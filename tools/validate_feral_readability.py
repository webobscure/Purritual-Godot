"""Deformation/foot-contact audit on the saved D13-B Blender actions, not a rest-pose test."""
import bpy,json,pathlib,math
import numpy as np
import sys
CROWD='--crowd' in sys.argv
from mathutils import Vector
ROOT=pathlib.Path(__file__).resolve().parents[1];BASE=ROOT/'assets/models/feral_readability'
bpy.ops.wm.open_mainfile(filepath=str(BASE/('source/feral_d13b2_crowd.blend' if CROWD else 'source/feral_d13b2.blend')))
arm=bpy.data.objects['FeralRig'];meshes=[o for o in bpy.data.objects if o.type=='MESH']
manifest=json.loads((BASE/'export/manifest.json').read_text());report={'weights':{},'clips':{},'foot_contact':{}}
for o in meshes:
    totals=[sum(g.weight for g in v.groups) for v in o.data.vertices]
    report['weights'][o.name]={'vertices':len(totals),'unweighted':sum(t<.999 or t>1.001 for t in totals),'max_influences':max(len(v.groups) for v in o.data.vertices)}
bone_names=[b.name for b in arm.data.bones]
hide=bpy.data.objects['D13B_Hide']
weighted=np.zeros((len(hide.data.vertices),len(bone_names)),dtype=np.float64)
for v in hide.data.vertices:
    for g in v.groups:weighted[v.index,bone_names.index(hide.vertex_groups[g.group].name)]=g.weight
# Probe actual blended deformation matrices at weighted joints, rather than using
# edge stretch as a proxy for crushing. A singular value near zero is LBS collapse.
joint_weights=weighted[np.max(weighted,axis=1)<.95]
rest_inverse={b.name:b.matrix_local.inverted() for b in arm.data.bones}
rest_edges={o.name:[(e.vertices[0],e.vertices[1],(o.data.vertices[e.vertices[0]].co-o.data.vertices[e.vertices[1]].co).length) for e in o.data.edges] for o in meshes}
for track in arm.animation_data.nla_tracks:track.mute=True
for name,duration in manifest['clips'].items():
    arm.animation_data.action=bpy.data.actions[name];max_stretch=0;max_edge='';lowest=10;highest=-10;bad=0
    previous={};max_drift=0;contacts=0;per_mesh={};min_singular=1.0;max_joint_gap=0.0
    for f in range(round(duration*30)+1):
        bpy.context.scene.frame_set(f);bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
        for prefix in ['FL','FR','HL','HR']:
            for i in range(3):
                max_joint_gap=max(max_joint_gap,(arm.pose.bones[f'{prefix}_{i}'].tail-arm.pose.bones[f'{prefix}_{i+1}'].head).length)
        matrices=np.array([np.array((arm.pose.bones[n].matrix@rest_inverse[n]).to_3x3()) for n in bone_names])
        blended=np.einsum('vb,bij->vij',joint_weights,matrices)
        min_singular=min(min_singular,float(np.min(np.linalg.svd(blended,compute_uv=False))))
        for o in meshes:
            ev=o.evaluated_get(deps);me=ev.to_mesh();pts=[v.co.copy() for v in me.vertices]
            lowest=min(lowest,min(p.z for p in pts));highest=max(highest,max(p.z for p in pts))
            bad+=sum(not all(math.isfinite(x) for x in p) for p in pts)
            for a,b,length in rest_edges[o.name]:
                if length<.002:continue
                ratio=(pts[a]-pts[b]).length/length
                per_mesh[o.name]=max(per_mesh.get(o.name,0),ratio)
                if ratio>max_stretch:max_stretch=ratio;max_edge=f'{o.name}:{a}-{b}@{f}'
            ev.to_mesh_clear()
        if name in manifest['motion_m_per_second']:
            duty=.76 if name=='walk' else .43
            offsets={'HL':0,'FL':.25,'HR':.51,'FR':.77} if name=='walk' else {'HL':0,'HR':.12,'FL':.47,'FR':.59}
            for pre,off in offsets.items():
                phase=((f/30)/duration+off)%1
                point=arm.pose.bones[pre+'_3'].head.copy();point.y-=manifest['motion_m_per_second'][name]*f/30
                if pre in previous and 0<phase<duty and previous[pre][1]<duty and phase>previous[pre][1]:
                    drift=(point-previous[pre][0]).length;max_drift=max(drift,max_drift);contacts+=1
                previous[pre]=(point,phase)
    report['clips'][name]={'frames':round(duration*30)+1,'max_edge_stretch':round(max_stretch,4),'worst_edge':max_edge,'min_z':round(lowest,5),'max_z':round(highest,5),'nonfinite':bad,'per_mesh_stretch':per_mesh,'min_blended_joint_singular_value':round(min_singular,5),'joint_vertices_checked':len(joint_weights),'max_leg_joint_gap_m':round(max_joint_gap,8)}
    if contacts:report['foot_contact'][name]={'samples':contacts,'maximum_world_drift_per_30hz_step_m':round(max_drift,7)}
# Exact same-frame endpoints should meet for cyclic animation. No inferred endpoint claim.
for name in ['idle','walk','run']:
    arm.animation_data.action=bpy.data.actions[name];bpy.context.scene.frame_set(0);bpy.context.view_layer.update();a={p.name:p.matrix.copy() for p in arm.pose.bones}
    bpy.context.scene.frame_set(round(manifest['clips'][name]*30));bpy.context.view_layer.update()
    report['clips'][name]['loop_matrix_max_delta']=max(abs(p.matrix[i][j]-a[p.name][i][j]) for p in arm.pose.bones for i in range(4) for j in range(4))
failures=[]
for name,result in report['weights'].items():
    if result['unweighted'] or result['max_influences']>4:failures.append(name+' weights')
for name,result in report['clips'].items():
    if result['nonfinite'] or result['min_z']<-.002:failures.append(name+' nonfinite/floor')
    if result['max_edge_stretch']>4.0:failures.append(name+' skin edge stretch >4x')
    if result['min_blended_joint_singular_value']<.4:failures.append(name+' severe linear-skin joint compression')
    if result['max_leg_joint_gap_m']>.002:failures.append(name+' leg joint separation >2 mm')
    if result.get('loop_matrix_max_delta',0)>1e-5:failures.append(name+' loop seam')
for name,result in report['foot_contact'].items():
    if result['maximum_world_drift_per_30hz_step_m']>1e-5:failures.append(name+' foot drift')
report['failures']=failures;report['result']='PASS' if not failures else 'FAIL'
(BASE/('review/crowd_deformation_audit.json' if CROWD else 'review/deformation_audit.json')).write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))

if failures:raise RuntimeError('D13-B deformation audit failed: '+', '.join(failures))
