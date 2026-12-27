#!/usr/bin/env python3
"""Append a reversible adult-feline artistic morph to PURRITUAL's existing C2 rig.

Input is the repository's existing C2 GLB (no external model or asset). Its
entire original binary chunk, base positions, normals, original Fat morph,
UVs, skin, weights, bind matrices, bone hierarchy and animations stay byte
identical. Only new morph accessors and zero-default target names are appended.
The authored texture is a deterministic UV pigment / fine coat detail atlas.
Requires numpy and Pillow. Use the original unmodified C2 GLB as input.
"""
from __future__ import annotations
import argparse, hashlib, json, struct
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
DT = {5126: '<f4', 5125: '<u4', 5123: '<u2', 5122: '<i2', 5121: 'u1', 5120: 'i1'}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
TARGET = 'ritual_feline'

def smooth(lo, hi, x):
    p = np.clip((x-lo)/(hi-lo), 0., 1.)
    return p*p*(3.-2.*p)

class GLB:
    def __init__(self, path):
        self.original = Path(path).read_bytes()
        magic, version, length = struct.unpack_from('<4sII', self.original)
        assert magic == b'glTF' and version == 2 and length == len(self.original)
        size, typ = struct.unpack_from('<I4s', self.original, 12); assert typ == b'JSON'
        self.json = json.loads(self.original[20:20+size]); off = 20+size
        nbin, typ = struct.unpack_from('<I4s', self.original, off); assert typ == b'BIN\0'
        self.bin = bytearray(self.original[off+8:off+8+nbin]); self.prefix = bytes(self.bin)
        assert not any(TARGET in m.get('extras', {}).get('targetNames', []) for m in self.json['meshes']), 'Use the original C2 GLB, not a previously augmented output.'
    def read(self, i):
        a = self.json['accessors'][i]; w = WIDTH[a['type']]
        if 'bufferView' in a:
            v = self.json['bufferViews'][a['bufferView']];off = v.get('byteOffset', 0)+a.get('byteOffset', 0)
            typ = np.dtype(DT[a['componentType']]); stride = v.get('byteStride', typ.itemsize*w)
            out = np.ndarray((a['count'], w), dtype=typ, buffer=self.bin, offset=off, strides=(stride,typ.itemsize)).copy()
        else: out = np.zeros((a['count'], w), dtype=DT[a['componentType']])
        if 'sparse' in a:
            s=a['sparse']; u=s['indices'];v=self.json['bufferViews'][u['bufferView']]
            ix=np.frombuffer(self.bin,dtype=DT[u['componentType']],offset=v.get('byteOffset',0)+u.get('byteOffset',0),count=s['count'])
            u=s['values'];v=self.json['bufferViews'][u['bufferView']]
            values=np.frombuffer(self.bin,dtype=DT[a['componentType']],offset=v.get('byteOffset',0)+u.get('byteOffset',0),count=s['count']*w).reshape(-1,w)
            out[ix]=values
        return out
    def append(self, data, position=False):
        data=np.asarray(data,dtype='<f4'); assert data.ndim==2 and data.shape[1]==3 and np.isfinite(data).all()
        while len(self.bin)%4:self.bin.append(0)
        start=len(self.bin); self.bin.extend(data.tobytes()); v=len(self.json['bufferViews'])
        self.json['bufferViews'].append({'buffer':0,'byteOffset':start,'byteLength':data.nbytes,'target':34962})
        a={'bufferView':v,'componentType':5126,'count':len(data),'type':'VEC3'}
        if position:a.update(min=data.min(0).tolist(),max=data.max(0).tolist())
        i=len(self.json['accessors']);self.json['accessors'].append(a);return i
    def save(self,path):
        assert bytes(self.bin[:len(self.prefix)])==self.prefix
        self.json['buffers'][0]['byteLength']=len(self.bin)
        js=json.dumps(self.json,separators=(',',':'),ensure_ascii=False).encode();js+=b' '*((-len(js))%4)
        self.bin.extend(b'\0'*((-len(self.bin))%4))
        total=12+8+len(js)+8+len(self.bin)
        Path(path).write_bytes(struct.pack('<4sII',b'glTF',2,total)+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(self.bin),b'BIN\0')+self.bin)

# Eye sockets and eyeballs use the SAME continuous local deformation. No
# isolated sphere scaling that could expose a hole around the lids. Body and
# eye GLB coordinates are the original model-native Y-up, +Z forward units.
EYES=(np.array([.5095,1.9732,3.9609]),np.array([-.4896,1.9750,3.9628]))

def deform(vertices):
    src=np.asarray(vertices,dtype=np.float64)
    q=src.copy()
    for center in EYES:
        d=src-center
        radius=np.linalg.norm(d,axis=1)
        w=1-smooth(.31,.77,radius)
        q += d*np.array([-.10,-.27,-.11])*w[:,None]
    x,y,z=q.T; ax=np.abs(x)
    # The shoulders/leg chain and floor are untouched. Cranial changes come
    # in over the neck, so no abrupt ring, rigid seam or disconnected head.
    head=smooth(1.65,2.65,z)*smooth(.05,.87,y)
    nose=smooth(3.75,4.72,z)
    crown=smooth(2.45,4.22,y)
    new=q.copy()
    new[:,0]=x*(1-head*(.135+.07*nose+.075*crown))
    new[:,1]=y-head*((y-1.54)*.115 + np.maximum(0.,y-2.55)*.17)
    # The smaller cranial vault tapers toward a credible feline muzzle. Keep
    # the exact nose-tip envelope and tail/feet; extend the lower jaw gently
    # behind that tip instead of shrinking the whole physical model.
    top_fix=smooth(4.55,4.86,z)
    muzzle=smooth(3.5,4.35,z)*(1-smooth(1.15,1.94,y))
    new[:,2]=z+head*(1-top_fix)*(.16*muzzle-.105*(z-3.45))
    # Adult flank: a little abdominal tuck, lean waist and defined chest.
    # Hips, forelegs, paw pads, and the original Fat morph remain untouched.
    waist=smooth(-2.10,-1.30,z)*(1-smooth(.35,1.25,z))*smooth(-1.3,-.48,y)
    new[:,0]*=1-.075*waist
    new[:,1]+=.145*waist*(1-smooth(-.62,.35,y))
    # Gentle pad taper at the very low fore/hind feet, never their Y floor or
    # Z support/throw envelope. The action clips keep their original axes.
    feet=(1-smooth(-2.72,-2.14,y))*smooth(.24,.50,ax)
    center=np.sign(x)*.57
    new[:,0]-=.045*feet*(x-center)
    return new

def transformed_normals(vertices, normals):
    # Analytic local inverse-transpose by centered finite differences of the
    # smooth deformation. Preserve imported seam-smooth normals/UV splits.
    eps=1e-4; basis=np.eye(3)*eps
    J=np.stack([(deform(vertices+e)-deform(vertices-e))/(2*eps) for e in basis],axis=2)
    det=np.linalg.det(J); assert np.isfinite(det).all() and det.min()>.15, ('non-injective local warp',float(det.min()))
    out=np.linalg.solve(J.transpose(0,2,1),normals[:,:,None])[:,:,0]
    out/=np.maximum(np.linalg.norm(out,axis=1)[:,None],1e-10)
    return out, float(det.min())

def face_texture(g, out, size=512):
    prim=g.json['meshes'][0]['primitives'][0]; attrs=prim['attributes']
    p=g.read(attrs['POSITION']); n=g.read(attrs['NORMAL']); uv=g.read(attrs['TEXCOORD_0'])
    tris=g.read(prim['indices']).reshape(-1,3)
    x,y,z=p.T; ax=np.abs(x)
    # Soft pigment on the actual triangular nose and forward inner ear.
    # No extra geometric object, no bright pink cartoon patch. Color chosen
    # in the material per species; this atlas is purely geometry-derived.
    nose=smooth(4.61,4.79,z)*smooth(1.08,1.24,y)*(1-smooth(1.43,1.56,y))*(1-smooth(.16,.29,ax))
    ear=smooth(2.58,3.08,y)*(1-smooth(3.88,4.25,y))*smooth(.72,1.02,ax)*(1-smooth(1.60,1.87,ax))*smooth(.06,.68,n[:,2])
    weights=np.stack([nose,ear],axis=1)
    # GlTF UV has v=0 at the image top. Rasterize the actual triangles, then
    # add a two-pixel dilation for filtered UV-borders. Existing coat mask
    # and orange UVs are untouched.
    result=np.zeros((size,size,2),dtype=np.float32)
    for tri in tris:
        w=weights[tri]
        if w.max()<.001: continue
        pos=uv[tri]*(size-1); lo=np.maximum(np.floor(pos.min(0)).astype(int),0); hi=np.minimum(np.ceil(pos.max(0)).astype(int),size-1)
        if np.any(hi<lo):continue
        a,b,c=pos; u=b-a;v=c-a; den=u[0]*v[1]-u[1]*v[0]
        if abs(den)<1e-7:continue
        gx,gy=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1)); dx=gx-a[0];dy=gy-a[1]
        wb=(dx*v[1]-dy*v[0])/den;wc=(u[0]*dy-u[1]*dx)/den;wa=1-wb-wc
        inside=(wa>=-.002)&(wb>=-.002)&(wc>=-.002)
        vals=wa[...,None]*w[0]+wb[...,None]*w[1]+wc[...,None]*w[2]
        tile=result[lo[1]:hi[1]+1,lo[0]:hi[0]+1];np.maximum(tile,np.where(inside[...,None],vals,0),out=tile)
    rgb=np.zeros((size,size,3),dtype=np.uint8)
    for c in range(2):
        channel=Image.fromarray(np.round(np.clip(result[...,c],0,1)*255).astype('uint8'),'L').filter(ImageFilter.MaxFilter(3))
        rgb[...,c]=np.asarray(channel)
    # Directional, low contrast matte fur flecks, generated once offline.
    # Periodic neighbor blending avoids sharp random pixels. No run RNG.
    rng=np.random.default_rng(763021)
    grain=rng.standard_normal((size,size));vertical=sum(np.roll(grain,k,axis=0)*(4-abs(k)) for k in range(-3,4))/16
    medium=rng.random((64,64));medium=np.asarray(Image.fromarray(np.round(medium*255).astype('uint8'),'L').resize((size,size),Image.Resampling.BICUBIC))/255.-.5
    grain=np.clip(.5+.13*vertical+.16*medium,.15,.85)
    rgb[...,2]=np.round(grain*255).astype('uint8')
    Image.fromarray(rgb,'RGB').save(out,optimize=True)
    return {'nose_pixels':int(np.count_nonzero(rgb[...,0]>48)),'ear_pixels':int(np.count_nonzero(rgb[...,1]>48)), 'grain_range':[int(rgb[...,2].min()),int(rgb[...,2].max())]}

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('source');ap.add_argument('out');ap.add_argument('texture');ap.add_argument('--report');args=ap.parse_args()
    g=GLB(args.source); report={'source_sha256':hashlib.sha256(g.original).hexdigest(),'original_bin_sha256':hashlib.sha256(g.prefix).hexdigest(),'original_bin_bytes':len(g.prefix),'meshes':[]}
    for mesh in g.json['meshes']:
        old_names=list(mesh.get('extras',{}).get('targetNames',[]));mesh.setdefault('extras',{})['targetNames']=old_names+[TARGET]
        mesh['weights']=list(mesh.get('weights',[0.]*len(old_names)))+[0.]
        for prim in mesh['primitives']:
            attrs=prim['attributes'];p=g.read(attrs['POSITION']).astype(np.float64);n=g.read(attrs['NORMAL']).astype(np.float64)
            q=deform(p); nn, determinant=transformed_normals(p,n)
            dpos=q-p; dnormal=nn-n
            prim.setdefault('targets',[]).append({'POSITION':g.append(dpos,True),'NORMAL':g.append(dnormal)})
            report['meshes'].append({'mesh':mesh.get('name'),'verts':len(p),'jacobian_min':determinant,'old_min':p.min(0).tolist(),'old_max':p.max(0).tolist(),'new_min':q.min(0).tolist(),'new_max':q.max(0).tolist(),'max_motion':float(np.linalg.norm(dpos,axis=1).max())})
    report['texture']=face_texture(g,args.texture);g.save(args.out)
    report['output_sha256']=hashlib.sha256(Path(args.out).read_bytes()).hexdigest()
    print(json.dumps(report,indent=2))
    if args.report:Path(args.report).write_text(json.dumps(report,indent=2)+'\n')
if __name__=='__main__':main()
