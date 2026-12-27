#!/usr/bin/env python3
"""Bake the original orange tabby stripe field into the existing C2 rig's UVs.
Development only: Python + numpy + Pillow. Runtime uses the small PNG, so stripes
stay fixed to the skin through animations, sharing the existing coat shader.
"""
from pathlib import Path
import json, struct
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
EXPORT = ROOT / "assets/models/cats/c2_cat/export"
SIZE = 512

def smooth(lo, hi, x):
    z = np.clip((x-lo)/(hi-lo), 0.0, 1.0)
    return z*z*(3-2*z)

def main():
    glb=(EXPORT/'c2_cat.glb').read_bytes()
    n, tag=struct.unpack_from('<I4s',glb,12)
    assert tag==b'JSON'
    data=json.loads(glb[20:20+n]); off=20+n
    length,tag=struct.unpack_from('<I4s',glb,off)
    assert tag==b'BIN\x00'
    buf=glb[off+8:off+8+length]
    def accessor(i):
        a=data['accessors'][i]; v=data['bufferViews'][a['bufferView']]
        dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]
        ncomp={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
        item=np.dtype(dtype).itemsize
        stride=v.get('byteStride',item*ncomp)
        return np.ndarray((a['count'],ncomp),dtype=dtype,buffer=buf,
            offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(stride,item)).copy()
    body=next(x for x in data['nodes'] if x.get('name')=='Body')
    mesh=data['meshes'][body['mesh']]['primitives'][0]
    pos=accessor(mesh['attributes']['POSITION']); uv=accessor(mesh['attributes']['TEXCOORD_0'])*SIZE
    idx=accessor(mesh['indices']).reshape(-1,3)
    out=np.zeros((SIZE,SIZE,3),np.uint8); covered=np.zeros((SIZE,SIZE),bool)
    for tri in idx:
        a,b,c=uv[tri]; lo=np.maximum(np.floor(np.min([a,b,c],axis=0)).astype(int),0)
        hi=np.minimum(np.ceil(np.max([a,b,c],axis=0)).astype(int),SIZE-1)
        if np.any(hi<lo):continue
        yy,xx=np.mgrid[lo[1]:hi[1]+1,lo[0]:hi[0]+1]
        px=xx+.5-a[0]; py=yy+.5-a[1]; ab=b-a; ac=c-a
        det=ab[0]*ac[1]-ab[1]*ac[0]
        if abs(det)<1e-8:continue
        v=(px*ac[1]-py*ac[0])/det; w=(ab[0]*py-ab[1]*px)/det
        hit=(v>=-1e-5)&(w>=-1e-5)&(v+w<=1.00001)
        if not hit.any():continue
        p=pos[tri[0]]+(pos[tri[1]]-pos[tri[0]])*v[hit,None]+(pos[tri[2]]-pos[tri[0]])*w[hit,None]
        x,y,z=p.T
        # Broad transverse flank and tail bars; the slight curve narrows onto
        # the belly. Head has a distinct forehead chevron and cheek strokes.
        flank=np.cos(z*2.85+.65*np.sin(y*1.25+abs(x)*.8))
        head=np.cos(abs(x)*4.8+(y-2.0)*.95+z*.55)
        cheek=np.cos(y*4.25+z*1.15)
        hmix=smooth(2.15,3.05,z)
        head=np.where(y>1.55,head,cheek)
        phase=flank*(1-hmix)+head*hmix
        amount=smooth(-2.2,-.25,y)*.82+.18
        bar=smooth(.20,.73,phase)*amount
        core=smooth(.83,.99,phase)*amount*.76
        pixels=np.stack((bar,core,np.zeros_like(bar)),axis=-1)
        out[yy[hit],xx[hit]]=np.round(np.clip(pixels,0,1)*255).astype(np.uint8)
        covered[yy[hit],xx[hit]]=True
    # Pad the UV islands for filtered/mipmapped sampling; never overwrite
    # covered texels or blur the actual stripe edges.
    for _i in range(3):
        wider=np.asarray(Image.fromarray(covered.astype(np.uint8)*255).filter(ImageFilter.MaxFilter(3)))>0
        grown=np.asarray(Image.fromarray(out).filter(ImageFilter.MaxFilter(3)))
        out[wider & ~covered]=grown[wider & ~covered]
        covered=wider
    Image.fromarray(out,'RGB').save(EXPORT/'orange_tabby_mask.png',optimize=True)
    print('orange tabby coverage',int(np.count_nonzero(out[:,:,0])), 'dark core',int(np.count_nonzero(out[:,:,1])))

if __name__=='__main__':main()
