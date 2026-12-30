"""Original model of a drowned ferryman with suspended cage. No external model or image.
Godot coordinates +Y up, -Z front. Run python3 sculpt.py /tmp/marsh.json.
The local-space meshes fit the original hunter's floating Pivot, tail, chain and cage.
The fabric is a continuous draped shell with separate turned edges; wood/metal and
face pigments are authored per vertex, not imported photographs."""
import sys,json,math,random
import numpy as np
from math import sin,cos,pi
from pathlib import Path
V=lambda *p:np.array(p,dtype=float)
P=lambda pts:np.array(pts,dtype=float)
def unit(v): return v/max(1e-8,np.linalg.norm(v))
def cvec(hex):return np.array([int(hex[i:i+2],16)/255 for i in [0,2,4]])
DARK,SHADOW,CLOTH,LINEN,SALT,SEAM,SKIN,HOLLOW,IRON,OXIDE,BRASS,EMBER=[cvec(v) for v in ['121c1b','343a34','535c4b','788071','92948a','7e8271','868879','202a26','60675d','3b514a','948063','9eb19b']]
parts={}
def obj(key,mat):
 global g
 g=parts[key]=[[],[],[],[],mat]
def vert(p,c,uv=(0.,0.)):
 g[0].append(np.round(p,6).tolist());g[1].append(np.clip(c,0,1).round(4).tolist());g[3].append([round(float(uv[0]),6),round(float(uv[1]),6)]);return len(g[0])-1
def face(a,b,c,flip=False):g[2].extend([a,c,b] if not flip else [a,b,c]) # Godot clockwise
def quad(a,b,c,d,flip=False):face(a,b,c,flip);face(a,c,d,flip)
def cubic(p,t):
 u=np.clip(t,0,1)*(len(p)-1);i=min(len(p)-2,int(u));u-=i
 p0,p1,p2,p3=p[max(0,i-1)],p[i],p[i+1],p[min(i+2,len(p)-1)]
 return .5*((2*p1)+(-p0+p2)*u+(2*p0-5*p1+4*p2-p3)*u*u+(-p0+3*p1-3*p2+p3)*u**3)
def pipe(points,radii,n=12,k=8,col=IRON,seed=1,crag=.12,flat=.78, cap=SHADOW):
 """Purposeful irregular forged tube or limb, oriented along authored control rail."""
 points=P(points);radii=P(radii); rings=[];length=sum(np.linalg.norm(d) for d in np.diff(points,axis=0));rep=max(1,round(2*pi*max(radii)/.33))
 for i in range(k):
  t=i/(k-1);center=cubic(points,t);tan=unit(cubic(points,t+.001)-cubic(points,t-.001))
  side=unit(np.cross(tan,V(0,0,1))) if abs(tan[2])<.95 else unit(np.cross(tan,V(1,0,0)))
  front=unit(np.cross(side,tan));r=float(cubic(radii,t))
  loop=[]
  for j in range(n+1):
   a=2*pi*j/n
   phase=a+.15*sin(3*t+seed*.4)
   ridges=.56*cos(5*a+seed+2*t)+.32*sin(3*a-seed+2.6*t)+.12*sin(7*a+seed*.7)
   off=(side*cos(phase)+front*sin(phase)*flat)*r*(1+crag*ridges)
   shade=.77+.20*(.5+.5*ridges)+.06*sin(j*2.7+t+seed)
   cc=col*shade+(SALT-col)*(.055*max(0,sin(j*2+seed+t*6)))
   loop.append(vert(center+off,cc,(j/n*rep+seed*.17,t*length/.66)))
  if i:
   for j in range(n):quad(rings[-1][j],loop[j],loop[j+1],rings[-1][j+1])
  rings.append(loop)
 c=vert(points[0],cap)
 for j in range(n):face(c,rings[0][j],rings[0][j+1])
 c=vert(points[-1],cap)
 for j in range(n):face(c,rings[-1][j+1],rings[-1][j])
def seam(path,widths,normal,col,seed=0,refine=False):
 p=P(path);w=P(widths);nn=unit(V(*normal));rings=[]
 if refine:
  ts=np.linspace(0,1,(len(p)-1)*3+1)
  p=P([cubic(p,t) for t in ts]);w=np.maximum(.001,P([cubic(w,t) for t in ts]))
  cross=[-1.,-.8,-.52,-.26,-.04,.22,.46,.74,1.]
 else:cross=[-1.,-.51,-.08,.38,1.]
 for i in range(len(p)):
  tangent=unit(p[min(len(p)-1,i+1)]-p[max(0,i-1)]);uu=unit(np.cross(tangent,nn));zz=unit(np.cross(uu,tangent));r=[]
  for q in cross:
   side=q*w[i]*(1+.1*sin(seed+5*q+i*.63));h=(1-abs(q))*.008+.002
   cc=col*(.84+.18*sin(seed+q*7+i*.29)+.03*cos(7*i))
   pv=p[i]+uu*side+zz*h
   r.append(vert(pv,cc,(pv[0]*2+.2,pv[1]*1.7)))
  if i:
   for j in range(len(cross)-1):quad(rings[-1][j],rings[-1][j+1],r[j+1],r[j])
  rings.append(r)
# Deep floating wet overcoat, pulled by the weight of the hanging sleeve,
# cinched at lower shoulder/waist; real overlapping folds and frayed bottom.
def drape(key,controls,n,k,seed,amp,rag,base,partial=False):
 obj(key,'fabric');p=P(controls);rings=[];shade=[]
 # controls are [y,cx,cz,rx,rz]. front of cloth is -Z.
 for i in range(k):
  t=i/(k-1); y,x,z,rx,rz=cubic(p,t);loop=[]
  for j in range(n+1):
   a=2*pi*j/n
   tear=(.60*sin(5*a+.6+seed)+.26*sin(11*a+seed)+.10*sin(19*a+.3))
   ridge=.62*cos(7*a+.7*sin(t*5+seed)+.4*a)+.24*cos(12*a+2.4*t+seed)+.14*sin(16*a+seed)
   damp=(.5+.5*sin(a*3+2*t+seed))**3
   r=1+amp*(1-t*.27)*ridge
   # asymmetrically gathered waist; two broad openings rather than a round tube bottom.
   slit=0
   if i<k*.30:slit=rag*.95*max(0,cos(a-1.6))**18
   yy=y+(rag*tear+slit)*(1-t)**5+.018*sin(a*2+seed)*sin(pi*t)
   off=V(x+rx*sin(a)*r,yy,z-rz*cos(a)*r)
   cc=base*(.79+.18*(.5+.5*ridge)+.12*t)
   cc*=.72+.28*t + .08*damp
   cc=cc*(1-damp*.08)+SALT*damp*.08
   loop.append(vert(off,cc,(j/n*5+seed*.07,yy/.57)))
  if i:
   for j in range(n):quad(rings[-1][j],loop[j],loop[j+1],rings[-1][j+1])
  rings.append(loop)
 # Reversed inner hem only, thickness hides a hollow bell silhouette. Inner remains dark.
 for q in [0,1]:
  row=rings[q];inner=[]
  for j,i in enumerate(row):
   pt=P(g[0][i]);a=2*pi*j/n;pt-=V(.013*sin(a),-.004,.013*-cos(a))
   inner.append(vert(pt,SHADOW*.69,g[3][i]))
  if q==0:
   for j in range(n):quad(row[j+1],row[j],inner[j],inner[j+1])
   first=inner
  else:
   for j in range(n):quad(first[j+1],first[j],inner[j],inner[j+1])
drape('Shroud',[(.145,-.035,.035,.29,.21),(.39,-.068,.048,.29,.212),(.61,-.032,.065,.253,.204),(.86,-.016,.03,.236,.195),(1.075,-.018,.025,.27,.189),(1.185,-.04,.04,.155,.16) ],40,17,2,.19,.132,CLOTH)
# Bishop-like shoulder collar only, not a cape copied from main hero.
drape('SoakedMantle',[(.72,-.035,.025,.33,.239),(.82,-.044,.028,.34,.228),(.99,-.036,.022,.298,.205),(1.13,-.048,.025,.255,.182),(1.21,-.062,.025,.165,.141) ],44,16,7,.16,.09,LINEN)
# Hood is its own actual open shell. Edge has rolled thickness; face is behind rim.
obj('Hood','fabric')
outer=[]
n=64
for i in range(23):
 t=i/22
 # frontal ellipse to rear cap; sloped upper peak and narrow hanging sides.
 z=-.327-.041*sin(pi*t)+.49*t
 yc=1.255+.049*sin(pi*t)-.01*t;xc=-.06-.04*t
 rx=.215*(.75+.42*sin(pi*t))*(1-.82*t**5)
 ry=.285*(.88+.20*sin(pi*t))*(1-.79*t**5)
 loop=[]
 for j in range(n+1):
  a=2*pi*j/n
  ring=1+.106*cos(4*a+2*t)+.027*sin(7*a+5*t)
  brow=max(0,sin(a+.16))**5
  y=yc+ry*sin(a)*ring+brow*.080*(.5+.5*sin(pi*t)) + .014*sin(a*3+1.6)*(1-t)**3
  x=xc+rx*cos(a)*ring*(.90+.13*abs(sin(a)))
  zz=z-.050*brow*(1-t)**2+.028*min(0,sin(a))*(1-t)**3+.012*sin(3*a+1.2)*sin(pi*t)
  c=CLOTH*(.69+.20*max(0,cos(a+1))+.13*brow)+SALT*(.032+.06*brow)
  loop.append(vert(V(x,y,zz),c,(j/n*3+.07,t*.98)))
 if i:
  for j in range(n):quad(outer[-1][j],outer[-1][j+1],loop[j+1],loop[j])
 outer.append(loop)
# Exactly one rear closure; never create internal fan faces at intermediate rings.
c=vert(V(-.103,1.246,.173),CLOTH*.7)
for j in range(n):face(c,outer[-1][j],outer[-1][j+1])
edge=outer[0]
# Preserve the exact profile controls of V1.1; finer monotone curvature
# interpolation rounds the cowl lip instead of exposing ring corners.
from scipy.interpolate import PchipInterpolator
profile=[(1.0,0.,CLOTH*.86),(1.005,-.004,CLOTH*.86),(.97,-.016,LINEN*.84),(.949,-.013,CLOTH*.85),(.93,-.007,CLOTH*.80),(.877,.007,SHADOW*.99),(.82,.028,SHADOW),(.68,.109,DARK)]
pc=P([[frac,off,*c] for frac,off,c in profile])
curve=PchipInterpolator(np.arange(len(profile)),pc,axis=0)
for k,t in enumerate(np.linspace(0,len(profile)-1,18)[1:]):
 frac,off,*cc=curve(t)
 cc=np.asarray(cc);loop=[]
 for j,i in enumerate(outer[0]):
  v=P(g[0][i]);v=V(-.06,1.255,v[2]+off)+(v-V(-.06,1.255,v[2]))*frac
  # The pigment frequency follows the original 44 samples, not the
  # number of new vertices. Preserve the actual linen color pattern.
  c=cc*(.96+.12*sin((j/n*44)*1.6+.5*(t-1)))
  loop.append(vert(v,c,(j/n*3,.1*(t-1))))
 for j in range(n):quad(edge[j+1],edge[j],loop[j],loop[j+1])
 edge=loop
# Drowned face geometry, recessed dark. Cross-sectional topography forms cheekbone and brow,
# longer gaunt chin, one less defined eye socket, broken nose. Not a mask or ball.
obj('HollowMask','pigment')
# facing front as actual continuous face surface, not isolated spherical eyes
N=24;R=9;loops=[]
for k in range(R+1):
 t=.015+.985*k/R;loop=[]
 for j in range(N+1):
  a=2*pi*j/N
  x=.123*t*cos(a)*(1-.32*max(0,-sin(a)))
  y=.200*t*sin(a)
  z=-.288+.10*t**2
  # subtract positive projection for nose/cheekbones/brow, recess eyes
  h=.039*math.exp(-((x+.005)/.026)**2-((y+.015)/.066)**2)
  h+=.016*math.exp(-((x-.009)/.038)**2-((y+.063)/.028)**2)
  eye=np.exp(-((np.abs(x)-.051)/.032)**2-((y-.045)/.038)**2)
  cheek=np.exp(-((np.abs(x)-.076)/.028)**2-((y+.010)/.029)**2)
  brow=np.exp(-((abs(x)-.050)/.046)**2-((y-.091)/.026)**2)
  z+=.032*eye-.022*cheek-.012*brow-h
  z+=.009*sin(18*x+20*y)
  c=SKIN*(.88+.20*brow+.16*cheek-.50*eye-.28*t)
  # Irregular grey lip, soaked jaw, livid facial scarring sit on real relief.
  mouth=np.exp(-((y+.075-.018*x)/.007)**2)*np.exp(-(x/.065)**4)
  lip=np.exp(-((y+.061)/.016)**2)*np.exp(-(x/.043)**2)
  c=(c*(1-mouth*.83)+DARK*mouth*.35)*(1-.14*lip)
  z+=.007*mouth
  loop.append(vert(V(-.06+x,1.274+y,z),c))
 if k:
  for j in range(N):quad(loops[-1][j+1],loops[-1][j],loop[j],loop[j+1],True)
 loops.append(loop)
# front wound mouth dark opening, slender sewn cowl seam/perished ties
obj('Bindings','fabric')
# Fine stitches follow the *actual* visible hood and cloth intersection.
# If their design point misses a piece, leave the stitch absent (no loose floating thread).
def front_at(x,y,key):
 pp,_,tri,_,_=parts[key];pts=P(pp)[np.array(tri).reshape(-1,3)]
 A,B,C=pts[:,0],pts[:,1],pts[:,2];AB=B-A;AC=C-A;qx=x-A[:,0];qy=y-A[:,1];den=AB[:,0]*AC[:,1]-AB[:,1]*AC[:,0];den[np.abs(den)<1e-10]=np.nan
 i=(qx*AC[:,1]-qy*AC[:,0])/den;j=(AB[:,0]*qy-AB[:,1]*qx)/den;ok=(i>=-.00001)&(j>=-.00001)&(i+j<=1.00001)
 if not np.any(ok):return None
 return min((A[:,2]+i*AB[:,2]+j*AC[:,2])[ok].tolist())
def stitch(key,x,y,seed):
 a=front_at(x-.004,y,key);b=front_at(x+.004,y-.004,key)
 if a is not None and b is not None and abs(a-b)<.018:
  p0=V(x-.004,y,a-.001);p1=V(x+.004,y-.004,b-.001)
  v1=p1-p0;side=unit(np.cross(v1,V(0,0,-1)))*.0022
  i0=vert(p0-side,LINEN*.85);i1=vert(p0+side,LINEN*.85)
  i2=vert(p1+side,LINEN*.85);i3=vert(p1-side,LINEN*.85)
  quad(i0,i1,i2,i3)
for j in range(10):
 t=j/9;x=-.128+t*.18;y=1.505+.052*sin(pi*t)
 stitch('Hood',x,y,5+j)
for j in range(9):
 t=j/8;y=.946-.104*t;x=.043-.073*t
 stitch('SoakedMantle',x,y,10+j)
seam([(-.207,1.094,-.283),(-.176,1.025,-.278),(-.113,.97,-.254),(-.056,.94,-.222),(-.011,.922,-.204)], [.005,.009,.009,.007,.003],(0,0,-1),LINEN*.85)
# diagonal lapelled strip across the chest
seam([(.133,1.111,-.164),(.071,1.012,-.184),(-.012,.906,-.196),(-.097,.781,-.202),(-.129,.650,-.210),(-.156,.489,-.186)], [.017,.032,.029,.026,.023,.009],(0,0,-1),SEAM*.91,3)
# cord cinches cloth, visible broken bronze buckle at staggered height.
pipe([(-.235,.64,-.106),(-.151,.622,-.187),(-.03,.605,-.216),(.105,.606,-.158),(.188,.646,-.10)], [.007,.010,.009,.009,.005],8,10,SHADOW*.97,5,.25,.9)
pipe([(.045,.617,-.214),(.045,.491,-.236),(.079,.385,-.230),(.078,.342,-.22)],[.016,.013,.01,.004],8,7,CLOTH,6,.22,.71)
# Real sleeves and bent wrist. Each sleeve spirals gathered fabric around the rail.
obj('Sleeves','fabric')
pipe([(.158,1.084,.020),(.291,.956,-.021),(.414,.911,-.048),(.51,.989,-.076),(.597,1.116,-.117),(.648,1.17,-.135)],[.126,.133,.119,.102,.069,.056 ],26,16,CLOTH,2,.28,.84)
pipe([(-.225,1.063,.026),(-.343,.942,.011),(-.373,.792,-.051),(-.397,.634,-.104),(-.373,.53,-.193)],[.141,.135,.117,.086,.061 ],26,16,LINEN*.87,3,.28,.85)
# loose drooping wet fabric at the wrist, not a floating separate taper cone
seam([(-.36,.68,-.126),(-.399,.557,-.199),(-.439,.439,-.239),(-.422,.354,-.267),(-.44,.267,-.271)],[.07,.062,.047,.027,.001 ],(0,0,-1),CLOTH,6,True)
seam([(.39,.91,-.139),(.462,.82,-.165),(.532,.87,-.168),(.59,.999,-.168)],[.039,.044,.032,.003 ],(0,0,-1),SHADOW*.94,2,True)
obj('Hands','pigment')
pipe([(.646,1.17,-.14),(.678,1.176,-.141),(.711,1.186,-.144),(.730,1.19,-.144)],[.050,.043,.039,.037],13,6,SKIN*.81,39,.2,.9)
# clasped fingers on the original HANGER joint, with separations and believable locked grip
for i in range(4):
 y=1.166+.017*i
 pipe([(.697,y,-.149),(.730,y,-.164),(.753,y,-.142),(.746,y,-.11)],[.012,.012,.010,.007],7,5,SKIN*.89,31+i,.15,.85)
pipe([(.669,1.200,-.125),(.703,1.216,-.117),(.734,1.209,-.104)],[.019,.015,.011],8,5,SKIN*.80,81,.16,.9)
pipe([(-.374,.55,-.192),(-.372,.497,-.213),(-.38,.438,-.235)],[.055,.047,.035],12,7,SKIN*.76,3,.18,.72)
for i in range(4):
 x=-.422+.028*i
 pipe([(x,.466,-.238),(x-.008,.424,-.249),(x-.005,.388-.014*sin(i),-.264),(x+.012,.372-.02*sin(i),-.276)],[.014,.012,.009,.003],7,5,SKIN*.84,4+i,.18,.84)
pipe([(-.341,.499,-.221),(-.322,.458,-.246),(-.328,.433,-.268)],[.021,.015,.008],8,5,SKIN*.8,7,.17,.9)
# A single short torn trailing piece keeps the inherited per-frame tail sway;
# geometry is a flat draped triangular cloth, not a separate solid tail.
obj('RearTatter','fabric')
seam([(0,0,0),(.016,-.10,.058),(-.012,-.19,.114),(-.006,-.29,.19),(.038,-.39,.27),(.06,-.48,.33)],[.114,.105,.093,.069,.045,.002],(.05,0,1),CLOTH*.92,4)
# Subtle, recessed glints, emplaced inside the face sockets.
for s in [-1,1]:
 obj('Eye%d'%s,'glint')
 seam([(-.007,-.001,0),(-.003,.001,-.002),(.003,.001,-.002),(.007,-.002,0)],[.001,.002,.0015,.001],(0,0,-1),EMBER*.65,3)
# Forged iron lower-to-upper cage as one mesh, open and readable from above.
# A hook at +.342 reaches the last link at -.17m from HANGER. Cage hangs .54m.
obj('LanternFrame','pigment')
# five slightly bent, flared cage bars + stable rolled collars
for j in range(6):
 a=2*pi*j/6+.14;rr=.142
 pts=[(rr*.88*sin(a),-.218,rr*.88*cos(a)),(rr*sin(a),-.148,rr*cos(a)),(rr*1.10*sin(a),.04,rr*1.10*cos(a)),(rr*.78*sin(a),.173,rr*.78*cos(a)),(rr*.69*sin(a),.213,rr*.69*cos(a))]
 pipe(pts,[.014,.012,.011,.013,.016],7,7,IRON if j%2 else OXIDE,10+j,.12,.87)
def lathe(profiles,n=18):
 rings=[]
 for r,y,col in profiles:
  if r<=0:r=.00001
  loop=[]
  for j in range(n+1):
   a=2*pi*j/n;rr=r*(1+.023*sin(a*7)+.018*cos(a*3));c=col*(.93+.055*cos(7*a)+.06*sin(a*3+y*50))
   loop.append(vert(V(rr*sin(a),y,rr*cos(a)),c))
  if rings:
   for j in range(n):quad(rings[-1][j+1],loop[j+1],loop[j],rings[-1][j])
  rings.append(loop)
# body metal material matte and weathered, not gold ornament
lathe([(0,-.256,DARK),(.142,-.256,IRON),(.165,-.238,BRASS),(.173,-.216,IRON),(.151,-.204,OXIDE),(.121,-.181,IRON),(.025,-.168,SHADOW),(0,-.168,SHADOW)])
lathe([(0,.192,SHADOW),(.107,.191,DARK),(.147,.210,IRON),(.164,.236,BRASS),(.143,.255,IRON),(.113,.275,OXIDE),(.055,.302,IRON),(.028,.312,BRASS),(0,.317,OXIDE)])
# forged hanging eye centered above cap, hooked by bottom link
def link(center,rx,ry,r,plane=0,n=20,k=8,col=IRON):
 rows=[]; C=P(center);ux=V(cos(plane),0,sin(plane));vz=V(-sin(plane),0,cos(plane))
 for j in range(n+1):
  a=2*pi*j/n;p=C+ux*rx*cos(a)+V(0,ry*sin(a),0)
  t=unit(-ux*rx*sin(a)+V(0,ry*cos(a),0));rad=unit(np.cross(t,vz));row=[]
  for i in range(k+1):
   b=2*pi*i/k;off=rad*r*cos(b)+vz*r*sin(b);cc=col*(.91+.1*sin(a*5+b*.8))
   row.append(vert(p+off,cc))
  if j:
   for i in range(k):quad(rows[-1][i],row[i],row[i+1],rows[-1][i+1])
  rows.append(row)
link((0,.328,0),.026,.028,.008,pi/2,18,8,IRON)
# narrower rimmed handle and cage flame, not lantern-shaped glowing sphere
obj('LampCore','glint')
pipe([(0,-.157,0),(.004,-.114,-.004),(-.009,-.055,0),(.014,.02,-.007),(.025,.075,.001)],[.021,.020,.023,.009,.001],12,9,EMBER*.84,6,.22,.80)
obj('Wick','pigment')
lathe([(0,-.175,DARK),(.073,-.175,IRON),(.078,-.161,BRASS),(.063,-.143,OXIDE),(.014,-.14,SHADOW),(0,-.14,SHADOW)],16)
pipe([(0,-.155,0),(.002,-.124,-.006)],[.009,.005],7,5,DARK,4)
for i in range(3):
 obj('LampChain%d'%i,'pigment');link((0,0,0),.025,.049,.008,pi*.5*(i%2),20,7,IRON)
print('parts',len(parts),'triangles',sum(len(p[2])//3 for p in parts.values()))
# Original small tile: interwoven broad thread, soaked stains and silt, fully seamless.
from PIL import Image
from scipy.ndimage import map_coordinates
W=256;yy,xx=np.mgrid[0:W,0:W]/W
rg=np.random.default_rng(81435)
def lattice(a,b,x=xx,y=yy):
 data=rg.random((b,a));return map_coordinates(data,np.stack([y*b,x*a]),order=3,mode='grid-wrap')
warp=.017*lattice(6,5)+.004*sin(2*pi)
x=xx+warp;y=yy+.007*lattice(5,10)
fibres=.86+.050*np.cos(2*pi*64*x)+.035*np.cos(2*pi*50*y)+.024*np.sin(2*pi*(64*x+50*y))
silt=lattice(7,7)*.15+.065*lattice(35,21)+.018*lattice(112,91)
tone=np.clip(fibres-silt,0,1)
alb=np.stack([tone+.035*lattice(7,4),tone+.031*lattice(5,4),tone-.035*lattice(9,8)],axis=-1)
Image.fromarray(np.uint8(np.clip(alb,0,1)*255)).save(str(Path(sys.argv[1]).with_name('marsh_fabric.png')))
with open(sys.argv[1],'w') as f:json.dump(parts,f,separators=(',',':'),allow_nan=False)
