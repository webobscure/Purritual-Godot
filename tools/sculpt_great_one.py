#!/usr/bin/env python3
"""Dread sculpt of THE GREAT ONE's existing Fold rig; presentation geometry only.

Usage: python tools/sculpt_great_one.py ORIGINAL.glb OUTPUT.glb
ORIGINAL is the unmodified `build_great_one.py` export (052a3f3c7034 reference).
This post-sculpt works in glTF (+Y up, +Z front) to avoid re-exporting the 25 bind
poses and seven authored clips through a different Blender version. The original
BIN data remains byte-for-byte intact; appended accessors replace presentation
positions/normals/materials only. All original body/face joint and weight values
are retained. New ornamental fur/claw/crest planes use the original skeleton.
Run render_dread_boss.py in Blender to review the resulting real GLB.
Requires numpy (available in Blender Python as well as common modelling tools).
"""
from __future__ import annotations
import argparse
import copy
import hashlib
import json
import math
import struct
import sys
from pathlib import Path
import numpy as np

REFERENCE_SHA256 = 'd722186381bdd5324f3c1405e7e7c750622fa11d137a38fe1fcd1489220e542c'
COMPONENTS = {5121: '<u1', 5123: '<u2', 5125:'<u4', 5126:'<f4'}
WIDTH = {'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}

class GLB:
    def __init__(self,path):
        raw=Path(path).read_bytes()
        assert raw[:4]==b'glTF' and struct.unpack_from('<I',raw,4)[0]==2
        n,k=struct.unpack_from('<II',raw,12);assert k==0x4e4f534a
        self.doc=json.loads(raw[20:20+n]);m,k=struct.unpack_from('<II',raw,20+n);assert k==0x004e4942
        self.bin=bytearray(raw[28+n:28+n+m]);self.sha=hashlib.sha256(raw).hexdigest()
        self.initial_bin=bytes(self.bin);self.initial_doc=copy.deepcopy(self.doc)
    def array(self,i):
        a=self.doc['accessors'][i];v=self.doc['bufferViews'][a['bufferView']]
        dtype=np.dtype(COMPONENTS[a['componentType']]);w=WIDTH[a['type']]
        offset=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',dtype.itemsize*w)
        return np.ndarray((a['count'],w),dtype=dtype,buffer=self.bin,offset=offset,strides=(stride,dtype.itemsize)).copy()
    def append(self,arr,comp,kind,target=None,bounds=False):
        arr=np.ascontiguousarray(arr,dtype=COMPONENTS[comp]).reshape(-1,WIDTH[kind]);assert len(arr)>0
        self.bin.extend(b'\0'*(-len(self.bin)%4));offset=len(self.bin);data=arr.tobytes();self.bin.extend(data)
        view={'buffer':0,'byteOffset':offset,'byteLength':len(data)}
        if target:view['target']=target
        v=len(self.doc['bufferViews']);self.doc['bufferViews'].append(view)
        a={'bufferView':v,'componentType':comp,'count':len(arr),'type':kind}
        if bounds:a.update(min=arr.min(axis=0).tolist(),max=arr.max(axis=0).tolist())
        i=len(self.doc['accessors']);self.doc['accessors'].append(a);return i
    def write(self,path):
        self.bin.extend(b'\0'*(-len(self.bin)%4));self.doc['buffers'][0]['byteLength']=len(self.bin)
        js=json.dumps(self.doc,separators=(',',':'),ensure_ascii=True).encode();js+=b' '*(-len(js)%4)
        raw=struct.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(self.bin))+struct.pack('<II',len(js),0x4e4f534a)+js+struct.pack('<II',len(self.bin),0x004e4942)+self.bin
        Path(path).write_bytes(raw)

def material(g,name,srgb,rough=.9,metal=0):
    rgb=[v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in srgb]
    m={'name':name,'doubleSided':False,'pbrMetallicRoughness':{'baseColorFactor':rgb+[1],'roughnessFactor':rough,'metallicFactor':metal}}
    g.doc['materials'].append(m);return len(g.doc['materials'])-1

def smoothstep(a,b,x):
    t=float(np.clip((x-a)/(b-a),0,1));return t*t*(3-2*t)
def interp(y,knots):return float(np.interp(y,[k[0] for k in knots],[k[1] for k in knots]))
def normalise(x):return x/max(np.linalg.norm(x),1e-12)

def sculpt_body(p,js,ws,bones):
    """Keep support pads, tail length and ears folded. Sculpt large, not tiny, planes.
    Bone blends localise limb edits without affecting the skeleton or skin influences.
    """
    x,y,z=map(float,p);blend={k:0. for k in ('tail','paw','ear','body')}
    for j,w in zip(js,ws):
        name=bones[int(j)]
        kind='tail' if name.startswith('Tail') else 'paw' if name.startswith('Leg_') else 'ear' if name.startswith('Ear_') else 'body'
        blend[kind]+=float(w)
    # Broad shoulder and more compact haunch; avoid altering the bottom support rim.
    sx=interp(y,[(0,1),(.16,1),(.68,.88),(1.3,.87),(1.95,1.075),(2.55,1.13),(3.05,.86),(3.5,.94),(3.82,1.02),(4.12,.94),(4.59,1)])
    depth=interp(y,[(0,1),(.18,1),(.65,.94),(1.4,.91),(2.0,.96),(2.65,1.0),(3.1,.99),(3.5,.98),(4.3,.97),(4.59,1)])
    pivot=interp(y,[(0,-.35),(1,-.25),(2,-.04),(3,.34),(4.59,.4)])
    bx=x*sx;bz=pivot+(z-pivot)*depth
    # Mild square-superellipse brow/shoulder cross section, with a limited ridge.
    # Do not enlarge outer horizontal rest radius or crown height.
    a=math.atan2(z-pivot,x if abs(x)+abs(z-pivot)>1e-9 else 1e-9)
    plane=.045*math.cos(4*a)*(smoothstep(1.35,1.95,y)*(1-smoothstep(3.0,3.55,y))+.65*smoothstep(3.3,3.6,y)*(1-smoothstep(4.1,4.55,y)))
    bx*=1+plane;bz=pivot+(bz-pivot)*(1+plane)
    # More prominent sloping, angular upper brows; lower muzzle still square/short.
    brow=smoothstep(3.40,3.65,y)*(1-smoothstep(3.86,4.22,y))*smoothstep(.72,1.1,z)
    bz+=.075*brow
    # Clear two differently angled leg planes without moving pads or paw tip.
    px=math.copysign(.532,x)+(x-math.copysign(.532,x))*(1-.12*smoothstep(.22,.62,y)*(1-smoothstep(1.5,2.1,y)))
    pz=z-.045*smoothstep(.25,.65,y)*(1-smoothstep(1.65,2.1,y))*smoothstep(1.4,1.9,z)
    # Folded ears acquire a defined outer crease, not high horns.
    ex=math.copysign(min(.92,.76+(abs(x)-.76)*1.23+.022*smoothstep(4.30,4.48,y)),x)
    ey=min(4.58802557,y+.076*smoothstep(4.30,4.52,y));ez=.62+(z-.62)*1.34+.035
    by=y-.16*smoothstep(4.08,4.588,y)*(1-smoothstep(.72,1.04,abs(x)))
    # Tail length and support pads unchanged. Folded ears now interrupt the flattened crown.
    return np.array([blend['body']*bx+blend['paw']*px+blend['ear']*ex+blend['tail']*x,
                     blend['body']*by+blend['ear']*ey+(blend['paw']+blend['tail'])*y,
                     blend['body']*bz+blend['paw']*pz+blend['ear']*ez+blend['tail']*z])

def smoothed_normals(pos,old_pos,tris,old_norm):
    # Smooth across the original material boundaries, but blend toward broader
    # sculpted planes instead of the overly rounded plush highlight.
    accum={};keys=[tuple(np.round(v,5)) for v in old_pos]
    for i,j,k in tris:
        n=np.cross(pos[j]-pos[i],pos[k]-pos[i]);
        for v in (i,j,k):accum[keys[v]]=accum.get(keys[v],np.zeros(3))+n
    return np.array([normalise(accum.get(key,old_norm[i])) for i,key in enumerate(keys)])

def skin_at(g,position,name):
    return [g.doc['skins'][0]['joints'].index(next(i for i,n in enumerate(g.doc['nodes']) if n.get('name')==name)),0,0,0]

class Details:
    def __init__(self,g):self.g=g;self.data={}
    def tri(self,pts,mat,bone):
        p,j,w,n,idx=self.data.setdefault(mat,([],[],[],[],[]))
        pts=[np.asarray(q,float) for q in pts];normal=normalise(np.cross(pts[1]-pts[0],pts[2]-pts[0]));
        if np.linalg.norm(normal)<.9:return
        k=len(p);p.extend(pts);n.extend([normal]*3);j.extend([skin_at(self.g,q,bone) for q in pts]);w.extend([[1,0,0,0]]*3);idx.extend([k,k+1,k+2])
    def gem(self,base,tip,ridge,mat,bone):
        """A low relief four-sided, closed, angular fur/metal/keratin lock."""
        l,r=[np.array(p,float) for p in base];t=np.array(tip,float);f=np.array(ridge,float)
        b=(l+r+t)/3;b[2]-=.025
        # Triangles outward: automatic orientation relative to the closed interior.
        centre=(l+r+t+f+b)/5
        for tri in [(l,r,f),(r,t,f),(t,l,f),(l,b,r),(r,b,t),(t,b,l)]:
            a,c,d=tri
            if np.dot(np.cross(c-a,d-a),(a+c+d)/3-centre)<0:tri=(a,d,c)
            self.tri(tri,mat,bone)
    def cone(self,base,tip,radius,mat,bone,sides=5, bend=None):
        base=np.array(base,float);tip=np.array(tip,float);axis=normalise(tip-base)
        u=normalise(np.cross(axis,[0,1,0] if abs(axis[1])<.9 else [1,0,0]));v=np.cross(axis,u)
        mid=base+(tip-base)*.57+(np.asarray(bend) if bend else 0)
        rings=[[c+r*(math.cos(k*2*math.pi/sides)*u+math.sin(k*2*math.pi/sides)*v) for k in range(sides)] for c,r in [(base,radius),(mid,radius*.64)]]
        centre=(base+tip)/2
        for k in range(sides):
            h=(k+1)%sides
            faces=[(rings[0][k],rings[0][h],rings[1][h]),(rings[0][k],rings[1][h],rings[1][k]),(rings[1][k],rings[1][h],tip),(rings[0][k],base,rings[0][h])]
            for tri in faces:
                a,b,c=tri
                if np.dot(np.cross(b-a,c-a),(a+b+c)/3-centre)<0:tri=(a,c,b)
                self.tri(tri,mat,bone)
    def finish(self):
        g=self.g;prims=[]
        for mat,(pos,j,w,n,idx) in sorted(self.data.items()):
            attr={'POSITION':g.append(pos,5126,'VEC3',34962,True),'NORMAL':g.append(n,5126,'VEC3',34962),
                  'JOINTS_0':g.append(j,5121,'VEC4',34962),'WEIGHTS_0':g.append(w,5126,'VEC4',34962)}
            prims.append({'attributes':attr,'indices':g.append(idx,5123,'SCALAR',34963),'material':mat})
        i=len(g.doc['meshes']);g.doc['meshes'].append({'name':'GreatOne_DreadDetails','primitives':prims})
        n=len(g.doc['nodes']);g.doc['nodes'].append({'name':'GreatOne_DreadDetails','mesh':i,'skin':0})
        next(node for node in g.doc['nodes'] if node.get('name')=='GreatOne_Armature')['children'].append(n)


def run(src,dst,allow_other=False):
    g=GLB(src)
    if g.sha!=REFERENCE_SHA256 and not allow_other:
        raise SystemExit('Not the audited original Great One GLB; use --allow-equivalent only with a fresh original procedural export.')
    d=g.doc; bones=[d['nodes'][i]['name'] for i in d['skins'][0]['joints']]
    assert len(bones)==25 and {'Head','Jaw','Ear_L','Eye_R','PawTip_R','Leg_FrontR_Paw'}<=set(bones)
    assert len(d['animations'])==7 and len(d['meshes'])==10
    materials={m['name'].removeprefix('GreatOne_'):i for i,m in enumerate(d['materials'])}
    ash=material(g,'GreatOne_Ash',(.38,.315,.255),.94)
    shadow=material(g,'GreatOne_Shadow',(.145,.125,.11),.95)
    bronze=material(g,'GreatOne_AncientBronze',(.60,.39,.19),.54,.48)
    cream,pale,apricot=materials['Cream'],materials['Pale'],materials['Apricot']
    body=d['meshes'][0];p0=[];p1=[];nn=[];jj=[];ww=[];tt=[];old_mat=[]
    for pr in body['primitives']:
        a=pr['attributes'];p=g.array(a['POSITION']);j=g.array(a['JOINTS_0']);w=g.array(a['WEIGHTS_0']);n=g.array(a['NORMAL'])
        t=g.array(pr['indices']).reshape(-1,3)+len(p0)
        p0.extend(p);p1.extend([sculpt_body(v,js,ws,bones) for v,js,ws in zip(p,j,w)]);nn.extend(n);jj.extend(j);ww.extend(w);tt.extend(t);old_mat.extend([pr['material']]*len(t))
    p0,p1,nn,jj,ww,tt=map(np.asarray,(p0,p1,nn,jj,ww,tt)); assert len(p0)<65536
    nn1=smoothed_normals(p1,p0,tt,nn)
    # One coherent mantle with broad interpolated pigment planes, not triangle
    # islands. glTF vertex colors multiply the original palette Cream albedo.
    # The hit emissive channel is still the existing per-instance material flash.
    def srgb(rgb):
        return np.array([v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in rgb])
    mantle=srgb((.415,.355,.30));deep=srgb((.17,.145,.125));bone=srgb((.70,.60,.48));warm=srgb((.55,.44,.32));
    factor=np.array(d['materials'][cream]['pbrMetallicRoughness']['baseColorFactor'][:3])
    colors=[]
    for (x,y,z),n in zip(p1,nn1):
        ax=abs(x)
        back=.65*smoothstep(.22,.80,-n[2]);foot=.62*(1-smoothstep(.14,.80,y));
        col=mantle*(1-max(back,foot))+deep*max(back,foot)
        # The old longhair Fold identity: a light chest ruff and pale short muzzle
        # over a newly ashen coat, with large readable orbital shadow.
        ruff=smoothstep(.54,1.25,z)*smoothstep(1.70,2.38,y)*(1-smoothstep(3.12,3.55,y))*(1-smoothstep(.78,1.58,ax))
        muzzle=smoothstep(1.40,1.64,z)*(1-smoothstep(.29,.64,ax))*smoothstep(2.84,3.02,y)*(1-smoothstep(3.31,3.48,y))
        mask=smoothstep(.65,1.22,z)*smoothstep(3.12,3.36,y)*(1-smoothstep(3.78,4.06,y))*smoothstep(.10,.28,ax)*(1-smoothstep(.69,1.10,ax))
        crown=smoothstep(3.78,4.30,y)*(.30+.35*(1-smoothstep(.40,.98,ax)))
        col=col*(1-crown)+warm*crown
        col=col*(1-.82*ruff)+bone*(.82*ruff)
        col=col*(1-.94*muzzle)+bone*(.94*muzzle)
        col=col*(1-.93*mask)+deep*(.93*mask)
        # A broad shoulder/foreleg gradient, not checkerboard skin polygons.
        colors.append(np.r_[np.clip(col/factor,0,1),1.])
    attr={'POSITION':g.append(p1,5126,'VEC3',34962,True),'NORMAL':g.append(nn1,5126,'VEC3',34962),
          'JOINTS_0':g.append(jj,5121,'VEC4',34962),'WEIGHTS_0':g.append(ww,5126,'VEC4',34962),
          'COLOR_0':g.append(colors,5126,'VEC4',34962)}
    body['primitives']=[{'attributes':attr.copy(),'indices':g.append(tt.reshape(-1),5123,'SCALAR',34963),'material':cream}]

    # Predatory expression: oblique, low amber apertures; pupils are thin vertical slits.
    # Keep original facial rigid weights, original Eye_L/R/Jaw binding and materials.
    for mesh in d['meshes'][1:10]:
        name=mesh['name'];pr=mesh['primitives'][0];a=pr['attributes'];p=g.array(a['POSITION']).astype(float);n=g.array(a['NORMAL']).astype(float);lo,hi=p.min(axis=0),p.max(axis=0);c=(lo+hi)/2
        side=-1 if 'LMesh' in name else 1
        def f(v):
            x,y,z=v
            if 'Catchlight' in name:
                # Remove the oversized toy-like white dot; a tiny physically shaped glint remains.
                return c+(v-c)*.20+np.array((-.04*side,-.055,.025))
            if 'Pupil' in name:
                return np.array([side*.50+(x-side*.50)*.155,3.428+(y-3.428)*.50+.28*(abs(x)-.50),z+.025])
            if 'Eye' in name:
                return np.array([side*.50+(x-side*.50)*1.12,3.428+(y-3.428)*.42+.28*(abs(x)-.50),z+.035])
            if 'Lid' in name:
                # Heavier carved brow, inclined towards the nose. Less rounded overhang.
                return np.array([side*.50+(x-side*.50)*1.14,3.59+(y-c[1])*.53+.29*(abs(x)-.50),z+.026])
            if 'Nose' in name:
                # The Fold's small nose remains; slightly narrower and more triangular.
                return np.array([x*.78*(.70+.30*smoothstep(lo[1],hi[1],y)),c[1]+(y-c[1])*.90,z-.018])
            return v
        new=np.array([f(v) for v in p]);tri=g.array(pr['indices']).reshape(-1,3)
        new_n=smoothed_normals(new,p,tri,n)
        a['POSITION']=g.append(new,5126,'VEC3',34962,True);a['NORMAL']=g.append(new_n,5126,'VEC3',34962)
        if 'Lid' in name:pr['material']=shadow

    # Project actual sculpted body along +Z to lay the layered ruff on the surface.
    # Using actual triangle positions keeps the locks from floating independently.
    def front(x,y,default=1.1):
        best=-1e9
        for tri in tt:
            a,b,c=p1[tri];v=b-a;w=c-a;det=v[0]*w[1]-v[1]*w[0]
            if abs(det)<1e-8:continue
            u=((x-a[0])*w[1]-(y-a[1])*w[0])/det;v2=(v[0]*(y-a[1])-v[1]*(x-a[0]))/det
            if u>=-.00001 and v2>=-.00001 and u+v2<=1.00001:best=max(best,a[2]+u*v[2]+v2*w[2])
        return best if best>-1e8 else default
    det=Details(g)
    def face_pt(x,y,lift=.025):return (x,y,front(x,y)+lift)
    def tuft(l,r,t,ridge,mat,bone='Head',elev=.11):
        # Base sits slightly IN the fur; tip lies on surface and ridge catches broad lighting.
        det.gem([face_pt(*l,-.045),face_pt(*r,-.045)],face_pt(*t,.038),face_pt(*ridge,elev),mat,bone)

    for s,tag in [(-1,'L'),(1,'R')]:
        # Broad angular, inward-sloping brow planes blend into the dark socket.
        tuft((s*.19,3.51),(s*.88,3.80),(s*.82,3.51),(s*.51,3.65),ash,'Head',.085)
        # Thick carved fur locks (five-sided tapered volumes), embedded at the
        # base in the cheek/neck instead of thin triangular stickers. Large,
        # irregular rhythm: the silhouette reads at actual pulled-back size.
        det.cone(face_pt(s*1.10,3.14,-.12),(s*1.67,2.56,.84),.275,ash,'Cheek_'+tag,5,bend=(s*.07,.04,.10))
        det.cone(face_pt(s*.71,3.08,-.13),face_pt(s*1.04,2.43,.10),.28,ash,'Cheek_'+tag,5,bend=(s*.035,.015,.13))
        det.cone(face_pt(s*.33,2.87,-.13),face_pt(s*.59,2.24,.075),.235,ash,'Neck',5,bend=(0,.02,.13))
        # Short fang follows Jaw. No long tusk or open cartoon mouth.
        fangz=front(s*.28,3.10)
        det.cone((s*.29,3.10,fangz+.025),(s*.34,2.87,fangz+.075),.077,pale,'Jaw',5)
        # Three clearly visible, short keratin claws lie in the existing pad-to-tip
        # range; lower than the pad's top, never below ground.
        for k in (-1,0,1):
            x=s*.53+k*.20;y=.16;z=2.09-.055*abs(k)
            det.cone((x,y+.035,z),(x,y-.025,min(z+.205,2.2948)),.080,apricot,'Leg_Front'+tag+'_Paw',5,bend=(0,.038,.015))
    # A single central carved neck lock and a thick bronze diamond set into the
    # forehead. The eyes stay the focal point; there is no crown of tiny flags.
    det.cone(face_pt(0,2.84,-.13),face_pt(0,2.20,.10),.265,ash,'Neck',5,bend=(0,.02,.13))
    corners=[np.array(face_pt(*xy,-.028)) for xy in [(0,4.12),(-.21,3.91),(0,3.60),(.21,3.91)]]
    face=np.array(face_pt(0,3.92,.14));back=np.array(face_pt(0,3.89,-.075));centre=(face+back)/2
    for k in range(4):
        a,b=corners[k],corners[(k+1)%4]
        for tri in [(a,b,face),(b,a,back)]:
            x,y,z=tri
            if np.dot(np.cross(y-x,z-x),(x+y+z)/3-centre)<0:tri=(x,z,y)
            det.tri(tri,bronze,'Head')
    det.finish()

    # Explicit invariants: binary animation accessors, skin, existing node transforms,
    # original geometry influence values, and original material palette are unmodified.
    old=g.initial_doc
    assert g.doc['animations']==old['animations'] and g.doc['skins']==old['skins']
    assert bytes(g.bin[:len(g.initial_bin)])==g.initial_bin
    for i,n in enumerate(old['nodes']):
        if n.get('name')=='GreatOne_Armature':continue
        assert g.doc['nodes'][i]==n
    assert np.array_equal(g.array(attr['JOINTS_0']),jj)
    assert np.array_equal(g.array(attr['WEIGHTS_0']),ww)
    assert np.abs(g.array(attr['WEIGHTS_0']).sum(axis=1)-1).max()<1e-4
    assert len(g.doc['materials'])==len(old['materials'])+3
    g.write(dst)
    print('Original SHA256:',g.sha)
    print('Candidate SHA256:',hashlib.sha256(Path(dst).read_bytes()).hexdigest())
    print('Existing rig, inverse bind matrices, animations, original binary preserved; body vertices:',len(p1),'original triangles:',len(tt),'new detail triangles:',sum(len(v[-1])//3 for v in det.data.values()))
    print('Rest body bounds',p1.min(axis=0),p1.max(axis=0),'body material:',g.doc['materials'][cream]['name'])

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('original');parser.add_argument('output');parser.add_argument('--allow-equivalent',action='store_true');args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else sys.argv[1:])
    if Path(args.original).resolve()==Path(args.output).resolve():raise SystemExit('Keep the original input and candidate output separate.')
    run(args.original,args.output,args.allow_equivalent)
