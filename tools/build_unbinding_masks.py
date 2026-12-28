"""Bake original rosettes / skin folds in the shipped C2 rig's rest space onto its UV.
No new model or external texture/sound is copied. Run from the repository root.
Requires numpy, Pillow, scipy. Output is ordinary editable, mipmap-safe PNG data.
"""
import json
import struct
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
ROOT=Path(__file__).resolve().parents[1]
src=ROOT/'assets/models/cats/c2_cat/export/c2_cat.glb'
with src.open('rb') as f:
    f.seek(12)
    n,_=struct.unpack('<I4s',f.read(8)); d=json.loads(f.read(n))
    n,_=struct.unpack('<I4s',f.read(8)); data=f.read(n)
def arr(i):
    a=d['accessors'][i]; v=d['bufferViews'][a['bufferView']]
    k={'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']]
    ty={5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]
    return np.frombuffer(data,dtype=ty,count=a['count']*k,offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,k)
p=d['meshes'][0]['primitives'][0]; xyz=arr(p['attributes']['POSITION']); uv=arr(p['attributes']['TEXCOORD_0'])
S=512; coords=np.zeros((S,S,3)); inside=np.zeros((S,S),bool)
for tri in arr(p['indices']).reshape(-1,3):
    verts=uv[tri]*S-.5
    x0,y0=np.maximum(0,np.floor(verts.min(0)).astype(int))
    x1,y1=np.minimum(S-1,np.ceil(verts.max(0)).astype(int))
    if x1<x0 or y1<y0: continue
    e1,e2=verts[1]-verts[0],verts[2]-verts[0]
    det=e1[0]*e2[1]-e1[1]*e2[0]
    if abs(det)<.00001:continue
    ys,xs=np.mgrid[y0:y1+1,x0:x1+1]; dx=xs-verts[0,0]; dy=ys-verts[0,1]
    u=(dx*e2[1]-dy*e2[0])/det; v=(dy*e1[0]-dx*e1[1])/det
    mask=(u>=0)&(v>=0)&(u+v<=1)
    coords[ys[mask],xs[mask]]=xyz[tri[0]]+(xyz[tri[1]]-xyz[tri[0]])*u[mask,None]+(xyz[tri[2]]-xyz[tri[0]])*v[mask,None]
    inside[ys[mask],xs[mask]]=1
# Dilate island borders rather than interpolate across UV seams.
edges=distance_transform_edt(~inside,return_distances=False,return_indices=True)
x,y,z=np.moveaxis(coords[tuple(edges)],-1,0); dest=ROOT/'assets/models/cats/unbinding/export'
def smooth(a,b,v):
    t=np.clip((v-a)/(b-a),0,1);return t*t*(3-2*t)
def save(n,r,g):
    Image.fromarray(np.uint8(255*np.stack((r,g,np.zeros_like(r)),axis=2).clip(0,1))).save(dest/(n+'.png'),optimize=True)
# Irregular, staggered rosettes concentrated on the flanks, narrow tabby braces on the limbs.
flank=(1-smooth(1.0,2.7,z))*smooth(-1.3,-.25,y)*(1-smooth(2.2,3.8,y))
a=z*1.79+.085*np.sin(y*4+x*3); b=y*2.39+abs(x)*.55+.10*np.sin(z*3); a+=.48*np.floor(b)
i=np.floor(a); j=np.floor(b); h=np.sin(i*12.7+j*7.9+np.sign(x)*2)
px=(a%1)-.5+.09*h; py=(b%1)-.5+.085*np.cos(i*8+j)
radius=np.sqrt((px*(.86+.15*h))**2+(py*1.20)**2)
opening=smooth(-.32,.08,px*np.cos(j+i*.75)+py*np.sin(j+i*.75))
spot=(1-smooth(.25,.36,radius))
braces=(.5+.5*np.cos(8.7*y+1.6*x+1.7*np.sin(z*2)))**7
face=(.5+.5*np.cos(x*7.5+z*2.8+1.45*y))**7
rump=(.5+.5*np.cos(z*6.4+y+2*np.sin(x)))**7
save('bengal_pigment',spot*flank+.28*braces*(1-flank),spot*smooth(.12,.22,radius)*opening*flank+.47*braces*(1-flank)*(1-smooth(-.2,.7,y))+.65*face*smooth(1.9,3.6,z)+.65*rump*(1-smooth(-3.9,-2.8,z)))
# Sphynx: gentle forehead and neck folds, not scale plates or all-over stripes.
fold=(.5+.5*np.cos(8.5*y+1.7*z+.8*np.sin(1.6*x)))**7
neck=smooth(.3,1.8,z)*(1-smooth(3.1,4.0,z))*smooth(.5,1.8,y)
save('sphynx_pigment',.50*fold*neck+.06*(.5+.5*np.sin(z+y)),.15*fold*neck)
