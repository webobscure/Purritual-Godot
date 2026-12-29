"""Soot-Runner V2. Original Godot native geometry authored offline in Blender.
Run blender -b -P sculpt.py -- /output. No external meshes, photography or AI art.
Based on our previous motion-compatible extremities. The head, eye surrounds,
cowl, garments and presence of sinew are new surfaces, not a head repaint.
"""
import bpy,json,math,random,sys,os
from mathutils import Vector,noise
from math import sin,cos,pi,sqrt,exp
OUT=sys.argv[sys.argv.index('--')+1];os.makedirs(OUT,exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
parts={}
random.seed(837)
def bl(p):return (p[0],-p[2],p[1])
def gd(p):return (p[0],p[2],-p[1])
def objmesh(name,pts,faces,style,color,group=None):
    m=bpy.data.meshes.new(name);m.from_pydata([bl(p) for p in pts],[],faces);m.update()
    o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o);o['style']=style;o['rgb']=color
    if group:parts.setdefault(group,[]).append(o)
    for p in m.polygons:p.use_smooth=True
    return o
def uv_ell(name,c,r,style,col,group=None,n=18,m=12):
    pts=[];faces=[]
    pts.append((c[0],c[1]+r[1],c[2]))
    for j in range(1,m):
        ph=pi*j/m
        for i in range(n):
            a=2*pi*i/n
            pts.append((c[0]+r[0]*sin(ph)*cos(a),c[1]+r[1]*cos(ph),c[2]+r[2]*sin(ph)*sin(a)))
    pts.append((c[0],c[1]-r[1],c[2]));bot=len(pts)-1
    for i in range(n):faces.append((0,1+(i+1)%n,1+i))
    for j in range(m-2):
        for i in range(n):
            a=1+j*n+i;b=1+j*n+(i+1)%n
            faces.append((a,b,b+n,a+n))
    for i in range(n):faces.append((bot,1+(m-2)*n+i,1+(m-2)*n+(i+1)%n))
    return objmesh(name,pts,faces,style,col,group)
def tube(name,path,widths,style,col,group=None,n=10,rough=.0,flat=False):
    pts=[];faces=[]
    for j,p in enumerate(path):
        t=(Vector(path[min(j+1,len(path)-1)])-Vector(path[max(0,j-1)])).normalized()
        guide=Vector((1,0,0)) if abs(t.x)<.80 else Vector((0,0,1))
        u=(guide-t*guide.dot(t)).normalized();v=t.cross(u)
        a,b=widths[j]
        for k in range(n):
            q=2*pi*k/n;factor=1+rough*(.68*cos(5*q+.6*j)+.32*sin(3*q+.9*j))
            pts.append(tuple(Vector(p)+factor*(a*cos(q)*u+b*sin(q)*v)))
    for j in range(len(path)-1):
        for i in range(n):
            a=j*n+i;b=j*n+(i+1)%n
            faces.append((a,b,b+n,a+n))
    faces.extend([tuple(reversed(range(n))),tuple(range((len(path)-1)*n,len(path)*n))])
    return objmesh(name,pts,faces,style,col,group)
def strand(name,path,r,style,col,group=None,n=8):
    return tube(name,path,[(x,x) for x in r],style,col,group,n)
def select(o):
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def apply(o,mod):
    select(o);bpy.ops.object.modifier_apply(modifier=mod.name)
def join(objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0];bpy.ops.object.join();return objs[0]
def recalc(o):
    select(o);bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT')
def simplify(o,count):
    m=o.modifiers.new('Game topology','DECIMATE');m.ratio=min(1., count/max(1,sum(len(p.vertices)-2 for p in o.data.polygons)));m.use_collapse_triangulate=True;apply(o,m)
    for p in o.data.polygons:p.use_smooth=True
def cut(o,cutter):
    recalc(cutter)
    m=o.modifiers.new('Anatomical cavity','BOOLEAN');m.operation='DIFFERENCE';m.solver='EXACT';m.object=cutter;apply(o,m);bpy.data.objects.remove(cutter,do_unlink=True)
# Slate ash skin with linen wraps and weathered grey hide mask. Moderately bright
# non-emissive edge pigments keep motion silhouette readable on a dark floor.
SKIN=(.267,.278,.269); RIDGE=(.358,.365,.333); SHADE=(.168,.171,.159)
LINEN=(.27,.263,.235); WRAP=(.365,.355,.306); LEATHER=(.25,.224,.181); MASK=(.42,.416,.354)
g='body/1'
# Continuous narrow, forward-flexed humanlike thorax: restrained pelvis, obliques,
# high shoulder blades. No pasted-on ball joints or dog snout.
def body():
    rings=[(.394,.135,.052,.054),(.427,.124,.090,.073),(.460,.108,.107,.079),(.493,.083,.086,.068),(.532,.042,.076,.064),(.572,.006,.102,.072),(.611,-.041,.133,.085),(.650,-.077,.150,.092),(.682,-.101,.145,.086),(.717,-.139,.093,.069),(.748,-.176,.047,.045)]
    pts=[];faces=[];n=24
    for j,(y,cz,w,d) in enumerate(rings):
        for k in range(n):
            a=2*pi*k/n;sin_a=sin(a);cos_a=cos(a)
            # Structural ridge around scapula, recessed sternum, abdominal lines
            # integrated in skin rather than detached muscle ellipsoids.
            sc=exp(-((y-.665)/.048)**2)*exp(-((abs(sin_a)-.64)/.28)**2)
            sr=exp(-((y-.578)/.08)**2)*sin(2*pi*(y-.52)/.042)*max(0.,cos_a)
            x=w*sin_a*(1+.035*sin(a*3+2*y))
            z=cz-d*cos_a-.007*sr+.017*sc*max(0.,-cos_a)-(.006*cos(4*a+11*y))
            pts.append((x,y,z))
    for j in range(len(rings)-1):
        for k in range(n):
            a=j*n+k;b=j*n+(k+1)%n;faces.append((a,b,b+n,a+n))
    faces.extend([tuple(reversed(range(n))),tuple(range((len(rings)-1)*n,len(rings)*n))])
    return objmesh('Emaciated ash walker anatomy',pts,faces,'skin',SKIN,g)
body()
# Rib lines and sternum carry the ash texture and anatomical landmarks. Fit close to
# the contour instead of protruding cartoon patches.
for side in [-1,1]:
    for j in range(3):
        y=.540+j*.035;end=.083+j*.014
        strand('Subcutaneous rib',[(side*.025,y+.002,-.033-j*.026),(side*.055,y+.008,-.043-j*.026),(side*end,y+.024,-.032-j*.026)],[.0035,.006,.0025],'skin',RIDGE,g,7)
    strand('Clavicular ridge',[(side*.015,.691,-.177),(side*.055,.690,-.177),(side*.101,.680,-.146),(side*.132,.663,-.124)],[.005,.009,.009,.003],'skin',RIDGE,g,8)
    strand('Pelvic tendon',[(side*.075,.432,.055),(side*.077,.474,.022),(side*.061,.517,-.008)],[.006,.010,.003],'skin',RIDGE,g,7)
from bisect import bisect_right
def interp(seq,x):
    i=max(0,min(len(seq)-2,bisect_right([p[0] for p in seq],x)-1));t=max(0,min(1,(x-seq[i][0])/(seq[i+1][0]-seq[i][0])))
    return tuple(a*(1-t)+b*t for a,b in zip(seq[i][1:],seq[i+1][1:]))
# Real face in rig coordinates. Forehead > zygomatic arch > wasted lower cheek > jaw.
# Defined separate left/right cheeks and brow tilt; the worn left side smiles higher.
rings=[(.702,.008,.024,-.230),(.711,.035,.038,-.227),(.721,.048,.045,-.221),(.735,.056,.049,-.220),
(.748,.058,.052,-.217),(.758,.060,.055,-.214),(.769,.060,.058,-.210),(.780,.066,.059,-.208),
(.793,.073,.064,-.206),(.805,.073,.066,-.205),(.815,.072,.064,-.201),(.828,.074,.066,-.198),
(.839,.073,.069,-.195),(.851,.073,.068,-.190),(.868,.068,.063,-.186),(.882,.055,.052,-.181),
(.892,.039,.037,-.178),(.899,.008,.013,-.179)]
def G(v,s):return exp(-min(60,(v/s)**2))
def eyey(x):return .813+(.22 if x<0 else .19)*(abs(x)-.033)
def lipy(x):return .750+.0018*(abs(x)/.036)**1.5+(.004 if x<0 else -.003)*(abs(x)/.046)
def surface(x,y,front=True):
    w,d,cz=interp(rings,y);t=min(1.,abs(x)/w);c=sqrt(max(0,1-t*t));a=abs(x)
    if not front:return cz+d*c
    # Brow ridges project over two recessed orbital bowls. Fold between cheek
    # and snout, deep hollow below cheek arch and a narrow protruding maxilla.
    elev= .015*G(a-.035,.021)*G(y-eyey(x)-.013,.009)
    elev-=.014*G(a-.034,.019)*G(y-eyey(x),.008)
    elev+=.012*G(a-.047,.020)*G(y-(.785+.20*(a-.04)),.0095)
    elev-=.012*G(a-.049,.014)*G(y-.767,.012)
    elev+=.020*G(x,.009)*G(y-.803,.028)+.013*G(x,.014)*G(y-.781,.012)
    elev+=.006*G(a-.012,.009)*G(y-.758,.016)
    elev-=.009*G(a-(.015+(.785-y)*.45),.004)*G(y-.769,.021)
    elev-=.005*G(y-lipy(x),.005)*G(a,.041)
    elev+=.009*G(x,.023)*G(y-.724,.012)-.004*G(x,.020)*G(y-.737,.004)
    elev+=.003*G(x+.022,.010)*G(y-.833,.009)
    return cz-d*c-c**.55*elev
# shape using enough face rows for topological eye + mouth bounds, reduced back panels
ys=sorted(set([r[0] for r in rings]+[.744,.753,.760,.773,.784,.800,.810,.818,.822,.833]))
ang=[-pi+i*pi/7 for i in range(7)]+[-pi/2+i*pi/24 for i in range(25)]+[pi/2+i*pi/14 for i in range(1,7)]
ang=sorted(set(round(a,6) for a in ang)) # no duplicate polar seam
p=[];f=[];N=len(ang)
for y in ys:
    w,d,cz=interp(rings,y)
    for a in ang:
        x=w*sin(a);z=surface(x,y,cos(a)>=0);p.append((x,y,z))
for j in range(len(ys)-1):
    for k in range(N):
        a=j*N+k;b=j*N+(k+1)%N;f.append((a,b,b+N,a+N))
f.extend([tuple(reversed(range(N))),tuple(range((len(ys)-1)*N,len(ys)*N))])
ob=objmesh('Withered continuous craniofacial planes',p,f,'flesh',(.58,.536,.463),'body/1');recalc(ob);simplify(ob,1040)
# Deliberate large-value surfaces: deep almond sockets, iris, fold raised above each lid.
# All offsets below follow actual face z; no jewellery hovering above the skin.
def patch(name,rows,style,col):
    p=[v for row in rows for v in row];N=len(rows[0]);f=[(j*N+i,j*N+i+1,(j+1)*N+i+1,(j+1)*N+i) for j in range(len(rows)-1) for i in range(N-1)]
    return objmesh(name,p,f,style,col,'body/1')
def crease(name,xy,r,col,style='flesh',off=.0007,n=7):
    return strand(name,[(x,y,surface(x,y)-off) for x,y in xy],r,style,col,'body/1',n)
bone=(.65,.591,.488);blood=(.298,.162,.133);eye_dark=(.071,.058,.052)
for s in [-1,1]:
    def eye_curve(t):
        x=s*(.0318+.0205*t);y=eyey(x);return x,y
    # Cavity dark around wet sclera, dark at corners. Two coaxial lenticular
    # inlays are low and raked rather than floating UV-sphere eyes.
    def almond(name,width,height,depth,col):
        ts=[-1,-.82,-.53,0,.54,.82,1]
        rows=[]
        for q in (-1,0,1):
            row=[]
            for t in ts:
                x,y=eye_curve(t*width);h=(max(0,1-t*t)**.66)*height
                yy=y+q*h
                row.append((x,yy,surface(x,yy)-depth*(.72+.28*(1-q*q)*(1-t*t))))
            rows.append(row)
        patch(name,rows,'ink',col)
    almond('Sunken almond orbit',1.08,.0074,.0016,(.175,.145,.119))
    almond('Dusty sclera under lowered lid',.91,.0043,.0035,(.63,.628,.542))
    # creased, attached lids; folded brow tissue and jaw.
    ts=[-.98,-.65,-.22,.23,.69,.97]
    for top in [-1,1]:
        xy=[(eye_curve(t)[0],eye_curve(t)[1]+top*.0058*(1-t*t)**.70) for t in ts]
        crease('Folded upper lid' if top>0 else 'Ash lower eyelid',xy,[.001,.0024,.0032,.0030,.0020,.0007],bone if top>0 else (.39,.27,.22),'flesh',.0039,6)
    xy=[(s*x,y) for x,y in [(.008,.818),(.017,.821),(.032,.830),(.050,.836),(.063,.831)]]
    crease('Oblique supraorbital torus',xy,[.002,.0049,.0054,.004,.0013],bone,off=.0007)
    xy=[(s*x,y) for x,y in [(.019,.797),(.028,.792),(.043,.793),(.057,.799),(.065,.804)]]
    crease('Zygomatic arch',xy,[.0008,.003,.004,.003,.001],(.61,.424,.315),off=.0005)
    crease('Thin nasal fold',[(s*.014,.780),(s*.019,.775),(s*.023,.765),(s*.033,.759)],[.0015,.0029,.0023,.001],(.49,.328,.241))
    crease('Ragged jaw tendon',[(s*.051,.767),(s*.051,.755),(s*.047,.737),(s*.032,.722)],[.001,.0035,.004,.001],(.526,.39,.286))
# Hooked broken bridge with actual stepped lower face, two fleshy nasal wings, dark nostrils.
tube('Bent cartilage of nose',[(.000,.823,-.285),(-.001,.811,-.294),(-.003,.797,-.302),(-.003,.784,-.310),(-.002,.780,-.305),(.000,.777,-.293)],[(.004,.003),(.005,.004),(.0065,.006),(.0095,.008),(.008,.007),(.004,.003)],'flesh',bone,'body/1',10)
for s in [-1,1]:
    uv_ell('Attached nose wing',(s*.0095,.779,-.292),(.0074,.0051,.008),'flesh',(.569,.394,.300),'body/1',8,5)
    uv_ell('Recessed nostril',(s*.0092,.7778,-.299),(.0038,.0017,.0018),'ink',(.105,.066,.052),'body/1',7,4)
# Mouth is a dark hollow with separate lifted corner and pale tooth edges.
# Surface darkening alone is insufficient at ordinary inspection zoom.
ts=[-1,-.84,-.63,-.43,-.22,0,.22,.46,.66,.84,1]
def mouth_xyz(t,q):
    x=.036*t;y=lipy(x);h=.0057*(1-abs(t)**1.6)**.72*(1.12-.10*t)
    yy=y+q*h;return x,yy,surface(x,yy)-.0058
rows=[[mouth_xyz(t,q) for t in ts] for q in (-1,0,1)]
patch('Half open asymmetrical snarl',rows,'ink',(.102,.063,.056))
for q in [1,-1]:
    path=[tuple(Vector(mouth_xyz(t,q))+Vector((0,0,-.0012))) for t in ts]
    rad=[.0005+.00165*(1-abs(t)**1.6) for t in ts]
    strand('Scabbed lip rim',path,rad,'flesh',(.42,.257,.206) if q>0 else (.54,.337,.269),'body/1',6)
for i,t in enumerate([-.72,-.50,-.28,-.05,.17,.39,.66]):
    x,y,z=mouth_xyz(t,1)
    w=.0026 if abs(t)>.6 else .0036
    q=1-(.0070 if abs(t)>.6 else .0050)/max(.002,y-lipy(x))
    ex,ey,ez=mouth_xyz(t,max(-.7,q))
    # six-sided incisor wedge, not uniform row of cartoon fangs
    pts=[(x-w,y+.001,z-.002),(x+w,y,z-.002),(x+w*.74,ey,ez-.002),(x-w*.72,ey-.0007,ez-.002),(x-w,y+.001,z+.0017),(x+w,y,z+.0017)]
    objmesh('Chipped ivory tooth',pts,[(0,1,2,3),(4,5,1,0),(3,2,5,4),(0,3,4),(1,5,2)],'bone',(.72,.66,.507),'body/1')
# One forked scar with paired muted ridge and seam, not a graphic stripe.
for s in [1]:
    xy=[(.017,.862),(.025,.852),(.031,.847),(.030,.838),(.036,.834)]
    crease('Healed oblique wound',xy,[.0006,.002,.0016,.0019,.0006],(.367,.215,.180),'ink',.001)
# cowl front opening is a complete shaped bevel, not a ball on skull.
def hoodpoint(a,t):
    # Lathe around face opening (0=top). Brow open to camera and window tilts
    # rearward on its dark side. Centre of cloth moves from brow towards spine.
    ca=cos(a);sa=sin(a);fore=max(ca,0);back=max(-ca,0)
    base_x=(.072+.008*fore+.012*back)*sa
    yy=.803+.089*ca +.005*sin(2*a+.5)
    zz=-.244-.018*fore+.014*back+.017*abs(sa)
    dome=sin(pi*t)**.8
    rr=1-.78*t**2.5
    fold=.0038*cos(9*a+3*t)+.0023*cos(15*a-.75*t)
    x=base_x*rr+sa*(.014*dome+fold)+.004*t
    y=yy*(1-t)+(.779+.022*ca)*t+(.068*fore-.029*back)*dome+fold*.75*ca
    z=zz*(1-t)+(-.095+.012*back)*t+(.009*back+.003*sin(4*a))*dome
    return (x,y,z)
rows=[[hoodpoint(2*pi*k/32,t) for k in range(33)] for t in [0,.072,.22,.44,.69,.87,1]]
patch('Deep soot linen hood with open brow',rows,'cloth',(.269,.269,.245))
path=[hoodpoint(2*pi*k/36,0) for k in range(37)]
strand('Turned russet hood selvedge',path,[.0038+.0007*cos(k*1.1) for k in range(37)],'cloth',(.414,.345,.258),'body/1',5)
# shoulder mantle and half-tunic (separate real edges, varied folds and rents)
def mantle(a,t):
    s,c=sin(a),cos(a)
    hem=.58+.055*s-.035*max(c,0)+.032*sin(3*a+.3)+.014*cos(9*a)
    hem-=.027*max(0,cos(5*a+.5))**8
    y=.738*(1-t)+hem*t
    r=.055+.114*(sin(t*pi*.56)**.82)
    # values follow the hunched chest and scapulae; fuller wool at the shoulder ridge
    z0=-.147+.126*t;d=.059+.039*sin(pi*t*.67)
    fold=.010*(.18+t)*sin(9*a-2*t+1.8*sin(2*a))+.003*sin(17*a)
    rw,rd,zc=interp([(.49,.09,.07,.085),(.53,.079,.062,.04),(.57,.104,.074,.006),(.61,.138,.09,-.041),(.65,.152,.096,-.077),(.683,.15,.09,-.102),(.718,.102,.071,-.142),(.744,.06,.055,-.17)],y)
    return ((rw+.013+.008*sin(pi*t)+fold)*s,y,zc-(rd+.021+fold)*c)
angs=[.43+(2*pi-.69)*k/34 for k in range(35)]
patch('Split cross shoulder storm mantle',[[mantle(a,t) for a in angs] for t in [0,.09,.28,.48,.68,.85,1]],'cloth',(.363,.304,.227))
strand('Folded torn cape hem',[mantle(a,1) for a in angs],[.0018+.00085*(1+sin(a*15)) for a in angs],'cloth',(.434,.368,.274),'body/1',4)
for i in [3,6,9,16,19,24,29]:
    a=angs[i];x,y,z=mantle(a,1)
    patch('Warp threads on tear',[[(x-.0016,y,z),(x+.0024,y+.002,z)],[(x+.0006,y-.009-i%4*.002,z+.002),(x+.0016,y-.013-i%5*.002,z+.002)]],'cloth',(.482,.407,.295))
def sk(a,t):
    s,c=sin(a),cos(a);fold=.0077*cos(9*a+1.1*t)+.0031*sin(17*a)
    return ((.099+.026*t+fold)*s,.486-(.117+.042*max(-s,0)+.031*sin(3*a+.2)+.012*sin(9*a))*t,.113+.025*t-(.084+.023*t+fold)*c)
A=[-.27+(2*pi-.46)*k/27 for k in range(28)]
patch('Layered ragged waistcoat tails',[[sk(a,t) for a in A] for t in [0,.16,.53,.80,1]],'cloth',(.286,.230,.187))
for yoff in (0,.014):
    path=[(sin(a)*.098,.486+yoff+.004*sin(a*2),.098-.084*cos(a)) for a in [k*2*pi/24 for k in range(25)]]
    strand('Soot leather waist cinch',path,[.005]*25,'leather',(.334,.242,.162),'body/1',5)
# tendon under head links jaw to clavicles, with one broken split collar.
for s in (-1,1):
    strand('Sternocleidomastoid',[(s*.043,.741,-.210),(s*.043,.729,-.190),(s*.026,.704,-.174),(s*.009,.690,-.164)],[.009,.008,.006,.003],'flesh',(.492,.383,.287),'body/1',7)
# Retain the proven limb envelopes, replace tint and add fitted layered wrappings.
# Tail is no longer an animal tail: existing motion anchor carries two soft frayed
# cloth streamers swept back, with shaped edges rather than a rod.
def streamer(name,xbase,zoff,length,col):
    pts=[];f=[];N=11;M=8
    for j in range(N):
        t=j/(N-1)
        xx=xbase+(.018 if xbase>0 else -.019)*sin(pi*t)+.010*t
        yy=.009-.17*t+.075*sin(pi*t);zz=zoff+length*t
        width=.025*(1-t)**.60+.003
        for k in range(M):
            a=2*pi*k/M;pts.append((xx+width*cos(a),yy+.009*sin(a)*(1-.8*t),zz+.009*cos(a)*sin(pi*t)))
    for j in range(N-1):
        for i in range(M):
            a=j*M+i;b=j*M+(i+1)%M;f.append((a,b,b+M,a+M))
    return objmesh(name,pts,f,'cloth',col,'tail/1')
streamer('Trailing waist binding A',-.012,0,.34,WRAP)
streamer('Trailing waist binding B',.011,.008,.28,LINEN)
# Thin long arms with narrow entheses, palms and fingers. Bone anchors stay
# exactly assigned by the existing processional view; no collision changes.
for s in (-1,1):
    g='arm/%d'%s
    tube('Taut upper arm and forearm',[(0,0,0),(s*.020,-.033,.022),(s*.040,-.093,.040),(s*.055,-.157,.054),(s*.072,-.196,.024),(s*.087,-.256,-.035),(s*.096,-.321,-.084),(s*.098,-.348,-.119)],[(.030,.034),(.040,.043),(.036,.039),(.025,.027),(.024,.024),(.019,.022),(.014,.017),(.016,.014)],'skin',SKIN,g,14,.075)
    strand('Visible extensor tendon',[(s*.053,-.159,.057),(s*.067,-.212,.022),(s*.084,-.271,-.026),(s*.092,-.325,-.086)],[.006,.008,.006,.0025],'skin',RIDGE,g,8)
    tube('Tattered upper arm wrap',[(s*.022,-.055,.019),(s*.035,-.086,.034),(s*.045,-.126,.045),(s*.054,-.157,.052)],[(.033,.035),(.036,.039),(.032,.034),(.027,.029)],'cloth',(.257,.268,.252),g,12,.21)
    # Wrist binding breaks a pure black silhouette, no glowing hand.
    tube('Wrist binding',[(s*.091,-.310,-.075),(s*.095,-.327,-.089),(s*.098,-.345,-.116)],[(.016,.020),(.020,.021),(.016,.016)],'cloth',WRAP,g,12,.12)
    tube('Narrow palm',[(s*.098,-.340,-.111),(s*.100,-.358,-.137),(s*.098,-.376,-.157)],[(.014,.014),(.020,.015),(.017,.010)],'skin',SKIN,g,10,.04)
    for j in range(4):
        x=s*(.084+.009*j);l=.017*sin(pi*(j+1)/5)
        strand('Ash-black finger',[(x,-.367,-.150),(x+s*.004,-.386-l*.3,-.174),(x+s*.005,-.405-l,-.191),(x+s*.004,-.411-l,-.204)],[.0047,.0042,.0033,.0021],'skin',RIDGE,g,7)
    strand('Thumb',[(s*.078,-.353,-.129),(s*.070,-.369,-.143),(s*.072,-.387,-.157),(s*.081,-.388,-.169)],[.007,.005,.004,.002],'skin',SKIN,g,7)
    for lower in (False,True):
        g=('lower' if lower else 'upper')+'/%d'%s
        if not lower:
            tube('Lean thigh',[(0,0,0),(s*.006,-.145,.002),(s*.008,-.35,.007),(s*.005,-.58,.005),(0,-.8,0),(0,-1,0)],[(.035,.035),(.049,.053),(.050,.053),(.036,.040),(.027,.029),(.028,.030)],'skin',SKIN,g,12,.09)
            strand('Thigh fascia',[(s*.016,-.11,.023),(s*.023,-.32,.032),(s*.018,-.63,.018),(s*.006,-.91,.006)],[.009,.013,.008,.003],'skin',RIDGE,g,7)
        else:
            tube('Tapered lower leg',[(0,0,0),(s*.002,-.13,.013),(s*.004,-.31,.024),(s*.002,-.59,.010),(0,-.81,.004),(0,-1,0)],[(.028,.030),(.032,.034),(.030,.035),(.019,.023),(.015,.017),(.018,.019)],'skin',SKIN,g,12,.075)
            strand('Achilles',[(0,-.16,.031),(s*.002,-.40,.035),(0,-.65,.021),(0,-.94,.014)],[.007,.008,.005,.002],'skin',RIDGE,g,7)
            # A tied band at the bottom reads as worn cloth, covering the narrow shank.
            tube('Shank wrap',[(0,-.71,.003),(0,-.78,.004),(0,-.88,.003),(0,-.96,.002)],[(.018,.021),(.022,.023),(.021,.022),(.020,.020)],'cloth',WRAP,g,10,.13)
# Narrow split leather footwrap, anatomically heel/toe and contact plane y>=0.
tube('Grounded split foot',[(0,.016,.047),(0,.031,.029),(0,.034,.007),(0,.028,-.021),(0,.022,-.067),(0,.013,-.106),(0,.011,-.120)],[(.018,.015),(.025,.027),(.030,.030),(.032,.025),(.032,.019),(.027,.011),(.015,.008)],'leather',LEATHER,'foot/1',12,.06)
for j in range(3):
    zz=-.004-j*.025
    strand('Frayed footwrap',[(-.023,.040,zz+.010),(-.010,.061-.006*j,zz),(.012,.061-.006*j,zz-.002),(.024,.037,zz-.011)],[.004,.0035,.0035,.003],'cloth',WRAP,'foot/1',7)


for s in (-1,1):
    grp='arm/%d'%s
    # garment shoulder/sleeve transition covers arm pivot; asymmetrical wrap.
    tube('Torn cap sleeve',[(0,.023,.002),(s*.006,-.007,.010),(s*.021,-.044,.022),(s*.036,-.104,.038)],[(.019,.021),(.042,.044),(.045,.047),(.036,.037)],'cloth',(.352,.302,.232),'arm/%d'%s,12,.19)
    for i in range(2 if s>0 else 4):
        t=i/5
        tube('Crossbound forearm linen',[(s*(.070+.023*t),-.20-.10*t,.019-.091*t),(s*(.074+.023*t),-.214-.10*t,.007-.091*t)],[(.026-.008*t,.029-.008*t),(.025-.008*t,.028-.008*t)],'cloth',(.398+.025*(i%2),.325,.237),grp,10,.16)
    # Real narrow knee cap and stretched knee tendons, not exposed disconnected marbles.
    uv_ell('Patellar front',(.001,-.07,-.018),(.021,.148,.019),'skin',(.453,.39,.31),'lower/%d'%s,9,5)
def color_at(p,col,style,n):
    x,y,z=p;v=Vector(p)
    low=noise.noise(v*18+Vector((7,1,1)),noise_basis='PERLIN_ORIGINAL')
    med=noise.noise(v*77+Vector((3,4,0)),noise_basis='PERLIN_ORIGINAL')
    val=.97+.18*low+.14*med+.055*max(0,n[1])
    if style=='flesh':
        if .705<y<.901 and z<-.22:
            a=abs(x);sunken=G(y-eyey(x),.012)*G(a-.035,.022)
            burn=.28*G(x+.047,.028)*G(y-.762,.030)
            return tuple(max(.018,min(.95,c*val*(1-.37*sunken-burn)*(1+(.09 if i==0 else -.10)*burn))) for i,c in enumerate(col))
    if style=='cloth':val+=.10*max(0,-n[1])+.05*sin(315*x+11*z)*sin(280*y+18*z)
    if style=='flesh':col=(col[0]*.97,col[1]*1.04,col[2]*1.08)
    if style=='ink':val=.97+.06*med
    return tuple(max(.014,min(.93,c*val)) for c in col)
# Per-group budgets guarantee total shared library <=20k on #96 (non-Fast 12994).
# Favor face, hand silhouettes and readable lip/eye edges over invisible cloth backs.
for key,objects in parts.items():
    for o in objects:
        nm=o.name
        if key.startswith(('arm/','lower/','upper/')) and ('finger' not in nm and 'Thumb' not in nm):simplify(o,int(max(14,sum(len(p.vertices)-2 for p in o.data.polygons)*.65)))
        if nm.startswith(('Trailing waist','Grounded split','Frayed footwrap','Pelvic tendon','Fitted','Folded torn cape','Turned russet','Soot leather waist')):simplify(o,int(max(12,sum(len(p.vertices)-2 for p in o.data.polygons)*.62)))
        if nm.startswith(('Deep soot','Split cross','Layered ragged','Emaciated ash walker')):simplify(o,int(max(20,sum(len(p.vertices)-2 for p in o.data.polygons)*.70)))
        if nm.startswith(('Folded torn cape hem','Turned russet','Soot leather waist','Healed oblique','Scabbed lip rim','Clavicular ridge','Subcutaneous rib','Ash-black finger','Emaciated ash walker')):simplify(o,int(max(14,sum(len(p.vertices)-2 for p in o.data.polygons)*.59)))
data={}
for key,objects in parts.items():
    row={'p':[],'n':[],'c':[],'idx':[]}
    for o in objects:
        recalc(o);m=o.data;m.calc_loop_triangles();base=len(row['p']);col=tuple(o['rgb']);style=o['style']
        ca=m.color_attributes.new(name='GamePigment',type='BYTE_COLOR',domain='POINT')
        for v in m.vertices:
            p=gd(v.co);n=gd(v.normal.normalized())
            if Vector(n).length<.98:n=(0,1,0)
            c=color_at(p,col,style,n)
            row['p'].append(p);row['n'].append(n);row['c'].append(c);ca.data[v.index].color_srgb=(*c,1)
        for t in m.loop_triangles:row['idx'].extend([base+t.vertices[0],base+t.vertices[2],base+t.vertices[1]])
        o.name=key+' · '+o.name
    data['slim/'+key]=row
    print('MESH',key,len(row['idx'])//3,flush=True)
with open(OUT+'/fast_meshes.json','w') as f:json.dump(data,f,separators=(',',':'))
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/fast_sculpt.blend')
print('TOTAL',sum(len(row['idx'])//3 for row in data.values()),flush=True)
