"""D13-B2. Copy the approved D13-B rig; no anatomical rebuild or source overwrite.
blender --background --python-exit-code 1 --python tools/build_feral_readability.py
"""
import bpy,sys,pathlib,math,json,shutil,datetime
from mathutils import Vector, Matrix
ROOT=pathlib.Path(__file__).resolve().parents[1];BASE=ROOT/'assets/models/feral_readability'
sys.path.insert(0,str(ROOT/'tools'))
import build_feral_animation as B

def smooth(a,b,x):
 t=max(0,min(1,(x-a)/(b-a)));return t*t*(3-2*t)
def linear(c):return c/12.92 if c<.04045 else ((c+.055)/1.055)**2.4

def export(meshes,path,arm):
 bpy.ops.object.select_all(action='DESELECT');arm.select_set(True)
 for o in meshes:o.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_apply=False,export_animations=True,export_animation_mode='ACTIONS',export_skins=True,export_influence_nb=4,export_vertex_color='ACTIVE',export_all_vertex_colors=False,export_active_vertex_color_when_no_material=True,export_cameras=False,export_lights=False,export_force_sampling=True,export_frame_range=False,export_optimize_animation_size=False)

bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/models/feral_animation/source/feral_d13b.blend'))
arm=bpy.data.objects['FeralRig'];meshes=[o for o in bpy.data.objects if o.type=='MESH'];hide=bpy.data.objects['D13B_Hide']
B.define_rig();B.ARM=arm
# Keep the existing six motions. Give anticipation 380 ms, strike 120 ms, then recover.
original_pose=B.pose
B.CLIPS['attack']=1.50

def reviewed_pose(clip,t):
 if clip=='attack':
  mapped=t/.38*.29 if t<.38 else .29+(t-.38)/.12*.16 if t<.50 else .45+(t-.50)/1.0*.85
  B.CLIPS['attack']=1.3
  try:result=original_pose(clip,mapped)
  finally:B.CLIPS['attack']=1.50
  mats,feet,stance=result
  # Recover with two short placement steps, not a grounded backward paw sweep.
  if t>=.86:
   for prefix,start,end in [('FL',.86,1.12),('FR',1.08,1.34)]:
    names=[f'{prefix}_{i}' for i in range(4)]
    q=smooth(start,end,t);swing=max(0,min(1,(t-start)/(end-start)))
    foot=B.REST[names[3]][0]+Vector((0,-.19*(1-q),.045*math.sin(math.pi*swing)**1.3))
    ankle=foot+B.REST[names[2]][0]-B.REST[names[3]][0]
    a=mats[names[0]].translation.copy()
    l1=(B.REST[names[0]][1]-B.REST[names[0]][0]).length
    l2=(B.REST[names[1]][1]-B.REST[names[1]][0]).length
    knee=B.ik(a,ankle,l1,l2,(0,1,0))
    paw=foot+B.REST[names[3]][1]-B.REST[names[3]][0]
    for i,(name,p,r) in enumerate(zip(names,[a,knee,ankle,foot],[knee,ankle,foot,paw])):mats[name]=B.frame_matrix(name,p,r,Matrix.Identity(4) if i>=2 else None)
    feet[prefix]=foot;stance[prefix]=not(start<t<end)
  return mats,feet,stance
 return original_pose(clip,t)
B.pose=reviewed_pose
arm.animation_data.action=None
for track in list(arm.animation_data.nla_tracks):arm.animation_data.nla_tracks.remove(track)
for action in list(bpy.data.actions):bpy.data.actions.remove(action)
B.bake(meshes)
# Vertex pigmentation only. Upward/rest-anatomical masks keep the underside intact.
source=hide.data.color_attributes.active_color
original=[d.color[:] for d in source.data]
masks={};variants={}
for variant in ['slate','ash']:
 attr=hide.data.color_attributes.new('B2_'+variant,'FLOAT_COLOR','POINT');values=[]
 for i,v in enumerate(hide.data.vertices):
  x,y,z=v.co;n=v.normal
  upper=smooth(.50 if variant=='ash' else .58,.66 if variant=='ash' else .70,z)*smooth(-.39,-.22,y)*(1-smooth(.47,.57,y))
  shoulder=smooth(.07,.10,abs(x))*(1-smooth(-.06,.10,y))*smooth(-.31,-.22,y)*smooth(.47 if variant=='ash' else .51,.64 if variant=='ash' else .67,z)
  head=(1-smooth(-.44,-.30,y))*smooth(.56 if variant=='ash' else .59,.65 if variant=='ash' else .68,z)
  up=smooth(-.15 if variant=='ash' else -.05,.50 if variant=='ash' else .65,n.z)
  mask=max(upper,shoulder*.85,head*.9)*up
  target=tuple(linear(c) for c in ((.48,.52,.56) if variant=='slate' else (.62,.65,.67)))
  strength=(.57 if variant=='slate' else .78)*mask
  base=original[i]
  # Preserve the existing pale bone accents instead of painting them grey.
  colour=[base[k]+max(0,target[k]-base[k])*strength for k in range(3)]+[1.0]
  attr.data[i].color=colour;values.append(mask)
 masks[variant]={'masked_vertices':sum(v>.01 for v in values),'max_mask':max(values),'lower_vertices_unchanged':all(tuple(attr.data[i].color[:3])==tuple(original[i][:3]) for i,v in enumerate(hide.data.vertices) if v.co.z<.43)}
 variants[variant]=attr
stamp=datetime.datetime.now().strftime('%Y%m%d_%H%M%S_%f')
for filename in ['feral_d13b2.blend','feral_d13b2.blend1','feral_d13b2_crowd.blend','feral_d13b2_crowd.blend1']:
 p=BASE/'source'/filename
 if p.exists():
  archive=BASE/'source/history';archive.mkdir(exist_ok=True);shutil.copy2(p,archive/(stamp+'_'+filename))
hide.data.color_attributes.active_color=source
bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'source/feral_d13b2.blend'))
for name,attribute in [('current',source),*variants.items()]:
 hide.data.color_attributes.active_color=attribute
 hide.data.color_attributes.render_color_index=hide.data.color_attributes.find(attribute.name)
 export(meshes,BASE/'export'/('feral_'+name+'.glb'),arm)
# One deliberately modest crowd candidate, not a production optimization project.
hide.data.color_attributes.active_color=variants['ash']
hide.data.color_attributes.render_color_index=hide.data.color_attributes.find('B2_ash')
for o in meshes:
 bpy.context.view_layer.objects.active=o;bpy.ops.object.select_all(action='DESELECT');o.select_set(True)
 o.data.calc_loop_triangles();target={'D13B_Hide':6200,'D13B_Tooth':400,'D13B_Talon':360,'D13B_EyeWet':80}[o.name]
 dec=o.modifiers.new('B2_crowd_candidate','DECIMATE');dec.ratio=target/len(o.data.loop_triangles)
 bpy.ops.object.modifier_apply(modifier=dec.name)
 for v in o.data.vertices:
  pairs=sorted([(g.group,g.weight) for g in v.groups],key=lambda x:x[1],reverse=True)[:4]
  for group in [g.group for g in v.groups]:o.vertex_groups[group].remove([v.index])
  total=sum(q for _,q in pairs)
  for group,q in pairs:o.vertex_groups[group].add([v.index],q/total,'REPLACE')
export(meshes,BASE/'export/feral_crowd.glb',arm)
counts={}
for o in meshes:o.data.calc_loop_triangles();counts[o.name]=len(o.data.loop_triangles)
bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'source/feral_d13b2_crowd.blend'))
manifest={'stage':'D13-B2','source':'approved D13-B copy; unchanged anatomy and proportions','triangles':13910,'crowd_triangles':sum(counts.values()),'crowd_meshes':counts,'bones':27,'materials':4,'clips':B.CLIPS,'motion_m_per_second':B.SPEEDS,'masks':masks,'attack_timing':{'anticipation_end':.38,'strike_end':.50,'recovery_end':1.50},'variants':['current','slate','ash','crowd']}
(BASE/'export/manifest.json').write_text(json.dumps(manifest,indent=2));print('B2_BUILD_OK',json.dumps(manifest))
