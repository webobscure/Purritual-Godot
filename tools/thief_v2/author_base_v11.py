"""Final V1.1 art-specific refinements. Load original sculpt made by sculpt.py.
No modifications to other actors, gameplay or rig pivot coordinates."""
import bpy,sys,os,json,math
from mathutils import Vector,noise
from math import *
OUT=sys.argv[sys.argv.index('--')+1]
bpy.ops.wm.open_mainfile(filepath=OUT+'/tiny_sculpt.blend')
def gd(p):return (p[0],p[2],-p[1])
def bl(p):return (p[0],-p[2],p[1])
def select(o):
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def apply(o,m):select(o);bpy.ops.object.modifier_apply(modifier=m.name)
def recalc(o):
    select(o);bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT')
def simplify(o,count):
    m=o.modifiers.new('Game topology','DECIMATE');m.ratio=min(1.,count/max(1,sum(len(p.vertices)-2 for p in o.data.polygons)));m.use_collapse_triangulate=True;apply(o,m)
    for p in o.data.polygons:p.use_smooth=True
# Fuse anatomy of all connected body forms into one watertight skin surface:
# subtract the separate shoulder pads/beads by shrinking them into body first.
torso=[]
for o in bpy.data.objects:
    if ' · ' not in o.name:continue
    key,nm=o.name.split(' · ',1)
    if key=='body/1' and nm.startswith(('Bent torso','Scapular ridge','Rib panel','Subtle rib','Iliac landmark','Spine ridge')):
        torso.append(o)
        for v in o.data.vertices:
            x,y,z=gd(v.co)
            if nm.startswith('Scapular ridge'):
                x*=.90;z-=.009
            elif nm.startswith('Rib panel'):
                x*=.90;z+=.016
            elif nm.startswith('Iliac landmark'):
                x*=.90;z-=.014
            elif nm.startswith('Subtle rib'):
                z+=.007
            elif nm.startswith('Spine ridge'):
                z-=.010
            v.co=bl((x,y,z))
if not torso:raise RuntimeError('No torso parts')
target=sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in torso)
bpy.ops.object.select_all(action='DESELECT')
for o in torso:o.select_set(True)
bpy.context.view_layer.objects.active=torso[0];bpy.ops.object.join();o=torso[0]
o.name='body/1 · Organic fused ribcage'
rm=o.modifiers.new('Coherent organic body','REMESH');rm.mode='VOXEL';rm.voxel_size=.0053;rm.use_smooth_shade=True;apply(o,rm)
sm=o.modifiers.new('Skin softens individual muscles','SMOOTH');sm.factor=.65;sm.iterations=4;apply(o,sm)
simplify(o,target+150);recalc(o);o['style']='torso';o['rgb']=(.30,.234,.192)
print('fused torso',len(o.data.vertices),flush=True)
for o in bpy.data.objects:
    if ' · ' not in o.name:continue
    key,nm=o.name.split(' · ',1)
    for v in o.data.vertices:
        x,y,z=gd(v.co)
        if key=='body/1' and nm.startswith(('Theft demon cranial sculpt','Mandibular edge','Short canine','Swept cranial horn','Short cartilage fin')):
            # Reduced and lowered head, horizontal temple not domed mascot skull.
            x*=.87;y=.735+(y-.735)*.82;z=-.200+(z+.200)*.98
            if nm.startswith('Swept cranial horn'):
                rootx=(1 if x>0 else -1)*.049
                f=.72 if x>0 else .58
                x=rootx+(x-rootx)*f;y=.765+(y-.765)*f
                z=-.157+(z+.157)*(.84 if x>0 else .72)
        if key.startswith('upper/'):
            # Reduced swollen thigh. Keep normalized hip and knee endpoints.
            t=min(1.,abs(y)); f=1-.18*sin(pi*t)
            x*=f;z*=f
        if key.startswith('arm/') and nm.startswith('Wiry forelimb'):
            sign=1 if key.endswith('/1') else -1
            if y>-.155:
                # A continuous arm grows from the actual shoulder seam. Less ball-like
                # upper limb, unchanged tip and forearm pose.
                t=max(0.,min(1.,abs(y)/.155))
                ctr=sign*.05*t
                x=ctr+(x-ctr)*(.86+.14*t);z*=.89+.11*t
        v.co=bl((x,y,z))
    o.data.update()
def color_at(p,col,style,n):
    x,y,z=p;v=Vector(p)
    low=noise.noise(v*12+Vector((7,1,1)),noise_basis='PERLIN_ORIGINAL')
    med=noise.noise(v*52+Vector((3,4,0)),noise_basis='PERLIN_ORIGINAL')
    grain=noise.noise(v*149+Vector((1,5,7)),noise_basis='PERLIN_ORIGINAL')
    # Rough hide pigment, darker hollows and scars; not uniform brown plastic.
    val=.93+.29*low+.17*med+.09*grain+.075*n[1]
    if style=='face':
        if .728<y<.769 and .016<abs(x)<.062 and -.269<z<-.204:val*=.40
        if .698<y<.721 and -.313<z<-.268:val*=.62
    if style=='torso':
        val*=.93+.055*cos(29*y+21*z)*sin(20*x)
    if style=='horn':val*=.90+.10*sin(220*y+70*z)+.045*sin(580*y-50*x)
    return tuple(max(.01,min(.9,c*val)) for c in col)
data={}
for o in bpy.data.objects:
    if ' · ' not in o.name:continue
    key=o.name.split(' · ',1)[0];row=data.setdefault('imp/'+key,{'p':[],'n':[],'c':[],'idx':[]});base=len(row['p'])
    recalc(o);m=o.data;m.calc_loop_triangles();col=tuple(o.get('rgb',(.30,.23,.18)));style=o.get('style','hide')
    att=m.color_attributes.get('GamePigment')
    if att:m.color_attributes.remove(att)
    att=m.color_attributes.new(name='GamePigment',type='BYTE_COLOR',domain='POINT')
    for v in m.vertices:
        p=gd(v.co);n=gd(v.normal.normalized())
        if Vector(n).length<.98:n=(0,1,0)
        c=color_at(p,col,style,n);row['p'].append(p);row['n'].append(n);row['c'].append(c);att.data[v.index].color_srgb=(*c,1)
    for t in m.loop_triangles:row['idx'].extend([base+t.vertices[0],base+t.vertices[2],base+t.vertices[1]])
with open(OUT+'/tiny_meshes.json','w') as f:json.dump(data,f,separators=(',',':'))
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/tiny_game.blend')
print('TOTAL',sum(len(o['idx'])//3 for o in data.values()),flush=True)
