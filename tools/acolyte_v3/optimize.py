"""Re-bake the saved authoring file with a conservative geometry budget. Blender 4.3."""
import bpy,sys,os,json
from mathutils import Vector
from math import *
OUT=sys.argv[sys.argv.index('--')+1]
bpy.ops.wm.open_mainfile(filepath=OUT+'/acolyte_sculpt.blend')
# Shape the highest shoulder seams around the neck like cut fabric. The original
# Blender source remains intact; these are deterministic game-mesh refinements.
from mathutils import noise
for o in bpy.data.objects:
    if ' · ' not in o.name: continue
    nm=o.name.split(' · ',1)[1]
    style=o.get('style','')
    for v in o.data.vertices:
        x,y,z=v.co.x,v.co.z,-v.co.y
        if nm.startswith('Worn shoulder mantle'):
            t=max(0.,min(1.,(y-.640)/.093))
            # The mantle tapers toward the collar on the highest ring, flaring
            # over the deltoid instead of sticking vertically out of its seam.
            f=1-.57*t*t
            x*=f;z=(z+.021)*f-.021;y-=.013*(abs(x)/.10)*t
        elif nm.startswith('Ragged cassock'):
            t=max(0.,min(1.,(y-.615)/.069))
            x*=1-.15*t*t
        elif nm.startswith('Shoulder sleeve'):
            # Settled rounded-fold sleeve, reduce bulk along humeral shaft.
            v0=min(1.,max(0.,(-y)/.176))
            side=-1. if '/-1' in o.name else 1.
            center=side*(.041*sin(v0*pi*.52))
            f=.84-.06*sin(v0*pi)
            x=center+(x-center)*f;z*=.87
            y+=.005*sin(v0*5*pi)*sin(20*z)
        elif nm.startswith('Neck wrap'):
            t=max(0.,min(1.,(y-.697)/.071));x*=1-.18*t
        elif nm.startswith('Mandible / open arch') or nm.startswith('Mandibular ramus'):
            y+=.0055
        elif nm.startswith('Worn tooth') and y<.803:
            y+=.0050
        v.co=(x,-z,y)
        if style in ('cloth','wrap','leather'):
            att=o.data.color_attributes.get('GamePigment')
            if att:
                c=att.data[v.index].color_srgb
                grain=noise.noise(Vector((x*74,y*86,z*67)),noise_basis='PERLIN_ORIGINAL')
                warp=sin(x*355.+z*28.)*sin(y*265.-z*39.)
                edge=max(0.,min(1.,(.29-y)*6)) if 'body/' in o.name else 0
                val=1.27+.18*grain+.07*warp+.115*edge
                att.data[v.index].color_srgb=(min(.78,c[0]*val),min(.75,c[1]*val),min(.73,c[2]*val),1.)
    o.data.update()
for o in bpy.data.objects:
    if ' · ' not in o.name: continue
    nm=o.name.split(' · ',1)[1]
    if nm.startswith('Ragged cassock'):ratio=.77
    elif nm.startswith('Worn shoulder mantle'):ratio=.60
    elif nm.startswith('Worn tooth'):ratio=.40
    else:continue
    bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
    mod=o.modifiers.new('Game mesh refinement','DECIMATE');mod.use_collapse_triangulate=True;mod.ratio=ratio
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in o.data.polygons:p.use_smooth=True
def gd(p):return (p[0],p[2],-p[1])
data={}
for o in bpy.data.objects:
    if ' · ' not in o.name:continue
    k=o.name.split(' · ',1)[0];r=data.setdefault('skeleton/'+k,{'p':[],'n':[],'c':[],'idx':[]});base=len(r['p']);m=o.data;m.calc_loop_triangles()
    for v in m.vertices:
        r['p'].append(gd(v.co));n=gd(v.normal.normalized());r['n'].append(n if Vector(n).length>.98 else (0,1,0))
        c=m.color_attributes['GamePigment'].data[v.index].color_srgb
        r['c'].append([c[0],c[1],c[2]])
    for t in m.loop_triangles:r['idx'].extend([base+t.vertices[0],base+t.vertices[2],base+t.vertices[1]])
with open(OUT+'/acolyte_meshes.json','w') as f:json.dump(data,f,separators=(',',':'))
bpy.ops.wm.save_as_mainfile(filepath=OUT+'/acolyte_game.blend')
print('TOTAL',sum(len(o['idx'])//3 for o in data.values()))
