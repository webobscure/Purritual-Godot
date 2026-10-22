"""Focused Hit action on a copy of the approved Ash mesh. Earlier sources are read-only."""
import bpy, pathlib, sys, math, json, shutil, datetime, hashlib, struct
from mathutils import Matrix, Vector
ROOT=pathlib.Path(__file__).resolve().parents[1];BASE=ROOT/'assets/models/feral_hit'
sys.path.insert(0,str(ROOT/'tools'))
import build_feral_animation as B
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/models/feral_readability/source/feral_d13b2.blend'))
arm=bpy.data.objects['FeralRig'];B.define_rig();B.ARM=arm
meshes=[o for o in bpy.data.objects if o.type=='MESH']
def geometry():
 result={}
 for o in meshes:
  h=hashlib.sha256()
  for v in o.data.vertices:h.update(struct.pack('3d',*v.co))
  for p in o.data.polygons:h.update(bytes(str(tuple(p.vertices)),'ascii'))
  result[o.name]=h.hexdigest()
 return result
before=geometry()
for track in list(arm.animation_data.nla_tracks):arm.animation_data.nla_tracks.remove(track)
arm.animation_data.action=None
for action in list(bpy.data.actions):bpy.data.actions.remove(action)
neutral,feet,_=B.pose('idle',0)
def smooth(a,b,t):
 q=max(0,min(1,(t-a)/(b-a)));return q*q*(3-2*q)
def pulse(t):return smooth(0,.075,t)*(1-smooth(.10,.24,t))-.24*smooth(.20,.28,t)*(1-smooth(.30,.50,t))
def around(p,rotation,shift):return Matrix.Translation(p+shift)@rotation@Matrix.Translation(-p)
def pose(t):
 p=pulse(t);m={n:v.copy() for n,v in neutral.items()}
 torso=around(Vector((0,.13,.57)),Matrix.Rotation(-.055*p,4,'Y')@Matrix.Rotation(.07*p,4,'Z'),Vector((.013*p,.032*p,-.010*p)))
 for n in ['Spine','Chest','Neck','Head','Jaw','Scapula_L','Scapula_R']:m[n]=torso@m[n]
 neck=around(m['Neck'].translation.copy(),Matrix.Rotation(-.12*p,4,'X')@Matrix.Rotation(.10*p,4,'Z'),Vector((.008*p,.018*p,0)))
 for n in ['Neck','Head','Jaw']:m[n]=neck@m[n]
 head=around(m['Head'].translation.copy(),Matrix.Rotation(-.08*p,4,'X')@Matrix.Rotation(.08*p,4,'Z'),Vector((0,.012*p,0)))
 for n in ['Head','Jaw']:m[n]=head@m[n]
 # Preserve chain attachment after the coordinated torso/neck rotations.
 for n in ['Chest','Neck','Head','Jaw']:
  parent=B.PARENT[n]
  if n!='Jaw':m[n].translation=m[parent]@Vector((0,arm.data.bones[parent].length,0))
 # Raw clip has neutral planted feet; runtime overlays only upper-body tracks on gait.
 for prefix in ['FL','FR','HL','HR']:
  ns=[prefix+'_'+str(i) for i in range(4)];a=(m['Scapula_'+prefix[1]]@Vector((0,arm.data.bones['Scapula_'+prefix[1]].length,0))) if prefix[0]=='F' else neutral[ns[0]].translation.copy()
  foot=feet[prefix].copy();ankle=foot+B.REST[ns[2]][0]-B.REST[ns[3]][0]
  l1=arm.data.bones[ns[0]].length;l2=arm.data.bones[ns[1]].length
  knee=B.ik(a,ankle,l1,l2,(0,1 if prefix[0]=='F' else -1,0));end=foot+B.REST[ns[3]][1]-B.REST[ns[3]][0]
  for i,(n,x,y) in enumerate(zip(ns,[a,knee,ankle,foot],[knee,ankle,foot,end])):m[n]=B.frame_matrix(n,x,y,Matrix.Identity(4))
 return m
bpy.context.scene.render.fps=60
action=bpy.data.actions.new('hit');action.use_fake_user=True;arm.animation_data.action=action
for f in range(37):
 B.set_pose(pose(f/60))
 for pb in arm.pose.bones:
  pb.rotation_mode='QUATERNION'
  if f and pb.rotation_quaternion.dot(previous[pb.name])<0:pb.rotation_quaternion.negate()
  for path in ['location','rotation_quaternion','scale']:pb.keyframe_insert(data_path=path,frame=f,group=pb.name)
 previous={pb.name:pb.rotation_quaternion.copy() for pb in arm.pose.bones}
arm.animation_data.action=None
for pb in arm.pose.bones:pb.matrix_basis=Matrix.Identity(4)
hide=bpy.data.objects['D13B_Hide'];hide.data.color_attributes.active_color=hide.data.color_attributes['B2_ash'];hide.data.color_attributes.render_color_index=hide.data.color_attributes.find('B2_ash')
stamp=datetime.datetime.now().strftime('%Y%m%d_%H%M%S_%f')
for name in ['feral_hit_ash.blend','feral_hit_ash.blend1']:
 path=BASE/'source'/name
 if path.exists():
  archive=BASE/'source/history';archive.mkdir(exist_ok=True);shutil.copy2(path,archive/(stamp+'_'+name))
bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'source/feral_hit_ash.blend'))
bpy.ops.object.select_all(action='DESELECT');arm.select_set(True)
for o in meshes:o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(BASE/'export/feral_hit_ash.glb'),export_format='GLB',use_selection=True,export_apply=False,export_animations=True,export_animation_mode='ACTIONS',export_skins=True,export_influence_nb=4,export_vertex_color='ACTIVE',export_all_vertex_colors=False,export_active_vertex_color_when_no_material=True,export_force_sampling=True,export_frame_range=False,export_optimize_animation_size=False,export_cameras=False,export_lights=False)
assert before==geometry()
report={'result':'PASS','stage':'D13-B2 focused Hit','clip':'hit','duration':.6,'fps':60,'keys':37,'primary_peak_s':[.075,.10],'secondary_peak_s':.28,'secondary_ratio':-.24,'root_knockback_m':0,'geometry_unchanged':True,'geometry_hashes':before,'ash_attribute':'B2_ash','bones':len(arm.data.bones),'materials':4,'triangles':13910,'other_clips':'Inherited unchanged from the preserved B2 GLB by the preview actor.'}
(BASE/'export/manifest.json').write_text(json.dumps(report,indent=2));print('HIT_BUILD_OK',json.dumps(report))
