"""Offline diagnostic for the production mesh, not a simulator or runtime.
Build the unmerged, EXACT authored pieces, apply bone matrices measured during
actual Skeleton3D.skeleton_updated. BVH overlap compares skinned triangles
past the shoulder sewing line against the external mantle/yoke fabric.
Usage: blender -b --factory-startup --python-exit-code 1 --python tools/audit_cultist_cloth.py -- --rig <capture/skin.json>
"""
import json,sys,os
from pathlib import Path
import math
import bpy
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
sys.path.insert(0,str(Path(__file__).parent))
import build_cultist_proto as b
from collections import defaultdict, Counter

def build():
    # Keep precisely the components of main() relevant to the overlap audit.
    coll=b.mk.scene_setup(b.COLLECTION);m=b.materials();o=[]
    o+=b.build_robe(coll,m);o+=b.build_sleeves(coll,m)
    split=hasattr(b,"build_split_yoke")
    o+=b.build_split_yoke(coll,m) if split else b.build_capelet(coll,m)
    b.production_tailoring(o)
    if split:o+=b.build_shoulder_mantles(coll,m,o)
    parts={}
    for part in o:
        part.data.calc_loop_triangles()
        name=part.name.removeprefix(b.PREFIX+"_")
        # Blender -> glTF/Godot skeleton space, same skin matrices as capture.
        verts=[Vector((v.co.x,v.co.z,-v.co.y)) for v in part.data.vertices]
        weights=[b.weights_for_vertex(part,v) if hasattr(b,"weights_for_vertex") else b._weights_for(part.name,v.co) for v in part.data.vertices]
        weights=[{k:w/sum(x for x in d.values() if x>1e-4) for k,w in d.items() if w>1e-4} for d in weights]
        faces=[tuple(t.vertices) for t in part.data.loop_triangles]
        if name.startswith(("Sleeve","Cuff","Hand")):
            s=name[-1];sh=b.SH_L if s=="L" else b.SH_R;hand=b.HAND_L if s=="L" else b.HAND_R
            axis=(hand-sh).normalized()
            # Intended shoulder sewing overlap is not a cloth collision.
            # Ignore all triangles that touch the first 45mm of arm axis (16%).
            along=[(v.co-sh).dot(axis) for v in part.data.vertices]
            faces=[f for f in faces if min(along[i] for i in f)>=float(os.environ.get("CULTIST_AUDIT_SEAM",".045"))]
        parts[name]=(verts,weights,faces)
    return parts

def matrix(rows):
    # JSON stores basis columns and origin.
    return Matrix((rows[0]+[0.],rows[1]+[0.],rows[2]+[0.],rows[3]+[1.])).transposed()

def audit(path):
    parts=build();records=json.loads(path.read_text())
    out=defaultdict(Counter)
    maxima=defaultdict(lambda:(-1,-1))
    by_stage=defaultdict(lambda:defaultdict(int))
    failures=defaultdict(list)
    detail=Counter()
    for record in records:
        # Exact linear skinning; all four effective weights were normalized in builder.
        mats={k:matrix(v) for k,v in record['skin'].items()}
        trees={}
        for name,(verts,weights,faces) in parts.items():
            vertices=[sum((mats[bone]@v * w for bone,w in ws.items()),Vector((0,0,0))) for v,ws in zip(verts,weights)]
            if faces:trees[name]=BVHTree.FromPolygons(vertices,faces,all_triangles=True,epsilon=0.)
        labels=defaultdict(int)
        stage=record["stage"]
        for side in ('L','R'):
            moving=[(k,t) for k,t in trees.items() if k.endswith(side) and k.startswith(('Sleeve','Cuff','Hand'))]
            for name,other in trees.items():
                group=('fixed_yoke' if name.startswith(('Capelet','Yoke')) else 'own_mantle' if name.startswith('Mantle') and name.endswith(side) else 'opposite_mantle' if name.startswith('Mantle') else 'torso' if name=='Robe' else '')
                if not group:continue
                for moving_name,mesh in moving:
                    pairs=len(mesh.overlap(other))
                    labels[group]+=pairs
                    if pairs and group in ("torso","fixed_yoke","own_mantle","opposite_mantle"):detail[stage,f"{moving_name}/{name}"]+=pairs
        for k in ('fixed_yoke','own_mantle','opposite_mantle','torso'):
            n=labels[k];by_stage[stage][k]+=int(n>0)
            out[k]['samples']+=1;out[k]['frames_crossing']+=int(n>0);out[k]['pairs']+=n
            if n>maxima[k][0]:maxima[k]=(n,record['frame'])
            if n>0:failures[k].append((stage,record['frame'],n))
    print("SOURCE",path,"sample_count",len(records),"part_count",len(parts))
    for k,v in out.items():print(k,dict(v),'peak',maxima[k])
    for stage,v in by_stage.items():print(stage,dict(v))
    for k,v in failures.items():print('worst',k,sorted(v,key=lambda x:x[2],reverse=True)[:5])
    print('piece totals',detail.most_common(24))
    return dict(out)
if __name__=="__main__":
    args=sys.argv[sys.argv.index('--')+1:]
    result=audit(Path(args[-1]))
    if '--assert-clear' in args:
        records=json.loads(Path(args[-1]).read_text())
        modes={r['stage'] for r in records}
        assert {'run','turn','slash','cast','catch','carry','throw','dash'} <= modes and len(records)>150
        for group in ('fixed_yoke','own_mantle','opposite_mantle'):
            assert result[group]['frames_crossing']==0,(group,result[group])
        print('RESULT: ALL PASS (sampled outer mantle clearance)')
