#!/usr/bin/env python3
"""Offline, original anatomical Scottish Fold / Sphynx sculpts. /usr/bin/python3 with vtk, numpy, scipy.
Input #80 Great One keeps every original bind, animation, node and byte; only render accessors change.
Source is a signed distance field: chest, neck, shoulder, stifle and paw are sculpted ONE skin,
not separate ellipsoids in game. A narrow-band surface is extracted and decimated OFFLINE.
"""
from pathlib import Path
import math,sys,copy,hashlib,vtk
import numpy as np
from vtk.util.numpy_support import numpy_to_vtk,vtk_to_numpy
from scipy.interpolate import CubicSpline,RegularGridInterpolator
from scipy.ndimage import gaussian_filter
from sculpt_great_one import GLB
from PIL import Image,ImageDraw
PI=np.pi
def normal(v):return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-8)
def smooth(a,b,t):
 t=np.clip((t-a)/(b-a),0,1);return t*t*(3-2*t)
def srgb(a):return np.where(a<.04045,a/12.92,((a+.055)/1.055)**2.4)
def smin(a,b,k):
 h=np.maximum(k-np.abs(a-b),0)/k;return np.minimum(a,b)-.25*k*h*h
def spec(center,r,bone,k=.15,var=None):
 c=np.array(center);r=np.array(r);v=np.eye(3) if var is None else var
 return (c,r,bone,k,v)
def ell(c,r,b,k=.15):return spec(c,r,b,k)
def muscle(a,b,rx,ry,bone,k=.12,cap=.12):
 a,b=np.array(a),np.array(b);d=b-a;axis=normal(d);u=normal(np.cross(axis,[1,0,0] if abs(axis[0])<.9 else [0,1,0]));v=normal(np.cross(axis,u))
 return spec((a+b)/2,(rx,ry,np.linalg.norm(d)/2+cap),bone,k,np.array([v,u,axis]))
def val(p,s):
 c,r,_,_,V=s;q=(p-c)@V.T;v=np.sqrt(np.sum((q/r)**2,axis=-1));w=np.sqrt(np.sum((q/r**2)**2,axis=-1));return v*(v-1)/np.maximum(.00001,w)
def polyline_shapes(out,points,radii,bone,k=.10):
 points=np.array(points);spl=CubicSpline(np.arange(len(points)),points);
 for i in range(len(points)-1):
  for j in range(3):
   a=i+j/3;b=i+(j+1)/3;rr=np.interp((a+b)/2,np.arange(len(points)),radii)
   out.append(muscle(spl(a),spl(b),rr,rr*.91,bone[i] if isinstance(bone,list) else bone,k,rr*.92))
def parts(fold):
 S=[]; E=lambda *a:S.append(ell(*a));M=lambda *a:S.append(muscle(*a))
 if fold:
  # Pelvis tucked under rib cage, chest leans forward, scapula tracks the upper arm.
  E((0,.93,-.35),(1.05,.91,1.14),'Hips',.35);M((0,.97,-.31),(0,2.50,.64),.83,.80,'Spine_01',.43,.30)
  M((0,1.73,.19),(0,2.72,.72),.78,.76,'Spine_02',.35,.24)
  M((0,2.32,.37),(0,3.54,.76),.59,.57,'Neck',.31,.24)
  for si in [-1,1]:
   tag='L' if si<0 else 'R';sg=lambda p:(si*p[0],p[1],p[2])
   E(sg((.95,.77,-.32)),(.69,.76,.98),'Hips',.34)
   # Layered longhair over the weight-bearing outer thigh; during the authored
   # roll this same side of the pelvis must meet the floor before the front paw.
   E(sg((1.27,.345,-.40)),(.59,.34,.68),'Hips',.24)
   M(sg((.81,1.15,-.61)),sg((1.02,.52,.35)),.51,.44,'Hips',.25,.25)
   M(sg((1.0,.37,.09)),sg((.99,.19,.68)),.25,.18,'Hips',.13,.14)
   for k in range(3):E(sg((.89+k*.11,.13,.68+.045*(k==1))),(.115,.12,.19),'Hips',.045)
   u='Leg_Front'+tag+'_Upper';l='Leg_Front'+tag+'_Lower';p='Leg_Front'+tag+'_Paw'
   M(sg((.53,2.61,.46)),sg((.63,1.91,1.31)),.35,.29,u,.27,.25)
   M(sg((.62,1.93,1.29)),sg((.61,1.18,1.42)),.25,.26,u,.21,.23)
   M(sg((.59,1.23,1.49)),sg((.54,.36,1.86)),.17,.18,l,.17,.14)
   M(sg((.54,.37,1.83)),sg((.535,.15,2.04)),.168,.14,p,.09,.13)
   E(sg((.535,.156,2.03)),(.217,.147,.258),p,.115)
   for k in range(4):E(sg((.535+(k-1.5)*.094,.103,2.14+.047*(k in (1,2)))),(.078,.091,.119),p,.036)
  path=[(0,.70,-1.06),(0,.55,-1.70),(.03,.56,-2.17),(.20,.64,-2.79),(1.34,.69,-3.39),(1.97,.70,-3.01),(2.28,.70,-2.37),(2.34,.64,-1.94),(2.27,.55,-1.67)]
  polyline_shapes(S,path,[.30,.30,.29,.26,.25,.24,.21,.15,.025],['Hips','Tail_01','Tail_01','Tail_02','Tail_03','Tail_04','Tail_05','Tail_05'],.16)
  H=np.array([0,3.81,.78]);K=1.13
 else:
  E((0,1.95,.36),(.76,.625,1.08),'Trunk',.22); E((0,1.89,-.58),(.48,.43,.84),'Trunk',.22);E((0,1.91,-1.28),(.75,.565,.70),'Trunk',.25)
  M((0,2.17,.53),(0,2.91,1.02),.46,.44,'Head',.25,.25)
  for si in [-1,1]:
   tag='L' if si<0 else 'R';sg=lambda p:(si*p[0],p[1],p[2]);f='Fore'+tag;h='Hind'+tag
   M(sg((.49,2.47,.43)),sg((.88,1.90,1.00)),.235,.255,f,.18,.23)
   M(sg((.88,1.89,1.00)),sg((1.09,1.21,.70)),.198,.219,f,.14,.15)
   M(sg((1.09,1.25,.71)),sg((1.34,.29,1.01)),.112,.14,f,.095,.102)
   M(sg((.51,2.05,-1.33)),sg((1.055,1.18,-.975)),.30,.35,h,.22,.21)
   M(sg((1.055,1.20,-.995)),sg((1.27,.51,-1.43)),.174,.215,h,.12,.14)
   M(sg((1.27,.51,-1.43)),sg((1.34,.19,-1.40)),.105,.122,h,.07,.10)
   for bone,x,z in [(f,1.34,1.04),(h,1.34,-1.4)]:
    M(sg((x,.25,z)),sg((x,.135,z+.17)),.134,.115,bone,.08,.105)
    E(sg((x,.12,z+.19)),(.178,.111,.221),bone,.077)
    for k in range(4):E(sg((x+(k-1.5)*.077,.084,z+.29+.032*(k in (1,2)))),(.054,.066,.094),bone,.029)
  path=[(0,2.00,-1.57),(.015,1.91,-1.96),(.09,1.58,-2.31),(.42,1.31,-2.61),(.80,1.39,-2.75),(1.05,1.79,-2.67),(1.00,2.08,-2.50),(.82,2.21,-2.39)]
  polyline_shapes(S,path,[.142,.127,.10,.079,.063,.050,.035,.009],'Tail',.075)
  H=np.array([0,3.04,1.09]);K=.99
 # Feline craniofacial landmarks, in a head-local basis: gently sloping frontal bone,
 # slanted orbit with a posterior zygomatic arch, nasal bridge narrowing to a flat
 # rhinarium, small double mystacial pad, closed mandible. No floating muzzle forms.
 def hp(p):return H+np.asarray(p)*K
 def he(c,r,b='Head',k=.1):E(hp(c),np.asarray(r)*K,b,k*K)
 def hm(a,b,w,h,bone='Head',k=.075,cap=.09):M(hp(a),hp(b),w*K,h*K,bone,k*K,cap*K)
 he((0,.01,-.11),(.625,.50,.66));he((0,.11,.13),(.593,.455,.48),k=.19)
 he((0,-.22,.13),(.54,.325,.45),k=.17)
 for s in [-1,1]:
  hm((s*.48,-.005,.0),(s*.39,-.07,.42),.19,.175,k=.12)
  hm((s*.43,.24,.30),(s*.20,.245,.47),.115,.107,k=.11)
  hm((s*.38,-.16,.41),(s*.17,-.23,.69),.157,.143,k=.085)
  he((s*.16,-.222,.651),(.192,.140,.192),k=.095)
 hm((0,.16,.41),(0,-.125,.78),.112,.123,k=.10)
 he((0,-.185,.758),(.128,.098,.097),k=.080)
 hm((0,-.36,.34),(0,-.35,.665),.233,.106,bone='Jaw' if fold else 'Head',k=.10)
 # temporal plane / low poll under ears; shape scruff by a broad nape, not a row of spikes.
 if fold: he((0,.17,-.30),(.55,.48,.41),k=.15)
 return S,H,K
def extract(S,fold,H,K):
 h=.044 if fold else .039;ori=np.array([-2.8,-.25,-3.95] if fold else [-1.8,-.22,-3.12]);hi=np.array([2.8,4.90,2.62] if fold else [1.8,4.53,2.87]);shape=np.ceil((hi-ori)/h).astype(int);D=np.full(shape,1.5,np.float32)
 for s in S:
  c,r,_,k,V=s;reach=np.sqrt(np.sum((r[:,None]*V)**2,axis=0))+.39
  lo=np.maximum(0,np.floor((c-reach-ori)/h).astype(int));up=np.minimum(shape,np.ceil((c+reach-ori)/h).astype(int)+1)
  g=tuple(slice(a,b) for a,b in zip(lo,up));q=np.stack(np.meshgrid(*[ori[j]+h*np.arange(lo[j],up[j]) for j in range(3)],indexing='ij'),axis=-1)
  D[g]=smin(D[g],val(q,s),k)
 # Flat but softly rounded planted pads and haunch; exactly y=0 after triangulation.
 Y=ori[1]+h*np.arange(shape[1]);D=np.maximum(D,-Y[None,:,None]-.0005)
 # Depress the orbit in the actual cranium; stretch it along the brow so lids project from
 # skin rather than laying a sticker or sphere on top of it.
 for side in (-1,1):
  c=H+np.array((side*.40,.077,.48))*K;lo=np.maximum(0,((c-.42*K-ori)/h).astype(int));up=np.minimum(shape,((c+.42*K-ori)/h).astype(int)+2);g=tuple(slice(a,b) for a,b in zip(lo,up));q=np.stack(np.meshgrid(*[ori[j]+h*np.arange(lo[j],up[j]) for j in range(3)],indexing='ij'),axis=-1);u=(q-c)/K
  depress=.076*K*np.exp(-(u[...,0]/.175)**2-((u[...,1]-side*u[...,0]*.15)/.122)**2-((u[...,2]+side*u[...,0]*.63)/.16)**2);D[g]+=depress
 if not fold:
  q=np.stack(np.meshgrid(*[ori[j]+h*np.arange(shape[j]) for j in range(3)],indexing='ij'),axis=-1);x,y,z=np.moveaxis(q,-1,0);hx,hy,hz=np.moveaxis((q-H)/K,-1,0);ax=np.abs(x)
  for i in range(4):
   line=2.21-.115*i+.105*np.sin(z*1.6+.43*i)-.29*(ax-.44)
   weight=smooth(.3,.57,ax)*np.exp(-((z-.53)/.58)**2)
   D+=weight*(.013*np.exp(-((y-line)/.025)**2)-.026*np.exp(-((y-line-.045)/.034)**2))
  for i in range(3):
   line=.19+.106*i-.053*np.cos(hx*8+i*.35)
   weight=smooth(.09,.40,hz)*(1-smooth(.39,.55,np.abs(hx)))*(1-smooth(.57,.72,hy))
   D+=K*weight*(.017*np.exp(-((hy-line)/.028)**2)-.034*np.exp(-((hy-line-.039)/.035)**2))
 # Smooth at sub-voxel scale and extract watertight triangles; decimate offline only.
 D=gaussian_filter(D,.36);img=vtk.vtkImageData();img.SetDimensions(*map(int,shape));img.SetOrigin(*ori);img.SetSpacing(h,h,h)
 img.GetPointData().SetScalars(numpy_to_vtk(np.ascontiguousarray(D.transpose(2,1,0)).reshape(-1),deep=True))
 iso=vtk.vtkFlyingEdges3D();iso.SetInputData(img);iso.SetValue(0,0);iso.ComputeNormalsOff();iso.Update()
 dec=vtk.vtkQuadricDecimation();dec.SetInputConnection(iso.GetOutputPort());dec.SetTargetReduction(max(.1,1-(12500 if fold else 10100)/iso.GetOutput().GetNumberOfCells()));dec.VolumePreservationOn();dec.Update()
 out=dec.GetOutput();P=vtk_to_numpy(out.GetPoints().GetData()).copy();T=vtk_to_numpy(out.GetPolys().GetData()).reshape(-1,4)[:,1:].copy()
 N=np.stack([RegularGridInterpolator([ori[j]+h*np.arange(shape[j]) for j in range(3)],g,bounds_error=False,fill_value=0)(P) for g in np.gradient(D,h)],axis=-1);N=normal(N)
 v=np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]]);wrong=np.sum(v*N[T].mean(1),axis=1)<0;T[wrong]=T[wrong][:,[0,2,1]]
 if fold:
  # Preserve frozen vertical stature with a feathered nape, not two upright horns.
  high=max(P[:,1]);P[:,1]+=(4.58802557-high)*smooth(3.82,high,P[:,1])
 P[:,1]-=P[:,1].min();return P,N,T
def weights(P,S,names):
 D=np.full((len(P),len(names)),20.0)
 for s in S:
  b=names.index(s[2]);D[:,b]=np.minimum(D[:,b],val(P,s))
 score=np.exp(-np.clip((D-D.min(1,keepdims=True))/.145,0,40));J=np.argsort(-score,axis=1)[:,:4];w=np.take_along_axis(score,J,axis=1);return J,w/w.sum(1,keepdims=True)
def base_color(P,N,H,K,fold):
 x,y,z=P.T;hx,hy,hz=((P-H)/K).T;ax=np.abs(x);X=np.abs(hx)
 def blend(C,col,t):
  return C*(1-t[:,None])+np.array(col)*t[:,None]
 if fold:
  # Oyster/ochre ticked Scottish coat, dark dorsal saddle, warm white chest, bicolor muzzle,
  # classic M brow and two natural painted cheek bars; subdued tabby on actual flanks.
  C=np.tile([.59,.48,.345],(len(P),1));C=blend(C,[.31,.282,.247],(.67*smooth(.0,.8,N[:,1])+.18*smooth(.2,1.8,-z)).clip(0,1))
  C=blend(C,[.82,.77,.685],(.73*smooth(.20,1.05,z)*(1-smooth(.2,1.05,ax))*(1-smooth(2.4,3.2,y))+.65*(1-smooth(.14,.43,y))*smooth(.55,1.47,z)).clip(0,1))
  side=smooth(.3,1.05,ax)*smooth(.12,.56,y)*(1-smooth(2.33,2.77,y))
  wave=(.5+.5*np.cos(z*10.8+y*3.1+1.6*np.sin(y*2.9)+.6*ax))**7;C=blend(C,[.25,.214,.185],.76*wave*side)
  head=smooth(2.87,3.35,y);C=blend(C,[.725,.646,.526],.44*head)
  blaze=np.exp(-((X-.025)/.17)**2)*smooth(.19,.62,hz);C=blend(C,[.79,.72,.61],.38*blaze*head)
  muzzle=smooth(.41,.70,hz)*(1-smooth(.17,.43,X))*(1-smooth(-.21,-.05,hy)); C=blend(C,[.89,.83,.72],.89*muzzle*head)
  for pos in [.15,.34,.48]:
   line=pos+.22*(hy-.12)+.045*np.sin(hy*8+pos*6);st=np.exp(-((X-line)/(.031 if pos<.4 else .06))**2)*smooth(.095,.28,hy)*(1-smooth(.45,.69,hy))*smooth(-.06,.40,hz);C=blend(C,[.30,.25,.19],.94*st*head)
  for off in [-.12,-.245]:
   line=off+.31*(X-.33)+.09*(hz-.2);st=np.exp(-((hy-line)/.05)**2)*smooth(.32,.54,X)*smooth(-.16,.19,hz);C=blend(C,[.255,.227,.19],.86*st*head)
  C=blend(C,[.25,.215,.18],.49*np.exp(-((X-.40)/.20)**2-((hy-.078)/.13)**2)*smooth(.28,.45,hz))
  # High- and low-frequency underfur pigment mottling, not a uniform flat toy fill.
  noise=(np.sin(x*24+y*8+z*13)*np.sin(x*9-y*21+z*8)+.5*np.sin(x*44-z*19))*0.027
  C*=1+noise[:,None]
 else:
  # Sphynx skin: pewter mink saddle, soft vascular rose at joints and muzzle,
  # cool temple/cheek/shoulder folds. No glossy high roughness plastic.
  C=np.tile([.53,.428,.416],(len(P),1));C=blend(C,[.325,.310,.329],(.52*smooth(-.1,.82,N[:,1])+.18*smooth(0,1.20,-z)).clip(0,1))
  C=blend(C,[.665,.515,.474],.38*smooth(.5,-.4,N[:,1])*(1-smooth(1.7,2.4,z)))
  mott=.017*np.sin(x*15-y*8+z*11)*np.sin(y*12+z*13)+.012*np.cos(31*x+17*z);C*=1+mott[:,None]
  C=blend(C,[.60,.483,.44],.56*smooth(.33,.75,hz)*smooth(2.30,2.67,y))
  # Anatomical shoulder/rib striae and brow pleats. These follow surface in UV-free space.
  for i in range(4):
   line=2.23-.13*i+.17*np.sin(z*1.4+.68*i)-.41*(ax-.44)
   foldmask=np.exp(-((y-line)/.035)**2)*smooth(.40,.63,ax)*np.exp(-((z-.46)/.93)**2)
   C=blend(C,[.328,.283,.292],.32*foldmask)
  for k in range(4):
   line=.19+.078*k+.07*(X-.2)-.024*np.cos(hx*13+k)
   f=np.exp(-((hy-line)/.020)**2)*smooth(.05,.4,hz)*(1-smooth(.39,.60,X))*(1-smooth(.57,.72,hy))
   C=blend(C,[.265,.221,.218],.48*f)
  C=blend(C,[.285,.23,.227],.61*np.exp(-((X-.40)/.18)**2-((hy-.075)/.14)**2)*smooth(.28,.47,hz))
 # The arena warning has a mid-value amber fill. Pale mink highlights belong
  # on the raised cranium/scapulae and pasterns, not in glowing eyes or in
  # the floor effect. Keep the crease contrast and the pink/pewter base.
  dorsal=np.clip(N[:,1],0,1)**.55;head=smooth(2.46,2.99,y);scap=np.exp(-((z-.54)/.87)**2)*smooth(1.63,2.34,y)
  lower=(1-smooth(.16,.76,y))*smooth(.55,1.08,z)
  value=np.clip(.03+.134*dorsal+.062*head+.064*scap+.156*lower,0,.235)
  C+=value[:,None]*np.array([.88,1.01,1.05])
 return np.clip(C,.025,.97)
class Shape:
 def __init__(self):self.p=[];self.t=[];self.c=[];self.b=[]
 def v(self,p,c,b):self.p.append(np.asarray(p));self.c.append(c);self.b.append(b);return len(self.p)-1
 def tri(self,a,b,c):self.t.append((a,b,c))
 def tube(self,points,radii,col,bone,sides=7):
  pts=np.array(points);ring=[]
  for i,p in enumerate(pts):
   axis=normal(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]);u=normal(np.cross(axis,[0,1,0] if abs(axis[1])<.9 else [1,0,0]));v=np.cross(axis,u)
   rr=[self.v(p+radii[i]*(u*np.cos(a)+v*np.sin(a)),col,bone) for a in 2*np.pi*np.arange(sides)/sides]
   if ring:
    for j in range(sides):
     k=(j+1)%sides;self.tri(ring[j],ring[k],rr[k]);self.tri(ring[j],rr[k],rr[j])
   ring=rr
 def normal(self):
  p=np.array(self.p);t=np.array(self.t);f=np.cross(p[t[:,1]]-p[t[:,0]],p[t[:,2]]-p[t[:,0]]);n=np.zeros_like(p)
  for i in range(3):np.add.at(n,t[:,i],f)
  return normal(n)
def ornament(P,T,H,K,fold,all_names):
 # Never extrapolate z from a made-up flat marking plane. Each facial feature is laid on
 # the contour of the actual baked head triangles at its real x/y before finite relief.
 tv=P[T];aa=tv[:,0];ab=tv[:,1]-aa;ac=tv[:,2]-aa;det=ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0]
 def front(x,y,lift=0):
  a,b=H[:2]+np.array([x,y])*K;dx=a-aa[:,0];dy=b-aa[:,1];safe=np.where(np.abs(det)>1e-8,det,1)
  u=(dx*ac[:,1]-dy*ac[:,0])/safe;v=(ab[:,0]*dy-ab[:,1]*dx)/safe;hit=(np.abs(det)>1e-8)&(u>=-.00001)&(v>=-.00001)&(u+v<=1.00001)
  if not np.any(hit):return H+np.array((x,y,.38+lift))*K
  return np.array([a,b,np.max((aa[:,2]+u*ab[:,2]+v*ac[:,2])[hit])+lift*K])
 d={};get=lambda key:d.setdefault(key,Shape())
 def plate(mesh,center,width,height,color,bone,bulge=.022,tilt=0,mode='ellipse',lift=.008):
  obj=get(mesh); cx,cy=center
  def uv(r,a):
   xx=np.cos(a)*r;yy=np.sin(a)*r
   if mode in ('eye','lid'):yy*=.75+.25*(1-abs(xx))**.45
   if mode=='nose':xx*=.58+.42*(yy+.8)
   return xx,yy
  mid=obj.v(front(cx,cy,lift+bulge),color(0,0,0),bone);prev=[]
  rings,segs=(2,10) if width < .036 else (5,32)
  for ir in range(1,rings+1):
   rr=ir/rings;ring=[]
   for j in range(segs):
    a=j*2*PI/segs;xx,yy=uv(rr,a);p=front(cx+xx*width,cy+yy*height+tilt*xx*width,lift+bulge*(1-rr**2));ring.append(obj.v(p,color(rr,xx,yy),bone))
   for j in range(segs):
    h=(j+1)%segs
    if not prev:obj.tri(mid,ring[j],ring[h])
    else:obj.tri(prev[j],ring[j],ring[h]);obj.tri(prev[j],ring[h],prev[h])
   prev=ring
 const=lambda c:lambda *args:np.array(c)
 # Skin-colored ears, one carefully modelled closed shell with helix, concha,
 # counterfold and tragus; fold dorsal cartilage bends forward/down over crown.
 for sg in (-1,1):
  tag='L' if sg<0 else 'R';bone='Ear_'+tag;skin=get('BodyDetail')
  if fold:
   # Closed folded pinna. Broad hairy dorsal flap falls down the temple
   # and forward, so there is no outward-facing pink bowl or round teddy ear.
   outline=np.array([(.32,.33,-.25),(.34,.47,-.22),(.44,.55,-.19),(.57,.56,-.11),(.70,.47,.02),(.74,.37,.11),(.71,.255,.24),(.64,.205,.28),(.565,.245,.31),(.49,.31,.25),(.38,.34,.12)])
   cen=np.array([.56,.40,.115]);dpth=np.array([.045,.061,.17]);outer=[.535,.444,.325];inner=[.483,.388,.292]
  else:
   outline=np.array([(.32,.27,-.23),(.38,.47,-.25),(.48,.75,-.24),(.64,.99,-.21),(.79,1.19,-.18),(.86,1.25,-.155),(.87,1.16,-.14),(.88,.96,-.13),(.90,.73,-.10),(.87,.53,-.045),(.77,.35,.025),(.63,.24,.046),(.46,.22,-.045)])
   cen=np.array([.646,.59,-.09]);dpth=np.array([-.03,-.038,-.163]);outer=[.539,.425,.407];inner=[.586,.399,.381]
  def ep(q):return H+np.asarray(q)*np.array([sg,1,1])*K
  # regular concentric contour sections with smooth catmull interpolation
  ol=np.vstack([outline,outline[0]]);spl=CubicSpline(np.arange(len(ol)),ol,bc_type='periodic');ol=spl(np.arange(len(outline)*3)/3.);m=len(ol)
  rings=[]
  for age,push,c in [(0,0,outer),(.09,.041,outer),(.18,.044,outer),(.28,.019,inner),(.42,-.029,inner),(.62,-.078,inner),(.82,-.110,inner)]:
   ring=[]
   for j,q in enumerate(ol):
    p=q*(1-age)+cen*age+np.array([0,0,push]) +dpth*(age**2*.42) if not fold else q*(1-age)+cen*age+dpth*np.sin(.57*PI*age)
    ring.append(skin.v(ep(p),np.clip(np.asarray(c)*(1+.055*np.cos(j*2*PI/m)),0,1),bone))
   if rings:
    rr=rings[-1]
    for j in range(m):
     h=(j+1)%m;skin.tri(rr[j],ring[j],ring[h]);skin.tri(rr[j],ring[h],rr[h])
   rings.append(ring)
  mid=skin.v(ep(cen+dpth*(.62 if not fold else 1.0)),inner,bone);back=skin.v(ep(cen+np.array([-.02,-.05,-.18])),outer,bone)
  for j in range(m):
   h=(j+1)%m;skin.tri(rings[-1][j],mid,rings[-1][h]);skin.tri(rings[0][j],rings[0][h],back)
  # two curved concha/helix ridges at the base, not pink polygon decals.
  if not fold:
   for j in (0,1):
    arr=[(.53,.32,-.035),(.59,.435,-.055),(.65+.027*j,.53,-.075),(.70+.03*j,.70,-.093)]
    skin.tube([ep(q) for q in arr],[v*K for v in [.008,.026,.017,.002]],[.54,.397,.38],bone)
  # Eye is an almond-shaped APERTURE, not a spherical globe: real orbital rim,
  # amber/hazel iris with a dark limbus, subtle vertical cervical pupil and lower lid.
  cx=sg*.332;cy=.064;tilt=.155*sg;ww=.128 if fold else .141;hh=.074 if fold else .079
  eb='Eye_'+tag if fold else 'Head';ey='Eye'+tag;pu='Pupil'+tag;hi='Catchlight'+tag;li='Lid'+tag
  plate(li,(cx,cy),ww*1.17,hh*1.13,const([.16,.123,.108] if fold else [.234,.159,.158]),'Head',.005,tilt,'eye',.009)
  def irisc(r,x,y):
   radial=np.hypot(x*.94,y*.77);s=(1-smooth(.62,.95,radial));f=.5+.5*np.sin(np.arctan2(y,x)*42+.7*np.sin(radial*19));return np.array([.174,.149,.110])+s*np.array([.253,.203 if fold else .261,.097 if fold else .161])*(.75+.25*f)
  plate(ey,(cx,cy),ww,hh,irisc,eb,.024,tilt,'eye',.017)
  plate(pu,(cx-sg*.007,cy-.002),ww*.35,hh*.89,const([.035,.035,.029]),eb,.016,.03*sg,'ellipse',.029)
  plate(hi,(cx-sg*.038,cy+.031),.0145,.009,const([.87,.88,.79]),eb,.004,0,'ellipse',.051)
  skin=get('BodyDetail')
  for up in (1,-1):
   pts=[];radi=[]
   for j in range(21):
    t=j/20;xx=(t*2-1)*ww*1.18;weight=np.sin(PI*t)**.77;yy=cy+tilt*xx+up*hh*(.96 if up>0 else 1.03)*weight
    pts.append(front(cx+xx,yy,.014+.007*weight));radi.append(K*(.003+(.020 if up==1 else .011)*weight))
   skin.tube(pts,radi,[.406,.322,.232] if fold else [.431,.319,.308],'Head',7)
  # Tapered trigeminal pores and vibrissae actually grow out of the whisker pad,
  # in a curved lateral fan. Sphynx has at most short, sparse broken whiskers.
  for row in range(2):
   for j in range(3):
    qx=sg*(.118+.066*j+.018*row);qy=-.239+.033*row+.012*j
    plate('BodyDetail',(qx,qy),.009,.007,const([.235,.195,.162]),'Head',.003,0,'ellipse',.006)
  for j in range(7 if fold else 2):
   x=sg*(.182+.022*(j%3));y=-.255+.021*j;root=front(x,y,.012);length=(.57+.137*(j%3)) if fold else .13+.055*j
   pts=[root+np.array([sg*length*t,((j-3)*.035-.07)*t*t+.025*np.sin(PI*t),(.20 if fold else .058)*np.sin(PI*t)-(.21 if fold else .06)*t*t])*K for t in np.linspace(0,1,8)]
   skin.tube(pts,K*np.linspace(.007 if fold else .004,.00075,8),[.66,.61,.53] if fold else [.55,.41,.38],'Head')
  xy=[(sg*x,y) for x,y in [(.028,-.276),(.089,-.310),(.152,-.319),(.202,-.306),(.246,-.276)]]
  skin.tube([front(x,y,.011) for x,y in xy],K*np.array([.005,.009,.009,.006,.001]),[.255,.183,.154] if fold else [.31,.20,.205],'Jaw' if fold else 'Head')
 # Soft triangular nose leather with nostrils, philtrum ends in a shallow W-shaped lip.
 plate('Nose',(0,-.139),.107,.073,lambda r,x,y:np.array([.46,.298,.25] if fold else [.388,.256,.242])*(1+.10*y-.20*r), 'Head',.024,0,'nose',.008)
 for s in [-1,1]:plate('BodyDetail',(s*.065,-.145),.024,.012,const([.138,.102,.093]),'Head',.003,.18*s,'ellipse',.032)
 get('BodyDetail').tube([front(0,y,.014) for y in [-.197,-.218,-.244,-.278]],K*np.array([.007,.008,.006,.004]),[.301,.224,.19],'Jaw' if fold else 'Head')
 return d
def uniform(n,b,names):
 J=np.zeros((n,4),int);W=np.zeros((n,4));J[:,0]=[names.index(a) for a in b];W[:,0]=1;return J,W
def prim(g,p,n,t,c,J,W,mat,uv=None,factor=None):
 p=np.asarray(p);cl=np.clip(srgb(np.array(c))/np.maximum(np.array(factor if factor is not None else [1,1,1]),1e-5),0,1)
 at={'POSITION':g.append(p,5126,'VEC3',34962,True),'NORMAL':g.append(n,5126,'VEC3',34962),'COLOR_0':g.append(np.c_[cl,np.ones(len(p))],5126,'VEC4',34962),'JOINTS_0':g.append(J,5121,'VEC4',34962),'WEIGHTS_0':g.append(W,5126,'VEC4',34962)}
 if uv is not None:at['TEXCOORD_0']=g.append(uv,5126,'VEC2',34962)
 return {'attributes':at,'indices':g.append(np.asarray(t).reshape(-1),5123 if len(p)<65536 else 5125,'SCALAR',34963),'material':mat}
def fur_fringe(g,P,N,T,J,W,C,m,f):
 """Sparse directional opaque guard hair ribbons; no billboards, alpha layers or runtime grooming."""
 rng=np.random.default_rng(370109);area=np.linalg.norm(np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]]),axis=1)
 tri=T[rng.choice(len(T),9500,replace=True,p=area/area.sum())];a=rng.random((len(tri),2));inv=a.sum(1)>1;a[inv]=1-a[inv];coef=np.c_[1-a.sum(1),a]
 root=(P[tri]*coef[:,:,None]).sum(1);n=normal((N[tri]*coef[:,:,None]).sum(1));col=(C[tri]*coef[:,:,None]).sum(1);x,y,z=root.T
 allow=(y>.14)&((z<1.17)|(y<3.41)) & (y<4.30);root=root[allow];n=n[allow];col=col[allow];tri=tri[allow];x,y,z=root.T;count=len(root)
 plume=(z<-1.37);ruff=(y>1.91)&(y<3.75);L=np.where(plume,.13,np.where(ruff,.102,.049))*rng.uniform(.48,1.64,count);L=np.minimum(L,y*.17)
 flow=np.stack([x*.13,np.full(count,-1.),-.29-.12*np.cos(y*2)],axis=1);flow[plume]=np.c_[x[plume]*.14,np.full(plume.sum(),-.55),np.full(plume.sum(),-.55)]
 t=normal(flow-n*np.sum(flow*n,axis=1,keepdims=True)+n*.16);b=normal(np.cross(n,t));width=L*rng.uniform(.022,.048,count);lift=L*rng.uniform(.055,.19,count)
 # Surface roots share one original interpolated rig binding per fibre. A strand
 # cannot tear apart at a shoulder even when the paw release is at full stretch.
 qs=[root-n*.0025-b*width[:,None],root-n*.0025+b*width[:,None],root+t*L[:,None]*.55+n*lift[:,None]*.54+b*width[:,None]*.42,root+t*L[:,None]+n*lift[:,None]]
 p=np.stack(qs,axis=1).reshape(-1,3);nn=np.repeat(n,4,0);vertex=tri[:,0];j=np.repeat(J[vertex],4,0);w=np.repeat(W[vertex],4,0);base=col*rng.uniform(.91,1.105,(count,1))
 cc=np.stack([base*.98,base*.98,base*1.03,base*1.065],axis=1).reshape(-1,3);ind=(np.arange(count)[:,None,None]*4+np.array([[0,1,2],[0,2,3]])).reshape(-1,3)
 uv=np.stack([.5+np.arctan2(p[:,0],p[:,2]-.1)/(2*PI),p[:,1]*.55+.10*p[:,2]],axis=-1)
 # Choose outward front faces; a two-sided reverse face shades as a
 # black scratch rather than a slightly lighter hair at grazing angles.
 dots=(np.cross(p[ind[:,1]]-p[ind[:,0]],p[ind[:,2]]-p[ind[:,0]])*nn[ind[:,0]]).sum(1)
 ind[dots<0]=ind[dots<0][:,[0,2,1]]
 return prim(g,p,nn,ind,cc,j,w,m,uv,f)
def oracle_g():
 # Independent original skin; exactly the same head/ears/hip/tail rotation pivots
 # as OracleRig. Godot's old gameplay clearance nodes remain untouched.
 names=['Trunk','Head','Ear_L','Ear_R','ForeL','ForeR','HindL','HindR','Tail']
 rests=np.array([[0,0,0],[0,3.02,-1.08],[-.52,3.41,-1.05],[.52,3.41,-1.05],[-.88,2.04,-.82],[.88,2.04,-.82],[-.88,1.70,1.],[.88,1.70,1.],[0,1.82,1.57]])
 parent=[-1,0,1,1,0,0,0,0,0];nodes=[]
 for i,name in enumerate(names):
  node={'name':name,'translation':(rests[i]-(rests[parent[i]] if parent[i]>=0 else 0)).tolist()};children=[k for k in range(len(names)) if parent[k]==i]
  if children:node['children']=children
  nodes.append(node)
 nodes.append({'name':'OracleSkin','mesh':0,'skin':0})
 g=GLB.__new__(GLB);g.bin=bytearray();g.doc={'asset':{'version':'2.0','generator':'PURRITUAL original sculpt (offline)'},'nodes':nodes,'scenes':[{'nodes':[0,9]}],'scene':0,'skins':[],'meshes':[{'name':'OracleNaturalSkin','primitives':[]}],'accessors':[],'bufferViews':[],'buffers':[{}],'materials':[]}
 bind=np.tile(np.eye(4),(len(names),1,1));bind[:,:3,3]=-rests;bind=g.append(bind.transpose(0,2,1),5126,'MAT4');g.doc['skins'].append({'joints':list(range(len(names))),'skeleton':0,'inverseBindMatrices':bind})
 for name,rough in [('OracleSkin',.79),('OracleIris',.36),('OracleFace',.68)]:
  g.doc['materials'].append({'name':name,'doubleSided':True,'pbrMetallicRoughness':{'baseColorFactor':[1,1,1,1],'roughnessFactor':rough,'metallicFactor':0}})
 return g,names
def generate(fold,reference,dest):
 if fold:
  g=GLB(reference);assert g.sha=='21483d3609e0549a8cc612a4c9380807ce2b204afedf8a62d108dff846d0b1bd','Use the exact original #80 baseline.'
  names=[g.doc['nodes'][i]['name'] for i in g.doc['skins'][0]['joints']]
 else:g,names=oracle_g()
 S,H,K=parts(fold);P,N,T=extract(S,fold,H,K);J,W=weights(P,S,names);col=base_color(P,N,H,K,fold);details=ornament(P,T,H,K,fold,names)
 sign=np.array([1.,1.,1. if fold else -1.]);tri=lambda t:np.asarray(t) if fold else np.asarray(t)[:,::-1]
 mats=g.doc['materials'];md={m.get('name'):i for i,m in enumerate(mats)}
 uv=np.stack([.5+np.arctan2(P[:,0],P[:,2]-.1)/(2*PI),P[:,1]*.55+.10*P[:,2]],axis=-1)
 m=md['GreatOne_Cream'] if fold else 0;f=mats[m]['pbrMetallicRoughness'].get('baseColorFactor',[1,1,1,1])[:3]
 skin=prim(g,P*sign,N*sign,tri(T),col,J,W,m,uv,f);g.doc['meshes'][0]['primitives']=[skin]
 if fold:
  idmap={'EyeL':3,'EyeR':4,'LidL':5,'LidR':6,'PupilL':8,'PupilR':9,'CatchlightL':1,'CatchlightR':2,'Nose':7,'BodyDetail':10}
  # These material names and their palette base factors are public presentation contracts.
  # Body detail uses same Cream material and exact imported texture as the body; iris
  # has authored per-vertex pigment rather than saturated flat emissive yellow.
  for name,mesh in details.items():
   idx=idmap[name];old=g.doc['meshes'][idx]['primitives'][0];mat=md['GreatOne_Cream'] if name=='BodyDetail' else old['material']
   f=mats[mat]['pbrMetallicRoughness'].get('baseColorFactor',[1,1,1,1])[:3];p=np.array(mesh.p);j,w=uniform(len(p),mesh.b,names)
   uv=np.stack([.5+np.arctan2(p[:,0],p[:,2]-.1)/(2*PI),p[:,1]*.55+.1*p[:,2]],axis=-1)
   g.doc['meshes'][idx]['primitives']=[prim(g,p,mesh.normal(),mesh.t,mesh.c,j,w,mat,uv,f)]
  mat=md['GreatOne_Cream'];f=mats[mat]['pbrMetallicRoughness']['baseColorFactor'][:3];g.doc['meshes'][10]['primitives'].append(fur_fringe(g,P,N,T,J,W,col,mat,f))
  # Two tiny keratin and hair accents use existing required original material roles.
  # These are genuine fine whisker fibres (Pale) and a claw ridge (Apricot).
  for side,tag in [(-1,'L'),(1,'R')]:
   for key,points,radii,mat,bone in [('paw',[(side*.539,.14,2.22),(side*.539,.11,2.262),(side*.539,.095,2.288)],[.019,.013,.002],'GreatOne_Apricot','Leg_Front'+tag+'_Paw'),('hair',[tuple(H+[side*.22,-.23,.83]),tuple(H+[side*.50,-.22,.93]),tuple(H+[side*.79,-.245,.85])],[.006,.003,.0008],'GreatOne_Pale','Head')]:
    sh=Shape();sh.tube(points,radii,[.69,.64,.54],bone);j,w=uniform(len(sh.p),sh.b,names);m=md[mat];f=mats[m]['pbrMetallicRoughness'].get('baseColorFactor',[1]*4)[:3];g.doc['meshes'][10]['primitives'].append(prim(g,sh.p,sh.normal(),sh.t,sh.c,j,w,m,factor=f))
  for mat in mats:mat['doubleSided']=True
  mats[md['GreatOne_Eye']]['extensions']['KHR_materials_emissive_strength']['emissiveStrength']=.06
  assert g.doc['skins']==g.initial_doc['skins'] and g.doc['nodes']==g.initial_doc['nodes'] and g.doc['animations']==g.initial_doc['animations']
 else:
  # Three draw surfaces, shared one skinned body. Merge same-material face details offline.
  packs={0:[],1:[],2:[]}
  for name,sh in details.items():packs[1 if name.startswith('Eye') else 0 if name=='BodyDetail' else 2].append(sh)
  for mat,shapes in packs.items():
   p=[];n=[];t=[];c=[];b=[];off=0
   for sh in shapes:
    p.extend(sh.p);n.extend(sh.normal());t.extend(np.array(sh.t)+off);c.extend(sh.c);b.extend(sh.b);off+=len(sh.p)
   j,w=uniform(len(p),b,names);g.doc['meshes'][0]['primitives'].append(prim(g,np.array(p)*sign,np.array(n)*sign,tri(t),c,j,w,mat))
 Path(dest).parent.mkdir(parents=True,exist_ok=True);g.write(dest);print(dest,hashlib.sha256(Path(dest).read_bytes()).hexdigest(),'isosurface voxels ->',len(P),'vertices',len(T),'tris',flush=True)
if __name__=='__main__':
 # GNU/Linux system Python with VTK is used only by artists; Godot imports finished models.
 if len(sys.argv)!=4:raise SystemExit('usage: build_natural_ritual_bosses.py fold|oracle BASELINE_FOLD.glb OUTPUT.glb')
 generate(sys.argv[1]=='fold',sys.argv[2],sys.argv[3])
