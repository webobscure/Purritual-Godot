"""Refine the shipped C2 locomotion takes without a re-export of the body.
Usage: python tools/art/refine_feline_footfalls.py input.glb output.glb
Input: c2_cat.glb from 051a0dff, see docs/FELINE_FOOTFALLS.md.
NumPy + scipy; the runtime needs neither. No textures, meshes, rest bones,
scales, clip durations, captured/carried/thrown frames or gameplay are edited.
"""
import argparse
import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation

BASE = "5f31e63f09572a98a834aa4bf5b2beddd2ce7dcee568060def7b3b6d7a72bb4b"
UNIT, FLOOR = .0554, -2.8837
CHAINS = [
    ("Thigh_front_R", "Calf_Front_R", "Foot_front_L2.002"),
    ("Thigh_front_L", "Calf_Front_L", "Foot_front_L2"),
    ("Thigh_Back_R", "Calf_back_R", "Foot_Back_R"),
    ("Thigh_Back_L", "Calf_back_L", "Foot_Back_L"),
]


def bake(source: bytes) -> bytes:
    if hashlib.sha256(source).hexdigest() != BASE:
        raise ValueError("Expected the reviewed original C2 GLB, refusing to double-apply")
    out = bytearray(source)
    js_len = struct.unpack_from("<I", out, 12)[0]
    doc = json.loads(out[20:20+js_len])
    def acc(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        assert "byteStride" not in v and "sparse" not in a
        dim = {"SCALAR":1, "VEC2":2, "VEC3":3, "VEC4":4, "MAT4":16}[a["type"]]
        ty = {5121:"u1", 5123:"<u2", 5125:"<u4", 5126:"<f4"}[a["componentType"]]
        return np.frombuffer(out, dtype=ty, offset=28+js_len+v.get("byteOffset",0)+a.get("byteOffset",0),
                             count=a["count"]*dim).reshape(a["count"], dim)
    nodes = doc["nodes"]
    names = [n["name"] for n in nodes]
    chains = [[names.index(n) for n in c] for c in CHAINS]
    joints = doc["skins"][0]["joints"]
    inverse_bind = acc(doc["skins"][0]["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    body = doc["meshes"][0]["primitives"][0]
    attr = body["attributes"]
    shape = acc(attr["POSITION"]) + acc(body["targets"][1]["POSITION"])
    near = shape[:,1] < -1.6
    xyz = np.pad(shape[near], ((0,0),(0,1)), constant_values=1)
    ids = np.hstack([acc(attr["JOINTS_"+str(i)]) for i in range(2)])[near]
    weights = np.hstack([acc(attr["WEIGHTS_"+str(i)]) for i in range(2)])[near]
    feet = [(xyz[:,0]*side > 0) & ((xyz[:,2]>0)==fore) for fore in [True,False] for side in [-1,1]]
    parents = {child:i for i,n in enumerate(nodes) for child in n.get("children",[])}
    root = doc["scenes"][0]["nodes"][0]
    def fk(local):
        m=np.empty_like(local)
        def walk(i,parent):
            m[i]=parent @ local[i]
            for c in nodes[i].get("children",[]):walk(c,m[i])
        walk(root,np.eye(4))
        return m
    def pose_stats(m):
        p=np.einsum("nv,nvij,nj->ni", weights, (m[joints]@inverse_bind)[ids], xyz)
        return np.array([[p[f,1].min(),p[f,2].mean()] for f in feet])
    def arc(a,b):
        a=a/np.linalg.norm(a); b=b/np.linalg.norm(b)
        return Rotation.from_quat(np.r_[np.cross(a,b),1.+np.dot(a,b)]).as_matrix()
    # All bones of these four existing takes were sampled at an identical 24 Hz.
    for anim in doc["animations"]:
        name=anim["name"]
        if name not in ("walk","tired","run","flee"):continue
        samples = anim["samplers"]
        channels={(c["target"]["node"],c["target"]["path"]):acc(samples[c["sampler"]]["output"])
                  for c in anim["channels"]}
        frames=len(acc(samples[0]["input"]))
        for s in samples:
            assert len(acc(s["input"]))==frames and s.get("interpolation","LINEAR")=="LINEAR"
        locals0=[]; globally=[]; probes=[]
        for f in range(frames):
            local=np.tile(np.eye(4),(len(nodes),1,1))
            for i,n in enumerate(nodes):
                q=channels[(i,"rotation")][f] if (i,"rotation") in channels else n.get("rotation",[0,0,0,1])
                scale=channels[(i,"scale")][f] if (i,"scale") in channels else n.get("scale",[1,1,1])
                loc=channels[(i,"translation")][f] if (i,"translation") in channels else n.get("translation",[0,0,0])
                local[i,:3,:3]=Rotation.from_quat(q).as_matrix()@np.diag(scale);local[i,:3,3]=loc
            m=fk(local);locals0.append(local);globally.append(m);probes.append(pose_stats(m))
        probes=np.stack(probes)
        # Forward foot travel indicates swing. A planted pad instead recedes
        # under the moving animal. Clamp only penetrating pads in a gallop:
        # its existing unsupported/suspended phase is intentional.
        z=probes[:-1,:,1]
        velocity=(np.roll(z,-1,0)-np.roll(z,1,0))*.5
        lift=np.clip(velocity/np.maximum(np.max(velocity,axis=0),.001),0,1)
        lift=lift*lift*(3-2*lift)
        lift=np.concatenate((lift,lift[:1]))
        peak={"walk":.034,"tired":.020,"run":0.,"flee":0.}[name]
        def orient(local,m,b,new_world):
            parent=parents[b]; par=Rotation.from_matrix(m[parent,:3,:3]).as_matrix()
            scale=np.linalg.norm(local[b,:3,:3],axis=0)
            local[b,:3,:3]=par.T @ new_world @ np.diag(scale)
        for f in range(frames):
            local=locals0[f].copy(); m=globally[f]
            for foot,(a,b,c) in enumerate(chains):
                delta=max(0.,FLOOR+(.001+peak*lift[f,foot])/UNIT-probes[f,foot,0])
                if delta<.00001:continue
                delta=min(delta,.045/UNIT)
                orig_c=Rotation.from_matrix(m[c,:3,:3]).as_matrix()
                A,B,C=[m[i,:3,3].copy() for i in (a,b,c)]
                goal=C+np.array([0.,delta,0.])
                axis=goal-A
                l1,l2=np.linalg.norm(B-A),np.linalg.norm(C-B)
                d=np.clip(np.linalg.norm(axis),abs(l1-l2)+1e-4,l1+l2-1e-4)
                axis/=np.linalg.norm(axis);goal=A+d*axis
                pole=B-A-np.dot(B-A,axis)*axis;pole/=np.linalg.norm(pole)
                along=(l1*l1-l2*l2+d*d)/(2*d)
                knee=A+along*axis+np.sqrt(max(0,l1*l1-along*along))*pole
                orient(local,m,a,arc(B-A,knee-A)@Rotation.from_matrix(m[a,:3,:3]).as_matrix())
                m=fk(local)
                orient(local,m,b,arc(m[c,:3,3]-m[b,:3,3],goal-m[b,:3,3])@Rotation.from_matrix(m[b,:3,:3]).as_matrix())
                m=fk(local)
                orient(local,m,c,orig_c)
                for bone in (a,b,c):
                    q=Rotation.from_matrix(local[bone,:3,:3]).as_quat()
                    dst=channels[(bone,"rotation")]
                    dst[f]=q if np.dot(q,dst[f])>=0 else -q
                m=fk(local)
    return bytes(out)


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("input",type=Path);ap.add_argument("output",type=Path)
    args=ap.parse_args();result=bake(args.input.read_bytes());args.output.write_bytes(result)
    print(hashlib.sha256(result).hexdigest(),args.output)
