#!/usr/bin/env python3
"""Second-pass natural feline proportions from the verified first-pass C2 GLB.

No new source or mesh topology. Rewrite only the six prior appended anatomy
morph POSITION/NORMAL blocks and their bounds; original 1,012,448 byte C2
binary, original UV/skin/rig/animations/Fat and all mesh/material indices stay
identical. A composed local smooth warp retains actual foot floor/tail/physical
scale and makes visually longer legs through adult chest/waist geometry.
"""
from __future__ import annotations
import argparse,hashlib,json,struct
from pathlib import Path
import numpy as np
from PIL import Image,ImageFilter
from build_ritual_feline_morph import GLB,smooth
PREFIX=1012448
FIRST_SHA='f91387bf73c1b6ae9080d44a71dbbc53d4574751c6eafbfaf1ed572880eef1e8'
EYES=(np.array([.42808,1.93466,3.90783]),np.array([-.41971,1.93247,3.90894]))

def load_pilot(path):
    g=GLB.__new__(GLB);g.original=Path(path).read_bytes()
    assert hashlib.sha256(g.original).hexdigest()==FIRST_SHA,'Use exact accepted seven-type first-pass C2 source.'
    ln,typ=struct.unpack_from('<I4s',g.original,12);assert typ==b'JSON';g.json=json.loads(g.original[20:20+ln]);size,typ=struct.unpack_from('<I4s',g.original,20+ln);assert typ==b'BIN\0';g.bin=bytearray(g.original[28+ln:28+ln+size]);g.prefix=bytes(g.bin[:PREFIX]);return g

def warp(points,body=True):
    p=np.asarray(points,dtype=np.float64);q=p.copy()
    # True smaller, less round eye geometry, matching orbit warp on both
    # meshes. Adjacent BODY-only upper/lower eyelid folds sit forward of
    # the globe, so the aperture is a shaped skin rim, not a painted bead.
    for center in EYES:
        d=p-center;dx,dy,dz=d.T;r=np.linalg.norm(d,axis=1);w=1-smooth(.25,.78,r)
        q+=d*np.array([-.015,-.055,-.015])*w[:,None]
        q[:,2]-=.035*w
        if body:
            upper=np.exp(-((dy-.25)/.15)**2-(dx/.30)**2)*smooth(.02,.23,dz)*(1-smooth(.37,.60,dz))
            lower=np.exp(-((dy+.19)/.14)**2-(dx/.29)**2)*smooth(.02,.23,dz)*(1-smooth(.35,.60,dz))
            q[:,2]+=.038*upper+.022*lower
            q[:,1]-=.012*upper;q[:,1]+=.008*lower
    x,y,z=q.T;ax=np.abs(x);out=q.copy()
    # Adult cat skull: less cranial dome, a clear forehead-nasal slope,
    # substantial cheek/jaw and separate forward whisker pads. Keep the
    # old nose-tip envelope, rather than ballooning the whole head.
    skull=smooth(2.25,3.02,z)*smooth(.27,.80,y)
    crown=smooth(2.05,2.70,y)*skull
    ears=smooth(2.36,3.23,y)*smooth(.57,1.00,ax)*smooth(2.35,2.92,z)
    out[:,0]=x*(1-.055*skull-.055*ears)
    out[:,1]=y-.22*crown*(1-.65*ears)-.15*ears
    out[:,2]=z-.15*crown*(1-.50*ears)
    bridge=smooth(4.10,4.70,z)*smooth(1.33,1.92,y)
    out[:,2]-=.12*bridge
    # A shorter feline nose-to-pad distance and distinct convex cheek pads.
    leather=smooth(4.59,4.86,z)*(1-smooth(1.33,1.69,y))
    out[:,2]-=.06*leather
    cheek=np.exp(-((ax-.65)/.48)**2-((y-1.42)/.55)**2-((z-3.85)/.61)**2)
    pad=np.exp(-((ax-.39)/.27)**2-((y-1.20)/.28)**2-((z-4.43)/.41)**2)
    out[:,0]+=np.sign(x)*(.055*cheek+.14*pad)
    out[:,2]+=.165*pad*(1-smooth(4.52,4.86,z))
    chin=np.exp(-(x/.45)**2-((y-.91)/.25)**2-((z-4.46)/.33)**2)
    out[:,1]+=.10*chin-.018*pad
    # Natural narrow ribcage with deeper shoulder flank but a much higher
    # tucked abdomen. Real apparent leg length increases without moving a
    # bone, foot contact Y, collision, original carry socket, or gait.
    trunk=smooth(-2.16,-1.57,z)*(1-smooth(1.02,1.83,z))*smooth(-1.66,-.81,y)*(1-smooth(1.75,2.43,y))
    out[:,0]*=1-.19*trunk
    # Rounded hindquarter musculature and shoulders stay broader than waist,
    # but no broad toy barrel at hip/cervical saddle.
    hip=smooth(-3.00,-2.62,z)*(1-smooth(-1.32,-.82,z))*smooth(-1.25,-.25,y)*(1-smooth(1.70,2.4,y))
    shoulder=smooth(.74,1.35,z)*(1-smooth(2.15,2.65,z))*smooth(-1.00,-.24,y)*(1-smooth(1.70,2.40,y))
    out[:,0]*=1-.10*hip-.10*shoulder
    belly=smooth(-1.62,-1.05,z)*(1-smooth(.62,1.31,z))*smooth(-1.55,-1.14,y)*(1-smooth(-.52,.88,y))
    out[:,1]+=.63*belly
    # Lean foreleg/hock shafts with slightly broader real paw ends. Preserve
    # each side's stance and entire original paw floor/Z support.
    legs=(1-smooth(-.91,-.26,y))*np.maximum(smooth(1.03,1.52,z),1-smooth(-1.74,-1.19,z))
    shaft=smooth(-2.70,-2.36,y)*(1-smooth(-1.17,-.55,y))
    paw=1-smooth(-2.74,-2.35,y)
    out[:,0]-=(x-np.sign(x)*.56)*legs*(.19*shaft+.09*paw)
    return out

def normals(points,n,body):
    eps=1e-4;J=np.stack([(warp(points+e,body)-warp(points-e,body))/(2*eps) for e in np.eye(3)*eps],axis=2)
    det=np.linalg.det(J);assert np.isfinite(det).all() and det.min()>.10,('non-injective composed local warp',float(det.min()))
    result=np.linalg.solve(J.transpose(0,2,1),n[:,:,None])[:,:,0];result/=np.maximum(np.linalg.norm(result,axis=1)[:,None],1e-10)
    return result,float(det.min())

def overwrite(g,idx,values,bounds=False):
    a=g.json['accessors'][idx];v=g.json['bufferViews'][a['bufferView']];off=v['byteOffset'];data=np.asarray(values,dtype='<f4').tobytes()
    assert off>=PREFIX and len(data)==v['byteLength'] and len(values)==a['count'];g.bin[off:off+len(data)]=data
    if bounds:a.update(min=np.asarray(values).min(0).tolist(),max=np.asarray(values).max(0).tolist())

def hashbytes(x):return hashlib.sha256(x).hexdigest()

def _value_noise(pos):
    # Deterministic float value noise, no user/run RNG or external bitmap.
    integer=np.floor(pos).astype(np.int64);w=pos-integer;w=w*w*(3-w*2)
    result=np.zeros(len(pos),dtype=np.float64)
    for a in range(2):
        for b in range(2):
            for c in range(2):
                k=integer+np.array([a,b,c]);h=(k[:,0]*73856093 ^ k[:,1]*19349663 ^ k[:,2]*83492791)&0xffffffff
                h=(h^(h>>13))*1274126177&0xffffffff;h=(h^(h>>16))&0xffffffff
                weight=(w[:,0] if a else 1-w[:,0])*(w[:,1] if b else 1-w[:,1])*(w[:,2] if c else 1-w[:,2]);result+=(h.astype(np.float64)/4294967295-.5)*weight
    return result

def texture_atlas(g,path,size=1024):
    # Texture detail is original native geometry-directed fur pigment, not
    # arbitrary photographic footage. B channel varies along real surface
    # coordinate flow: back/cheeks longitudinal, paws and raised tail axial.
    # R channel is the distinct triangular nose; A is lip/philtrum, tiny
    # follicle marks and skin-lid rim pigment (data, not transparency). G
    # softly shades existing inner ear surfaces.
    pr=g.json['meshes'][0]['primitives'][0];attrs=pr['attributes'];p=g.read(attrs['POSITION']);n=g.read(attrs['NORMAL']);uv=g.read(attrs['TEXCOORD_0']);tris=g.read(pr['indices']).reshape(-1,3)
    field=np.zeros((size,size,3),np.float32);normal=np.zeros_like(field);valid=np.zeros((size,size),bool)
    for tri in tris:
        pts=uv[tri]*(size-1);lo=np.maximum(np.floor(pts.min(0)).astype(int),0);hi=np.minimum(np.ceil(pts.max(0)).astype(int),size-1)
        if np.any(hi<lo):continue
        a,b,c=pts;u=b-a;v=c-a;den=u[0]*v[1]-u[1]*v[0]
        if abs(den)<1e-8:continue
        gx,gy=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1));dx=gx-a[0];dy=gy-a[1];wb=(dx*v[1]-dy*v[0])/den;wc=(u[0]*dy-u[1]*dx)/den;wa=1-wb-wc;inside=(wa>=-.002)&(wb>=-.002)&(wc>=-.002)
        tile=np.s_[lo[1]:hi[1]+1,lo[0]:hi[0]+1];w=np.stack([wa,wb,wc],axis=-1)
        field[tile][inside]=(w@p[tri])[inside];normal[tile][inside]=(w@n[tri])[inside];valid[tile]|=inside
    pp=field[valid].astype(float);nn=normal[valid];x,y,z=pp.T;ax=np.abs(x)
    along=pp.copy();along[:,2]+=np.where(z>2.6,.30*ax-.16*y,0.)
    body_grain=.57*_value_noise(along*np.array([42.,37.,5.5]))+.27*_value_noise(along*np.array([19.,23.,3.1])+17)+.16*_value_noise(pp*np.array([6.,7.,2.]))
    leg_grain=.62*_value_noise(pp*np.array([39.,5.5,35.])+29)+.38*_value_noise(pp*np.array([16.,3.,15.])+7)
    axial=np.maximum(1-smooth(-1.3,-.55,y),(1-smooth(-2.9,-2.35,z))*smooth(.1,1.0,y));grain=np.clip(.5+1.23*((1-axial)*body_grain+axial*leg_grain),.05,.95)
    nose_width=.13+.105*smooth(1.13,1.43,y)
    nose=smooth(4.52,4.77,z)*smooth(1.08,1.22,y)*(1-smooth(1.43,1.56,y))*(1-smooth(nose_width-.025,nose_width+.045,ax))
    phil=.45*np.exp(-(x/.045)**2)*smooth(.99,1.08,y)*(1-smooth(1.29,1.38,y))*smooth(4.46,4.65,z)
    mouth=.39*np.exp(-((y-(.96+.065*ax))/.045)**2)*smooth(4.29,4.51,z)*(1-smooth(.54,.80,ax))
    follicles=np.zeros(len(pp))
    for cx,cy in [(.25,1.22),(.40,1.27),(.32,1.12),(.47,1.15),(.37,1.35)]:
        follicles=np.maximum(follicles,.36*np.exp(-((ax-cx)/.032)**2-((y-cy)/.035)**2)*smooth(4.29,4.48,z)*(1-smooth(4.70,4.86,z)))
    lids=np.zeros(len(pp))
    for center in (np.array([.5095,1.9732,3.9609]),np.array([-.4896,1.9750,3.9628])):
        dx,dy,dz=(pp-center).T;r=np.sqrt((dx/.32)**2+(dy/.25)**2)
        lids=np.maximum(lids,.29*np.exp(-((r-1.10)/.22)**2)*smooth(.04,.27,dz)*(1-smooth(.43,.64,dz)))
    ear=smooth(2.58,3.10,y)*(1-smooth(3.88,4.25,z))*smooth(.72,1.02,ax)*(1-smooth(1.60,1.87,ax))*smooth(.06,.68,nn[:,2]);ear*=.88+.20*grain
    rgb=np.zeros((size,size,4),np.float32);rgb[:,:,2]=.5;rgb[valid]=np.stack([nose,ear,grain,np.maximum.reduce([phil,mouth,follicles,lids])],axis=1)
    # Four nearest-border dilations fill only previously vacant UV texels,
    # preserving seamless physical-coordinate grain inside actual islands.
    for _ in range(4):
        for axis,shift in [(0,1),(0,-1),(1,1),(1,-1)]:
            ext=np.roll(valid,shift,axis);fill=ext&~valid
            if axis==0:fill[0 if shift==1 else -1,:]=False
            else:fill[:,0 if shift==1 else -1]=False
            rgb[fill]=np.roll(rgb,shift,axis)[fill];valid|=fill
    pixels=np.round(np.clip(rgb,0,1)*255).astype('uint8');Image.fromarray(pixels,'RGBA').save(path,optimize=True)
    return {'size':size,'nose_pixels':int(np.count_nonzero(pixels[:,:,0]>48)),'crease_pixels':int(np.count_nonzero(pixels[:,:,3]>28)),'ear_pixels':int(np.count_nonzero(pixels[:,:,1]>48)),'grain_range':[int(pixels[:,:,2].min()),int(pixels[:,:,2].max())],'sha256':hashbytes(Path(path).read_bytes())}

def generate(source,out,texture,report):
    g=load_pilot(source);summary={'first_sha':hashbytes(g.original),'original_binary_sha':hashbytes(g.prefix),'meshes':[]}
    for i,mesh in enumerate(g.json['meshes']):
        for pr in mesh['primitives']:
            attrs=pr['attributes'];p=g.read(attrs['POSITION']).astype(np.float64);n=g.read(attrs['NORMAL']).astype(np.float64);t=pr['targets'][-1]
            old=p+g.read(t['POSITION']);old_n=n+g.read(t['NORMAL']);old_n/=np.maximum(np.linalg.norm(old_n,axis=1)[:,None],1e-10)
            q=warp(old,i==0);nn,det=normals(old,old_n,i==0)
            overwrite(g,t['POSITION'],q-p,True);overwrite(g,t['NORMAL'],nn-n)
            summary['meshes'].append({'mesh':mesh['name'],'count':len(p),'jacobian_min':det,'first_min':old.min(0).tolist(),'first_max':old.max(0).tolist(),'new_min':q.min(0).tolist(),'new_max':q.max(0).tolist(),'max_motion':float(np.linalg.norm(q-old,axis=1).max())})
    g.save(out)
    summary['texture']=texture_atlas(g,texture)
    summary['output_sha']=hashbytes(Path(out).read_bytes());Path(report).write_text(json.dumps(summary,indent=2)+'\n');print(json.dumps(summary,indent=2))

if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('source');ap.add_argument('out');ap.add_argument('texture');ap.add_argument('--report',required=True);a=ap.parse_args();generate(a.source,a.out,a.texture,a.report)
