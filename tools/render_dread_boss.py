"""Review the original and modified shipped GLB with consistent actual Blender camera renders.
Run: blender -b -t 2 -P tools/render_dread_boss.py -- INPUT.glb OUTDIR PREFIX
No scene or gameplay claims; isolated studio geometry lit to approximate the game's key.
"""
import math, os, sys
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index('--')+1:]
path,out,prefix=args[:3]
views=set(args[3:]) or {'front','side','game'}
os.makedirs(out,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))
scene=bpy.context.scene
# Show exact imported rest geometry, not an arbitrary frame of last glTF action.
for o in bpy.data.objects:
    if o.type=='ARMATURE':
        o.data.pose_position='REST'
# glTF +Z forward => Blender -Y. Same origin and ground plane, fixed cameras for A/B.
def area(name, pos, color, size, power):
    obj=bpy.data.objects.new(name,bpy.data.lights.new(name,'AREA'))
    scene.collection.objects.link(obj); obj.location=pos
    obj.rotation_euler=(Vector((0,0,2.2))-obj.location).to_track_quat('-Z','Y').to_euler()
    obj.data.energy=power; obj.data.color=color; obj.data.shape='DISK'; obj.data.size=size
    return obj
area('Warm boss key',(-4.5,-6,7),(1,.72,.44),5.0,1550)
area('Cool sky',(4,-1,8),(.55,.65,1),7.0,1100)
area('Rim',(-2,5,6),(.6,.7,1),4.0,1800)
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-.015))
plane=bpy.context.object; plane.name='Review ground'
mat=bpy.data.materials.new('Dark field'); mat.diffuse_color=(.045,.055,.05,1);mat.use_nodes=True
bsdf=mat.node_tree.nodes.get('Principled BSDF');bsdf.inputs['Base Color'].default_value=(.045,.055,.05,1);bsdf.inputs['Roughness'].default_value=.92
plane.data.materials.append(mat)
world=bpy.data.worlds.new('Dim neutral sky');scene.world=world;world.use_nodes=True
world.node_tree.nodes['Background'].inputs[0].default_value=(.15,.17,.22,1);world.node_tree.nodes['Background'].inputs[1].default_value=.34
cam=bpy.data.objects.new('ReviewCamera',bpy.data.cameras.new('ReviewCamera'));scene.collection.objects.link(cam);scene.camera=cam
cam.data.sensor_fit='VERTICAL';cam.data.sensor_height=24
scene.render.engine='CYCLES';scene.cycles.samples=int(os.environ.get('DREAD_RENDER_SAMPLES','20'));scene.cycles.use_denoising=False;scene.render.image_settings.file_format='PNG';scene.render.resolution_percentage=100
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.render.film_transparent=False
for v in ['front','side','game','game1280']:
    if v not in views:continue
    if v=='front':
        at=Vector((0,.1,2.3));cam.location=(6.6,-14,5.6);cam.data.type='ORTHO';cam.data.ortho_scale=7.25
        scene.render.resolution_x=720;scene.render.resolution_y=720
    elif v=='side':
        at=Vector((0,.1,2.3));cam.location=(15,0,4.2);cam.data.type='ORTHO';cam.data.ortho_scale=7.5
        scene.render.resolution_x=720;scene.render.resolution_y=720
    else:
        # CameraRig: height/dist 11.6/13.2, +7.4/+8.6 pullback length, fixed pitch.
        # Representative front-quarter encounter; player implied at (0,-5), 34% boss bias.
        # Move the camera azimuth to match a boss facing the player a little off axis.
        pitch=math.atan2(11.6,13.2);boom=math.hypot(11.6,13.2)+math.hypot(7.4,8.6)
        yaw=math.radians(22); focus=Vector((0,-5*(1-.34),1.05));
        cam.location=focus+Vector((math.sin(yaw)*math.cos(pitch),-math.cos(yaw)*math.cos(pitch),math.sin(pitch)))*boom
        # Same pitch nudge of 0.06*30 degrees used by Godot, vfov 46.
        p2=pitch+math.radians(1.8);at=cam.location+Vector((-math.sin(yaw)*math.cos(p2),math.cos(yaw)*math.cos(p2),-math.sin(p2)))
        cam.data.type='PERSP';cam.data.lens=24/(2*math.tan(math.radians(46)/2))
        scene.render.resolution_x=800 if v=='game' else 1280;scene.render.resolution_y=600 if v=='game' else 720
    cam.rotation_euler=(at-cam.location).to_track_quat('-Z','Y').to_euler()
    scene.render.filepath=os.path.join(out,f'{prefix}_{v}.png');bpy.ops.render.render(write_still=True)
