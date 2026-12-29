"""Original Graveyard Bellringer. A burial-wrapped ancient pallbearer carrying
a cracked, hollow, forged handbell. Godot +Y up, -Z front; original geometry and
procedural pigment only. Run python3 sculpt.py /tmp/bellringer.json.
Existing local-space BellArm/BronzeBell/Clapper sockets remain authoritative."""
import sys,json,math,random
import numpy as np
from math import sin,cos,pi
from pathlib import Path
V=lambda *p:np.array(p,dtype=float)
P=lambda pts:np.array(pts,dtype=float)
def unit(v): return v/max(1e-8,np.linalg.norm(v))
def cvec(hex):return np.array([int(hex[i:i+2],16)/255 for i in [0,2,4]])
DARK,SHADOW,CLOTH,LINEN,SALT,SEAM,SKIN,HOLLOW,IRON,OXIDE,BRASS,EMBER=[cvec(v) for v in ['1d211f','32363a','44464a','62645f','a49f89','79786e','b7b4a1','302c25','625953','455e55','948269','8bb2a0']]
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
def seam(path,widths,normal,col,seed=0):
 p=P(path);w=P(widths);nn=unit(V(*normal));rings=[]
 for i in range(len(p)):
  tangent=unit(p[min(len(p)-1,i+1)]-p[max(0,i-1)]);uu=unit(np.cross(tangent,nn));zz=unit(np.cross(uu,tangent));r=[]
  for q in [-1.,-.51,-.08,.38,1.]:
   side=q*w[i]*(1+.1*sin(seed+5*q+i*.63));h=(1-abs(q))*.008+.002
   cc=col*(.84+.18*sin(seed+q*7+i*.29)+.03*cos(7*i))
   pv=p[i]+uu*side+zz*h
   r.append(vert(pv,cc,(pv[0]*2+.2,pv[1]*1.7)))
  if i:
   for j in range(4):quad(rings[-1][j],rings[-1][j+1],r[j+1],r[j])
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
BONE=SKIN;TARNISH=IRON;FOSSIL=SKIN*.79
# A weathered funeral garment, open at the exposed ribs, weighted toward one hip.
drape('Cassock',[(.06,-.045,.025,.326,.23),(.22,-.035,.035,.329,.217),(.43,-.04,.05,.285,.207),(.64,-.025,.045,.247,.188),(.79,-.025,.004,.217,.151) ],32,12,26,.21,.115,CLOTH)
# Thin pelvis, sacrum and exposed spinal body. Very little cartoon shoulder bulk.
obj('Ribcage','bone')
pipe([(0,.60,.024),(.011,.78,.025),(.007,.94,.037),(-.019,1.08,.044),(-.043,1.25,.016),(-.066,1.365,-.021)],[.086,.072,.062,.060,.053,.045],13,12,FOSSIL,4,.21,.84)
# Hard rib-bone arcs bend backward from front chest to lateral arch and spine.
for i in range(5):
 y=1.071-.075*i;rad=.188+.048*sin((i+.5)*pi/5)
 for s in [-1,1]:
  # left shroud later conceals asymmetrical ribs
  pipe([(s*.022,y,-.132),(s*.089,y-.031,-.165),(s*rad*.82,y-.033,-.124),(s*rad,y-.004,-.027),(s*rad*.71,y+.015,.088),(s*.032,y+.025,.082)],
       [.018,.024,.022,.021,.017,.013 ],6,7,BONE*(.95-.035*i),61+i*3+s,.14,.62)
# thin, scalloped sternum and collarbones beneath the shroud
pipe([(-.002,1.108,-.13),(.006,1.037,-.156),(.003,.945,-.181),(0,.864,-.152),(-.01,.802,-.106)],[.044,.036,.031,.023,.012],10,8,BONE,5,.16,.60)
for s in [-1,1]:
 pipe([(-.012,1.114,-.115),(s*.107,1.123,-.141),(s*.182,1.145,-.079),(s*.249,1.115,-.023)],[.033,.036,.034,.032],9,7,BONE,13+s,.12,.70)
# uneven pelvic wings under lower folds
for s in [-1,1]:
 pipe([(s*.027,.695,.032),(s*.15,.69,.023),(s*.179,.66,-.068),(s*.132,.62,-.13)],[.066,.082,.054,.037],10,7,FOSSIL,31+s,.14,.65)
# Ancient human skull. A continuous asymmetric skull shell with sunken
# orbital sockets, strongly projected zygoma, narrow maxilla and nasal notch.
obj('Skull','bone')
N=28; K=16; rings=[]
ctrl=P([(1.330,.084,.093,-.055), (1.365,.116,.127,-.048),(1.414,.142,.137,-.047),(1.465,.134,.139,-.043),(1.526,.151,.149,-.025),(1.582,.146,.147,-.011),(1.632,.111,.117,-.01),(1.654,.045,.053,-.005)])
for i in range(K):
 t=i/(K-1);y,rx,rz,zc=cubic(ctrl,t);row=[]
 for j in range(N+1):
  a=2*pi*j/N
  x=-.048+rx*sin(a)*(1+.035*sin(5*a+2*t));relx=x+.048
  yy=y+.006*sin(a*3+2*t)
  zz=zc-rz*cos(a)*(1+.027*sin(7*a+.4))
  front=max(0,cos(a))**2.5
  eyes=np.exp(-((abs(relx)-.066)/.048)**4-((yy-1.459)/.041)**4)
  brow=np.exp(-((abs(relx)-.063)/.049)**2-((yy-1.503)/.023)**2)
  cheek=np.exp(-((abs(relx)-.108)/.033)**2-((yy-1.416)/.034)**2)
  nasal=np.exp(-(relx/.027)**4-((yy-1.409)/.035)**4)
  slit=np.exp(-((relx-.101)/.021)**2-((yy-1.55)/.048)**2)*(1 if relx>.075 else .1)
  zz+=front*(.065*eyes+.046*nasal-.013*brow-.015*cheek)
  zz+=.009*slit*front
  stain=.76+.13*sin(3*a+1.6)+.08*cos(8*a+3*t)+.06*sin(i*1.5+j*.7)
  c=BONE*stain
  mask=max(eyes*.96,nasal*.92)*front
  c=c*(1-mask)+HOLLOW*mask*.78
  c=c*(1-.38*slit)*(1-.05*sin(14*a+3*t))
  row.append(vert(V(x,yy,zz),c,(j/N*2.7+.2,t*.72)))
 if i:
  for j in range(N):quad(rings[-1][j],row[j],row[j+1],rings[-1][j+1])
 rings.append(row)
for row,at,flip in [(rings[0],(-.048,1.329,-.055),False),(rings[-1],(-.048,1.654,-.005),True)]:
 c=vert(V(*at),FOSSIL)
 for j in range(N):face(c,row[j+1],row[j],flip)
# mandible slopes around both cheeks to an offset broken chin
obj('Jaw','bone')
for s in [-1,1]:
 pipe([(-.048+s*.101,1.388,-.076),(-.048+s*.112,1.325,-.086),(-.048+s*.101,1.287,-.142),(-.048+s*.074,1.266,-.199),(-.048+s*.037,1.261,-.220),(-.048+s*.005,1.259,-.226)],
       [.027,.024,.024,.027,.022,.021],10,10,BONE*.9,41+s,.19,.80)
# Individual aged teeth (some missing). Their roots and enamel meet jaw/maxilla.
def tooth(cx,cy,cz,w,h,top,seed):
 y=cy+(.015 if top else -.012);y2=cy-h if top else cy+h
 pipe([(cx,y,cz+.007),(cx,cy,cz),(cx+.001*sin(seed),y2,cz+.003)],[w*.67,w,w*.81 ],6,3,BONE*(.88+.08*sin(seed)),seed,.22,.69)
for i in range(8):
 x=(-.095+.027*i)*.84
 if i==1:continue
 z=-.205+abs(x)*.40
 tooth(-.048+x,1.333+.009*cos(i),z,.013,.028,True,21+i)
for i in range(7):
 if i in (0,5):continue
 x=-.075+.024*i;z=-.222+abs(x)*.42
 tooth(-.048+x,1.274,z,.012,.023,False,31+i)
# thin broken burial veil behind cranium, ripped diagonally across the left temple, not a hood sphere.
obj('Pall','fabric')
# radial patches wrap behind head, then over one shoulder; varied folds and tears.
N=24;K=11;rows=[]
for i in range(K):
 t=i/(K-1);y=1.075+.58*t;loop=[]
 for j in range(N+1):
  u=j/N;a=(-.57+u*1.18)*pi # draped over rear skull, never through the face
  rx=.248*(1-t)+.183*t;rz=.20*(1-t)+.18*t
  flare=.09*(1-t)*sin(pi*u)
  fold=.060*cos(6*a+3*t)+.028*sin(11*a+4*t)
  x=-.062+(rx+flare)*sin(a)*(1+fold)
  z=.047+(rz+flare)*cos(a)*(1+fold)
  yy=y-(.078*sin(7*a+1)+.035*sin(13*a))*(1-t)**5+.016*sin(3*a+1)
  if t>.7:yy-=.042*max(0,sin(a))*t**2
  c=CLOTH*(.80+.20*t+.11*sin(5*a+2*t))+SALT*(.05+.03*sin(a*2))
  loop.append(vert(V(x,yy,z),c,(u*3.1,yy/.57)))
 if i:
  for j in range(N):quad(rows[-1][j],loop[j],loop[j+1],rows[-1][j+1])
 rows.append(loop)
# one side shroud covers shoulder and torn rib cage just above waist
N=20;K=10;rows=[]
for i in range(K):
 t=i/(K-1);y=.68+.5*t;loop=[]
 for j in range(N+1):
  u=j/N;a=pi*.50+pi*1.35*u
  rx=.255+.073*sin(pi*t);rz=.196+.033*sin(pi*t)
  fold=(.09*cos(6*a+2*t)+.09*sin(9*a+3*t))
  x=-.04+rx*sin(a)*(1+fold)
  z=.023-rz*cos(a)*(1+fold)
  yy=y+.03*sin(5*a)+.11*sin(7*a)*(1-t)**6
  c=CLOTH*(.79+.16*t+.14*sin(6*a))+LINEN*.08
  loop.append(vert(V(x,yy,z),c,(u*3.1,yy/.64)))
 if i:
  for j in range(N):quad(rows[-1][j],loop[j],loop[j+1],rows[-1][j+1])
 rows.append(loop)
# A loose torn funeral wrapping crosses torso, sweeping front right at the belt.
seam([(-.248,1.116,-.120),(-.186,.994,-.181),(-.123,.885,-.203),(-.032,.754,-.203),(.049,.674,-.235)],[.065,.078,.073,.06,.044],(0,0,-1),LINEN*.89,3)
seam([(-.207,.647,-.192),(-.113,.618,-.204),(-.035,.619,-.231),(.083,.65,-.205),(.199,.698,-.149)],[.023,.033,.031,.038,.028],(0,0,-1),SEAM*.86,9)
# Shoulder and slack free arm. Visible bent radius and ulna, with real long fingers.
obj('LeftSleeve','fabric')
pipe([(-.25,1.114,-.031),(-.31,1.025,-.03),(-.359,.924,-.012),(-.391,.833,-.041),(-.436,.77,-.085)],[.092,.109,.094,.069,.056],15,9,CLOTH,11,.24,.70)
seam([(-.306,1.003,-.117),(-.349,.902,-.084),(-.411,.799,-.091),(-.481,.737,-.032),(-.537,.629,.003)],[.047,.062,.045,.032,.001],(0,0,-1),CLOTH,3)
obj('LeftHand','bone')
pipe([(-.415,.807,-.047),(-.455,.694,-.080),(-.48,.65,-.103)],[.036,.025,.033],10,7,FOSSIL,23,.17,.69)
pipe([(-.442,.815,-.014),(-.473,.704,-.060),(-.495,.652,-.104)],[.026,.018,.025],9,7,BONE*.94,29,.13,.69)
for i in range(4):
 x=-.532+.026*i
 pipe([(x,.661,-.104),(x-.010,.616,-.138),(x+.003,.568-.014*sin(i),-.169),(x+.020,.557-.013*sin(i),-.176)],[.013,.011,.009,.005 ],7,6,BONE*.89,41+i,.17,.70)
pipe([(-.456,.675,-.092),(-.429,.629,-.124),(-.439,.601,-.156)],[.018,.015,.007],8,6,BONE*.88,8)
# Bony right arm in exactly the original articulated local shoulder socket.
obj('UpperBone','bone')
pipe([(0,-.013,0),(.07,-.078,-.027),(.135,-.173,-.027),(.203,-.248,-.015)],
     [.061,.046,.039,.043],13,9,BONE,32,.14,.74)
# elbow has paired condyles and a short olecranon end rather than a smooth stick
pipe([(.175,-.223,-.027),(.201,-.25,-.016),(.220,-.254,.012)],
     [.028,.039,.021],10,6,FOSSIL,42,.14,.72)
obj('Forearm','bone')
pipe([(.199,-.244,-.030),(.213,-.236,-.130),(.247,-.2,-.223),(.259,-.177,-.301)],
     [.038,.023,.025,.028],12,9,BONE,43,.13,.75)
pipe([(.228,-.252,-.015),(.253,-.239,-.112),(.277,-.204,-.201),(.285,-.177,-.297)],
     [.028,.020,.019,.023],11,9,BONE*.86,37,.16,.71)
obj('Grip','bone')
# Clenched skeletal hand wraps hooked fingers on the actual suspension loop.
pipe([(.269,-.177,-.289),(.267,-.170,-.323),(.268,-.165,-.345)],[.033,.042,.030],11,7,BONE,12,.14,.72)
for i in range(4):
 x=.233+.022*i;y=-.167+.007*sin(i)
 pipe([(x,y,-.320),(x,y+.018,-.350),(x+.005,y-.011,-.370),(x+.004,y-.052,-.332)],[.012,.013,.011,.007 ],7,6,BONE*.93,19+i,.16,.79)
pipe([(.302,-.161,-.303),(.31,-.151,-.328),(.297,-.192,-.345)],[.019,.016,.009],8,6,BONE*.85,14,.18,.77)
# Eye notches are tiny and recessed in the eye sockets, not luminous marbles.
for s in [-1,1]:
 obj('Eye%d'%s,'glint')
 seam([(-.007,-.002,0),(-.002,.001,-.002),(.003,.001,-.002),(.007,-.001,0)],[.001,.002,.0015,.001],(0,0,-1),EMBER*.65,3)
# A real hollow hand-bell. Outer curve, forged rolled lip, tapering inner wall.
# Each profile ring follows the same continuous metal shell: thick crown, opening,
# and inner ceiling. No solid flat cap fills the mouth.
obj('FlaredBronze','metal')
n=32;rows=[]
profiles=[
 (.023,-.117,IRON),(.075,-.135,IRON),(.112,-.174,BRASS*.94),(.138,-.204,OXIDE),
 (.151,-.251,IRON),(.164,-.303,IRON),(.180,-.349,IRON),(.199,-.398,IRON),(.224,-.445,IRON),
 (.254,-.487,IRON),(.277,-.513,BRASS*.91),(.294,-.535,IRON),(.302,-.548,BRASS),
 (.301,-.568,IRON),(.280,-.575,IRON*.91),(.261,-.56,OXIDE),(.249,-.536,HOLLOW),(.223,-.492,HOLLOW),
 (.198,-.450,HOLLOW),(.173,-.391,HOLLOW),(.153,-.323,HOLLOW),(.134,-.253,HOLLOW),(.108,-.192,SHADOW),(.064,-.159,SHADOW),(.018,-.147,SHADOW)]
for k,(rr,y,col) in enumerate(profiles):
 row=[]
 for j in range(n+1):
  a=j*2*pi/n
  dent=-.04*max(0,cos(4*a+1))**12*(.3+.7*min(1,-y/.55))
  warp=1+.011*cos(9*a)+.008*sin(6*a+1)+dent
  seam_line=sin(a*23+1.2*sin(y*13)+y*16)
  corrode=.16*(max(0,sin(5*a+y*9)+.53*cos(11*a-y*22))+.3*max(0,seam_line))
  dent_y=.013*max(0,cos(a-1.8))**18
  c=col*(.91+.14*sin(a*3+y*10)+.04*seam_line)
  c=c*(1-corrode)+OXIDE*corrode
  c*=1-.09*max(0,cos(a*13+y))
  row.append(vert(V(rr*warp*cos(a),y+dent_y,rr*warp*sin(a)),c,(j/n*2.3,-y*.9)))
 if rows:
  for j in range(n):quad(rows[-1][j],row[j],row[j+1],rows[-1][j+1],True)
 rows.append(row)
for row,yy,flip in [(rows[0],-.119,True),(rows[-1],-.147,False)]:
 i=vert(V(0,yy,0),IRON*.67)
 for j in range(n):face(i,row[j],row[j+1],flip)
# forged oval handle, holding at the original Grip center
def link(center,rx,ry,r,plane=0,n=20,k=8,col=IRON):
 rows=[];C=P(center);ux=V(cos(plane),0,sin(plane));vz=V(-sin(plane),0,cos(plane))
 for j in range(n+1):
  a=2*pi*j/n;p=C+ux*rx*cos(a)+V(0,ry*sin(a),0)
  t=unit(-ux*rx*sin(a)+V(0,ry*cos(a),0));rad=unit(np.cross(t,vz));row=[]
  for i in range(k+1):
   b=2*pi*i/k;off=rad*r*cos(b)+vz*r*sin(b);cc=col*(.89+.12*sin(a*5+b*.8))
   row.append(vert(p+off,cc))
  if j:
   for i in range(k):quad(rows[-1][i],row[i],row[i+1],rows[-1][i+1])
  rows.append(row)
obj('Loop','metal')
link((0,-.064,0),.035,.078,.012,0,20,7,IRON)
# Tarnished shallow marks follow actual shell facets. Project to outer bronze
# at exact y and angle; omit any ray that misses the solid silhouette.
def shell_surface(y,a):
 pp,_,tri,_,_=parts['FlaredBronze'];pts=P(pp)[np.array(tri).reshape(-1,3)]
 radial=V(cos(a),0,sin(a));side=V(-sin(a),0,cos(a))
 U=pts@side;Y=pts[:,:,1]
 x0=U[:,0]; y0=Y[:,0]
 dx=U[:,1]-x0;dy=Y[:,1]-y0;ex=U[:,2]-x0;ey=Y[:,2]-y0
 den=dx*ey-dy*ex;den[np.abs(den)<1e-10]=np.nan
 i=(-x0*ey-(y-y0)*ex)/den;j=(dx*(y-y0)+dy*x0)/den
 ok=(i>=-.00001)&(j>=-.00001)&(i+j<=1.00001)
 if not np.any(ok):return None
 p=pts[:,0]+i[:,None]*(pts[:,1]-pts[:,0])+j[:,None]*(pts[:,2]-pts[:,0])
 return max((p@radial)[ok].tolist())
obj('BellWear','metal')
for j in range(10):
 a=j*2*pi/10+.25;rows=[]
 for y,t,w in [(-.274,0,.001),(-.325,.13,.004),(-.376,.16,.005),(-.431,.22,.001)]:
  angle=a+t;row=[]
  for offset in [-1,0,1]:
   aa=angle+offset*w/.2;radius=shell_surface(y,aa)
   if radius is None:continue
   rad=radius+.0008+(.0012 if offset==0 else .0001)
   row.append(vert(V(rad*cos(aa),y,rad*sin(aa)),OXIDE*.90,(aa/pi,-y*.9)))
  if rows and len(row)==3 and len(rows[-1])==3:
   for q in range(2):quad(rows[-1][q],row[q],row[q+1],rows[-1][q+1],True)
  rows.append(row)
# Real long clapper as one movable part at the original center. It nests
# inside the bell opening with the bottom at -.64 and visually pivots/recoils.
obj('Clapper','metal')
pipe([(0,.245,0),(0,.165,0),(0,.080,0),(0,.037,0)],[.011,.010,.015,.020],10,8,IRON,4,.08,.92)
pipe([(0,.055,0),(0,.038,0),(0,0,0),(0,-.033,0),(0,-.059,0)],
     [.018,.039,.057,.046,.017],13,8,BRASS*.78,4,.14,.93)
print('parts',len(parts),'triangles',sum(len(p[2])//3 for p in parts.values()))
# Original small seamless linen tile, plus sparse corrosion on matte bell
# metal and fine porous weathered bone, no protected media or sampled photo.
from PIL import Image
from scipy.ndimage import map_coordinates
W=256;yy,xx=np.mgrid[0:W,0:W]/W
rg=np.random.default_rng(81437)
def lattice(a,b,x=xx,y=yy):
 data=rg.random((b,a));return map_coordinates(data,np.stack([y*b,x*a]),order=3,mode='grid-wrap')
def save(tile,name):Image.fromarray(np.uint8(np.clip(tile,0,1)*255)).save(str(Path(sys.argv[1]).with_name(name)))
warp=.016*lattice(6,5);x=xx+warp;y=yy+.006*lattice(5,10)
fibres=.86+.050*np.cos(2*pi*64*x)+.035*np.cos(2*pi*50*y)+.024*np.sin(2*pi*(64*x+50*y))
silt=lattice(7,7)*.15+.065*lattice(35,21)+.018*lattice(112,91)
tone=np.clip(fibres-silt,0,1)
alb=np.stack([tone+.035*lattice(7,4),tone+.031*lattice(5,4),tone-.035*lattice(9,8)],axis=-1);save(alb,'bell_linen.png')
noise=lattice(22,22)*.16+.1*lattice(63,65)+.08*lattice(105,101)
tone=np.clip(.92-noise,0,1);alb=np.stack([tone+.029,tone+.024,tone],axis=-1);save(alb,'bell_bone.png')
pits=np.maximum(0,lattice(38,42)+.35*lattice(98,97)-.75)
tone=np.clip(.85-.34*pits-.16*lattice(7,11)-.08*lattice(20,25),0,1)
alb=np.stack([tone+.026*lattice(8,10),tone,tone-.028*lattice(6,8)],axis=-1);save(alb,'bell_iron.png')
with open(sys.argv[1],'w') as f:json.dump(parts,f,separators=(',',':'),allow_nan=False)
