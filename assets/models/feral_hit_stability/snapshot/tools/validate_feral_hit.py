"""Read-only full Hit deformation and preservation audit at every 60 Hz key."""
import bpy,pathlib,json,hashlib,struct,numpy as np
ROOT=pathlib.Path(__file__).resolve().parents[1];BASE=ROOT/'assets/models/feral_hit'
def signature(path):
 bpy.ops.wm.open_mainfile(filepath=str(path));out={}
 for o in bpy.data.objects:
  if o.type!='MESH':continue
  h=hashlib.sha256()
  for v in o.data.vertices:
   h.update(struct.pack('3d',*v.co))
   for g in v.groups:h.update(struct.pack('Id',g.group,g.weight))
  for p in o.data.polygons:h.update(str(tuple(p.vertices)).encode())
  if o.name=='D13B_Hide':
   for c in o.data.color_attributes['B2_ash'].data:h.update(struct.pack('4d',*c.color))
  out[o.name]=h.hexdigest()
 out['rig']={b.name:[b.parent.name if b.parent else None,*[v for row in b.matrix_local for v in row]] for b in bpy.data.objects['FeralRig'].data.bones}
 return out
old=signature(ROOT/'assets/models/feral_readability/source/feral_d13b2.blend')
new=signature(BASE/'source/feral_hit_ash.blend');assert old==new,'Geometry, skin weights, Ash or rig changed'
arm=bpy.data.objects['FeralRig'];meshes=[o for o in bpy.data.objects if o.type=='MESH'];arm.animation_data.action=bpy.data.actions['hit']
edges={o.name:[(e.vertices[0],e.vertices[1],(o.data.vertices[e.vertices[0]].co-o.data.vertices[e.vertices[1]].co).length) for e in o.data.edges] for o in meshes}
names=[b.name for b in arm.data.bones];rest={b.name:b.matrix_local.inverted() for b in arm.data.bones};hide=bpy.data.objects['D13B_Hide'];weights=np.zeros((len(hide.data.vertices),len(names)))
for v in hide.data.vertices:
 for g in v.groups:weights[v.index,names.index(hide.vertex_groups[g.group].name)]=g.weight
assert np.max(abs(np.sum(weights,axis=1)-1))<.001
joint=weights[np.max(weights,axis=1)<.95];rows=[]
for frame in range(37):
 bpy.context.scene.frame_set(frame);bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get();low=10;stretch=0;bad=0
 for o in meshes:
  ev=o.evaluated_get(deps);mesh=ev.to_mesh();pts=np.array([list(v.co) for v in mesh.vertices]);low=min(low,float(np.min(pts[:,2])));bad+=int(np.sum(~np.isfinite(pts)))
  for a,b,length in edges[o.name]:
   if length>.002:stretch=max(stretch,float(np.linalg.norm(pts[a]-pts[b])/length))
  ev.to_mesh_clear()
 mats=np.array([np.array((arm.pose.bones[n].matrix@rest[n]).to_3x3()) for n in names]);singular=float(np.min(np.linalg.svd(np.einsum('vb,bij->vij',joint,mats),compute_uv=False)))
 gap=max((arm.pose.bones[f'{pre}_{i}'].tail-arm.pose.bones[f'{pre}_{i+1}'].head).length for pre in ['FL','FR','HL','HR'] for i in range(3))
 rows.append(dict(frame=frame,time=frame/60,min_z=low,max_skin_edge_stretch=stretch,min_joint_singular_value=singular,max_leg_gap_m=gap,nonfinite=bad))
assert all(r['min_z']>-.002 and r['max_skin_edge_stretch']<4 and r['min_joint_singular_value']>.4 and r['max_leg_gap_m']<.002 and not r['nonfinite'] for r in rows)
report=dict(result='PASS',geometry_skin_weights_ash_and_rest_rig_identical=True,source_signature=old,frames=rows)
(BASE/'review/source_audit.json').write_text(json.dumps(report,indent=2));print('HIT_AUDIT_PASS',len(rows),'frames; mesh, weights, Ash, rig identical')
