"""Original face-only anatomical refinement of the approved ossuary pallbearer.
Godot +Y up, -Z front. The cranium has a triangulated front with three explicit
opening boundaries and real recessed orbital/nasal walls, not a sculpting mask.
No outside geometry, textures, samples or references. Python NumPy/SciPy.
The old head center, eye anchors, garment, body, bell and materials remain.
Run: python3 tools/bellringer/face_v2.py /tmp/bell-face.json"""
import json,sys,math
from math import sin,cos,pi
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial import Delaunay
V=lambda *p:np.array(p,float)
P=lambda pts:np.array(pts,float)
def unit(v):return v/max(1e-10,np.linalg.norm(v))
def cvec(h):return V(*(int(h[i:i+2],16)/255 for i in [0,2,4]))
BONE=cvec('b7b4a1')
FOSSIL=BONE*.79
HOLLOW=cvec('302c25')
DARK=cvec('1d211f')
parts={}
def obj(key):
 global g
 g=parts[key]=[[],[],[],[],'bone']
def vert(p,c,uv=(0.,0.)):
 g[0].append(np.round(p,6).tolist());g[1].append(np.clip(c,0,1).round(4).tolist());g[3].append([round(float(uv[0]),6),round(float(uv[1]),6)]);return len(g[0])-1
def face(i,j,k,direction):
 p,q,r=P([g[0][i],g[0][j],g[0][k]])
 if np.dot(np.cross(q-p,r-p),direction)<0:j,k=k,j
 g[2].extend([i,k,j]) # Godot clockwise
def quad(i,j,k,l,direction):
 face(i,j,k,direction);face(i,k,l,direction)
def gauss(x,c,w):return math.exp(-((x-c)/w)**2)
def cub(p,t):
 u=np.clip(t,0,1)*(len(p)-1);i=min(len(p)-2,int(u));u-=i
 p0,p1,p2,p3=p[max(0,i-1)],p[i],p[i+1],p[min(i+2,len(p)-1)]
 return .5*((2*p1)+(-p0+p2)*u+(2*p0-5*p1+4*p2-p3)*u*u+(-p0+3*p1-3*p2+p3)*u**3)
# Retain the approved old cranium envelope; reduce its flattened cap to a small
# smooth dome, still inside the existing veil. Dimensions in metres, not inference.
ctrl=P([
 (1.324,.078,.091,-.057),
 (1.350,.101,.112,-.048),
 (1.386,.126,.133,-.044),
 (1.421,.141,.138,-.043),
 (1.462,.134,.139,-.043),
 (1.522,.151,.149,-.025),
 (1.579,.145,.145,-.013),
 (1.626,.116,.116,-.011),
 (1.649,.068,.071,-.009),
 (1.659,.012,.014,-.006)])
profile=PchipInterpolator(ctrl[:,0],ctrl[:,1:],axis=0)
X0=-.048
FRONT=V(0,0,-1)
def shape(x,y,a):
 rx,rz,zc=profile(y);r=abs(x-X0)
 gate=max(0,cos(a))**2.5
 # Deliberate sharp angry brow line, inner end lower than outer;
 # anatomical glabella and the pyriform bridge.
 brow=gauss(r,.059,.044)*gauss(y,1.492+(r-.066)*.22,.014)
 bridge=gauss(r,.012,.017)*gauss(y,1.467,.040)
 cheek=gauss(r,.105,.023)*gauss(y,1.413,.022)
 temporal=gauss(r,.126,.024)*gauss(y,1.478,.034)
 maxilla=gauss(r,.044,.058)*gauss(y,1.349,.027)
 hollow=gauss(r,.10,.032)*gauss(y,1.365,.037)
 crackline=.092+.017*sin((y-1.53)*18+.6)
 scar=gauss(x-X0,crackline,.0038)*gauss(y,1.557,.067)
 # Shape details are actual bone contour, not tint alone.
 z=zc-rz*cos(a)*(1+.018*sin(7*a+.4))
 z+=gate*(-.024*brow-.016*bridge-.028*cheek+.013*temporal-.045*maxilla+.015*hollow)
 z+=scar*.006*gate
 tint=.82+.08*cos(4*a+1.6)+.047*sin((y-1.32)*45+a*2)+.034*sin(a*16+(y-1.32)*93)
 c=BONE*tint*(1-.35*scar*gate)*(1-.10*temporal*gate)*(1-.06*hollow*gate)
 c+=BONE*.038*max(brow,cheek)*gate
 return z,c
def position(y,a):
 rx,rz,zc=profile(y)
 x=X0+rx*sin(a)
 z,c=shape(x,y,a)
 return V(x,y,z),c
def front_at(x,y):
 rx,_,_=profile(y)
 a=math.asin(float(np.clip((x-X0)/rx,-.99999,.99999)))
 z,c=shape(x,y,a)
 return V(x,y,z),c
# Curved back and side of the cranium; leave a clean front panel for the real holes.
obj('Skull')
ny=30;ns=24;a0=1.28
ys=np.linspace(ctrl[0,0],ctrl[-1,0],ny);side=[]
for k,y in enumerate(ys):
 row=[]
 for j in range(ns+1):
  a=a0+(2*pi-2*a0)*j/ns
  p,c=position(float(y),a)
  row.append(vert(p,c,(a/pi*1.35,(y-1.32)/.34)))
 if k:
  for j in range(ns):
   a=a0+(2*pi-2*a0)*(j+.5)/ns
   quad(side[-1][j],row[j],row[j+1],side[-1][j+1],V(sin(a),0,-cos(a)))
 side.append(row)
# Build one exact planar front outline from the actual side shell boundaries.
# Cap arc points belong to shared bottom/top face loop.
top=[];bot=[]
for k,row in [(0,bot),(ny-1,top)]:
 y=float(ys[k]);n=12
 for j in range(1,n):
  a=a0-2*a0*j/n;p,c=position(y,a)
  row.append(vert(p,c,(a/pi*1.35+.3,(y-1.32)/.34)))
boundary=[r[0] for r in side]+top+[r[-1] for r in reversed(side)]+list(reversed(bot))
def xy(ids):return P([g[0][i][:2] for i in ids])
outer=xy(boundary)
# Authored asymmetric eye rims: actual holes constrained into the front panel.
def orbit(s):
 center=V(X0+s*.066,1.459)
 points=[]
 for j in range(28):
  a=2*pi*j/28
  dx=(.042 if s<0 else .039)*cos(a)*(1+.08*cos(3*a+.6))
  dy=(.031 if s<0 else .030)*sin(a)*(1+.11*cos(2*a+.2))
  # Outer corner upward; brow sweeps down toward nasal bridge, stern but not cartoon.
  dy+=s*.22*dx
  points.append(center+V(dx,dy))
 return center,P(points)
def nose():
 center=V(X0+.001,1.405);points=[]
 for j in range(24):
  a=2*pi*j/24;dy=.031*sin(a);dx=.023*cos(a)*(1-.54*sin(a))
  points.append(center+V(dx,dy))
 return center,P(points)
holes=[orbit(-1),orbit(1),nose()]
hole_ids=[]
for _,loop in holes:
 ids=[]
 for x,y in loop:
  p,c=front_at(x,y)
  ids.append(vert(p,c,(x/.22+.3,(y-1.32)/.34)))
 hole_ids.append(ids)
# Constrained planar triangulation of face: use only points inside the actual
# outline and outside all nasal/orbital apertures. Dense rings keep every
# constrained edge in Delaunay triangulation; verify all edges explicitly.
def inside(pt,poly):
 x,y=pt;result=False
 for i in range(len(poly)):
  a=poly[i];b=poly[(i+1)%len(poly)]
  if (a[1]>y)!=(b[1]>y) and x<(b[0]-a[0])*(y-a[1])/(b[1]-a[1])+a[0]:result=not result
 return result
def segment_distance(pt,poly):
 a=poly;b=np.roll(poly,-1,axis=0);d=b-a
 t=np.clip(np.sum((pt-a)*d,axis=1)/np.maximum(1e-10,np.sum(d*d,axis=1)),0,1)
 return np.min(np.linalg.norm(a+t[:,None]*d-pt,axis=1))
loops=[outer]+[loop for _,loop in holes]
grid_ids=[]
for y in np.arange(1.33,1.657,.0095):
 for x in np.arange(X0-.149,X0+.150,.0095):
  p=V(x,y)
  if inside(p,outer) and not any(inside(p,k) for k in loops[1:]) and min(segment_distance(p,k) for k in loops)>.0049:
   q,c=front_at(x,y);grid_ids.append(vert(q,c,(x/.22+.3,(y-1.32)/.34)))
all_ids=boundary+[v for ids in hole_ids for v in ids]+grid_ids
coords=xy(all_ids)
tri=Delaunay(coords)
edges=set()
for ids in tri.simplices:
 p=coords[ids].mean(axis=0)
 if not inside(p,outer) or any(inside(p,k) for k in loops[1:]):continue
 v=[all_ids[i] for i in ids]
 face(*v,FRONT)
 for i in range(3):edges.add(tuple(sorted((v[i],v[(i+1)%3]))))
for contour in [boundary]+hole_ids:
 for i,j in zip(contour,contour[1:]+contour[:1]):
  if tuple(sorted((i,j))) not in edges:raise RuntimeError('Face constrained opening lost edge %s'%((i,j),))
# Complete each cap only once. The existing face boundary shares vertices
# with the side shell, giving continuous external normals, no intersecting fans.
for k,arc in [(0,bot),(ny-1,top)]:
 y=float(ys[k]);row=side[k]+list(reversed(arc))
 rx,rz,zc=profile(y);cen=vert(V(X0,y,float(zc)),FOSSIL)
 for i,j in zip(row,row[1:]+row[:1]):face(cen,i,j,V(0,-1 if k==0 else 1,0))
# Real inset orbital surfaces, taper to a recessed cavity floor; no front cap.
# Opening edge uses exact shared vertices of the planar reconstruction.
for h,((center,loop),rim) in enumerate(zip(holes,hole_ids)):
 previous=rim
 # Extra turn on walls close to lip, smooth transitional curvature and dark interior.
 is_nose=h==2
 for frac,depth,cc in [(1.018,.006,BONE*.71),(.92,.018,BONE*.57),(.74,.033,HOLLOW*.94),(.48,.054,HOLLOW*.62),(.20,.071,DARK*.8)]:
  row=[]
  for j,p in enumerate(loop):
   pxy=center+(p-center)*frac;y=float(pxy[1]);x=float(pxy[0])
   q,c=front_at(x,y);q[2]+=depth*(.83 if is_nose else 1.)
   c=cc*(.92+.10*cos(j*.71+h))
   row.append(vert(q,c,(x/.22+.3,(y-1.32)/.34)))
  for j in range(len(row)):
   k=(j+1)%len(row);d=unit(V(*(center-loop[j]),-.34))
   quad(previous[j],previous[k],row[k],row[j],d)
  previous=row
 q,_=front_at(*center);q[2]+=.073*(.83 if is_nose else 1.)
 m=vert(q,DARK*.71,(.5,.5))
 for j in range(len(previous)):face(m,previous[j],previous[(j+1)%len(previous)],FRONT)
# Tiny septum inside nasal opening; accurate narrow internal ridge.
def limb(points,radii,n,k,col,seed=1,flat=.78):
 points=P(points);radii=P(radii);rr=[]
 for i in range(k):
  t=i/(k-1);p=cub(points,t);tan=unit(cub(points,t+.001)-cub(points,t-.001))
  side=unit(np.cross(tan,V(0,0,1))) if abs(tan[2])<.95 else unit(np.cross(tan,V(1,0,0)))
  front=unit(np.cross(side,tan));rad=float(cub(radii,t));row=[]
  for j in range(n+1):
   a=j*2*pi/n;off=(cos(a)*side+sin(a)*front*flat)*rad*(1+.065*cos(a*3+seed+t*2))
   color=col*(.92+.075*cos(4*a+t*6+seed))
   pv=p+off;row.append(vert(pv,color,(j/n*.63,t*.71)))
  if i:
   for j in range(n):
    q=(P(g[0][row[j]])-p)+(P(g[0][row[j+1]])-p)
    quad(rr[-1][j],row[j],row[j+1],rr[-1][j+1],q)
  rr.append(row)
 for row,at,tvec in [(rr[0],points[0],points[0]-points[1]),(rr[-1],points[-1],points[-1]-points[-2])]:
  c=vert(at,col*.82)
  for j in range(n):face(c,row[j],row[j+1],tvec)
limb([(X0+.002,1.429,-.133),(X0+.004,1.409,-.132),(X0+.003,1.389,-.131)],[.005,.004,.004],8,5,FOSSIL*.68,32,1.)
# Continuous maxillary alveolar bone meets every upper tooth root. This
# is part of the skull, not a row of floating crowns or a candy-like gum.
arch=[(-.082,1.352,-.160),(-.066,1.348,-.179),(-.050,1.344,-.193),(-.030,1.342,-.202),(-.011,1.341,-.204),(0,1.341,-.203),(.020,1.341,-.203),(.040,1.343,-.198),(.060,1.347,-.182),(.082,1.352,-.160)]
arch=P(arch);arch[:,0]+=X0
limb(arch,[.010,.012,.013,.014,.014,.013,.014,.014,.011,.010],10,16,BONE*.92,34,.93)
for s in [-1,1]:
 limb([(X0+s*.081,1.353,-.161),(X0+s*.080,1.369,-.150),(X0+s*.084,1.389,-.129)],[.013,.018,.018],7,5,BONE*.83,39+s,.8)
# Real mandibular arch: temporal hinge on each side, thinner and less
# cartoonish than inflated denture, cheek angle and narrow chin unified.
obj('Jaw')
points=[(-.104,1.386,-.075),(-.113,1.329,-.097),(-.098,1.29,-.148),(-.074,1.268,-.194),(-.037,1.253,-.219),(.001,1.254,-.224),(.039,1.258,-.216),(.078,1.271,-.189),(.101,1.299,-.143),(.112,1.339,-.094),(.103,1.389,-.073)]
points=P(points)
# Retain the old condyle attachment, narrow and slightly raise the lower
# arch only. Asymmetry in the old broken jaw avoids a theatrical grin.
for i,q in enumerate(points):
 w=float(np.clip((1.345-q[1])/.09,0,1))
 points[i,0]=q[0]*(1-.17*w)+.004*w
 points[i,1]=q[1]+.007*w-.003*max(0,-q[0]/.09)*w
points[:,0]+=X0
limb(points,[.017,.020,.019,.019,.019,.021,.019,.018,.019,.018,.017],14,25,BONE*.91,9,.79)
# Subtle anatomical rear coronoid/condyle differences, preserving same jaw envelope.
for s in [-1,1]:
 limb([(X0+s*.105,1.334,-.090),(X0+s*.106,1.359,-.119),(X0+s*.094,1.383,-.115)],[.012,.013,.007],7,5,FOSSIL,21+s,.70)
# Rounded rectangular incisor crowns; individual roots, narrower teeth and
# minor breakage. No duplicate floating cylinder rows or giant grinning blocks.
def tooth(cx,cy,cz,w,h,top,kind,seed):
 n=8;rings=[];s=-1 if top else 1
 rz=w*(.58 if kind=="incisor" else .85)
 degree=.012*sin(seed*1.8)
 for k,(progress,scale) in enumerate([(-.30,.72),(.18,1.),(.75,.97),(1.,.72 if kind=='canine' else .90)]):
  row=[]
  for j in range(n+1):
   a=j*2*pi/n
   q=2.8 if kind=="incisor" else 2.2
   x=math.copysign(abs(cos(a))**(2/q),cos(a))*w*scale
   z=math.copysign(abs(sin(a))**(2/q),sin(a))*rz*scale
   yy=cy+s*(h*progress+(.0027*sin(3*a+seed) if k>=2 else 0))
   p=V(cx+x+degree*progress*.3,yy,cz+z+.003*progress)
   tint=.92+.05*sin(seed)+(.03 if k>=2 else -.05)+.035*cos(4*a)
   row.append(vert(p,BONE*tint,(j/n*.3,progress*.2)))
  if k:
   for j in range(n):
    a=j*2*pi/n;quad(rings[-1][j],row[j],row[j+1],rings[-1][j+1],V(cos(a),0,sin(a)))
  rings.append(row)
 for row,py,d in [(rings[0],cy-s*.32*h,-s),(rings[-1],cy+s*h,s)]:
  c=vert(V(cx,py,cz),BONE*.94)
  for j in range(n):face(c,row[j],row[j+1],V(0,d,0))
for s in [-1,1]:
 # Positions follow dental arch, roots meet actual maxilla and realistic incisors.
 for i,(x,z,w,h,kind) in enumerate([(.011,-.211,.010,.022,"incisor"),(.031,-.209,.009,.021,"incisor"),(.050,-.200,.009,.024,"canine"),(.066,-.186,.008,.019,"premolar"),(.079,-.171,.008,.016,"premolar")]):
  if s<0 and i==3:continue
  if s>0 and i==0:h=.009  # broken central incisor remains attached
  if s<0 and i==2:h*=.66
  tooth(X0+s*x,1.332+.002*i,z,w,h,True,kind,20+i*3+s)
 for i,(x,z,w,h,kind) in enumerate([(.011,-.217,.0085,.019,"incisor"),(.030,-.213,.0083,.018,"incisor"),(.049,-.202,.009,.022,"canine"),(.064,-.190,.008,.017,"premolar"),(.076,-.175,.008,.015,"premolar")]):
  if s>0 and i==1:continue
  if s<0 and i==0:h=.007  # angled chipped lower incisor
  if s>0 and i==3:h*=.72
  tooth(X0+.004+s*x*.84,1.279+.005*i+(0.003 if s>0 else 0),z+.003,w*.94,h,False,kind,42+i*3+s)
for k,p in parts.items():print(k,len(p[0]),len(p[2])//3)
with open(sys.argv[1],'w') as f:json.dump(parts,f,separators=(',',':'),allow_nan=False)
