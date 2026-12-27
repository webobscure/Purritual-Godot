#!/usr/bin/env python3
"""Original adult longhair Scottish Fold on THE GREAT ONE's existing rig.

Usage: python tools/realism_great_one.py SHIPPED.glb CANDIDATE.glb
The replacement anatomical skin uses the exact existing 25 bind joints and
seven animation tracks, with new smooth blend weights for the sculpted
surface. Original BIN, all skin/inverse bind data, transform hierarchy and
PawTip_R remain byte-identical. No game/attack/collision changes. The
seated Fold retains its massive silhouette; real chest/haunch structure,
articulated forelegs, folded ear flaps and a tapered fur plume replace the
bean and wooden bead beard. All geometry and fine fur texture are original.
"""
from __future__ import annotations
import argparse,hashlib,io,math,copy
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
from sculpt_great_one import GLB, Details, smoothstep, smoothed_normals
REFERENCE='55a8e0f15f3634c3a15cca48e56344497f132ae9609e163d2b2d882844883c06'
def norm(v):return np.asarray(v,float)/max(np.linalg.norm(v),1e-10)
def srgb(c):
 c=np.asarray(c,float);return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def mix(a,b,t):return np.asarray(a)*(1-t)+np.asarray(b)*t
def gauss(x,c,w):return math.exp(-((x-c)/w)**2)

def image_bytes(seed=92431):
 rng=np.random.default_rng(seed);w,h=512,1024
 a=np.asarray(Image.fromarray(np.uint8(rng.uniform(0,255,(48,216)))).resize((w,h),Image.Resampling.BICUBIC),float)/255
 b=np.asarray(Image.fromarray(np.uint8(rng.uniform(0,255,(192,480)))).resize((w,h),Image.Resampling.BILINEAR),float)/255
 yy,xx=np.mgrid[0:h,0:w];flow=np.sin(xx*.088+np.sin(yy*.034)*.9)*.5+.5
 lum=np.clip(.93+.07*(a-.5)+.035*(b-.5)+.017*(flow-.5),.84,1.)
 im=Image.fromarray(np.uint8(lum*255)).convert('RGBA');d=ImageDraw.Draw(im,'RGBA')
 for i in range(3100):
  x=int(rng.integers(0,w));y=int(rng.integers(0,h));L=int(rng.integers(5,25));c=int(rng.integers(207,255));s=float(rng.uniform(-.28,.28))
  d.line([(x,y),(int(x+s*L*.45),y+L//2),(int(x+s*L),y+L)],fill=(c,c,c,int(rng.integers(25,70))),width=1)
 canvas=Image.new('RGBA',(w,h),(236,236,236,255));canvas.alpha_composite(im);out=io.BytesIO();canvas.convert('RGB').save(out,format='PNG');return out.getvalue()
def add_texture(g,raw):
 g.bin.extend(b'\0'*(-len(g.bin)%4));offset=len(g.bin);g.bin.extend(raw)
 view=len(g.doc['bufferViews']);g.doc['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(raw)})
 images=g.doc.setdefault('images',[]);i=len(images);images.append({'name':'Original_Fold_FurMicrograin','bufferView':view,'mimeType':'image/png'})
 samplers=g.doc.setdefault('samplers',[]);s=len(samplers);samplers.append({'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497})
 textures=g.doc.setdefault('textures',[]);t=len(textures);textures.append({'name':'Fold_FurMicrograin','sampler':s,'source':i});return t

class Surface:
 def __init__(self,names):self.names=names;self.p=[];self.c=[];self.uv=[];self.j=[];self.w=[];self.tri=[]
 def vertex(self,p,color,weights,uv):
  p=np.asarray(p,float);self.p.append(p);self.c.append(color);self.uv.append(uv)
  sortedw=sorted(weights.items(),key=lambda x:(-x[1],x[0]))[:4];total=sum(max(w,0.) for _,w in sortedw)
  j=[self.names.index(k) for k,_ in sortedw];w=[max(0.,q)/total for _,q in sortedw];self.j.append(j+[0]*(4-len(j)));self.w.append(w+[0.]*(4-len(w)));return len(self.p)-1
 def face(self,a,b,c,inside):
  pa,pb,pc=self.p[a],self.p[b],self.p[c];n=np.cross(pb-pa,pc-pa)
  if np.linalg.norm(n)<1e-10:return
  if np.dot(n,(pa+pb+pc)/3-np.asarray(inside))<0:b,c=c,b
  self.tri.append((a,b,c))
 def sweep(self,centers,widths,depths,ink,weights,segments=20,side=(1,0,0),fur=True):
  cs=np.asarray(centers,float);rings=[];length=np.r_[0,np.cumsum(np.linalg.norm(np.diff(cs,axis=0),axis=1))];length/=max(length[-1],1e-6)
  for i,at in enumerate(cs):
   axis=norm(cs[min(i+1,len(cs)-1)]-cs[max(i-1,0)]);across=norm(np.array(side)-axis*np.dot(axis,side))
   if np.linalg.norm(across)<.5:across=norm(np.array([0,1,0])-axis*axis[1])
   if np.linalg.norm(across)<.5:across=np.array([0,0,1.])
   up=norm(np.cross(axis,across));r=[]
   for k in range(segments):
    angle=math.tau*k/segments;rad=across*math.cos(angle)*widths[i]+up*math.sin(angle)*depths[i]
    # Subtle natural irregular guard-fur contour, never change the core
    # pose or ground supports by more than a few millimetres.
    noise=1+(.012*math.sin(angle*5.0+i*.8)+.009*math.cos(angle*9.0-i*.7))*(1 if fur else 0)
    pos=at+rad*noise
    if pos[1]<0:pos[1]=0
    r.append(self.vertex(pos,ink(pos,i,angle),weights(pos,i),[k/segments,length[i]*max(1.,np.linalg.norm(cs[-1]-cs[0])*.65)]))
   rings.append(r)
  for i in range(len(rings)-1):
   inside=(cs[i]+cs[i+1])*.5
   for k in range(segments):
    h=(k+1)%segments;self.face(rings[i][k],rings[i][h],rings[i+1][h],inside);self.face(rings[i][k],rings[i+1][h],rings[i+1][k],inside)
  for i,inside in [(0,cs[1]),(len(cs)-1,cs[-2])]:
   middle=self.vertex(cs[i],ink(cs[i],i,0),weights(cs[i],i),[.5,length[i]])
   for k in range(segments):self.face(middle,rings[i][k],rings[i][(k+1)%segments],inside)
 def arrays(self,g,factor):
  p=np.asarray(self.p);tri=np.asarray(self.tri);n=np.zeros_like(p)
  for a,b,c in tri:
   v=np.cross(p[b]-p[a],p[c]-p[a]);n[a]+=v;n[b]+=v;n[c]+=v
  n=np.asarray([norm(q) if np.linalg.norm(q)>1e-10 else [0,1,0] for q in n]);pigment=np.asarray([np.r_[np.clip(srgb(c)/factor,0,1),1] for c in self.c])
  attrs={'POSITION':g.append(p,5126,'VEC3',34962,True),'NORMAL':g.append(n,5126,'VEC3',34962),'COLOR_0':g.append(pigment,5126,'VEC4',34962),'TEXCOORD_0':g.append(self.uv,5126,'VEC2',34962),'JOINTS_0':g.append(self.j,5121,'VEC4',34962),'WEIGHTS_0':g.append(self.w,5126,'VEC4',34962)}
  return attrs,g.append(tri.reshape(-1),5123 if len(p)<65536 else 5125,'SCALAR',34963)

def build(source,destination):
 g=GLB(source)
 if g.sha!=REFERENCE:raise SystemExit('Not the exact audited shipped Fold GLB.')
 d=g.doc;old=g.initial_doc;original_bin=g.initial_bin
 names=[d['nodes'][i]['name'] for i in d['skins'][0]['joints']];mats={m['name']:i for i,m in enumerate(d['materials'])}
 cream=mats['GreatOne_Cream'];ash=mats['GreatOne_Ash'];shadow=mats['GreatOne_Shadow'];pale=mats['GreatOne_Pale'];apricot=mats['GreatOne_Apricot'];bronze=mats['GreatOne_AncientBronze']
 ibm=g.array(d['skins'][0]['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1);rest=np.linalg.inv(ibm)[:,:3,3];bone={n:rest[i] for i,n in enumerate(names)}
 # Warm smoky ash / faint silver-apricot sheen, real pale muzzle/chest and
 # berry-toned folded skin. No dominant flat toy-orange or white eyes.
 mantle=np.array((.43,.37,.31));back=np.array((.275,.245,.224));bone_fur=np.array((.76,.69,.58));warm=np.array((.55,.43,.32));cheek=np.array((.58,.49,.39));ear_skin=np.array((.49,.34,.31))
 def pigment(p,i,t,part='body'):
  x,y,z=p;shade=.50*(1-max(0.,math.cos(t)))*smoothstep(.15,.80,-z);col=mix(mantle,back,shade)
  front=smoothstep(.15,1.55,z)
  if part=='body':col=mix(col,bone_fur,.77*front*smoothstep(1.25,2.1,y)*(1-smoothstep(2.85,3.3,y))*(1-smoothstep(.6,1.15,abs(x))))
  if part=='head':
   col=mix(col,warm,.45*smoothstep(3.55,4.35,y));col=mix(col,cheek,.54*front*gauss(y,3.24,.35));col=mix(col,bone_fur,.85*front*gauss(y,3.13,.18)*(1-smoothstep(.32,.68,abs(x))))
   col=mix(col,back,.51*front*gauss(y,3.47,.24)*gauss(abs(x),.52,.27))
  if part=='paw':col=mix(col,bone_fur,.64*(1-smoothstep(.12,.52,y)))
  if part=='ruff':col=mix(mantle,bone_fur,.24+.37*front+.05*math.cos(t))
  if part=='tail':col=mix(mantle,back,.42+.17*math.sin(i*1.6))
  if part=='ear':col=mix(warm,ear_skin,.29+.30*max(0.,math.sin(t)))
  wiggle=.032*math.sin(9*x+2*y+math.sin(5*z))*math.sin(7*z-3*y)+.014*math.sin(13*x-6*z+y)
  return np.clip(col*(1+wiggle),0,1)
 def ink(part):return lambda p,i,t:pigment(p,i,t,part)
 def vertical(p,i):
  stations=[('Hips',.30),('Spine_01',1.208),('Spine_02',1.858),('Neck',2.408),('Head',3.058)]
  y=float(p[1]);
  if y<=stations[0][1]:return {stations[0][0]:1.}
  for (a,ay),(b,by) in zip(stations,stations[1:]):
   if y<=by:
    t=smoothstep(ay,by,y);return {a:1-t,b:t}
  return {'Head':1.}
 def exact(w):return lambda p,i:w
 S=Surface(names)
 # True seated core angled toward the neck, with distinct lateral tucked
 # haunch volumes. The body no longer has one snowman perimeter.
 S.sweep([(0,.075,-.30),(0,.31,-.34),(0,.70,-.31),(0,1.14,-.12),(0,1.58,.05),(0,1.95,.18),(0,2.24,.26),(0,2.56,.31),(0,2.82,.34)],
         [1.01,1.31,1.31,1.10,.91,.86,.81,.68,.50],[.93,1.26,1.34,1.22,1.05,.94,.79,.62,.47],ink('body'),vertical,32)
 # two integrated folded thigh/hip volumes, low hind paws tucked under fur.
 for s in (-1,1):
  hip=[(s*1.12,.14,-.34),(s*1.20,.36,-.44),(s*1.22,.72,-.43),(s*1.20,1.04,-.34),(s*1.09,1.35,-.28),(s*.88,1.58,-.12)]
  S.sweep(hip,[.38,.67,.67,.60,.44,.25],[.48,.77,.82,.67,.49,.27],ink('body'),vertical,26)
  S.sweep([(s*1.18,.19,-.12),(s*1.26,.17,.22),(s*1.26,.155,.49),(s*1.28,.13,.69)],[.24,.32,.29,.15],[.18,.17,.155,.12],ink('paw'),exact({'Hips':1}),20,side=(1,0,0),fur=False)
  # Natural thigh surface and tapered tucked hind feet remain clean; no
  # decorative protrusions interrupt the feline silhouette.
 # Narrower defined chest and sloping shoulders. Join to the actual high
 # front-leg bind anchors (not four loose cylinders below the belly).
 S.sweep([(0,1.26,.81),(0,1.62,1.02),(0,1.97,.91),(0,2.28,.63),(0,2.53,.46)],
         [.43,.78,.85,.82,.64],[.32,.57,.60,.50,.44],ink('body'),vertical,26)
 for side,tag in [(-1.,'L'),(1.,'R')]:
  u='Leg_Front'+tag+'_Upper';l='Leg_Front'+tag+'_Lower';p='Leg_Front'+tag+'_Paw'
  centres=[(side*.40,2.28,.96),(side*.53,2.06,1.34),(side*.56,1.82,1.55),(side*.60,1.51,1.75),(side*.60,1.15,1.90),(side*.56,.86,1.91),(side*.53,.56,1.85),(side*.534,.35,1.843)]
  ws=[{'Spine_02':.90,u:.10},{'Spine_02':.52,u:.48},{u:.93,'Spine_02':.07},{u:.82,l:.18},{u:.35,l:.65},{l:1.},{l:.72,p:.28},{p:1.}]
  S.sweep(centres,[.18,.28,.31,.27,.225,.195,.165,.19],[.18,.31,.29,.26,.22,.18,.16,.17],ink('paw'),lambda q,i,ws=ws:ws[i],22)
  # Pad centre and raised attacking toe remain at the old PawTip_R envelope;
  # claws are small dark keratin within the existing reach.
  S.sweep([(side*.534,.21,1.66),(side*.534,.18,1.84),(side*.534,.155,2.04),(side*.534,.142,2.22),(side*.534,.139,2.286)],
          [.16,.24,.31,.28,.15],[.15,.17,.155,.13,.08],ink('paw'),exact({p:1}),24,fur=False)
  for k in (-1,0,1):
   x=side*.534+k*.145;S.sweep([(x,.14,2.17),(x,.105,2.255),(x,.095,2.292)], [.045,.034,.008],[.048,.033,.008],lambda q,i,t:np.array((.32,.257,.206)),exact({p:1}),8,fur=False)
 # Feline neck distinct from skull and a genuine low, longhair ruff shape.
 S.sweep([(0,2.24,.30),(0,2.51,.35),(0,2.78,.40),(0,3.05,.44)], [.78,.86,.75,.59],[.67,.66,.58,.43],ink('ruff'),vertical,26)
 # Adult round-faced Fold with flatter forehead, substantial natural cheeks
 # and a distinct muzzle. Original Jaw/Eye/Ear centres remain untouched.
 headcentres=[(0,3.43,-.39),(0,3.48,-.18),(0,3.54,.18),(0,3.53,.57),(0,3.48,.94),(0,3.42,1.24),(0,3.30,1.47)]
 S.sweep(headcentres,[.52,.74,.92,.99,.92,.70,.43],[.48,.59,.65,.69,.62,.49,.30],ink('head'),exact({'Head':1}),32,side=(1,0,0))
 # cheek volume lightly blends into skull, cheeks lag on existing bones.
 for side,tag in [(-1.,'L'),(1.,'R')]:
  S.sweep([(side*.47,3.22,.82),(side*.53,3.27,1.02),(side*.49,3.25,1.29),(side*.38,3.18,1.48)],
          [.27,.30,.24,.14],[.24,.24,.20,.13],ink('head'),lambda q,i,tag=tag:{'Head':.78,'Cheek_'+tag:.22},20)
  # Broad little whisker-pad pair with muzzle fold and jaw, not a beak.
  S.sweep([(side*.23,3.16,1.32),(side*.23,3.10,1.53),(side*.20,3.13,1.69),(side*.10,3.16,1.80)],
          [.19,.21,.17,.10],[.15,.135,.11,.07],ink('head'),lambda q,i:{'Jaw':.42,'Head':.58},20)
 S.sweep([(0,2.93,1.31),(0,2.94,1.53),(0,2.99,1.72)],[.35,.30,.15],[.14,.13,.08],ink('head'),lambda q,i:{'Jaw':.83,'Head':.17},18)
 # The longhair ruff follows neck/cheek anatomy, not wooden prisms. Fine
 # shallow sculpted tapered locks overlap an integrated skin base.
 for row in range(2):
  count=17 if row==0 else 13
  for k in range(count):
   angle=-2.15+4.30*k/(count-1);x=math.sin(angle);z=math.cos(angle)
   root=np.array([x*(.67+.025*row),2.85-.035*row,.43+z*(.48+.04*row)]);tip=root+np.array([x*(.15+.035*row),-(.22+.055*z+.05*row+.035*math.sin(3*k)),z*(.16+.035*row)])
   mid=root*.46+tip*.54+np.array([x*.035,.02,z*.03]);width=.101 if row==0 else .085
   w={'Neck':.80,'Head':.20} if abs(x)<.57 else {'Neck':.52,'Cheek_'+('L' if x<0 else 'R'):.31,'Head':.17}
   S.sweep([root,mid,tip],[width,width*.74,.012],[.035,.035,.009],ink('ruff'),exact(w),10,side=(math.cos(angle),0,-math.sin(angle)))
 # Real folded pinnae: broad bases hug the skull, a softly curved upper
 # cartilage rim bends forward and down. Neither round stubs nor tall horns.
 for side,tag in [(-1.,'L'),(1.,'R')]:
  vv=[(side*.37,3.94,.39),(side*.44,4.15,.37),(side*.66,4.48,.46),(side*.79,4.58802557,.59),(side*.90,4.48,.75),(side*.94,4.30,.92),(side*.81,4.09,.98),(side*.72,3.95,.79)]
  center=np.array((side*.69,4.25,.79));backpoint=np.array((side*.68,4.24,.46));inside=(center+backpoint)/2
  def eweight(p):
   t=smoothstep(3.96,4.40,p[1]);return {'Head':.52*(1-t),'Ear_'+tag:.48+.52*t}
  ids=[S.vertex(p,ink('ear')(np.array(p),0,0),eweight(p),[k/len(vv),.2]) for k,p in enumerate(vv)]
  fi=S.vertex(center,ear_skin,eweight(center),[.5,.65]);bi=S.vertex(backpoint,warm,eweight(backpoint),[.5,.5])
  for k in range(len(ids)):
   h=(k+1)%len(ids);S.face(ids[k],ids[h],fi,inside);S.face(ids[k],bi,ids[h],inside)
 # Tail follows original rig path. Smaller, tapered soft fur plume; retains
 # the distinctive long curl and each old tail animation joint.
 tail_names=['Tail_01','Tail_02','Tail_03','Tail_04','Tail_05']
 path=[(0,.57,-1.47),tuple(bone['Tail_01']),tuple(bone['Tail_02']),tuple(bone['Tail_03']),tuple(bone['Tail_04']),tuple(bone['Tail_05']),(1.98,.65,-1.30),(1.79,.52,-1.08)]
 tw=[{'Hips':.64,'Tail_01':.36},{'Tail_01':1.},{'Tail_01':.30,'Tail_02':.70},{'Tail_02':.25,'Tail_03':.75},{'Tail_03':.23,'Tail_04':.77},{'Tail_04':.18,'Tail_05':.82},{'Tail_05':1.},{'Tail_05':1.}]
 # Sample a smooth Catmull-Rom centreline along the original tail rig; the
 # rounded plume narrows naturally instead of a kinked thick tube.
 widths=[.31,.38,.42,.42,.37,.29,.21,.08];depths=[.28,.35,.38,.38,.33,.25,.18,.07]
 path=np.asarray(path,float);pp=[];ww=[];dd=[];wwgt=[]
 for i in range(len(path)-1):
  a=path[max(0,i-1)];b=path[i];c=path[i+1];d0=path[min(len(path)-1,i+2)]
  for k in range(5):
   t=k/5.;q=.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d0)*t*t+(-a+3*b-3*c+d0)*t*t*t);pp.append(q);ww.append(widths[i]*(1-t)+widths[i+1]*t);dd.append(depths[i]*(1-t)+depths[i+1]*t)
   wwgt.append({name:tw[i].get(name,0)*(1-t)+tw[i+1].get(name,0)*t for name in sorted(set(tw[i])|set(tw[i+1]))})
 pp.append(path[-1]);ww.append(widths[-1]);dd.append(depths[-1]);wwgt.append(tw[-1])
 S.sweep(pp,ww,dd,ink('tail'),lambda q,i:wwgt[i],24,side=(0,1,0))
 # Ground-contact correction from the actual old 60Hz chase gait: lift the
 # extreme toe underside only, leaving the planted pad and PawTip intact.
 for i,q in enumerate(S.p):
  if names[S.j[i][0]].startswith('Leg_Front') and names[S.j[i][0]].endswith('Paw') and q[2]>2.07 and q[1]<.05:q[1]+=.035*(1-smoothstep(0,.05,q[1]))*smoothstep(2.07,2.25,q[2])
 # Ensure actual frozen top and floor without changing bone positions. Ear
 # flaps have a soft upper lobe; scale only the highest tiny region to exact
 # established stature (4.588 m), not the torso or hitbox height.
 max_y=max(p[1] for p in S.p);target=4.58802557
 if abs(max_y-target)>.0001:
  for p0 in S.p:
   if p0[1]>4.40:p0[1]=4.40+(p0[1]-4.40)*(target-4.40)/max(.001,max_y-4.40)
 # Skin mesh uses the same named Cream surface, palette factor and owned
 # COLOR_0 runtime. The original source glTF buffers remain available for
 # reproducibility; only visible render primitive accessors are replaced.
 oldbody=d['meshes'][0]['primitives'][0];factor=np.array(d['materials'][cream]['pbrMetallicRoughness']['baseColorFactor'][:3])
 attrs,indices=S.arrays(g,factor);d['meshes'][0]['primitives']=[{'attributes':attrs,'indices':indices,'material':cream}]
 d['materials'][cream]['pbrMetallicRoughness']['baseColorTexture']={'index':add_texture(g,image_bytes())}
 # Retain exact Palette base colors for existing materials. Re-shape rigid
 # facial parts around the original eye/jaw anchors; no black rectangular
 # “eyebrows”, reduce amber gleam, keep genuine feline eye direction.
 P=np.asarray(S.p);TT=np.asarray(S.tri);tv=P[TT];aa=tv[:,0];ab=tv[:,1]-aa;ac=tv[:,2]-aa;det=ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0]
 def front(x,y):
  dx=x-aa[:,0];dy=y-aa[:,1];valid=np.abs(det)>1e-8;safe=np.where(valid,det,1.);u=(dx*ac[:,1]-dy*ac[:,0])/safe;v=(ab[:,0]*dy-ab[:,1]*dx)/safe;hit=valid&(u>=-.00001)&(v>=-.00001)&(u+v<=1.00001)
  if hit.any():return float(np.max((aa[:,2]+u*ab[:,2]+v*ac[:,2])[hit]))
  near=np.argsort(np.linalg.norm(P[:,:2]-np.array([x,y]),axis=1))[:5];return float(P[near,2].max())
 eye_depth={}
 for mesh in d['meshes'][1:10]:
  if 'Eye' in mesh['name']:
   ap=mesh['primitives'][0]['attributes'];points=g.array(ap['POSITION']);key=-1. if 'LMesh' in mesh['name'] else 1.
   eye_depth[key]=float(points[:,2].max())
 for mesh in d['meshes'][1:10]:
  name=mesh['name'];prim=mesh['primitives'][0];a=prim['attributes'];p=g.array(a['POSITION']);n=g.array(a['NORMAL']);tri=g.array(prim['indices']).reshape(-1,3);mid=(p.min(0)+p.max(0))/2;side=-1. if 'LMesh' in name else 1.
  out=[]
  for v in p:
   x,y,z=v
   if 'Catchlight' in name or 'Eye' in name or 'Pupil' in name:
    xx=side*.51+(x-side*.50)*.79;yy=3.55+(y-3.428)*.70;zz=front(xx,yy)+.022+(z-eye_depth.get(side,z))*.48;v=np.array([xx,yy,zz])
   elif 'Lid' in name:
    xx=side*.51+(x-side*.50)*.79;yy=3.665+(y-mid[1])*.14;v=np.array([xx,yy,front(xx,yy)+.008+(z-mid[2])*.15])
   elif 'Nose' in name:v=np.array([x*1.32*(.78+.22*smoothstep(p.min(0)[1],p.max(0)[1],y)),mid[1]+(y-mid[1])*.94,z+.014])
   out.append(v)
  new=np.array(out);newn=smoothed_normals(new,p,tri,n);a['POSITION']=g.append(new,5126,'VEC3',34962,True);a['NORMAL']=g.append(newn,5126,'VEC3',34962)
  if 'Lid' in name:prim['material']=ash
 eye=d['materials'][mats['GreatOne_Eye']];eye['pbrMetallicRoughness']['roughnessFactor']=.31;eye.setdefault('extensions',{})['KHR_materials_emissive_strength']={'emissiveStrength':.43}
 if 'KHR_materials_emissive_strength' not in d.setdefault('extensionsUsed',[]):d['extensionsUsed'].append('KHR_materials_emissive_strength')
 d['materials'][mats['GreatOne_Catchlight']]['extensions']['KHR_materials_emissive_strength']['emissiveStrength']=.35
 # Natural tiny philtrum/whiskers and one restrained bronze collar pendant;
 # fully remove the previous chunky beard spikes, giant tooth ornaments and
 # wood-block brow relief. The old details node stays attached to same skin,
 # only the visible primitive buffers become understated original geometry.
 details=Details(g)
 def fp(x,y,lift=.016):return (x,y,front(x,y)+lift)
 for sign in (-1,1):
  mouth=[(sign*.04,3.035),(sign*.15,3.01),(sign*.29,3.02),(sign*.39,3.06)]
  for a,b in zip(mouth,mouth[1:]):details.cone(fp(*a),fp(*b),.009,shadow,'Jaw',5)
  for k in range(3):
   y=3.10+k*.061;x=sign*(.27+k*.025);tx=sign*(.67+k*.065);ty=y+(.045 if k==2 else -.034 if k==0 else .014)
   details.cone(fp(x,y,.014),fp(tx,ty,.033),.006,pale,'Head',4)
  # Real tiny pad nose/fold-friendly ritual keratin; old palette colors
  # retained on small physical details, instead of chunky claws/fangs.
  details.cone((sign*.52,.14,2.24),(sign*.52,.115,2.285),.021,apricot,'Leg_Front'+('L' if sign<0 else 'R')+'_Paw',5)
 details.cone(fp(0,3.16,.009),fp(0,3.035,.012),.009,shadow,'Jaw',5)
 # Thin carved bronze tag at chest ruff, small and flush, not jewelry crown.
 center=np.array(fp(0,2.37,.045));corners=[np.array(fp(x,y,.022)) for x,y in [(0,2.50),(-.10,2.37),(0,2.23),(.10,2.37)]]
 backp=center-np.array([0,0,.045]);inside=(center+backp)*.5
 for k in range(4):
  a,b=corners[k],corners[(k+1)%4]
  for t in [(a,b,center),(b,a,backp)]:
   x,y,z=t
   if np.dot(np.cross(y-x,z-x),(x+y+z)/3-inside)<0:t=(x,z,y)
   details.tri(t,bronze,'Neck')
 details.finish()
 # Reuse the original details mesh/node with the new authored primitives,
 # dropping only the temporary extra node. All 25 joint/scene node transforms
 # and original rig tracks are untouched; don't leave an invisible old mesh.
 newmesh=d['meshes'].pop();d['meshes'][10]['primitives']=newmesh['primitives'];newnode=len(d['nodes'])-1;d['nodes'].pop();next(node for node in d['nodes'] if node.get('name')=='GreatOne_Armature')['children'].remove(newnode)
 assert d['animations']==old['animations'] and d['skins']==old['skins'] and d['nodes']==old['nodes']
 assert bytes(g.bin[:len(original_bin)])==original_bin
 W=g.array(attrs['WEIGHTS_0']);J=g.array(attrs['JOINTS_0']);assert np.isfinite(P).all() and np.abs(W.sum(1)-1).max()<1e-5 and (J>=0).all() and (J<25).all()
 assert P[:,1].min()>=-.0001 and abs(P[:,1].max()-4.58802557)<.006 and abs(P[:,0]).max()<3
 g.write(destination)
 print('Input',g.sha,'output',hashlib.sha256(Path(destination).read_bytes()).hexdigest())
 print('New anatomical skin',len(P),'vertices',len(TT),'triangles; exact original 25 joints, all seven clips and all original nodes/skin/animation bytes retained.')
 print('Rest body bounds',P.min(0).round(4),P.max(0).round(4),'normalized weight max deviation',np.abs(W.sum(1)-1).max())
if __name__=='__main__':
 parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('source');parser.add_argument('candidate');a=parser.parse_args()
 if Path(a.source).resolve()==Path(a.candidate).resolve():raise SystemExit('Keep original and candidate separate.')
 build(a.source,a.candidate)
