#!/usr/bin/env python3
"""Standard-library natural-feline shape and texture integrity check.
Use optional --prior against the exact former pilot GLB for independent
triangle/metric comparison; historic pilot binary is not shipped with game.
The ordinary original-binary/rig/UV/animation checker remains separate.
"""
import argparse,hashlib,json,math,struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]/'assets/models/cats/c2_cat/export'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
class GLB:
 def __init__(self,path):
  raw=path.read_bytes();l,typ=struct.unpack_from('<I4s',raw,12);assert typ==b'JSON';self.j=json.loads(raw[20:20+l]);self.bin=raw[28+l:]
 def read(self,index):
  a=self.j['accessors'][index];formats={5121:'B',5123:'H',5125:'I',5126:'f'};f=formats[a['componentType']];width={'SCALAR':1,'VEC3':3}[a['type']];s=struct.Struct('<'+f*width)
  if 'bufferView' in a:
   v=self.j['bufferViews'][a['bufferView']];off=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',s.size);out=[s.unpack_from(self.bin,off+i*stride) for i in range(a['count'])]
  else:out=[(0,)*width for _ in range(a['count'])]
  if 'sparse' in a:
   p=a['sparse'];ix=p['indices'];v=self.j['bufferViews'][ix['bufferView']];off=v.get('byteOffset',0)+ix.get('byteOffset',0);it=struct.Struct('<'+formats[ix['componentType']]);vv=p['values'];v=self.j['bufferViews'][vv['bufferView']];start=v.get('byteOffset',0)+vv.get('byteOffset',0)
   for i in range(p['count']):out[it.unpack_from(self.bin,off+i*it.size)[0]]=s.unpack_from(self.bin,start+i*s.size)
  return out
 def mesh(self,i):
  m=self.j['meshes'][i]['primitives'][0];p=self.read(m['attributes']['POSITION']);morph=self.read(m['targets'][-1]['POSITION']);q=[add(a,b) for a,b in zip(p,morph)];return m,p,q

def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def norm(a):return math.sqrt(dot(a,a))
def cross(a,b):return(a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def span(points,axis):return max(p[axis] for p in points)-min(p[axis] for p in points)
checks=0
def check(label,ok):
 global checks
 checks+=1
 if not ok:raise AssertionError(label)
 print('[PASS]',label)

def main():
 ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--prior',type=Path);args=ap.parse_args();g=GLB(ROOT/'c2_cat.glb');m,p,q=g.mesh(0)
 check('original approved C2 and Orange coat mask bytes untouched',sha(ROOT/'c2_coat_mask.png')=='1dabf9e095ce3f06dd187aade516d13b84f367a4eb9b8855ffd5fb3a27e8cbea' and sha(ROOT/'orange_tabby_mask.png')=='dc9ab486989646885ecf0d5b9949170f8e0cccd438534e5af794bcc4204d46d7')
 check('all original paw-floor Y and rear raised tail geometry remain unchanged',all(abs(v[1]-w[1])<1e-6 for v,w in zip(p,q) if v[1]<-2.20) and all(norm(sub(v,w))<1e-6 for v,w in zip(p,q) if v[2]<-3.2 and v[1]>2.2))
 check('natural body physical envelope remains on same floor, height and length within 1.5%',abs(min(v[1] for v in p)-min(v[1] for v in q))<1e-6 and abs(max(v[1] for v in p)-max(v[1] for v in q))<1e-6 and abs(span(q,2)/span(p,2)-1)<.015)
 atlas=(ROOT/'ritual_feline_detail.png').read_bytes();w,h,depth,color=struct.unpack_from('>2IBB',atlas,16)
 check('original 1024-square RGBA UV data atlas, alpha stores crease pigment',atlas[:8]==b'\x89PNG\r\n\x1a\n' and (w,h,depth,color)==(1024,1024,8,6))
 settings=(ROOT/'ritual_feline_detail.png.import').read_text();check('mipmapped data atlas without alpha-premultiplication or alpha-edge color replacement','mipmaps/generate=true' in settings and 'process/fix_alpha_border=false' in settings and 'process/premult_alpha=false' in settings)
 # Original tabby RG channels and its unmodified source PNG are kept. The
 # separate deterministic pilot atlas adds only a rest-space ventral mask
 # and its own mip chain; the three tabby unbinding endings still use old PNG.
 check('held/rolling Orange separate ventral-atlas fingerprint',sha(ROOT/'orange_tabby_grounded.png')=='5fc6dbdd94dde3895ea4a82040d8931c2a8d17d71761c570cb30e6747d1f3fea')
 check('only the separate Orange pilot generates filtered colour-mask mips','mipmaps/generate=true' in (ROOT/'orange_tabby_grounded.png.import').read_text() and 'mipmaps/generate=false' in (ROOT/'orange_tabby_mask.png.import').read_text())
 if args.prior:
  old=GLB(args.prior);m0,p0,prev=old.mesh(0);assert p==p0
  check('exact approved prior pilot source identity',sha(args.prior)=='f91387bf73c1b6ae9080d44a71dbbc53d4574751c6eafbfaf1ed572880eef1e8')
  torso=[i for i,(x,y,z) in enumerate(prev) if -.95<z<.8 and -.5<y<1.6];belly=[i for i,(x,y,z) in enumerate(prev) if -1<z<.9 and -1.6<y<-.8]
  check('midribcage narrowed at least 18% against prior, independent of Fat shape',span([q[i] for i in torso],0)/span([prev[i] for i in torso],0)<.82)
  check('central adult abdominal skin lifts >0.55 native units with same feet',min(q[i][1] for i in belly)-min(prev[i][1] for i in belly)>.55)
  for i in (1,2):
   _,_,a=old.mesh(i);_,_,b=g.mesh(i);check('real almond eye retains mature visible opening '+str(i),.84<span(b,1)/span(a,1)<1.02)
  indices=[x[0] for x in g.read(m['indices'])];fat=g.read(m['targets'][0]['POSITION'])
  for name,extra in [('lean',[(0,0,0)]*len(q)),('Fat',fat)]:
   low=1e9;flips=0
   for i in range(0,len(indices),3):
    n=indices[i:i+3];a=[add(prev[k],extra[k]) for k in n];b=[add(q[k],extra[k]) for k in n];na=cross(sub(a[1],a[0]),sub(a[2],a[0]));nb=cross(sub(b[1],b[0]),sub(b[2],b[0]));area=norm(na)
    if area>1e-8:low=min(low,norm(nb)/area);flips+=dot(na,nb)<0
   check(f'{name} prior→natural original 6228 body triangles: no face reversals, min area ratio {low:.3f}',flips==0 and low>.25)
 print(f'checks: {checks}    failures: 0\nRESULT: ALL PASS')
if __name__=='__main__':main()
