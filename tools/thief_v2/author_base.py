"""Original Tiny Demon: anatomically grounded crouching grave-thief.
Blender 4.3.2 background. Existing arm, tail and leg pivots preserved.
The mesh dimensions are in the original normalized processional rig space.
"""
import bpy,json,math,random,sys,os
from mathutils import Vector,noise
from math import sin,cos,pi,sqrt,exp
OUT=sys.argv[sys.argv.index('--')+1];os.makedirs(OUT,exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
parts={}
random.seed(1409)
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
# Dry umber/olive hide, sinew, worn horn. No blood, plastic specular or candy color.
HIDE=(.285,.211,.174); RIDGE=(.36,.274,.211); SHADE=(.18,.136,.115); BONE=(.40,.330,.247); HORN=(.24,.21,.176); PALM=(.225,.17,.137)
g='body/1'
# Curved trunk, shoulder blades higher than the head, taper at the loaded waist.
tube('Bent torso',[(0,.396,.145),(-.009,.435,.130),(-.012,.480,.11),(-.007,.523,.065),(0,.569,.015),(.003,.612,-.036),(.005,.662,-.073),(0,.706,-.117),(0,.732,-.147)],
    [(.066,.065),(.112,.090),(.086,.069),(.080,.074),(.116,.090),(.146,.115),(.165,.120),(.111,.092),(.061,.055)],'hide',HIDE,g,24,.065)
# Broad restrained scapulae flow into arms; separate oval forms sculpted as muscle, not toys.
for s in [-1,1]:
    tube('Scapular ridge',[(s*.037,.527,.105),(s*.070,.589,.093),(s*.100,.641,.045),(s*.142,.688,-.025),(s*.124,.702,-.067)],
        [(.012,.017),(.036,.024),(.043,.024),(.046,.030),(.017,.014)],'sinew',RIDGE,g,10,.08)
    tube('Rib panel',[(s*.030,.525,-.001),(s*.067,.543,-.055),(s*.095,.583,-.109),(s*.113,.629,-.154),(s*.088,.659,-.171)],
        [(.012,.010),(.038,.018),(.047,.021),(.044,.023),(.012,.012)],'hide',HIDE,g,10,.08)
    # Visible lower ribs only: no skeleton costume.
    for j in range(3):
        y=.540+j*.034
        strand('Subtle rib',[(s*.042,y+.004,-.055),(s*.073,y+.007,-.080),(s*.093+j*.006,y+.031,-.084)],[.005,.009,.003],'sinew',RIDGE,g,7)
    # Pelvic landmarks and tendon across flank.
    tube('Iliac landmark',[(s*.037,.421,.152),(s*.079,.431,.113),(s*.102,.471,.108),(s*.071,.494,.081)],[(.010,.010),(.028,.017),(.024,.014),(.006,.006)],'sinew',RIDGE,g,8,.08)
# Segmented dorsal tendons under skin. A few short recurved dorsal crests, not decorative spikes.
for j in range(5):
    u=j/4; y=.45+.21*u;z=.204-.136*u
    strand('Spine ridge',[(0,y-.024,z-.003),(0,y,z+.014),(0,y+.021,z+.006)],[.009,.014,.006],'sinew',RIDGE,g,8)
# Head sculpt in local model units; flattened frontal bone, recess temples, forward chin,
# very short upturned nose. Neck sits ahead and below shoulder line.
head=[]
def el(name,c,r,n=20,m=14):
    return uv_ell(name,c,r,'hide',HIDE,None,n,m)
head.append(el('Compact cranial vault',(0,.755,-.190),(.088,.071,.104)))
head.append(el('Lean maxilla',(0,.721,-.259),(.060,.040,.060)))
head.append(el('Mandible',(-.005,.689,-.249),(.049,.024,.061)))
for s in [-1,1]:
    head.append(tube('Narrow brow arch',[(s*.011,.768,-.271),(s*.036,.784,-.262),(s*.066,.780,-.235),(s*.081,.759,-.201)],[(.010,.010),(.014,.012),(.011,.013),(.008,.010)],'hide',HIDE,None,10,.04))
    head.append(tube('Zygomatic arch',[(s*.041,.725,-.285),(s*.068,.728,-.255),(s*.080,.737,-.205),(s*.065,.749,-.172)],[(.013,.013),(.016,.017),(.009,.011),(.009,.009)],'hide',HIDE,None,10))
head.append(tube('Flat nasal bridge',[(0,.760,-.274),(0,.740,-.288),(0,.723,-.303)],[(.014,.011),(.016,.014),(.021,.012)],'hide',HIDE,None,12))
for o in head:recalc(o)
sk=join(head);sk.name='Theft demon cranial sculpt'
rm=sk.modifiers.new('Organic sculpt union','REMESH');rm.mode='VOXEL';rm.voxel_size=.0035;rm.use_smooth_shade=True;apply(sk,rm)
sm=sk.modifiers.new('Contour smoothing','SMOOTH');sm.factor=.65;sm.iterations=4;apply(sk,sm)
for s in [-1,1]:
    cut(sk,el('Recessed orbit',(s*.045,.754,-.270),(.027,.017,.043),16,12))
    cut(sk,el('Temporal hollow',(s*.084,.749,-.201),(.027,.022,.041),16,12))
    cut(sk,el('Nasal vent',(s*.012,.725,-.310),(.008,.007,.018),12,8))
# Narrow mouth seam under short nose, asymmetry and anatomical recess in cheeks.
cut(sk,el('Mouth recess',(0,.708,-.302),(.043,.0075,.024),16,8))
for v in sk.data.vertices:
    p=Vector(gd(v.co));nn=Vector(gd(v.normal))
    p+=nn*(.0009*noise.noise(p*120,noise_basis='PERLIN_ORIGINAL')+.0006*noise.noise(p*230,noise_basis='PERLIN_ORIGINAL'))
    p.x+=.0015*sin(20*p.y)
    v.co=bl(p)
simplify(sk,1030);recalc(sk);sk['style']='face';sk['rgb']=HIDE;parts.setdefault(g,[]).append(sk)
# Narrow cheek and jaw ridges, small worn canine, cheek creases, no animated grin.
for s in [-1,1]:
    strand('Mandibular edge',[(s*.018,.686,-.292),(s*.042,.697,-.263),(s*.054,.705,-.220),(s*.058,.722,-.192)],[.004,.008,.009,.003],'sinew',RIDGE,g,8)
    strand('Short canine',[(s*.027,.713,-.296),(s*.030,.703,-.302),(s*.033,.699,-.297)],[.0045,.0031,.0006],'horn',BONE,g,7)
    # Slender backward goatlike horns pressed along neck silhouette; different length
    # and bend on each side so this is not a two-cone plush toy.
    q=1 if s>0 else .86
    tube('Swept cranial horn',[(s*.057,.790,-.154),(s*.076,.824,-.118),(s*.096,.834,-.070),(s*.121*q,.820,-.008),(s*.130*q,.786,.027),(s*.115*q,.771,.055)],
        [(.021,.020),(.023,.018),(.019,.015),(.012,.011),(.006,.006),(.0015,.0015)],'horn',HORN,g,11,.16)
    # Split tapered cheek membranes like a nocturnal scavenger, no big round ears.
    tube('Short cartilage fin',[(s*.071,.752,-.179),(s*.091,.748,-.145),(s*.114,.739,-.111),(s*.111,.726,-.082)],[(.020,.012),(.024,.010),(.015,.006),(.001,.001)],'hide',SHADE,g,8,.07)
# Slender prehensile tail follows existing yaw inertia; asymmetry is mesh shape, not AI.
tube('Counterbalance tail',[(0,0,0),(.005,-.033,.067),(.017,-.068,.143),(.035,-.106,.215),(.056,-.124,.288),(.091,-.117,.343),(.133,-.088,.390),(.162,-.048,.418),(.162,-.008,.437)],
    [(.038,.033),(.038,.032),(.032,.030),(.026,.023),(.020,.018),(.016,.014),(.012,.010),(.007,.006),(.0015,.0015)],'hide',HIDE,'tail/1',12,.12)
# Long, wiry arms with angled elbow and separated muscle landmarks.
for s in [-1,1]:
    g='arm/%d'%s
    tube('Wiry forelimb',[(0,0,0),(s*.020,-.038,.017),(s*.047,-.100,.034),(s*.056,-.155,.044),(s*.074,-.193,.024),(s*.091,-.259,-.036),(s*.095,-.313,-.080),(s*.097,-.338,-.115)],
        [(.030,.033),(.045,.044),(.044,.043),(.029,.031),(.027,.029),(.020,.023),(.016,.018),(.017,.015)],'hide',HIDE,g,14,.085)
    strand('Forearm tendon',[(s*.059,-.174,.054),(s*.075,-.223,.022),(s*.086,-.270,-.018),(s*.095,-.319,-.078)],[.007,.009,.007,.003],'sinew',RIDGE,g,8)
    tube('Narrow grasping palm',[(s*.095,-.328,-.102),(s*.098,-.348,-.124),(s*.097,-.368,-.149)],[(.015,.013),(.027,.017),(.023,.010)],'hide',PALM,g,10,.08)
    # Three hooked elongated fingers and opposed thumb. Curved bones articulate the grip
    # silhouette without changing parent arm animation or any grab math.
    for j in range(3):
        x=s*(.078+.018*j);y=-.358-.003*(1-j)**2
        path=[(x,y,-.149),(x+s*.008,y-.025,-.174),(x+s*.010,y-.043,-.195),(x+s*.006,y-.046,-.216)]
        strand('Grasping digit',path,[.0075,.007,.005,.004],'hide',HIDE,g,8)
        strand('Hooked claw',[path[-1],(x+s*.005,y-.047,-.231),(x+s*.004,y-.036,-.236)],[.004,.0033,.0009],'horn',BONE,g,7)
    strand('Opposing thumb',[(s*.073,-.348,-.122),(s*.058,-.369,-.143),(s*.055,-.387,-.164),(s*.061,-.388,-.181)],[.009,.0075,.005,.0015],'hide',HIDE,g,8)
    for lower in (False,True):
        g=('lower' if lower else 'upper')+'/%d'%s
        if not lower:
            tube('Loaded thigh',[(0,0,0),(s*.008,-.15,-.002),(s*.008,-.35,.005),(s*.004,-.58,.005),(0,-.8,0),(0,-1,0)],[(.039,.044),(.065,.065),(.067,.065),(.050,.045),(.032,.034),(.026,.029)],'hide',HIDE,g,12,.06)
            strand('Lateral thigh tendon',[(s*.026,-.10,.026),(s*.034,-.30,.041),(s*.026,-.61,.024),(s*.008,-.90,.006)],[.012,.016,.010,.004],'sinew',RIDGE,g,8)
        else:
            tube('Long lower limb',[(0,0,0),(s*.001,-.15,.016),(s*.004,-.32,.023),(s*.002,-.57,.013),(0,-.81,.006),(0,-1,0)],[(.028,.028),(.033,.039),(.034,.040),(.022,.026),(.017,.020),(.020,.021)],'hide',HIDE,g,12,.09)
            strand('Achilles',[(0,-.16,.037),(s*.003,-.39,.041),(0,-.65,.025),(0,-.94,.013)],[.008,.009,.006,.003],'sinew',RIDGE,g,8)
# Small narrow digitigrade feet with low nonpenetrating pads; keep y=0 local
# floor anchor and exact parent IK.
tube('Hock and midfoot',[(0,.020,.030),(0,.038,.020),(0,.041,-.005),(0,.027,-.035),(0,.022,-.071)],[(.018,.015),(.030,.030),(.033,.032),(.037,.022),(.028,.015)],'hide',PALM,'foot/1',12,.09)
for j in range(3):
    x=(j-1)*.025
    strand('Planted toe',[(x,.031,-.037),(x*1.14,.026,-.065),(x*1.2,.018,-.095),(x*1.23,.013,-.106)],[.012,.011,.008,.006],'hide',HIDE,'foot/1',8)
    strand('Worn talon',[(x*1.23,.013,-.106),(x*1.25,.019,-.118),(x*1.24,.008,-.129)],[.006,.004,.0015],'horn',BONE,'foot/1',7)

def color_at(p,col,style,n):
    x,y,z=p;v=Vector(p)
    low=noise.noise(v*13+Vector((3,1,1)),noise_basis='PERLIN_ORIGINAL')
    med=noise.noise(v*58+Vector((4,3,7)),noise_basis='PERLIN_ORIGINAL')
    fine=noise.noise(v*142+Vector((1,5,7)),noise_basis='PERLIN_ORIGINAL')
    val=.91+.24*low+.13*med+.07*fine+.065*n[1]
    if style=='face':
        if .725<y<.779 and .019<abs(x)<.071 and -.268<z<-.204:val*=.48
        if .696<y<.717 and -.312<z<-.270:val*=.68
    if style=='horn':
        val*=.92+.10*sin(230*y+70*z)+.045*sin(620*y-50*x)
    return tuple(max(.01,min(.9,c*val)) for c in col)
# Keep the existing shared MeshLibrary's 20k budget. Trim scalp, softened ridges,
# and secondary superficial forms if needed; preserve silhouette and joint pivots.
for key,objects in parts.items():
    for o in objects:
        count=sum(len(p.vertices)-2 for p in o.data.polygons)
        if o.name.startswith('Bent torso'):simplify(o,int(count*.82))
        elif o.name.startswith('Rib panel') or o.name.startswith('Iliac landmark'):simplify(o,int(count*.64))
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
            row['p'].append(p);row['n'].append(n);row['c'].append(c);ca.data[v.index].color_srgb=(*c,1.)
        for t in m.loop_triangles:row['idx'].extend([base+t.vertices[0],base+t.vertices[2],base+t.vertices[1]])
        o.name=key+' · '+o.name
    data['imp/'+key]=row
    print('MESH',key,len(row['idx'])//3,flush=True)
with open(OUT+'/tiny_meshes.json','w') as f:json.dump(data,f,separators=(',',':'))
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/tiny_sculpt.blend')
print('TOTAL',sum(len(o['idx'])//3 for o in data.values()),flush=True)
