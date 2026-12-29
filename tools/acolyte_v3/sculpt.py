"""Original, deterministic skeletal acolyte asset for PURRITUAL.
Only the skeleton-cultist presentation geometry. Units in existing rig space.
Run with Blender 4.3: blender -b -t 6 --python sculpt.py -- /output_dir.
"""
import bpy, math, sys, json, os, random
from mathutils import Vector
from mathutils import noise
from math import sin, cos, pi, sqrt, exp
OUT=sys.argv[sys.argv.index('--')+1]
os.makedirs(OUT,exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
parts={}
B=(.42,.385,.31); IV=(.55,.50,.40); CLOTH=(.155,.145,.131); WRAP=(.23,.200,.150); LEATHER=(.18,.155,.125); METAL=(.27,.232,.16); WOOD=(.24,.185,.126)
random.seed(8711)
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
def A(p):
    # Local anatomical coordinates, 1 unit = .074 rig units. Adult cranial vault ~.15m wide.
    return (.071*p[0],.856+.074*p[1],-.071+.076*p[2])
def skull_part(name,c,r):
    # temporary large sculpt geometry: operate in anatomical coordinate-space before reducing
    return uv_ell(name,c,r,'bone',IV,n=24,m=18)
def bone_sweep(name,path,w,n=12):
    return tube(name,path,w,'bone',IV,n=n,rough=.06)
head=[]
# Neurocranium: broad behind, steep frontal plane, cranial vault recedes to occiput.
head.append(skull_part('Neurocranium',(0,.43,.20),(.88,.81,.94)))
head.append(skull_part('Frontal',(0,.43,-.29),(.75,.61,.58)))
head.append(skull_part('Sphenoid',(0,-.03,.03),(.61,.50,.68)))
head.append(skull_part('Maxilla',(0,-.385,-.50),(.49,.36,.48)))
# Zygomatic bodies, temporal arch and recessed temporal fossa.
for s in (-1,1):
    head.append(bone_sweep('Zygomatic arch',[(s*.40,-.14,-.69),(s*.69,-.21,-.57),(s*.80,-.13,-.25),(s*.83,-.05,.10),(s*.71,.03,.38)],[(.155,.13),(.15,.16),(.10,.12),(.08,.10),(.10,.12)]))
    head.append(skull_part('Orbital rim',(s*.55,.18,-.56),(.15,.36,.27)))
    head.append(bone_sweep('Supraorbital ridge',[(s*.10,.29,-.68),(s*.27,.42,-.75),(s*.47,.42,-.71),(s*.65,.31,-.57)],[(.07,.08),(.106,.09),(.092,.08),(.06,.06)],10))
    head.append(skull_part('Mastoid',(s*.64,-.245,.32),(.16,.29,.26)))
head.append(bone_sweep('Nasal bridge',[(0,.34,-.80),(0,.12,-.91),(0,-.10,-.91)],[(.12,.10),(.105,.10),(.086,.08)]))
for o in head:recalc(o)
sk=join(head);sk.name='Acolyte / fused cranium'
rm=sk.modifiers.new('Sculpt union','REMESH');rm.mode='VOXEL';rm.voxel_size=.031;rm.use_smooth_shade=True;apply(sk,rm)
sm=sk.modifiers.new('Soften union','SMOOTH');sm.factor=.65;sm.iterations=5;apply(sk,sm)
for s in (-1,1):
    cutter=skull_part('Orbit negative',(s*.358,.114,-.796),(.283,.230,.45))
    # Rotate the orbit subtly: nasal corner narrower, lateral plane higher.
    select(cutter);cut(sk,cutter)
    cut(sk,skull_part('Temple recess',(s*.91,.06,-.02),(.24,.23,.40)))
    cut(sk,skull_part('Infraorbital recess',(s*.29,-.276,-.83),(.13,.12,.19)))
# Pear-shaped nasal aperture: acute bridge and broad inferior piriform opening.
nas=bone_sweep('Nasal aperture negative',[(0,-.075,-.94),(0,-.19,-.97),(0,-.35,-.97),(0,-.41,-.94)],[(.025,.36),(.11,.38),(.167,.38),(.12,.33)],16)
cut(sk,nas)
# Imperfect dry bone, asymmetric physical flakes on external crown only.
rng=random.Random(44)
for vv in sk.data.vertices:
    p=Vector(gd(vv.co));n=Vector(gd(vv.normal));grain=noise.noise(p*19.0,noise_basis='PERLIN_ORIGINAL')
    p+=n*(.0075*grain+.0035*sin(p.z*31+p.y*27))
    p.y+=.014*sin(p.x*3.1)*max(p.y,0)
    vv.co=bl(p)
simplify(sk,1900);recalc(sk);sk['style']='bone';sk['rgb']=IV
for v in sk.data.vertices:v.co=bl(A(gd(v.co)))
parts.setdefault('body/1',[]).append(sk)
# Mandible is a separate U, not a second sphere. Jaw angle ascends to a real ramus.
mand_path=[(-.57,-.39,.25),(-.58,-.73,.14),(-.48,-.93,-.33),(-.28,-1.03,-.74),(0,-1.055,-.85),(.28,-1.03,-.74),(.48,-.93,-.33),(.58,-.73,.14),(.57,-.39,.25)]
mand=tube('Mandible / open arch',[A(p) for p in mand_path],[(.071*x,.074*y) for x,y in[(.10,.10),(.135,.16),(.14,.155),(.11,.14),(.10,.135),(.11,.14),(.14,.155),(.135,.16),(.10,.10)]],'bone',B,'body/1',12,.07)
for side in [-1,1]:
    # The mandibular ramus is vertically thin and broad in side view.
    path=[(side*.57,-.83,.07),(side*.56,-.56,.14),(side*.53,-.35,.20)]
    tube('Mandibular ramus',[A(p) for p in path],[(.005,.014),(.006,.011),(.005,.007)],'bone',B,'body/1',8,.04)
# Uneven worn teeth, no bright porcelain grin. Broken dentition and dark gaps.
for upper in (True,False):
    for i in range(8):
        if (upper and i==5) or (not upper and i==1):continue
        x=(i-3.5)*.094;y=(-.665 if upper else -.877)+.012*sin(i*1.7)
        z=-.87+.22*(abs(x)/.42)**2
        uv_ell('Worn tooth',A((x,y,z)),(.0035,.0067+.0007*cos(i*2),.0042),'tooth',(.48,.445,.35),'body/1',7,5)
# Hood is dropped at neck, not a rounded anthropomorphic hat. Existing head height maintained.
# Layered fitted corpse shroud; chest narrows to waist and includes long sculpted folds.
def cloth(name,top,bottom,n,m,group,col=CLOTH,open_angle=.0,back=0.0,extra=.0,kind='cloth',deform=.0):
    pts=[];faces=[]
    for j in range(m):
        t=j/(m-1)
        for k in range(n):
            a=open_angle+(2*pi-2*open_angle)*k/(n-1)
            sign=sin(a);front=cos(a)
            hem=bottom+.035*front+deform*(.65*sin(3*a+.4)+.32*cos(7*a+.2)+.18*sin(12*a))
            # Torn edge at specific threads; not a repeat saw-tooth.
            hem+=.025*sum(exp(-((a-h)/.12)**2)*d for h,d in [(1.26,.9),(2.89,1.3),(4.36,-.45),(5.63,.65)])
            y=top*(1-t)+hem*t + .035*sin(a)*t*t
            shoulder=.108+.065*exp(-((t-.05)/.21)**2)
            waist=.070*exp(-((t-.33)/.22)**2)
            flare=extra*t*t
            fold=(.012*cos(7*a+.55*t+1.6*sin(3*a))+.009*cos(11*a+.5*t)+.0045*cos(17*a+2.1*t))*(.45+.70*t)
            w=shoulder-waist*.72+flare+fold
            d=.084-waist*.26+flare*.40+fold*.75
            z=-front*d + back*t+.028*t*t
            pts.append((sign*w+.014*sin(a)*t*t,y,z))
    for j in range(m-1):
        for i in range(n-1):
            a=j*n+i;faces.append((a,a+1,a+n+1,a+n))
    if open_angle==0:
        # duplicated seam, intentional; ends capped by collar/leg geometry not a floating sphere
        pass
    return objmesh(name,pts,faces,kind,col,group)
tube('Emaciated trunk',[(0,.457,.035),(0,.51,.016),(-.004,.58,.007),(-.018,.648,-.018),(-.012,.692,-.027),(-.005,.729,-.02)],[(.073,.063),(.088,.064),(.108,.083),(.143,.086),(.136,.082),(.050,.050)],'cloth',(.13,.12,.108),'body/1',16,.09)
cloth('Ragged cassock',.684,.182,44,16,'body/1',CLOTH,0.12,.012,.057,'cloth',.05)
# Shoulder mantle: open front, skewed shoulder silhouette. Folds do not invade casting hand.
cloth('Worn shoulder mantle',.733,.414,40,9,'body/1',(.203,.182,.148),.70,.037,.036,'cloth',.060)
# Thick weighted scarf loop and torn strip: lower neck remains distinct from skull.
tube('Neck wrap',[(0,.691,-.024),(0,.713,-.027),(0,.741,-.033),(0,.765,-.041)],[(.071,.058),(.080,.064),(.073,.057),(.057,.044)],'wrap',WRAP,'body/1',14,.095)
# Burial strip draped over clavicle to lower side, asymmetrical, broad in front but not a cartoon belt.
tube('Burial stole',[(-.10,.217,-.027),(-.082,.35,-.080),(-.055,.467,-.078),(.007,.551,-.103),(.080,.630,-.104),(.115,.695,-.078)],[(.012,.010),(.025,.013),(.028,.014),(.029,.013),(.030,.014),(.025,.017)],'wrap',(.23,.193,.145),'body/1',10,.11)
# Partial belt only at the narrow waist.
tube('Remnant belt',[(0,.454,.012),(0,.463,.012),(0,.481,.012)],[(.089,.066),(.097,.070),(.093,.069)],'leather',LEATHER,'body/1',16,.04)
# Broken edge and hanging threads (merge into body mesh, no per-instance cost).
for k in range(5):
    x=-.076-k*.007; z=-.045+k*.012
    strand('Frayed hanging cord',[(x,.259,z),(x+.012,.213-.007*k,z+.004),(x+.005,.180-.006*k,z+.012)],[.0019,.0015,.0006],'wrap',WRAP,'body/1',5)
# Tail is a backing sash using the existing inertia node.
tube('Back sash',[(0,0,0),(.007,-.072,.016),(.011,-.145,.037),(.024,-.216,.054),(.016,-.259,.063)],[(.025,.007),(.029,.007),(.022,.005),(.016,.004),(.007,.003)],'cloth',(.177,.155,.130),'tail/1',8,.17)
# Separate arms: preserve arm mount and hand/crozier orientation.
for s in (-1,1):
    g='arm/%d'%s
    tube('Shoulder sleeve',[(0,0,0),(s*.025,-.03,.005),(s*.043,-.102,.003),(s*.050,-.154,-.014),(s*.047,-.176,-.022)],[(.044,.045),(.053,.046),(.044,.045),(.031,.031),(.027,.024)],'cloth',CLOTH,g,12,.16)
    # Radius and ulna, with separate surface landmarks. Keep elbow/hand anchors.
    strand('Ulna',[(s*.043,-.167,-.017),(s*.054,-.212,-.040),(s*.072,-.237,-.080),(s*.088,-.248,-.115)],[.013,.009,.009,.011],'bone',B,g,9)
    strand('Radius',[(s*.064,-.174,-.022),(s*.078,-.203,-.051),(s*.091,-.231,-.083),(s*.105,-.248,-.118)],[.013,.010,.008,.0105],'bone',IV,g,9)
    uv_ell('Wrist',(s*.098,-.248,-.123),(.014,.013,.012),'bone',B,g,9,6)
    # four metacarpal lines, thin bent phalanges wrapping around existing staff.
    for j in range(4):
        x=s*(.084+.009*j);end=(.087+.007*j)*s
        y=-.257+.004*cos(j*1.8);z=-.143-.001*cos(j)
        strand('Finger',[(x,-.248,-.120),(x,y,z),(end,-.276-.004*sin(j),-.151),(end+s*.004,-.288-.013*sin(pi*(j+1)/5),-.145 if s>0 else -.166)],[.0045,.0044,.0036,.0032],'bone',IV,g,7)
    strand('Thumb',[(s*.112,-.251,-.119),(s*.121,-.265,-.128),(s*.116,-.270,-.141),(s*.105,-.271,-.149)],[.006,.005,.0045,.0031],'bone',B,g,8)
    # Legs authored in 0..-1 space. Existing IK scales only Y between joints.
    for key in ('upper','lower'):
        g=key+'/%d'%s
        if key=='upper':
            tube('Femur',[(0,0,0),(s*.008,-.11,.0),(s*.010,-.31,-.007),(s*.004,-.65,-.005),(0,-.86,0),(0,-1,0)],[(.022,.025),(.027,.024),(.014,.014),(.013,.014),(.024,.022),(.028,.025)],'bone',B,g,10,.08)
            uv_ell('Proximal femur',(s*.004,-.035,.001),(.028,.068,.024),'bone',IV,g,9,6)
        else:
            tube('Tibia',[(0,0,0),(0,-.12,.004),(-s*.004,-.29,.004),(-s*.007,-.55,.002),(-s*.006,-.80,-.001),(0,-1,0)],[(.027,.023),(.024,.026),(.014,.020),(.012,.014),(.014,.016),(.022,.020)],'bone',IV,g,10,.11)
            strand('Fibula',[(s*.026,-.10,.015),(s*.023,-.29,.009),(s*.021,-.51,.012),(s*.019,-.75,.008),(s*.007,-.96,.008)],[.010,.007,.0065,.007,.0085],'bone',B,g,8)
            uv_ell('Patella',(0,-.034,-.025),(.022,.072,.012),'bone',B,g,10,6)
# Feet: cloth-wrapped narrow worn leather shoe with a grounded flat-ish sole.
tube('Worn foot',[(0,.018,.037),(0,.030,.023),(0,.036,.006),(0,.032,-.023),(0,.024,-.064),(0,.015,-.097),(0,.013,-.106)],[(.019,.015),(.028,.027),(.030,.031),(.032,.030),(.032,.020),(.026,.013),(.012,.009)],'leather',LEATHER,'foot/1',12,.07)
for j in range(3):
    zz=-.008-j*.017
    strand('Foot binding',[(-.025,.034,zz+.007),(-.013,.061-.005*j,zz),(.012,.062-.006*j,zz-.003),(.026,.038,zz-.009)],[.0035,.004,.004,.003],'wrap',WRAP,'foot/1',6)
# Staff: narrow irregular ash timber, closed oxidized cage around a single focus.
strand('Ashwood crozier',[(0,-.45,.012),(.007,-.32,.006),(-.006,-.15,0),(.003,.052,-.007),(.004,.25,-.016),(-.002,.42,-.018),(.002,.49,-.028)],[.012,.013,.012,.012,.011,.013,.015],'wood',WOOD,'staff/1',11)
for j in range(5):
    y=-.023+j*.020
    tube('Leather grip band',[(0,y-.006,0),(0,y+.004,0)],[(.015,.014),(.015,.014)],'leather',LEATHER,'staff/1',10)
for j in range(4):
    a=j*pi/2+.24
    points=[]
    for y,r in [(.480,.014),(.510,.028),(.551,.041),(.589,.027),(.606,.012)]:
        points.append((r*cos(a),y,-.029+r*sin(a)))
    strand('Tarnished cage strut',points,[.007,.0065,.006,.005,.004],'metal',METAL,'staff/1',7)
for y,r in [(.494,.022),(.606,.015)]:
    tube('Cage collar',[(0,y-.004,-.029),(0,y+.004,-.029)],[(r,r),(r,r)],'metal',METAL,'staff/1',10)
# Recalculate normals for all actual parts, vertex-pigmented material variation.
def vcolor(p,col,style,n):
    x,y,z=p
    v=Vector(p)
    # local model-space dry grain and gentle value structure, no flat candy-tone.
    m=noise.noise(v*26+Vector((3,0,1)),noise_basis='PERLIN_ORIGINAL')
    q=noise.noise(v*113+Vector((1,3,7)),noise_basis='PERLIN_ORIGINAL')
    d=noise.noise(v*88+Vector((17,1,1)),noise_basis='PERLIN_ORIGINAL')
    if style=='bone':
        val=.88+.16*m+.10*q+.09*d
        # Shaded internal orbit and mouth. Object-space cavities naturally darken
        # on a renderer without AO; remain real negative geometry.
        if y>.77:
            if abs(x-.025)<.020 or abs(x+.025)<.020:
                if y>.842 and y<.884 and z>-.130 and z<-.073: val*=.39
            if abs(x)<.012 and .819<y<.85 and z>-.131:val*=.63
        return tuple(max(.015,min(.93,c*val)) for c in col)
    if style in ('cloth','wrap','leather'):
        # Worn weave, fading high folds, dark lower hem. These are baked, not a renderer-only filter.
        ridge=.085*cos(240*x+16*y)*cos(240*y+11*z)
        val=.88+.21*m+.16*q+.09*d+ridge+.09*max(0,n[1])
    else:val=.91+.17*m+.11*q+.06*d
    return tuple(max(.008,min(.95,c*val)) for c in col)
data={}
for key,objects in parts.items():
    p=[];normals=[];cols=[];tri=[]
    for o in objects:
        recalc(o)
        m=o.data;m.calc_loop_triangles();base=len(p)
        color=tuple(o['rgb']);style=o['style']
        for vv in m.vertices:
            po=gd(vv.co);no=gd(vv.normal.normalized())
            if Vector(no).length<.98:no=(0,1,0)
            p.append(po);normals.append(no);cols.append(vcolor(po,color,style,no))
        for t in m.loop_triangles:
            tri.extend([base+t.vertices[0],base+t.vertices[2],base+t.vertices[1]])
        # Persist exact colors in the Blender source for studio playback.
        ca=m.color_attributes.new(name='GamePigment',type='BYTE_COLOR',domain='POINT')
        for v in m.vertices:ca.data[v.index].color_srgb=(*vcolor(gd(v.co),color,style,gd(v.normal)),1)
        o.name=key+' · '+o.name
    data['skeleton/'+key]={'p':p,'n':normals,'c':cols,'idx':tri}
    print('MESH',key,len(p),len(tri)//3,flush=True)
with open(OUT+'/acolyte_meshes.json','w') as f:json.dump(data,f,separators=(',',':'))
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/acolyte_sculpt.blend')
print('TOTAL',sum(len(o['idx'])//3 for o in data.values()),flush=True)
