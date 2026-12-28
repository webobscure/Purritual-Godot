#!/usr/bin/env python3
"""Original procedural anatomical sculptures for PURRITUAL, metres, Godot Y up / -Z forward.

No external geometry, photographs, AI output or third-party assets. Uses numpy / scipy,
VTK for isosurface extraction/quadric reduction, and Pillow for original baked coat pigment.
Exports mesh data in the existing animation pivots' rest coordinates, not new hit geometry.
Run with system python3 including vtk. The runtime adapter expands indexed import once.
"""
import numpy as np, vtk, json, struct, io, math
from vtk.util.numpy_support import numpy_to_vtk, vtk_to_numpy
from scipy.interpolate import PchipInterpolator, CubicSpline
from PIL import Image
from pathlib import Path
V=lambda x:np.asarray(x,float)
def unit(a): return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-10)
def smooth(a,b,x):
 q=np.clip((x-a)/(b-a),0,1); return q*q*(3-2*q)
def sm(a,b,k):
 h=np.maximum(k-np.abs(a-b),0)/k
 return np.minimum(a,b)-h*h*k*.25
def ell(p,c,r,rot=0,power=2):
 d=p-V(c)
 if rot:
  y=d[...,1].copy(); z=d[...,2].copy(); d[...,1]=y*np.cos(rot)+z*np.sin(rot);d[...,2]=-y*np.sin(rot)+z*np.cos(rot)
 return (np.sum(np.abs(d/V(r))**power,axis=-1)**(1/power)-1)*min(r)
def capsule(p,a,b,ra,rb=None):
 a,b=V(a),V(b); v=b-a; t=np.clip(np.sum((p-a)*v,axis=-1)/np.dot(v,v),0,1);r=ra if rb is None else ra+(rb-ra)*t
 return np.linalg.norm(p-(a+t[...,None]*v),axis=-1)-r
def rgb(s):
 return V([int(s[i:i+2],16) for i in (0,2,4)])/255
def mix(a,b,t):return V(a)*(1-np.asarray(t)[...,None])+V(b)*np.asarray(t)[...,None]
colors={
 'regent':{'coat':'736d66','light':'c7bca8','dark':'393633','nose':'765d55','iris':'94804e','ear':'9b817b'},
 'bengal':{'coat':'b88b50','light':'ddc9a9','dark':'44372a','nose':'9a7369','iris':'828453','ear':'a88777'},
 'lunar':{'coat':'72808d','light':'b4bec5','dark':'465362','nose':'66616b','iris':'709375','ear':'968e92'}}
for d in colors.values():
 for k in d:d[k]=rgb(d[k])
class M:
 def __init__(self):self.p=[];self.n=[];self.f=[];self.tag=[];self.uv=None
 def add(self,p,n,f,tag):
  p=np.asarray(p,float);n=unit(np.asarray(n,float));f=np.asarray(f,np.int32);start=len(self.p)
  # glTF uses CCW outward; Godot importer converts.
  a,b,c=p[f[:,0]],p[f[:,1]],p[f[:,2]];flip=np.sum(np.cross(b-a,c-a)*n[f].mean(1),axis=1)<0
  f=f.copy();f[flip]=f[flip][:,[0,2,1]]
  valid=np.linalg.norm(np.cross(b-a,c-a),axis=1)>1e-10
  self.p.extend(p);self.n.extend(n);self.f.extend(f[valid]+start);self.tag.extend([tag]*sum(valid))
 def combine(self,m,tag=None):
  if not m.f:return
  n=len(self.p);self.p.extend(m.p);self.n.extend(m.n);self.f.extend(np.array(m.f)+n);self.tag.extend(m.tag if tag is None else [tag]*len(m.f))
 def subset(self,mask):
  m=M();f=np.array(self.f)[mask];uniq,inv=np.unique(f,return_inverse=True)
  m.p=list(np.array(self.p)[uniq]);m.n=list(np.array(self.n)[uniq]);m.f=list(inv.reshape(-1,3));m.tag=list(np.array(self.tag)[mask]);return m
def iso(fn,lo,hi,step,tris,tag):
 lo,hi=V(lo),V(hi);shape=np.ceil((hi-lo)/step).astype(int)+1
 grid=np.stack(np.meshgrid(*[lo[i]+np.arange(shape[i])*step for i in range(3)],indexing='ij'),axis=-1)
 val=fn(grid.reshape(-1,3)).reshape(shape)
 im=vtk.vtkImageData();im.SetDimensions(*shape);im.SetOrigin(*lo);im.SetSpacing(step,step,step)
 im.GetPointData().SetScalars(numpy_to_vtk(val.astype(np.float32).ravel(order='F'),deep=True))
 fe=vtk.vtkFlyingEdges3D();fe.SetInputData(im);fe.SetValue(0,0);fe.ComputeNormalsOff();fe.ComputeGradientsOff();fe.Update()
 count=fe.GetOutput().GetNumberOfCells();dec=vtk.vtkQuadricDecimation();dec.SetInputConnection(fe.GetOutputPort());dec.SetTargetReduction(max(0.,1-tris/max(count,1)));dec.VolumePreservationOn();dec.Update();out=dec.GetOutput()
 p=vtk_to_numpy(out.GetPoints().GetData()).astype(float);f=vtk_to_numpy(out.GetPolys().GetData()).reshape(-1,4)[:,1:]
 h=.002; norm=unit(np.stack([fn(p+np.eye(3)[i]*h)-fn(p-np.eye(3)[i]*h) for i in range(3)],axis=1));m=M();m.add(p,norm,f,tag);return m
def tube(points,widths,depths=None,tag='coat',segs=10,steps=12,side=(1,0,0),cap=True):
 pts=V(points);t0=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))];t0/=t0[-1]
 ts=np.linspace(0,1,steps);cf=CubicSpline(t0,pts,axis=0,bc_type='natural');c=cf(ts);d=unit(cf(ts,1));wi=np.maximum(.0005,PchipInterpolator(t0,widths)(ts));de=wi if depths is None else np.maximum(.0005,PchipInterpolator(t0,depths)(ts))
 p=[];ns=[];fs=[]
 for i,(cen,ax) in enumerate(zip(c,d)):
  a=V(side)-ax*np.dot(ax,side)
  if np.linalg.norm(a)<.1:a=np.cross(ax,[0,0,1] if abs(ax[2])<.9 else [0,1,0])
  a=unit(a);b=unit(np.cross(ax,a))
  for j in range(segs):
   th=2*np.pi*j/segs;v=cen+a*np.cos(th)*wi[i]+b*np.sin(th)*de[i]
   p.append(v);ns.append(unit(a*np.cos(th)/wi[i]+b*np.sin(th)/de[i]))
  if i:
   for j in range(segs):
    k=(j+1)%segs;A=(i-1)*segs+j;B=(i-1)*segs+k;C=i*segs+k;D=i*segs+j;fs.extend([[A,B,C],[A,C,D]])
 if cap:
  for i,sig in [(0,-1),(-1,1)]:
   k=len(p);p.append(c[i]);ns.append(d[i]*sig);base=(len(c)-1 if i<0 else i)*segs
   for j in range(segs):fs.append([k,base+j,base+(j+1)%segs])
 m=M();m.add(p,ns,fs,tag);return m
def sheet(grid,tag):
 g=np.array(grid);nr,nc,_=g.shape
 n=unit(np.cross(np.gradient(g,axis=0),np.gradient(g,axis=1)));f=[]
 for i in range(nr-1):
  for j in range(nc-1):
   a=i*nc+j;b=a+1;c=a+nc+1;d=a+nc; f.extend([[a,b,c],[a,c,d]])
 m=M();m.add(g.reshape(-1,3),n.reshape(-1,3),f,tag);return m
def triangle_strip(points,tag):
 p=V(points);n=unit(np.cross(p[1]-p[0],p[2]-p[0]));m=M();m.add(p,np.tile(n,(len(p),1)),[[0,i,i+1] for i in range(1,len(p)-1)],tag);return m
def paint(b,tag,p,normal):
 """Pigment in anatomical coordinates. Individual guard hairs and tabby marks are
 baked once; no runtime random seed, shader noise or shadow-dependent projection."""
 d=colors[b];x,y,z=p.T;ax=abs(x);n=len(p)
 base=np.tile(d['coat'],(n,1));light=d['light'];dark=d['dark']
 if tag=='groom':tag='ruff' if y.mean()>1.3 else 'head' if y.mean()<.3 else 'tail'
 if tag=='head':
  # Cheeks and under-chin lighten gently, nose bridge and crown retain coat.
  pale=(1-smooth(-.22,.04,y))*.72+smooth(.44,.55,-z)*(.42-.15*smooth(-.14,.06,y))
  base=mix(base,light,np.clip(pale,0,.92))
  if b!='lunar':
   # Fine broken forehead M stripes, not painted eyes or polygon masks.
   phase=22*ax+2.6*z+.65*np.sin(7*z)
   stripes=np.exp(-((np.sin(phase)/(0.25+.06*np.cos(8*z)))**2))
   footprint=smooth(.08,.30,y)*(1-smooth(.34,.47,ax))*smooth(-.53,-.34,z)
   cheek=np.exp(-((y+.05+.17*(z+.29)+.025*np.sin(11*z))/.022)**2)*smooth(.28,.42,ax)*smooth(-.42,-.22,z)
   base=mix(base,dark,np.minimum(.62,.54*stripes*footprint+.6*cheek))
  # Natural short hair across bridge. Sparse follicle spots are pigment, not beads.
  if b!='lunar':
   # Paired pencil marks beside the eyes; small cheek flecks and chin accent.
   cheek2=np.exp(-((y+.052-.18*z)/.034)**2)*smooth(.23,.41,ax)*smooth(-.53,-.24,z)
   base=mix(base,dark,.40*cheek2)
  g=.038*np.sin(41*x+10*np.sin(8*z))*.5+.018*np.sin(72*y-15*z)
  base=np.clip(base*(1+g[:,None]),0,1)
 elif tag in ('body','limb','tail','ruff'):
  if tag in ('body','ruff'):
   # Countershading, silver tip in directional dorsal guard hair.
   base=mix(base,light,np.clip((.6-y/4)*.5+(1-smooth(-1,-.30,z))*.12,0,.38))
   if b=='regent':
    w=np.exp(-(np.sin(5.4*z+2.6*y+.6*np.sin(2.9*z+2*x))/.35)**2)*smooth(.20,.9,ax)
    base=mix(base,dark,.24*w)
   if b=='lunar':base=mix(base,light,.12*np.maximum(0,normal[:,1]))
  if b=='regent':
   # Silver underfur opens at a naturally paler bib. A smoke-tabby dorsal
   # line and broken bands follow scapula and haunch, not circular decals.
   if tag in ('body','ruff'):
    bib=(1-smooth(-1.27,-.55,z))*(.4+.55*(1-smooth(2.0,2.77,y)))
    base=mix(base,light,.61*bib)
    theta=np.arctan2(x,-z-1.09)
    locks=.5+.5*np.cos(19*theta+.96*y+.5*np.sin(y*4+theta))
    base=mix(base,dark,.15*locks*bib)
    flank=smooth(.38,.72,ax)*(1-smooth(1.33,1.71,z))
    bars=np.exp(-(np.sin(5.4*z+2.6*y+.6*np.sin(2.9*z+2*x))/.31)**2)
    base=mix(base,dark,.51*bars*flank)
   if tag=='tail':base=mix(base,light,.18+.14*np.sin(6*z+1.5*y)**2)
  if tag=='limb' and b!='lunar':
   w=np.exp(-(np.sin(6.6*y+1.4*z+.72*np.sin(3*x))/.36)**2)
   base=mix(base,dark,(.42 if b=='bengal' else .22)*w)
  if tag=='tail' and b!='lunar':
   w=np.exp(-(np.sin(4.6*z+1.2*y+.18*np.sin(6*x))/.65)**2)
   base=mix(base,dark,(.67 if b=='bengal' else .38)*w)
 elif tag in ('earskin','earrim','earback'):
  base[:]=d['ear'] if tag=='earskin' else d['coat']
  if tag=='earskin':base=mix(base,dark,.14+.14*np.sin(9*y+5*x)**2)
 elif tag=='muzzle':
  base[:]=light
 elif tag=='lid':base[:]=mix(dark,d['coat'],.35)
 elif tag=='lowerlid':base[:]=mix(d['coat'],d['nose'],.4)
 elif tag=='nose':base[:]=d['nose']
 elif tag=='nostril' or tag=='mouth':base[:]=rgb('342d2d')
 elif tag=='iris':base[:]=d['iris']
 elif tag=='pupil':base[:]=rgb('171c1b')
 elif tag=='glint':base[:]=rgb('cecfbd')
 elif tag=='whisker':base[:]=mix(light,dark,.22)
 elif tag=='follicle':base[:]=mix(dark,d['coat'],.28)
 elif tag=='tuft':base[:]=mix(dark,d['coat'],.15)
 elif tag=='gold':base[:]=rgb('977c53')
 elif tag=='silver':base[:]=rgb('adb6b2')
 # 3-D coherent fine guard hairs flow along the body, above the broad pigment.
 if tag in ('head','body','ruff','limb','tail','earrim','earback','muzzle'):
  # In the face the fur parts from the nose, on limbs it follows the shaft.
  a=(x+.25*y+.05*np.sin(5*z))*(420 if b=='regent' else 530)
  c=(y+.13*x+.03*np.sin(7*z))*(260 if b=='regent' else 350)
  if tag=='limb':a=(x+.11*y)*470;c=(z+.09*y)*335
  if tag=='head':a=(ax+.28*y-.11*z)*470;c=(y+.17*z)*315
  if b=='regent' and tag in ('body','ruff','tail'):
   # Longer tufts split in gradual curves; preserve coherence across triangles.
   u1=23*(x+.27*np.sin(2.7*y+.9*z)+.10*np.sin(4*z))
   u2=91*(x+.16*z+.10*np.sin(3.2*y-1.5*z))
   bands=np.sin(u1+.62*np.sin(.07*u2))
   base*=1+(.102*bands+.053*np.sin(u2+.51*np.sin(3.5*y+z))+.031*np.sin(1.6*u2+.4*bands))[:,None]
  g=.05*np.sin(a+2.4*np.sin(c*.31))+.033*np.sin(c+np.sin(16*z))+.028*np.sin(.43*a+.2*c)+.011*np.sin(a*1.72+c*.48)
  base*=1+g[:,None]
 return np.clip(base,0,1)


HEAD_SCALE={'regent':V([1.28,1.30,1.25]),'bengal':V([1.02,1.06,1.09]),'lunar':V([1.02,1.15,1.11])}
HEAD_SHIFT={'regent':V([0,.09,-.09]),'bengal':V([0,.05,-.10]),'lunar':V([0,.07,-.09])}
def head_parts(b):
    h=M();detail=M();eyes=M();regalia=M()
    broad=1.09 if b=='regent' else 1.0;wedge=.94 if b=='lunar' else 1.
    def base(p):
        s=ell(p,(0,.077,.035),(.405*broad,.355,.388),-.08)
        # Zygomatic arch to face and jaw are sculpted as a fused surface, not cheek balls.
        for side in (-1,1):
            s=sm(s,ell(p,(side*.235,-.013,-.179),(.202*broad,.214,.302),-.23),.095)
        s=sm(s,ell(p,(0,.062,-.286),(.303*wedge,.239,.237),-.30),.087)
        s=sm(s,ell(p,(0,.026,-.426),(.142,.143,.208),-.30),.055)
        if b=='regent':
            for side in (-1,1):
                s=sm(s,ell(p,(side*.318,-.096,-.055),(.229,.257,.293),-.37,2.25),.090)
        s=sm(s,ell(p,(0,-.139,-.223),(.272,.155,.304),.02),.081)
        s=sm(s,ell(p,(0,-.185,-.424),(.193,.084,.173),-.09,2.4),.056)
        for side in (-1,1):
            s=sm(s,ell(p,(side*.125,-.075,-.460),(.171 if b=='regent' else .132,.120 if b=='regent' else .106,.172 if b=='regent' else .161),-.11,2.75 if b=='regent' else 2.25),.049)
        # Slight midline break between whisker pads, no outward-painted smile.
        return s
    def anterior(x,y,offset=.003):
        # The visible nose, philtrum, mouth and follicles sit on this specific
        # sculpt (not floating/intersecting template coordinates).
        lo=-.86;hi=-.265
        for _ in range(18):
            mid=(lo+hi)*.5
            if base(np.array([[x,y,mid]]))[0]>0:lo=mid
            else:hi=mid
        return np.array([x,y,.5*(lo+hi)-offset])
    def eye_frame(side):
        front=unit(V([side*.50,.072,-.865])); axis=unit(V([side*.865,.115,.50])); up=unit(np.cross(front,axis))*-side
        if up[1]<0:up*=-1
        axis=unit(np.cross(up,front))*-side
        if axis[0]*side<0:axis*=-1
        pivot=V([side*.247,.102,-.338]);lo=-.14;hi=.23
        for _ in range(24):
            mid=(lo+hi)*.5
            if base((pivot+front*mid)[None,:])[0]>0:hi=mid
            else:lo=mid
        return pivot+front*((lo+hi)*.5),front,axis,up
    frames=[eye_frame(s) for s in (-1,1)]
    def skull(p):
        out=base(p)
        for pos,fw,ax,up in frames:
            d=p-(pos+fw*.023);u=d@ax;v=d@up;z=d@fw
            hole=(np.sqrt((u/.135)**2+(v/.067)**2+(z/.069)**2)-1)*.075
            out=-sm(-out,hole,.012)
        return out
    h.combine(iso(skull,(-.7,-.42,-.75),(.7,.57,.53),.025,515 if b=='lunar' else 810,'head'))
    for side,(pos,fw,ax,up) in zip((-1,1),frames):
        # The outer helix wraps around recessed cartilage. A real ear is a cupped
        # asymmetric sail with thickness and a broad root, not a three-sided cone.
        eh={'regent':.525,'bengal':.294,'lunar':.393}[b]
        outw={'regent':.241,'bengal':.205,'lunar':.221}[b]
        baseear=V([side*(.307 if b=='regent' else .283),.268 if b=='regent' else .304,.075]); rows=6 if b=='lunar' else 8;cols=8 if b=='lunar' else 10
        def earpoint(t,v,back=False):
            width=outw*max(.0008,(1-t**1.5)**.77)
            x=baseear[0]+side*(.093*t+v*width-.060*(1-t))
            y=baseear[1]+eh*t-.133*(1-t)**1.28-.097*v*v*(1-t)+.014*np.cos(v*2+t*2)*(1-t)
            z=baseear[2]+.057*t+side*0-.045*v+(.039+.086*(1-v*v)*np.sin(np.pi*t)**.68 if not back else .128+.032*(1-v*v))
            z-=.075*(1-t); return V([x,y,z])
        for rear in (False,True):
            grid=[[earpoint(t,v,rear) for v in np.linspace(-1,1,cols)] for t in np.linspace(0,.995,rows)]
            side_m=sheet(grid,'earback' if rear else 'earskin')
            if not rear:
                # The direction of normals is toward -Z on inner pinna.
                for i,n in enumerate(side_m.n):
                    if n[2]>0:side_m.n[i]=-n
            else:
                for i,n in enumerate(side_m.n):
                    if n[2]<0:side_m.n[i]=-n
            rebuild=M();rebuild.add(side_m.p,side_m.n,side_m.f,'earback' if rear else 'earskin');h.combine(rebuild)
        for v in (-1,1):
            grid=[[earpoint(t,v,False),earpoint(t,v,True)] for t in np.linspace(0,.995,rows)]
            h.combine(sheet(grid,'earrim'))
            ws=[.036,.028,.021,.013,.006]
            h.combine(tube([earpoint(t,v,False) for t in [0,.24,.55,.81,.975]],ws,tag='earrim',segs=5,steps=6,side=(0,0,1)))
        # Guard hairs / lynx tips. Compact tufts, finer strands above, not antlers.
        tip=earpoint(.995,0.)
        if b=='regent':
            for j in range(4):
                root=tip+V([side*(.013*j-.018),-.036-.023*j,.021*j])
                end=root+V([side*(.054+.013*j),.217+.035*np.sin(j),.052+.019*j])
                h.combine(tube([root,root*.5+end*.5+V([0,.004,-.013]),end],[.018,.010,.001],tag='tuft',segs=4,steps=3))
        # Some short paler hair from ear base, following the rim rather than painted triangles.
        for j in range(3 if b=='regent' else 2):
            v=-.62+.49*j;r=earpoint(.08,v)
            h.combine(tube([r,r+V([side*v*.04,.07,-.018]),r+V([side*v*.08,.14+.023*j,-.025])],[.012,.006,.001],tag='earrim',segs=3,steps=3))
        # A low wet corneal lens constrained to the almond aperture; not a ball.
        ew={'regent':.118,'bengal':.116,'lunar':.116}[b];eh2=.045
        ctr=pos-fw*.005
        def eyept(theta,rad=1.):
            a=np.cos(theta);v=np.sin(theta)*(1-.18*abs(a))
            return ctr+ax*(ew*rad*a)+up*(eh2*rad*v+.011*rad*a)+fw*(.018-.031*rad**2)
        def disk(rad,tag,off=0):
            p=[ctr+fw*(.019+off)];norm=[fw];f=[]
            for ring,r in enumerate([.34,.68,1.]):
                for k in range(18):
                    t=2*np.pi*k/18;pt=eyept(t,r*rad)+fw*off
                    p.append(pt);norm.append(unit(fw+ax*(.14*np.cos(t)*r)+up*(.21*np.sin(t)*r)))
                for k in range(18):
                    j=(k+1)%18;u=1+ring*18
                    if ring==0:f.append([0,u+k,u+j])
                    else:f.extend([[u-18+k,u+k,u+j],[u-18+k,u+j,u-18+j]])
            eyes.add(p,norm,f,tag)
        disk(1,'iris')
        # Pupil a soft vertical lance, not a comic goggle/glowing sticker.
        q=[ctr+fw*.022]
        for t in np.linspace(0,2*np.pi,17)[:-1]:
            q.append(ctr+fw*.023+ax*(.031*np.cos(t)*(1-.32*abs(np.sin(t))))+up*(eh2*.89*np.sin(t)))
        detail.add(q,np.tile(fw,(len(q),1)),[[0,1+i,1+(i+1)%16] for i in range(16)],'pupil')
        gl=ctr+fw*.026+ax*(-.035)+up*.021
        detail.combine(triangle_strip([gl+ax*.009,gl+up*.0045,gl-ax*.008,gl-up*.0045],'glint'))
        for upper in (True,False):
            ts=np.linspace(0,np.pi,10) if upper else np.linspace(np.pi,2*np.pi,10)
            dots=[eyept(t,1.01)+fw*.003 for t in ts]
            widths=[.009+.007*np.sin(i*np.pi/9)**2 for i in range(10)]
            detail.combine(tube(dots,widths,tag='lid' if upper else 'lowerlid',segs=4,steps=8,side=fw))
        # Whiskers and pigment follicles sit on the pads; relaxed lateral, slight droop.
        for j in range(4 if b=='regent' else 3):
            start=anterior(side*(.174+.014*j),-.071-.020*j,.004);end=start+V([side*(.34+.040*j),-.042+.029*j,.015+.045*j])
            detail.combine(tube([start,start+V([side*.14,.009,.002]),end],[.0054,.0038,.0006],tag='whisker',segs=3,steps=4,side=(0,1,0)))
    # Sculpted nose leather with rounded kite-shaped tip and distinct lateral nares.
    def nosefield(p):
        y=p[:,1];wide=.030+.070*smooth(-.066,.020,y)
        d=p-V([0,-.011,-.613]);return ((abs(d[:,0]/wide)**2.7+abs(d[:,1]/.058)**2+abs(d[:,2]/.043)**2)**.5-1)*.042
    snout=iso(nosefield,(-.15,-.11,-.70),(.15,.09,-.54),.010,77,'nose')
    np0=np.array(snout.p)
    for i,pt in enumerate(np0):np0[i,2]=anterior(pt[0],pt[1],0)[2]+(pt[2]+.613)-.014
    snout.p=list(np0);detail.combine(snout)
    for s in (-1,1):
        p0=anterior(s*.062,-.007,.048)
        detail.combine(tube([p0+V([-s*.014,.003,-.002]),p0,p0+V([s*.011,.007,.006])],[.003,.009,.003],tag='nostril',segs=5,steps=4))
        ks=[(0,-.059),(.003,-.101),(.014,-.136),(.053,-.165),(.107,-.180),(.157,-.165),(.193,-.148)]
        detail.combine(tube([anterior(s*x,y,.007) for x,y in ks],[.006,.0054,.006,.007,.006,.004,.0015],tag='mouth',segs=4,steps=11))
        for jj in range(2):
            for j in range(4):
                p0=anterior(s*(.126+.020*j+.012*jj),-.070-.021*jj-.010*(j%2),.006)
                detail.combine(triangle_strip([p0+V([-.006,.005,0]),p0+V([.007,.003,0]),p0+V([0,-.006,-.001])],'follicle'))
    off=HEAD_SHIFT[b];sc=HEAD_SCALE[b]
    # Existing coat originally left the boss head high and forward. Preserve its anchor,
    # reshape local skull and maintain smooth neck insertion at its rear.
    for obj in [h,detail,eyes]:
        obj.p=list(np.array(obj.p)*sc+off);obj.n=list(unit(np.array(obj.n)/sc))
    return h,detail,eyes
def torso(b):
    coon=b=='regent';blue=b=='lunar'
    Y=2.04 if coon else 1.84 if blue else 1.88
    # Long spine through ribcage, tucked flank and rounded ilium; scapulae flow
    # over the ribs rather than giant attached shoulder balls.
    def fn(p):
        s=ell(p,(0,Y-.035,-.47),(.80 if coon else .630,.74 if coon else .625,1.14),.025)
        s=sm(s,ell(p,(0,Y+.04,.39),(.655 if coon else .467,.59 if coon else .445,.97),-.035),.33)
        s=sm(s,ell(p,(0,Y+.018,1.09),(.723 if coon else .611,.65 if coon else .547,.73),.04),.25)
        for side in (-1,1):
            s=sm(s,ell(p,(side*(.52 if coon else .404),Y+.04,-.83),(.323 if coon else .268,.62 if coon else .535,.42),-.36),.128)
            s=sm(s,ell(p,(side*(.45 if coon else .401),Y-.02,1.09),(.312,.498,.487),-.19),.115)
        # Continuous neck/breastbone is longer on the three-quarter facing breeds;
        # low athletic Bengal carries the skull ahead of its scapular crest.
        if coon:
            s=sm(s,ell(p,(0,2.40,-1.11),(.752,.865,.690),-.24),.21)
            s=sm(s,ell(p,(0,2.77,-1.18),(.554,.49,.52),-.18),.17)
            s=sm(s,ell(p,(0,1.98,-1.22),(.634,.590,.62),-.18,2.22),.145)
            d=p-V([0,2.35,-1.25]);ang=np.arctan2(d[:,0],-d[:,2]);s+=.021*np.sin(8*ang+3.1*p[:,1])*np.sin(2.0*p[:,1])*np.exp(-((p[:,2]+1.11)/.65)**2)
        elif blue:
            s=sm(s,ell(p,(0,2.16,-1.05),(.39,.55,.45),-.42),.182)
            s=sm(s,ell(p,(0,2.36,-1.17),(.304,.36,.33),-.34),.141)
        else:
            s=sm(s,ell(p,(0,1.99,-1.21),(.39,.42,.55),-.29),.18)
            s=sm(s,ell(p,(0,2.016,-1.48),(.29,.30,.31),-.12),.11)
        if coon:
            # Fine contiguous coat relief along shoulder, flank and mane. The
            # relief grows out of the signed surface rather than attached spikes.
            x,y,z=p.T; theta=np.arctan2(x,-z-1.10)
            bib=np.exp(-((z+1.23)/.67)**2)*smooth(1.34,1.87,y)
            s-=.026*bib*(.55*np.cos(17*theta+.87*y)+.45*np.cos(28*theta+1.18*y))
        return s
    m=iso(fn,(-1.22,.71,-2.14),(1.22,3.54,2.03),.048,920 if coon else 750 if blue else 1050,'body')
    return m


def legs(b,i):
    side=1 if i%2 else -1; fore=i<2
    def paw(p,Y,Z,X=0,s=1.):
        q=(p-V([X,Y,Z]))/s
        d=ell(q,(0,.003,-.022),(.155,.116,.212),-.17,2.25)
        for j in range(4):
            x=(j-1.5)*.103;z=-.196-.042*(1.5-abs(j-1.5))
            d=sm(d,ell(q,(x,-.021,z),(.068,.073,.118),-.07),.011)
        return d*s
    if b=='regent':
        # Smooth muscle bellies, olecranon, pronounced reverse hock, narrowing to metacarpus.
        def fn(p):
            x=side*.067
            hip=(0,.06,.02);el=(x,-.61,.14 if fore else -.30);heel=(x,-1.23,.04 if fore else .21);ank=(x,-1.70,-.064 if fore else .082)
            d=ell(p,(0,.055,.015),(.285 if fore else .342,.510,.334 if fore else .418),-.19 if fore else -.31)
            d=sm(d,capsule(p,hip,el,.26,.185),.13)
            d=sm(d,capsule(p,el,heel,.182,.128),.076)
            d=sm(d,capsule(p,heel,ank,.132,.115),.044)
            d=sm(d,capsule(p,ank,(x,-1.796,ank[2]-.131),.112,.083),.042)
            return sm(d,paw(p,-1.79,-.077 if fore else .073,x,1.39),.057)
        leg=iso(fn,(-.59,-2.05,-.76),(.59,.72,.72),.033,379,'limb')
        q=np.array(leg.p);q[:,0]=np.where(q[:,1]<-1.66,side*.067+(q[:,0]-side*.067)*(1+.055*(1-smooth(-1.80,-1.66,q[:,1]))),q[:,0])
        q[:,0]-=side*.19*smooth(-.30,.42,q[:,1]);leg.p=list(q)
        return [leg]
    if b=='lunar':
        kz=.02 if fore else -.25
        def uf(p):
            d=ell(p,(0,.01,.015),(.225 if fore else .248,.405,.247 if fore else .271),.1 if fore else -.33)
            return sm(d,capsule(p,(0,-.045,0),(0,-.64,kz),.184,.113),.075)
        def lf(p):
            h=(0,-.465,-.054 if fore else .232);a=(0,-.943,-.13 if fore else .12)
            d=sm(capsule(p,(0,.026,0),h,.118,.098),capsule(p,h,a,.099,.085),.029)
            return sm(d,paw(p,-1.025,-.13 if fore else .12,0,.92),.045)
        return [iso(uf,(-.38,-.82,-.51),(.38,.47,.44),.038,106,'limb'),iso(lf,(-.29,-1.2,-.55),(.29,.19,.41),.033,153,'limb')]
    l1=1.03 if fore else 1.10;l2=.99 if fore else 1.03
    m=tube([[0,-.25,.011],[0,.04,0],[side*.025,.30,-.032],[side*.022,.59,-.017],[0,l1-.15,0],[0,l1+.08,0]],[.065,.273 if fore else .301,.28 if fore else .33,.232,.149,.112],[.225,.345 if fore else .40,.31 if fore else .38,.26,.166,.12],tag='limb',steps=10,segs=9)
    n=tube([[0,-.10,0],[0,.065,0],[0,.29,-.019],[0,.55,-.008],[0,l2+.033,0]],[.107,.157,.139,.109,.085],[.121,.17,.148,.111,.094],tag='limb',steps=8,segs=9)
    foot=iso(lambda p:paw(p,-.012,-.066,0,1.19),(-.32,-.18,-.56),(.32,.23,.25),.025,122,'limb')
    q=np.array(foot.p);q[:,0]*=1.04;foot.p=list(q)
    return [m,n,foot]
def groom(m,kind,count):
    P=np.array(m.p);N=np.array(m.n)
    if kind=='bib':ok=(P[:,2]<-.81)&(P[:,1]>1.44)&(P[:,1]<2.89)&(N[:,1]<.59)&(N[:,2]<.41)
    elif kind=='cheek':ok=(abs(P[:,0])>.32)&(P[:,1]<.205)&(P[:,1]>-.23)&(P[:,2]>-.43)&(P[:,2]<.235)&(N[:,1]<.5)
    else:ok=np.ones(len(P),bool)
    ids=np.where(ok)[0]
    if len(ids)<3:return
    # Farthest point spacing; no seed/random ordering, polygon spikes, detached shells or sprites.
    j=int(np.argmin(P[ids,2]));sel=[];dist=np.ones(len(ids))*1e5
    for _ in range(min(count,len(ids))):
        k=ids[j];sel.append(k);dist=np.minimum(dist,np.linalg.norm(P[ids]-P[k],axis=1));j=int(dist.argmax())
    for i,k in enumerate(sel):
        p=P[k];n=N[k];side=np.sign(p[0]);f=(.82+.23*np.sin(1.7*i+.5))
        if kind=='bib':flow=V([side*.29,-1.,.26]);L=.365*f;W=.073*f
        elif kind=='cheek':flow=V([side*.46,-.75,.65]);L=.247*f;W=.048*f
        else:flow=V([.19,.21,.65]);L=.215*f;W=.041*f
        t=unit(flow-n*np.dot(flow,n)*.80);w=unit(np.cross(n,t))
        # Lovelock tapers to two soft organic filaments; basal half buried.
        q=[p-t*L*.17-n*.031-w*W,p-t*L*.19-n*.035+w*W,
           p+t*L*.27+n*.019-w*W*.92,p+t*L*.23+n*.045,p+t*L*.28+n*.016+w*W*.89,
           p+t*L*.72+n*.052-w*W*.34,p+t*L*.76+n*.041+w*W*.27,
           p+t*L+n*.049+w*W*.093]
        nn=[unit(n-w*.17),unit(n+w*.17),unit(n-w*.19),n,unit(n+w*.19),unit(n-w*.13),unit(n+w*.13),n]
        m.add(q,nn,[[0,1,3],[0,3,2],[3,1,4],[2,3,5],[5,3,6],[3,4,6],[5,6,7]],'groom')
def append_parts(b):
    h,details,eyes=head_parts(b); body=torso(b)
    d={}
    if b=='lunar':
        q=np.array(body.p);q[:,0]*=1+.205*np.exp(-((q[:,2]+.55)/.76)**2-((q[:,1]-1.91)/.54)**2);body.p=list(q)
    if b=='regent':
        groom(body,'bib',33);groom(h,'cheek',13)
        nm=['LynxEarsAndMask','SmokeWhiskersAndPupils','AmberEyes']
        z=np.array(body.p)[np.array(body.f)].mean(1)[:,2];d['TwoTierWinterRuff']=body.subset(z<-.78);d['SmoketabbyBody']=body.subset(z>=-.78)
        crest=M()
        for side in (-1,1):
            # Two small dark bronze sprigs following the contour behind the ear, not antlers.
            crest.combine(tube([[0,.60,-.18],[side*.23,.625,-.13],[side*.45,.543,.01],[side*.535,.47,.12]],[.018,.021,.017,.007],tag='gold',segs=5,steps=8))
            crest.combine(tube([[side*.26,.615,-.107],[side*.28,.669,-.075],[side*.27,.716,-.06]],[.016,.008,.001],tag='gold',segs=4,steps=4))
        d['BriarCoronet']=crest
        pts=V([[0,2.01,1.3],[.20,2.08,1.93],[.55,2.34,2.42],[.84,2.73,2.69],[.97,3.10,2.67],[.97,3.36,2.41],[.77,3.50,2.12]])
        radii=V([.18,.282,.389,.405,.321,.180,.012])
        for i in range(3):
            k=i*2; seg=pts[k:k+3]-pts[k]
            d['Brush%d__Plume'%i]=tube(seg,radii[k:k+3],radii[k:k+3]*.87,tag='tail',steps=7,segs=10)
        for i in range(3):groom(d['Brush%d__Plume'%i],'plume',4)
        for i in range(4):d[['FrontLeft','FrontRight','BackLeft','BackRight'][i]+'__Snowshoe']=legs(b,i)[0]
    elif b=='bengal':
        nm=['ShortFaceRoundedEars','BlackTabbyMask','GreenHunterEyes']
        pts=np.array(body.p)[np.array(body.f)].mean(1);split=(pts[:,2]<-.88)&(pts[:,1]<1.99)&(abs(pts[:,0])<.52)
        d['PaleThroat']=body.subset(split);d['RosetteCoat']=body.subset(~split)
        for i in range(4):
            up,lo,foot=legs(b,i);pref=['ForeLeft','ForeRight','HindLeft','HindRight'][i]+'__';d[pref+'UpperMuscle']=up;d[pref+'LongCalf']=lo
            if i==0:d['NarrowSplitPaw']=foot
        pts=V([[0,1.83,1.54],[.07,1.85,2.07],[.16,1.78,2.64],[.33,1.65,3.19],[.65,1.56,3.70],[.94,1.74,4.15],[.99,2.02,4.44]])
        rad=V([.158,.136,.125,.115,.098,.075,.028])
        curve=CubicSpline(np.arange(7),pts,axis=0);rc=PchipInterpolator(np.arange(7),rad)
        for i in range(6):
            ts=i+np.linspace(0,1,6);d['RingTail%d__RingedWhip'%i]=tube(curve(ts)-pts[i],rc(ts),tag='tail',steps=6,segs=9)
    else:
        nm=['WedgeSkullAndUprightEars','FaceLinerNoseAndPupils','JadeAlmondEyes'];d['SilverTippedLeanCoat']=body
        for i in range(4):
            u,l=legs(b,i);d['UpperBlueLimb%d'%i]=u;d['LowerLimbWithPaw%d'%i]=l
        d['SilverTailRoot']=tube([[0,0,0],[.015,.02,.30],[.045,.07,.63],[.095,.18,.98]],[.171,.157,.145,.116],tag='tail',steps=7,segs=8)
        d['LongTaperedTail']=tube([[0,0,0],[.10,.14,.34],[.19,.28,.66],[.12,.38,.94],[-.08,.46,1.10]],[.116,.101,.078,.051,.011],tag='tail',steps=9,segs=8)
        # Forehead inlay: tessellate a thin crescent onto the actual new visible surface.
        hp=np.array(h.p);fi=np.array(h.f);tris=hp[fi];tt=np.array(h.tag)=='head';tris=tris[tt]
        def surface(x,y):
            A=tris[:,0,:2];v0=tris[:,1,:2]-A;v1=tris[:,2,:2]-A;q=V([x,y])-A
            det=v0[:,0]*v1[:,1]-v1[:,0]*v0[:,1];det=np.where(abs(det)<1e-10,np.nan,det)
            a=(q[:,0]*v1[:,1]-v1[:,0]*q[:,1])/det;b0=(v0[:,0]*q[:,1]-q[:,0]*v0[:,1])/det;valid=(a>=0)&(b0>=0)&(a+b0<=1)
            return np.array([x,y,np.min((tris[:,0,2]+a*(tris[:,1,2]-tris[:,0,2])+b0*(tris[:,2,2]-tris[:,0,2]))[valid])-.006])
        xs=np.linspace(-.11,.11,11);path=[surface(x,.39+.065*(abs(x)/.11)**2) for x in xs];d['LunarBrowCrescent']=tube(path,.003+.011*np.sin(np.linspace(0,np.pi,len(xs))),tag='silver',segs=5,steps=11,side=(0,0,1))
    for k,m in zip(nm,(h,details,eyes)):d[k]=m
    return d

# A short raw interchange is consumed by our own Godot baker, producing one
# native MeshLibrary. Geometry is already triangle-expanded in Godot's CW winding.
def bounded(b,n,p,env):
    # Offline fit only: use unchanged original per-joint release protection
    # ellipsoids. No gameplay, physics or clearance changes at runtime.
    hits=[k for k in env[b] if k==n or k.endswith('__'+n)]
    if not hits:return p
    k=hits[0];j=k.split('__')[0]
    sp=[v for ki,s in env[b].items() if ki==k or (ki.startswith(j+'__') and 'LongCalf' not in ki and 'UpperMuscle' not in ki and 'LongCalf' not in k and 'UpperMuscle' not in k) for v in s]
    S=np.array(sp);a=p.reshape(-1,3);v=a[:,None]-S[None,:,:3];ds=np.linalg.norm(v,axis=2)-S[None,:,3]
    mi=ds.argmin(1);marg=np.min(ds,axis=1);ix=np.arange(len(a))
    # Smoothly round the outermost ~14mm at transitions between protected regions.
    delta=np.maximum(0,marg+.004)**2/(np.maximum(0,marg+.004)+.0001)
    return (a-unit(v[ix,mi])*delta[:,None]).reshape(p.shape)

def anat_coords(b,t,p):
    return (p-HEAD_SHIFT[b])/HEAD_SCALE[b] if t in ('head','nose','mouth','earskin','earrim','earback','lid','pupil','tuft','iris','whisker') else p
def linear(x):return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def srgb(x):return np.where(x<=.0031308,12.92*x,1.055*x**(1/2.4)-.055)
def blended_interfaces(b,meshes,frames):
    # Soften two contacting volumes in the original articulated rest space,
    # including normals across the join. Keep the rig and part identities.
    from scipy.spatial import cKDTree
    ref={};world={}
    def fam(k):
        if k in ('PaleThroat','RosetteCoat','SilverTippedLeanCoat','SmoketabbyBody','TwoTierWinterRuff'):return 'body'
        if k in ('ShortFaceRoundedEars','LynxEarsAndMask','WedgeSkullAndUprightEars'):return 'skull'
        if 'Snowshoe' in k or 'UpperMuscle' in k or 'UpperBlueLimb' in k:return 'upper'
        if 'LongCalf' in k or 'LowerLimbWithPaw' in k:return 'lower'
        return ''
    for key,m in meshes.items():
        matches=[n for n in frames[b] if n==key or n.endswith('__'+key)]
        if not matches:continue
        frame=np.array(frames[b][matches[0]]);A=frame[:3];o=frame[3];P=np.array(m.p)@A+o;N=unit(np.array(m.n)@np.linalg.inv(A).T)
        if b=='bengal' and 'UpperMuscle' in key:
            local=np.array(m.p);P[:,0]-=np.sign(o[0])*.20*(1-smooth(-.17,.48,local[:,1]))
        world[key]=(A,o,P.copy(),N.copy())
        typ=fam(key)
        if not typ:continue
        allow=np.isin(np.array(m.tag),['body','limb','head'])
        if not allow.any():continue
        ids=np.unique(np.array(m.f)[allow]);ref[key]=[typ,cKDTree(P[ids]),P[ids],N[ids]]
    for key,(A,o,P,N) in world.items():
        family=fam(key)
        if family not in ('body','upper','lower','skull'):continue
        rest=P.copy();nround=N.copy();ws=np.zeros(len(P));dround=np.zeros_like(P)
        for k2,(typ,tree,q,nn) in ref.items():
            if k2==key or (family==typ):continue
            if set([family,typ]) not in [{'body','upper'},{'body','skull'},{'upper','lower'}]:continue
            k=.165 if 'body' in (family,typ) else .100
            dist,ii=tree.query(P,k=4)
            valid=dist[:,0]<k*1.50
            if not np.any(valid):continue
            ww=1/(.003+dist[valid])**2;ww/=ww.sum(1)[:,None]
            ob=unit((nn[ii[valid]]*ww[:,:,None]).sum(1));surf=(q[ii[valid]]*ww[:,:,None]).sum(1)
            signed=((P[valid]-surf)*ob).sum(1);alignment=(N[valid]*ob).sum(1)
            blend=.58*(1-smooth(.015,k,abs(signed)))*(1-smooth(k*.73,k*1.50,dist[valid,0]))*smooth(-.90,-.23,alignment)
            if family=='skull':blend*=smooth(-.33,.16,(P[valid]-o)[:,2])
            use=np.maximum(0,blend-ws[valid]);ws[valid]=np.maximum(blend,ws[valid])
            nround[valid]+=use[:,None]*(ob-N[valid]);dround[valid]+=.043*use[:,None]*unit(ob+N[valid])
        m=meshes[key];m.p=list((rest+dround-o)@np.linalg.inv(A));m.n=list(unit(nround@A.T))
    return world
def export(out):
    env=json.loads((Path(__file__).parent/'art/boss_breed_pose_envelopes.json').read_text())
    data={};T=13;lin=np.arange(T)+.5
    vv,uu=np.meshgrid(lin,lin,indexing='ij')
    # Gutter duplication; distance to each triangle edge covers bilinear taps.
    U=np.maximum(0,(uu-2)/(T-5));Vv=np.maximum(0,(vv-2)/(T-5));tot=np.maximum(1,U+Vv)
    B=np.stack([1-(U+Vv)/tot,U/tot,Vv/tot],axis=-1).reshape(-1,3)
    for b in ['regent','bengal','lunar']:
        meshes=append_parts(b)
        frames=json.loads((Path(__file__).parent/'art/boss_breed_rest_frames.json').read_text())
        world=blended_interfaces(b,meshes,frames)
        coat=np.asarray(Image.open(Path(__file__).resolve().parents[1]/'assets/models/great_one/bengal/bengal_coat.png'),dtype=float)/255
        N=int(np.ceil(np.sqrt(sum(len(m.f) for m in meshes.values()))))
        atlas=np.full((N*T,N*T,3),255,np.uint8);at=0
        for nm,m in meshes.items():
            f=np.array(m.f)[:,[0,2,1]];pg=bounded(b,nm,np.array(m.p)[f],env);ng=np.array(m.n)[f];cg=np.empty_like(pg);tags=np.array(m.tag)
            uv=np.zeros((len(f),3,2));texmode=nm not in ('AmberEyes','GreenHunterEyes','JadeAlmondEyes','RosetteCoat','BriarCoronet','LunarBrowCrescent')
            sel=np.arange(len(f))+at;rows,cols=sel//N,sel%N
            uv[:,:,0]=(cols[:,None]*T+np.array([2,T-3,2]))/(N*T)
            uv[:,:,1]=(rows[:,None]*T+np.array([2,2,T-3]))/(N*T)
            for tag in set(tags):
                selected=np.where(tags==tag)[0]
                for ids in np.array_split(selected,1+len(selected)//48):
                    pp=anat_coords(b,tag,pg[ids].reshape(-1,3)).reshape(-1,3,3);nn=ng[ids]
                    if texmode:
                        # Bake true pigment and individual fur flow in local surface coordinates.
                        # Color vertices carry a smooth breed-dependent base for the historical
                        # hide-and-seek visibility gate. The atlas supplies high-frequency marks.
                        cp=np.einsum('kv,tvc->tkc',B,pp);cn=np.einsum('kv,tvc->tkc',B,nn)
                        pig=paint(b,tag,cp.reshape(-1,3),cn.reshape(-1,3))
                        if b=='bengal' and 'UpperMuscle' in nm:
                            A,o,_,_=world[nm];uvp=cp.reshape(-1,3)@A+o;x,y,z=uvp.T
                            u=(np.arctan2(y-1.88,x)/(np.pi*2))%1;v=np.clip((z+1.79)/3.62,0,.9999)
                            cc=coat[(v*coat.shape[0]).astype(int),(u*coat.shape[1]).astype(int)%coat.shape[1]]
                            w=.86*smooth(1.38,1.92,y);pig=mix(pig,cc,w)
                        target=linear(pig).reshape(len(ids),T*T,3)
                        maxc=np.minimum(1,np.maximum(.018,target.max(1)*1.025))
                        cg[ids]=maxc[:,None,:]
                        pixels=np.uint8(np.clip(srgb(target/maxc[:,None,:])*255+.5,0,255)).reshape(len(ids),T,T,3)
                        for ii,pix in zip(ids,pixels):atlas[rows[ii]*T:(rows[ii]+1)*T,cols[ii]*T:(cols[ii]+1)*T]=pix
                    else:cg[ids]=linear(paint(b,tag,pp.reshape(-1,3),nn.reshape(-1,3))).reshape(-1,3,3)
            if nm=='RosetteCoat':
                x,y,z=pg.transpose(2,0,1);u=(np.arctan2(y-1.88,x)/(np.pi*2))%1;fix=np.ptp(u,axis=1)>.55;u[fix]=np.where(u[fix]<.5,u[fix]+1,u[fix])
                uv[:,:,0]=u;uv[:,:,1]=np.clip((z+1.79)/3.62,0,1);cg[:]=.93
            data[b+'__'+nm]=np.concatenate([pg,ng,cg,uv],axis=-1).reshape(-1,11).round(6).tolist();at+=len(f)
        Image.fromarray(atlas).save(Path(out).parent/(b+'-pigment.png'),optimize=False)
        print(b,len(meshes),'parts',at,'triangles',flush=True)
    Path(out).write_text(json.dumps(data,separators=(',',':')))
if __name__=='__main__':
    import sys
    export(sys.argv[1])
