"""Lightning-struck yew, an original offline mesh authoring script. No textures or external assets.
Coordinate system: Godot +Y up, -Z front. Run: python3 tools/rootwood/sculpt.py /tmp/yew.json
Meshes are in the local coordinates of the eight mobile sockets and static trunk pivot.
All shapes, colours and bolt scar are drawn parametrically, not sampled from a source model."""
import sys,json,math,random
import numpy as np
from math import sin,cos,pi
V=lambda *p:np.array(p,dtype=float)
P=lambda pts:np.array(pts,dtype=float)
rng=random.Random(38491)
def unit(v): return v/max(1e-8,np.linalg.norm(v))
def cvec(hex):return np.array([int(hex[i:i+2],16)/255 for i in [0,2,4]])
DARK,SHADOW,BARK,RIDGE,DRY,PALE,MOSS,CUT,SOOT=[cvec(v) for v in ['161815','302e29','50483b','706650','8a8067','aca78b','515643','80715a','25241f']]
parts={}
def obj(key):
 global g
 g=parts[key]=[[],[],[],[]]
def vert(p,c,uv=(0.,0.)):
 g[3].append([round(float(uv[0]),6),round(float(uv[1]),6)]);g[0].append(np.round(p,6).tolist());g[1].append(np.clip(c,0,1).round(4).tolist());return len(g[0])-1
def face(a,b,c,flip=False):g[2].extend([a,c,b] if not flip else [a,b,c]) # Godot clockwise
def quad(a,b,c,d,flip=False):face(a,b,c,flip);face(a,c,d,flip)
def cubic(p,t): # smooth interpolated control rail, interpolating end points
 u=np.clip(t,0,1)*(len(p)-1);i=min(len(p)-2,int(u));u-=i
 p0,p1,p2,p3=p[max(0,i-1)],p[i],p[i+1],p[min(i+2,len(p)-1)]
 return .5*((2*p1)+(-p0+p2)*u+(2*p0-5*p1+4*p2-p3)*u*u+(-p0+3*p1-3*p2+p3)*u**3)
def rail(points, radii, n=14,k=7,col=BARK,seed=1,crag=.17,rot=.25, flat=.82, splinter=0, cap=CUT):
 """Non-circular fluted section following a crooked rail. A jagged broken end has inset growth rings."""
 points=P(points);radii=P(radii); rings=[];end=[];length=sum(np.linalg.norm(d) for d in np.diff(points,axis=0));rep=max(1,round(2*pi*max(radii)/.47));offv=(seed*.167)%1
 for i in range(k):
  t=i/(k-1);center=cubic(points,t); tangent=unit(cubic(points,t+.001)-cubic(points,t-.001))
  side=unit(np.cross(tangent,V(0,0,1))) if abs(tangent[2])<.95 else unit(np.cross(tangent,V(1,0,0)))
  front=unit(np.cross(side,tangent));r=float(cubic(radii,t))
  ring=[];end=[]
  for j in range(n):
   a=2*pi*j/n
   phase=a+rot*sin(2.4*t+seed*.29)+.12*sin(5*t+1.9*a)
   furrow=(.55*cos(5*a+seed+1.1*t)+.27*sin(3*a-seed+2.6*t)+.18*sin(8*a+seed*.7))
   off=(side*cos(phase)+front*sin(phase)*flat)*r*(1+crag*furrow)
   edge=splinter*(.6*cos(a+seed)+.26*sin(4*a+seed)+.5*sin(7*a+.9))*t**6
   p=center+off+tangent*edge
   grain=.2+.52*(.5+.5*furrow)+.12*sin(a*2.7+t*4+seed)
   cc=SHADOW*(1-grain)+col*grain
   cc+= (.5+.5*sin(4*a+seed+2*t))**6*.12*(DRY-cc)
   ring.append(vert(p,cc,((j/n)*rep+seed*.071,t*length/.98+offv)));end.append(p)
  if i:
   for j in range(n):
    l=(j+1)%n;quad(rings[-1][j],ring[j],ring[l],rings[-1][l])
  rings.append(ring)
 # Resolve longitudinal wrap locally rather than interpolating across a cylinder's seam.
 for i in range(len(rings)-1):
  a,b=rings[i][-1],rings[i+1][-1];lo,hi=rings[i][0],rings[i+1][0]
  aa=vert(P(g[0][lo]),P(g[1][lo]),(g[3][lo][0]+rep,g[3][lo][1]));bb=vert(P(g[0][hi]),P(g[1][hi]),(g[3][hi][0]+rep,g[3][hi][1]))
  start=len(g[2])-(len(rings)-1-i)*n*6+(n-1)*6
  for k1 in range(start,start+6):
   q=g[2][k1]
   if q==lo:g[2][k1]=aa
   elif q==hi:g[2][k1]=bb
 # close butt, and the original exposed rings on each fractured end; not a flat cylinder cap
 st=vert(points[0],SHADOW)
 for j in range(n):face(st,rings[0][j],rings[0][(j+1)%n])
 rim=rings[-1]
 if splinter:
  for frac,cc in [(1.,DRY),(.79,cap),(.61,DRY*.83),(.25,cut_center(cap))]:
   loop=[vert(points[-1]+(p-points[-1])*frac-tangent*.008*(1-frac),cc*(.92+.08*cos(j*2.1))) for j,p in enumerate(end)]
   for j in range(n):l=(j+1)%n;quad(rim[j],loop[j],loop[l],rim[l])
   rim=loop
 middle=vert(points[-1]-tangent*.009 if splinter else points[-1],cap)
 for j in range(n):face(middle,rim[(j+1)%n],rim[j])
def cut_center(col):return col*.65
def sheet(path,widths,normal,col,seed=0):
 """Pointed delaminating layer or exposed ribbon: several asymmetric longitudinal planes."""
 p=P(path);w=P(widths);nn=unit(V(*normal));rings=[]
 for i in range(len(p)):
  tangent=unit(p[min(len(p)-1,i+1)]-p[max(0,i-1)]);uu=unit(np.cross(tangent,nn));zz=unit(np.cross(uu,tangent));r=[]
  for q in [-1.,-.51,-.08,.38,1.]:
   side=q*w[i]*(1+.1*sin(seed+5*q+i*.63));h=(1-abs(q))*.024*(.7+.3*sin(i*.7+seed))+.002
   cc=col*(.87+.18*sin(seed+q*7+i*.29)+.03*cos(7*i))
   r.append(vert(p[i]+uu*side+zz*h,cc,(.21+q*w[i]*1.8,p[i][1]/.98+seed*.13)))
  if i:
   for j in range(4):quad(rings[-1][j],rings[-1][j+1],r[j+1],r[j])
  rings.append(r)
# Damaged wood morphology: squat living buttress and one twisted living leader, never discrete head and neck.
obj('SplitBarkTorso')
rail([(-.025,.18,.01),(.015,.39,.015),(.035,.65,.02),(.075,.90,.04),(.16,1.13,.05),(.22,1.32,.08)],[.25,.33,.31,.285,.215,.12],28,14,RIDGE,4,.27,.39,.87,.065)
# Deep charcoal pocket between the lightning-struck leaders. Offset the hollow instead of constructing a mouth.
rail([(-.09,.55,-.075),(-.11,.75,-.10),(-.075,.94,-.095),(-.035,1.09,-.04),(.01,1.22,.025)],[.09,.16,.15,.10,.045],13,8,SOOT,9,.27,.1,.78)
obj('CarvedStumpHead') # old path remains a valid aim/readability reference; no detached mask
rail([(-.16,.65,-.04),(-.22,.86,-.10),(-.21,1.05,-.13),(-.245,1.26,-.12),(-.18,1.42,-.07),(-.11,1.53,.015)],[.15,.16,.13,.115,.09,.04],17,11,DRY,77,.27,.30,.71,.075)
sheet([(-.17,.72,-.149),(-.235,.89,-.218),(-.19,1.07,-.225),(-.24,1.225,-.21),(-.191,1.37,-.163),(-.106,1.55,-.024)],[.002,.056,.065,.044,.035,.002],(.05,0,-1),PALE,5)
obj('WindbrokenLeader')
rail([(.10,.99,.08),(.20,1.18,.065),(.26,1.35,.04),(.25,1.54,.085),(.386,1.697,.137),(.398,1.792,.158)],[.16,.16,.14,.12,.099,.085],18,12,RIDGE,3,.32,.36,.83,.115)
# The outer bow sweeps away from the crown. No matched antler pair, no prop floating above a 'face'.
rail([(.25,1.39,.06),(.38,1.49,.07),(.49,1.53,.01),(.58,1.62,-.06),(.635,1.62,-.115)],[.092,.081,.055,.026,.004],10,7,DRY,4,.25,.19,.86)
rail([(.46,1.525,.029),(.475,1.62,.026),(.52,1.69,.041)],[.043,.027,.009],8,5,RIDGE,7,.2,.1,.9,.011)
sheet([(.19,1.21,-.055),(.265,1.35,-.091),(.224,1.54,-.007),(.323,1.71,.033),(.345,1.83,.051)],[.001,.041,.045,.032,.006],(0,0,-1),DRY,7)
obj('IronwoodSnag')
rail([(-.17,1.10,-.04),(-.27,1.20,-.04),(-.38,1.29,-.01),(-.425,1.42,.04)],[.117,.106,.091,.07],14,8,RIDGE,13,.28,.26,.88,.054)
rail([(-.36,1.27,0),(-.465,1.31,-.02),(-.51,1.35,-.06)],[.065,.044,.015],8,5,DRY,19,.25,.16,.8,.019)
# Tall grain plates spiral into the hips rather than encircling the neck like a collar.
for j,(ang,ht) in enumerate([(-2.81,1.03),(-2.31,.86),(-1.85,.85),(-.99,1.23),(-.54,1.31),(.16,1.20),(.85,1.14),(1.6,1.26),(2.28,.93),(2.72,.82)]):
 if j%4==0:obj('BarkFlitches%d'%j)
 pp=[];ww=[]
 for i in range(8):
  t=i/7;a=ang+.32*sin(2.8*t+j*.53);y=.2+(ht-.2)*t
  cx=np.interp(y,[.2,.65,.90,1.30],[0,.03,.075,.22]);cz=.025
  rr=np.interp(y,[.2,.39,.65,.9,1.13,1.32],[.27,.33,.31,.285,.215,.12])*(1.025+.075*sin(j*2+t*3))
  pp.append((cx+cos(a)*rr,y,cz+sin(a)*rr*.87));ww.append(.002+sin(t*pi)**.65*(.037+.019*((j+1)%3)))
 sheet(pp,ww,(cos(ang),0,sin(ang)),([DRY,BARK,RIDGE,DRY*.89,MOSS][j%5]),j)
# Asymmetric strips of peeling cambium frame a deep knot high enough to be read from the chase camera.
obj('LightningScar')
sheet([(-.139,.44,-.225),(-.135,.63,-.261),(-.09,.81,-.245),(-.031,.935,-.232),(.02,1.08,-.199),(.09,1.18,-.116)],[.004,.037,.034,.028,.022,.003],(0,0,-1),DRY,9)
sheet([(.065,.61,-.248),(.094,.75,-.257),(.11,.91,-.205),(.124,1.04,-.174),(.163,1.125,-.152)],[.001,.026,.036,.023,.003],(0,0,-1),PALE*.87,2)
# Dying shelf fungus clustered only in one sheltered wound, not decorative confetti.
obj('BracketCluster')
for h,x,z,rad in [(.69,.255,-.12,.091),(.733,.273,-.105,.075),(.785,.256,-.099,.054),(.635,.243,-.13,.047)]:
 rings=[]
 for k,(rr,dy,col) in enumerate([(0,.026,MOSS),(.62,.016,BARK),(1,0,DRY),(.95,-.014,PALE*.68),(.07,-.012,BARK)]):
  loop=[]
  for j in range(13):
   a=j*2*pi/13;loop.append(vert(V(x+rad*(.45+cos(a)*rr),h+dy+rr*.004*sin(3*a),z+rad*.71*sin(a)*rr),col))
  if rings:
   for j in range(13):l=(j+1)%13;quad(rings[-1][j],loop[j],loop[l],rings[-1][l],True)
  rings.append(loop)
# Curved negative-space burl around one deep split: eccentric compression wood,
# grey torn sapwood, then a black recess. Not an engraved cartoon face.
obj('LightningScar') if 'LightningScar' not in parts else None
g=parts['LightningScar']
center=V(.009,.875,-.236);u=V(.91,-.41,0);v=V(.41,.91,0);rings=[]
for k,(rx,ry,z,c) in enumerate([(.104,.154,.032,BARK),(.093,.14,-.008,RIDGE),(.076,.124,-.026,DRY),(.052,.098,-.021,SHADOW),(.037,.08,.008,SOOT),(.006,.019,.016,DARK)]):
 loop=[]
 for j in range(24):
  a=2*pi*j/24;ex=rx*cos(a)*(1+.17*sin(3*a+.6));wy=ry*sin(a)*(1+.07*sin(5*a))
  pv=center+u*ex+v*wy+V(0,0,z+.009*sin(2*a+.2));loop.append(vert(pv,c*(.94+.08*cos(4*a+k)),(pv[0]*2+.4,pv[1])))
 if rings:
  for j in range(24):l=(j+1)%24;quad(rings[-1][j],loop[j],loop[l],rings[-1][l],True)
 rings.append(loop)
# Find actual bark surface at each design point. Glints are glued to a split, not floating eyes.
def front_at(x,y):
 hits=[]
 for name in ['SplitBarkTorso','CarvedStumpHead','LightningScar','BarkFlitches0','BarkFlitches4','BarkFlitches8','WindbrokenLeader','IronwoodSnag']:
  pp,_,tri,_=parts[name];p=P(pp)[np.array(tri).reshape(-1,3)]
  A,B,C=p[:,0],p[:,1],p[:,2];AB=B-A;AC=C-A;qx=x-A[:,0];qy=y-A[:,1];den=AB[:,0]*AC[:,1]-AB[:,1]*AC[:,0];den[np.abs(den)<1e-10]=np.nan
  i=(qx*AC[:,1]-qy*AC[:,0])/den;j=(AB[:,0]*qy-AB[:,1]*qx)/den;good=(i>=-.00001)&(j>=-.00001)&(i+j<=1.00001)
  if np.any(good):hits.extend((A[:,2]+i*AB[:,2]+j*AC[:,2])[good].tolist())
 return min(hits) if hits else -.2
for s,cx,cy,cz in [(-1,-.16,1.17,-.2),(1,.11,1.14,-.16)]:
 obj('Resin%d'%s);last=[]
 for k in range(6):
  t=k/5
  xx=cx+(.029*(t-.5) if s<0 else .015*(t-.5));yy=cy+.070*(t-.5);ring=[]
  for dx in [-1.,1.]:
   x=xx+dx*(.001+.0048*sin(pi*t));z=front_at(x,yy)-.002
   ring.append(vert(V((x-cx)/1.25,(yy-cy)/.8,(z-cz)/.7),cvec('d4ac68')))
  if k:quad(last[0],last[1],ring[1],ring[0],True)
  last=ring
for s in [-1,1]:
 obj('Grasp%d'%s)
 arm=[(0,.01,0),(s*.108,-.065,.026),(s*.185,-.200,.078),(s*.29,-.275,.033),(s*.335,-.43,-.082),(s*.386,-.53,-.193)]
 if s<0: arm=[(0,0,0),(s*.085,-.085,.025),(s*.173,-.22,.045),(s*.223,-.32,-.035),(s*.285,-.39,-.14),(s*.302,-.405,-.252)]
 rail(arm,[.158,.142,.119,.115,.088,.054],16,10,RIDGE,51+s,.30,.46,.77)
 palm=P(arm[-1]);prev=P(arm[-2])
 rail([prev,palm,palm+V(s*.059,-.084,-.076),palm+V(s*.062,-.105,-.145),palm+V(s*.031,-.072,-.213)],[.078,.065,.048,.025,.002],10,8,DRY,8,.28,.17,.82)
 rail([palm+V(-s*.016,.015,.045),palm+V(-s*.057,-.052,-.015),palm+V(-s*.09,-.076,-.084),palm+V(-s*.091,-.071,-.119)],[.053,.040,.021,.002],9,6,RIDGE,10,.23,.14,.86)
 rail([P(arm[2]),P(arm[2])+V(s*.07,.038,.068),P(arm[2])+V(s*.101,.085,.103)],[.044,.035,.022],9,5,DRY,5,.25,.1,.8,.011)
 sheet([P(a)+V(s*.035,0,-.071) for a in arm[1:-1]],[.004,.026,.032,.002],(0,0,-1),DRY,5+s)
# Four independent diagonal foot anchors. Actual terminal mesh vertex is at tip;
# no disconnected decorative toe and no geometry extends beyond the support.
for idx,(a,b) in enumerate([((-.22,.30,0),(-.40,.018,-.24)),((-.23,.24,.055),(-.34,.012,.32)),((.22,.30,0),(.40,.018,-.24)),((.23,.24,.055),(.34,.012,.32))]):
 obj('Buttress%d'%idx);dist=np.linalg.norm(P(a)-P(b));s=-1 if idx<2 else 1
 rail([(0,-dist/2,0),(s*.013,-dist*.28,-.015),(s*.025,-dist*.07,-.023),(s*.019,dist*.15,-.026),(s*.012,dist*.36,-.012),(0,dist*.5-.004,0)],[.145,.128,.097,.083,.045,.003],14,9,RIDGE,37+idx,.31,.26,.80)
 # grounded vertex, explicit unambiguous tip used by contact verification
 g[0][-1]=[0.,round(dist*.5,6),0.]
obj('TrailingRoot')
rail([(0,0,0),(.02,-.025,.12),(.01,-.065,.23),(-.025,-.104,.31),(-.032,-.112,.37)],[.093,.082,.051,.030,.003],11,6,BARK,24,.29,.26,.80)
print('parts',len(parts),'triangles',sum(len(p[2])//3 for p in parts.values()))
# A small seamless, original bark colour tile. Long split grain is bent around
# knots by a periodic distortion; no photo sources, shaders, extra material passes or UV2.
from PIL import Image
from scipy.ndimage import map_coordinates,gaussian_filter
from pathlib import Path
W=256
yy,xx=np.mgrid[0:W,0:W]/W
rg=np.random.default_rng(81432)
def lattice(a,b,x=xx,y=yy):
 data=rg.random((b,a));return map_coordinates(data,np.stack([y*b,x*a]),order=3,mode='grid-wrap')
warp=.057*(lattice(4,3)-.5)+.028*(lattice(7,3)-.5)+.008*np.sin(2*pi*(yy*2+xx*3))
tw=xx+warp
grain=lattice(30,3,tw)+.44*lattice(74,7,tw)+.24*lattice(120,14,tw)
crevice=np.minimum(1,np.maximum(0,(grain-.95)*3.1))**1.25
plates=.16*lattice(14,7,tw)+.07*lattice(88,73)
chip=(lattice(16,7,tw)>.68)*(grain<.88)
lichen=np.maximum(lattice(7,9)-.64,0)*lattice(53,45)
tone=np.clip(.76+plates-.45*crevice+.10*chip+(.5-lattice(95,94))*.06,0,1)
rgb=np.stack([tone+.035*chip, tone+.056*lichen,.98*tone-.025*chip],axis=-1)
Image.fromarray(np.uint8(np.clip(rgb,0,1)*255)).save(str(Path(sys.argv[1]).with_name('rootwood_bark.png')))
with open(sys.argv[1],'w') as f:json.dump(parts,f,separators=(',',':'),allow_nan=False)
