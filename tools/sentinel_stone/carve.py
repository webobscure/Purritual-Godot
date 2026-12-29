"""Original hand-profiled mausoleum warder for PURRITUAL. Godot +Y up, -Z front.
All outlines below are new, drawn in metres. No scanned or preexisting artwork.
python3 tools/sentinel_stone/carve.py /path/to/warder.json  (NumPy, SciPy, Pillow)
"""
import sys,math,json,random
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image,ImageDraw
rng=random.Random(14419); V=lambda x:np.asarray(x,float); D={}; K={}; mats={}
def C(h):return np.array([int(h[i:i+2],16)/255 for i in (0,2,4)])
FLINT=C('6c7878'); SILT=C('898982'); LIGHT=C('a6a296'); DEEP=C('4f595a'); ASH=C('434641'); CHAR=C('292e2e'); BRONZE=C('877055'); WEAR=C('a78b63'); IRON=C('505858'); BONE=C('a9a391'); CORE=C('e4ac73'); EYE=C('e2b87b'); VERD=C('65766a')
def begin(name,kind='stone'):
 global rec,part,kind0;part=name;kind0=kind;rec=D.setdefault(name,[[],[],[],[],[]]);K[name]=kind

def area(q):return .5*sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(q,np.roll(q,-1,axis=0)))
def tris(q):
 # Ear clipping on the supplied 2D outline. This preserves deep chips and the negative space.
 p=list(range(len(q)));out=[]
 cr=lambda a,b,c:(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]);ori=1 if area(q)>0 else -1
 for _ in range(3*len(q)):
  if len(p)<4:break
  for j,i in enumerate(p):
   a,b,c=p[j-1],i,p[(j+1)%len(p)]
   if cr(q[a],q[b],q[c])*ori<=1e-10:continue
   if any(min(cr(q[a],q[b],q[k])*ori,cr(q[b],q[c],q[k])*ori,cr(q[c],q[a],q[k])*ori)>=-1e-9 for k in p if k not in (a,b,c)):continue
   out.append((a,b,c));p.pop(j);break
  else:raise ValueError(('invalid contour',part,q))
 if len(p)==3:out.append(tuple(p))
 return out

def plane(points,col,n,edge=1.):
 points=V(points);n=V(n);nn=np.linalg.norm(n)
 if nn<1e-10:return
 n=n/nn;axis=np.argmax(abs(n));uv=points[:,[1,2] if axis==0 else [0,2] if axis==1 else [0,1]]*2.35
 # Each plane has its own normals, but all coplanar triangles share indexed vertices.
 t=tris(uv) if len(points)>3 else [(0,1,2)];base=len(rec[0]);offset=(sum(map(ord,part))%253)*.017
 for pt,tex in zip(points,uv):
  baked=.98 + .022*math.sin(17*pt[1]+6*pt[0]+4*pt[2]); rec[0].append(np.round(pt,6).tolist());rec[1].append(np.clip(col*baked*edge,0,1).round(5).tolist());rec[3].append((tex+[offset,.35*offset]).round(6).tolist());rec[4].append(n.round(6).tolist())
 for i,j,k in t:
  if np.dot(np.cross(points[j]-points[i],points[k]-points[i]),n)>0:j,k=k,j
  rec[2].extend([base+i,base+j,base+k])

def shell(rings, top, col, under=.72, wear=.05):
 rings=[V(r) for r in rings]
 winding=1 if np.dot(np.cross(rings[0],np.roll(rings[0],-1,axis=0)).sum(axis=0),top)>0 else -1
 for i in range(len(rings)-1):
  a,b=rings[i:i+2];m=len(a)
  for j in range(m):
   k=(j+1)%m;q=V([a[j],a[k],b[k],b[j]]);n=np.cross(q[1]-q[0],q[3]-q[0]); n*=winding
   # Side orientation from sweep rather than the centroid (which fails on notched concavities).
   norm=np.linalg.norm(n)
   if norm<1e-10:continue
   fac=1.+(.5-rng.random())*wear
   projected=q[:,[1,2] if abs(n[0])==max(abs(n)) else [0,2] if abs(n[1])==max(abs(n)) else [0,1]]
   if abs(area(projected))<1e-8:continue
   # Twisted bevel quads: separate triangles; surface still watertight and flat-faceted.
   for face in [[0,1,2],[0,2,3]]:
    qq=q[face];fn=np.cross(qq[1]-qq[0],qq[2]-qq[0]);fn*=1 if np.dot(fn,n)>0 else -1;plane(qq,col,fn,fac)
 plane(rings[-1],col*1.04,top);plane(rings[0],col*under,-V(top))

def panel(q,z,depth,bevel,col,tilt=0,slant=0):
 # Hand-chiselled extruded in the depth axis, with lip, bevel and a pitched face.
 q=V(q);c=q.mean(0);r=max(.001,max(np.ptp(q,axis=0)));f=min(.18,bevel/r*2); rings=[]
 for dep,scale in [(depth,1-f),(.85*depth,1),(.2*depth,1),(0.,1-f)]:
  qq=c+(q-c)*scale;rings.append([[x,y,z+dep+(x-c[0])*slant+(y-c[1])*tilt] for x,y in qq])
 shell(rings,[slant,tilt,-1],col)

def course(x,y,z,levels,col,N=10,notch=.0,shear=(0,0),yaw=0):
 # Horizontal incised masonry/armour courses with real broken corners. Each row
 # is (relative height, x half-width, z half-depth), not a scaled capsule.
 base=[]
 for i in range(N):
  a=(i+.5)*2*math.pi/N; h=lambda val:math.copysign(abs(val)**.64,val)
  xx,zz=h(math.cos(a)),h(math.sin(a));s=1-rng.random()*notch;base.append(np.array([xx*s,zz*s]))
 rings=[];lo,hi=levels[0][0],levels[-1][0]
 for dy,rx,rz in levels:
  q=[];t=(dy-lo)/max(1e-4,hi-lo)
  for u,v in base:
   px,pz=u*rx,v*rz;q.append((x+px*math.cos(yaw)-pz*math.sin(yaw)+t*shear[0],y+dy,z+px*math.sin(yaw)+pz*math.cos(yaw)+t*shear[1]))
  rings.append(q)
 shell(rings,[0,1,0],col)

def bar(a,b,width,depth,col):
 a,b=V(a),V(b);d=b-a;d=d/np.linalg.norm(d);s=np.cross(d,V([0,0,1]))
 if np.linalg.norm(s)<1e-6:s=np.cross(d,V([0,1,0]));
 s=s/np.linalg.norm(s);t=np.cross(d,s);M=8
 pts=lambda p,r:[p+s*math.cos((i+.5)*2*math.pi/M)*width*r+t*math.sin((i+.5)*2*math.pi/M)*depth*r for i in range(M)]
 shell([pts(a,.74),pts(a+(b-a)*.06,1),pts(a+(b-a)*.9,1),pts(b,.74)],d,col)

def mirror(q,s):return [(s*x,y) for x,y in q]
def facet(x,y,z,w,h,d,col):panel([(x-w,y),(x-w*.72,y+h*.63),(x,y+h),(x+w*.85,y+h*.45),(x+w,y-h*.38),(x+.07*w,y-h),(x-w*.8,y-h*.53)],z,d,.008,col)
# A recut reliquary, built as three load paths round an exposed rear cavity.
begin('StoneTorso');course(0,.72,-.065,[(0,.30,.18),(.10,.36,.25),(.23,.36,.25),(.33,.41,.26),(.56,.49,.28),(.67,.46,.24)],DEEP,12,.06)
for side in [-1,1]:
 for i in range(4):
  y=.84+i*.128;x=side*(.21+i*.027)
  course(x,y,.035,[(-.048,.127,.234),(-.025,.155,.249),(.062,.156,.237),(.091,.13,.197)],(FLINT if i%2 else SILT)*(.9+.033*i),9,.1,(side*.021,-.014),side*.17)
# Worn neck-bearing stump; separate rings avoid the stacked toy-cube mass.
course(0,1.31,-.025,[(0,.35,.23),(.07,.37,.22),(.15,.23,.17),(.21,.17,.13)],CHAR,12,.1)
begin('BuriedIron','iron');course(0,.48,.015,[(-.07,.229,.173),(.028,.346,.21),(.063,.356,.222),(.097,.315,.195),(.16,.29,.21),(.244,.325,.226)],IRON,10,.055)
for s in [-1,1]:
 bar((s*.19,.68,-.08),(s*.33,1.36,-.09),.068,.077,BRONZE)
 bar((s*.34,.68,.15),(s*.43,1.25,.1),.061,.052,IRON)
# A sculpted helmet with a forward, low pointed nasal keel and real dark recesses below its brow.
begin('GateHelm');course(0,1.62,-.09,[(-.15,.184,.174),(-.10,.242,.193),(.0,.268,.192),(.10,.265,.187),(.18,.219,.182),(.245,.109,.115),(.285,.042,.07)],SILT,12,.055,(.025,.06))
for s in [-1,1]:
 panel(mirror([(.048,1.73),(.138,1.8),(.265,1.8),(.306,1.758),(.27,1.72),(.129,1.69),(.062,1.674)],s),-.337,.12,.013,LIGHT,slant=s*.15)
 panel(mirror([(.092,1.614),(.21,1.65),(.274,1.69),(.269,1.58),(.162,1.50),(.105,1.525)],s),-.308,.113,.012,FLINT,slant=s*.16)
 panel(mirror([(.267,1.75),(.306,1.76),(.342,1.712),(.31,1.562),(.225,1.477),(.248,1.606)],s),-.18,.20,.012,SILT*.9)
panel([(-.051,1.76),(0,1.81),(.06,1.765),(.047,1.65),(.018,1.56),(-.03,1.58)],-.374,.127,.011,FLINT,tilt=-.16)
# Vertical swept crest is cut from stone, not an iron toy crown.
panel([(-.044,1.798),(-.023,1.893),(.031,1.959),(.064,1.899),(.078,1.821),(.025,1.765)],-.24,.26,.009,FLINT,tilt=.85)
# Nape flutes are recessed by dark joints between three stone fins. They are
# tapered into the existing occipital block so the rear is not a blank sphere.
for s in [-1,1]:
 bar((s*.092,1.827,.078),(s*.204,1.594,.105),.035,.037,SILT*.92)
 bar((s*.055,1.843,.089),(s*.067,1.60,.114),.023,.031,FLINT)
begin('HollowVisor','iron')
for s in [-1,1]:
 panel(mirror([(.05,1.676),(.18,1.725),(.277,1.728),(.244,1.656),(.12,1.622),(.049,1.63)],s),-.322,.065,.003,CHAR*.64,slant=s*.075)
 begin('Eye'+('L' if s==-1 else 'R'),'eye');panel(mirror([(-.088,-.010),(-.047,.018),(.081,.042),(.102,.034),(.06,.001),(-.058,-.024)],s),-.004,.013,.002,EYE,slant=s*.075);begin('HollowVisor','iron')
# Major shoulder carries the impact. Its silhouette breaks higher than the narrow, already fractured side.
for s in [-1,1]:
 n='L' if s<0 else 'R'; k=1.0 if s<0 else .79
 begin('Pauldron'+n);course(s*.51,1.25,.005,[(-.12,.196,.24),(-.043,.219,.285),(.10,.243*k,.299),(.194,.182*k,.242),(.22,.146*k,.18)],FLINT,10,.08,(s*.078,-.027),s*.17)
 for j in range(3 if s<0 else 2):
  y=1.18+j*.09;course(s*(.55+j*.02),y,-.01,[(-.035,.166,.233),(-.006,.222,.288),(.039,.21,.268),(.064,.168,.218)],(SILT if j%2==0 else DEEP),10,.09,(s*.018,.008),s*.20)
 if s<0:
  # Stepped remnant of a carved capital on the load-bearing shoulder.
  panel([(-.787,1.314),(-.74,1.45),(-.647,1.56),(-.529,1.545),(-.475,1.49),(-.526,1.424),(-.617,1.417),(-.664,1.357)],-.22,.32,.022,SILT,tilt=.27,slant=.06)
  for j in range(3):bar((-.736+j*.068,1.382+j*.022,-.222),(-.690+j*.064,1.466+j*.019,-.202),.015,.022,FLINT)
 else:
  panel([(.484,1.395),(.513,1.484),(.594,1.486),(.642,1.445),(.689,1.442),(.704,1.406),(.642,1.39)],-.19,.271,.014,DEEP,tilt=.19)
 begin('Brace'+n);bar((s*.548,1.19,.015),(s*.638,.91,-.02),.135,.162,CHAR);course(s*.625,.85,-.058,[(-.077,.13,.138),(-.026,.156,.193),(.09,.148,.207),(.187,.114,.166)],FLINT,9,.08,(s*.026,.057),s*.18)
 # Fold forearm towards the shield grip; no floating fists below the shield.
 bar((s*.622,.88,-.11),(s*.482,.84,-.32),.157,.13,SILT)
 for j in range(3):bar((s*(.50+j*.044),.895,-.30),(s*(.479+j*.043),.799,-.37),.029,.025,BRONZE)
 begin('Leg'+n);course(0,0,0,[(-.235,.137,.157),(-.202,.145,.165),(-.162,.125,.133),(-.077,.13,.152),(.05,.178,.166),(.13,.185,.179),(.22,.12,.13),(.24,.116,.11)],DEEP,10,.07)
 panel([(-.133,-.142),(-.161,.043),(-.11,.16),(.055,.185),(.142,.116),(.131,-.016),(.052,-.181),(-.051,-.192)],-.169,.076,.013,FLINT,tilt=-.14)
 course(0,-.134,0,[(-.025,.145,.147),(-.012,.154,.161),(.026,.153,.161),(.036,.14,.146)],BRONZE,10,.03)
 begin('Foot'+n);course(0,0,-.02,[(-.095,.185,.261),(-.080,.207,.28),(-.034,.213,.291),(.02,.191,.27),(.089,.12,.165),(.101,.107,.116)],DEEP,10,.075,(0,.043),s*.065)
 # An actual raised instep takes force down toward the toe. The joint is under its rear edge.
 for j in range(2):
  course(j*.013*s,.021+j*.024,-.128+j*.045,[(-.013,.145-j*.012,.088),(.006,.157-j*.018,.082),(.029,.119-j*.013,.065)],(FLINT if j==0 else SILT*.83),10,.09,(s*.016,.013),s*.10)
# Face of a recovered door-stone. A continuous front rim joins unequal rim facets; no studs stuck on a flat billboard.
SH=V([(-.58,.44),(-.448,.517),(-.216,.508),(-.179,.47),(-.147,.505),(.25,.493),(.438,.507),(.557,.461),(.654,.32),(.642,.245),(.69,.191),(.559,-.254),(.358,-.403),(.107,-.546),(-.059,-.585),(-.335,-.452),(-.40,-.386),(-.493,-.361),(-.589,-.246),(-.694,.19),(-.669,.31)])
begin('BronzeRim','iron'); rings=[]
for scale,z in [(1.,.086),(1.008,.048),(1.,-.052),(.977,-.099),(.893,-.106),(.854,-.066),(.842,.066)]:rings.append(np.c_[SH*scale, np.full(len(SH),z)])
# Manually outward face orientation for an annular ring. Each cap is an open annulus, aperture remains real.
for j in range(len(rings)):
 a=rings[j];b=rings[(j+1)%len(rings)];mat=[IRON,BRONZE*.85,WEAR*.85,BRONZE,BRONZE*.67,CHAR,IRON][j]
 for i in range(len(SH)):
  k=(i+1)%len(SH);q=V([a[i],a[k],b[k],b[i]]);normal=np.cross(q[1]-q[0],q[2]-q[0]);nn=normal
  if j==3:nn=V([0,0,-1])
  elif j==6:nn=V([0,0,1])
  elif j<=2 and np.dot(nn[:2],SH[i])<0:nn=-nn
  elif j>=4 and np.dot(nn[:2],SH[i])>0:nn=-nn
  plane(q,mat,nn,.92+.1*rng.random())
begin('ShieldFace');panel(SH*.902,-.077,.136,.021,DEEP*.74)
# The recessed lancet portal is carved into fractured masonry segments. Joints are open and remain dark even in grayscale.
outer=[(-.512,.403),(-.214,.437),(-.18,.401),(-.14,.431),(.053,.43),(.05,.349),(-.081,.284),(-.183,.15),(-.222,-.064),(-.218,-.301),(-.363,-.298),(-.496,-.209),(-.589,.126)]
# Actually split the broad side courses. A two-branch fracture opens into the old
# black backing and under the left repair pin; painted black lines would look flat.
seam=[(-.539,.245),(-.477,.201),(-.452,.204),(-.424,.143),(-.398,.156),(-.350,.053),(-.315,.070),(-.287,.008),(-.227,-.038)]
top=[outer[0],*outer[1:9],*list(reversed(seam))];bottom=[*seam,(-.228,-.078),*outer[9:]]
for q,off,colour in [(top,-.111,SILT*.92),(bottom,-.107,FLINT*.89)]:
 q=V(q);c=q.mean(0);panel(c+(q-c)*.987,off,.042,.012,colour,tilt=.009,slant=.012)
# The right tympanum is less eroded. A sheared section and dark tight seam
# cut the shield's peak into unequal courses.
q=[(-x+.014,y-.011) for x,y in outer];panel(q,-.108,.039,.011,FLINT*1.045,slant=-.012)
panel([(-.349,-.314),(-.207,-.312),(-.154,-.364),(.09,-.369),(.122,-.493),(.02,-.523),(-.079,-.522),(-.223,-.431)],-.105,.033,.011,FLINT)
panel([(.15,-.484),(.127,-.36),(.223,-.312),(.332,-.312),(.362,-.326),(.276,-.411)],-.106,.03,.008,SILT*.86)
# Recessed two leaves of the arched door. The raised archivolt is NOT a generic pasted-on chevron.
for s in [-1,1]:
 panel(mirror([(.015,-.345),(.125,-.33),(.198,-.24),(.183,.034),(.155,.146),(.108,.214),(.012,.28)],s),-.09,.02,.004,CHAR)
 panel(mirror([(.028,-.286),(.139,-.255),(.141,-.01),(.09,.097),(.028,.147)],s),-.101,.021,.006,DEEP)
 # Trapezoidal voussoirs follow elliptical Gothic pointed arch and continue with two carved jambs.
 rail=[(.0,.328),(.091,.281),(.168,.2),(.207,.098),(.223,-.002),(.224,-.153),(.222,-.30)]
 for j in range(len(rail)-1):
  a=V(rail[j]);b=V(rail[j+1]);v=b-a;v=v/np.linalg.norm(v);out=V([-v[1],v[0]]);p=a+v*.0035;r=b-v*.004
  t=.047+(.009 if j<2 else 0);q=[p+out*.008,r+out*.008,r+out*t,p+out*t];panel(mirror(q,s),-.126-(.008 if j==2 else 0),.052,.005,(SILT if j%3 else LIGHT)*.97)
begin('ShieldIron','iron');panel([(-.063,.337),(-.037,.398),(.021,.422),(.072,.38),(.057,.321),(.005,.282)],-.149,.064,.006,BRONZE)
for s in [-1,1]:
 for x,y in [(.48,.32),(.48,-.17),(.22,-.397)]:facet(s*x,y,-.133,.022,.021,.048,WEAR)
 # Repairs are swallowtail clamps crossing real joints; the outward teeth and web give an irregular hand-forged profile.
 for x,y,w in ([(.407,.121,.09)] if s<0 else [(.488,-.041,.062)]):
  q=[(x-w,y+.017),(x-w*.49,y+.032),(x-w*.33,y+.014),(x+w*.31,y+.004),(x+w*.57,y+.018),(x+w,y+.001),(x+w*.89,y-.033),(x+w*.4,y-.019),(x-w*.25,y-.007),(x-w*.58,y-.02),(x-w*.94,y-.012)]
  panel(mirror(q,s),-.128,.034,.004,BRONZE*.83)
# Rear open spine: paired eroded rib-stays frame (never cover) the protruding stone ember. Deep rear cavity is cut away between shoulder and pelvis.
begin('ExposedRibs');
for s in [-1,1]:
 bar((s*.255,.78,.187),(s*.347,1.33,.242),.06,.062,SILT)
 for i in range(3):
  y=.878+i*.126;bar((s*.329,y,.223),(s*(.213+i*.017),y+.057,.333),.04,.045,(LIGHT if i==2 else FLINT))
begin('RearSocket','iron');
for i in range(7):
 a=math.tau*i/7;b=math.tau*(i+1)/7; bar((math.cos(a)*.194,math.sin(a)*.246,.048),(math.cos(b)*.194,math.sin(b)*.246,.048),.035,.039,BRONZE*.72)
begin('ExposedCore','core');course(0,0,.038,[(-.207,.016,.027),(-.118,.103,.057),(-.005,.148,.091),(.106,.102,.056),(.168,.042,.024),(.185,.015,.022)],CORE,6,.03,(.015,-.025));
# A narrow cage attached to the socket, not a second plate covering the exposed back.
begin('CoreKeys','iron');
for s in [-1,1]:
 bar((s*.153,.99,.43),(s*.116,.931,.494),.022,.025,IRON);bar((s*.12,1.233,.416),(s*.079,1.205,.504),.02,.022,BRONZE)
# Tiled mineral and corrosion maps. Periodic frequency bands, fine tool marks,
# eroded mica grains and naturally branching fissures. No third-party pixels.
out=Path(sys.argv[1]);out.parent.mkdir(parents=True,exist_ok=True);rg=np.random.default_rng(81527);N=256; yy,xx=np.meshgrid(np.arange(N),np.arange(N),indexing='ij')
def band(s):
 a=gaussian_filter(rg.normal(size=(N,N)),s,mode='wrap');return a/max(a.std(),1e-9)
co=band(14);mid=band(3.2);fine=band(.7);noise=rg.normal(size=(N,N)); veins=np.sin((xx*3+yy*2)*2*np.pi/N + 1.4*co + .45*mid);inclusions=(abs(veins)<.08)*(.4+.6*(co>.05)); pits=np.maximum(-fine-1.09,0)*5
for name in ['stone','iron']:
 value=(216+7*co+6*mid+4*fine+3*noise-22*inclusions-pits) if name=='stone' else (214+9*co+5*mid+3*fine+4*noise - (np.cos(yy*math.tau/8+.15*mid)> .86)*4)
 pigment=np.stack([value+2.8*mid,value+1.4*co,value-3.1*mid],axis=-1)
 im=Image.fromarray(np.uint8(np.clip(pigment,0,255)));im.save(out.parent/(name+'_grain.png'))
# Deduplicate matching normals, face pigment and UV, without merging real hard edges.
for key,r in D.items():
 lookup={};new=[[],[],[],[],[]];mapping=[]
 for vertex in zip(r[0],r[1],r[3],r[4]):
  k=tuple(map(tuple,vertex))
  if k not in lookup:
   lookup[k]=len(new[0]);new[0].append(vertex[0]);new[1].append(vertex[1]);new[3].append(vertex[2]);new[4].append(vertex[3])
  mapping.append(lookup[k])
 new[2]=[mapping[i] for i in r[2]];D[key]=new
out.write_text(json.dumps({'pieces':D,'kinds':K},separators=(',',':')))
print(len(D),'parts',sum(len(r[2])//3 for r in D.values()),'triangles')
