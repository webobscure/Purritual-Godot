#!/usr/bin/env python3
"""Cold smoke Fold and ash-painted Oracle: edit COLOR_0 floats on exact source only.

Usage: python3 tools/art/darken_ritual_bosses.py BASE_PROJECT TARGET_PROJECT
The target project may equal the baseline; re-running on altered files is refused.
"""
from pathlib import Path
import struct, json, hashlib, sys
import numpy as np

FILES = {
    "fold": ("assets/models/great_one/export/great_one.glb","d40fa69ac56a1b78658f9fffcd6ad95c12ee718bfd126e87c8fc246d21b1d18c"),
    "oracle": ("assets/models/great_one/oracle/oracle_natural.glb","73eb39005d396a71f7cf35ddbbc524c1376e7e777155bcc6612378dd8d7ef72b"),
}
def smooth(a,b,x):
    t = np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)
def srgb(c):
    return np.where(c<.0031308,12.92*c,1.055*np.maximum(c,0)**(1/2.4)-.055)
def linear(c):
    return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def ramp(value, stops, pigments):
    return np.stack([np.interp(value,stops,np.array(pigments)[:,i]/255) for i in range(3)],axis=1)
def blend(c,target,w):
    return c+(np.array(target)-c)*np.asarray(w).reshape(-1,1)

def finish(breed, material, rgb, p, normal):
    x,y,z=p.T; nx,ny,nz=normal.T
    gray=rgb @ [.2126,.7152,.0722]
    if breed=="fold":
        if material=="GreatOne_Cream":
            # Broad black-smoke dorsal mantle; guard hairs retain the original
            # ticked undercoat, with smoke-taupe rather than chalk on the bib.
            c=ramp(gray,[0,.19,.32,.49,.63,.81,1],[(4,6,9),(22,23,26),(41,42,45),(66,67,69),(99,95,90),(154,144,129),(186,172,151)])
            c+=.12*(rgb-gray[:,None])
            silver=np.clip(ny,0,1)**1.4
            c+=silver[:,None]*np.array([.052,.057,.063])*(.48+.52*smooth(1.7,3.8,y))[:,None]
            return c
        if material=="GreatOne_Eye": return rgb*[.95,.80,.69]
        if material=="GreatOne_Nose": return rgb*[.62,.65,.69]
        if material=="GreatOne_Ash": return rgb*[.74,.81,.90]
        return rgb*[.90,.90,.86]
    if material=="OracleIris": return rgb*[.94,.88,.70]
    if material=="OracleFace": return rgb*[.85,.78,.85]
    # The razor-thin brow and cheek seals stain the skin, not emissive decals:
    # paired descending arcs are anchored in the existing anatomical coordinates.
    hz=(-z-1.09)/.99; hy=(y-3.04)/.99; hx=np.abs(x)/.99
    c=ramp(gray,[0,.18,.32,.46,.59,.79,1],[(6,7,10),(30,28,34),(52,47,55),(85,75,87),(118,105,117),(162,148,150),(190,178,180)])
    c+=.085*(rgb-gray[:,None])
    v=.036*np.clip(ny,0,1)**1.2+.013*np.exp(-((hx-.40)/.19)**2)*smooth(.29,.64,hz)
    c+=v[:,None]*np.array([.80,.89,1.03])
    line=np.exp(-((hx-(.085+.30*(.57-hy)))/.025)**2)*smooth(.18,.28,hy)*(1-smooth(.53,.61,hy))
    cheek=np.exp(-((hy-(-.03-.45*(hx-.45)))/.020)**2)*smooth(.40,.48,hx)*(1-smooth(.61,.71,hx))
    w=(line+.72*cheek)*smooth(.18,.47,hz)
    return blend(c,[.286,.233,.197],np.minimum(.62,w*.62))

def run(breed,base,target):
    rel,expected=FILES[breed]; raw=(base/rel).read_bytes()
    if hashlib.sha256(raw).hexdigest()!=expected: raise ValueError(f"{breed}: exact undyed anatomy required")
    buf=bytearray(raw)
    jl=struct.unpack_from("<I",buf,12)[0];doc=json.loads(buf[20:20+jl]);bin_off=28+jl
    def array(ai):
        a=doc['accessors'][ai];v=doc['bufferViews'][a['bufferView']]
        n={'VEC3':3,'VEC4':4}[a['type']]
        assert a['componentType']==5126 and v.get('byteStride',n*4)==n*4
        off=bin_off+v.get('byteOffset',0)+a.get('byteOffset',0)
        return np.frombuffer(buf,dtype='<f4',count=a['count']*n,offset=off).reshape(-1,n),off
    permitted=np.zeros(len(buf),dtype=bool);visited=set();n=0
    for m in doc['meshes']:
        for prim in m['primitives']:
            a=prim['attributes']; col,off=array(a['COLOR_0']);p,_=array(a['POSITION']);nor,_=array(a['NORMAL'])
            assert a['COLOR_0'] not in visited;visited.add(a['COLOR_0']);n+=len(col)
            mat=doc['materials'][prim['material']]
            factor=np.array(mat['pbrMetallicRoughness'].get('baseColorFactor',[1]*4)[:3])
            c=srgb(col[:,:3].astype(float)*factor)
            dest=finish(breed,mat['name'],c,p.astype(float),nor.astype(float))
            col[:,:3]=np.clip(linear(np.clip(dest,0,1))/np.maximum(factor,.00001),0,1)
            permitted[off:off+16*len(col)].reshape(-1,16)[:,:12]=True
    same=np.frombuffer(raw,'u1')==np.frombuffer(buf,'u1')
    assert np.all(same|permitted) and len(visited)==(16 if breed=='fold' else 4)
    (target/rel).write_bytes(buf)
    print(breed,n,"vertices;",len(visited),"COLOR_0 only;",int((~same).sum()),"bytes; sha256",hashlib.sha256(buf).hexdigest())
if __name__=="__main__":
    for breed in FILES:run(breed,Path(sys.argv[1]),Path(sys.argv[2]))
