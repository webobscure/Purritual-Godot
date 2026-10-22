"""D13-B isolated deformation/animation prototype. Never writes D13-A4 or production.
blender --background --python tools/build_feral_animation.py
Analytical two-bone leg solving is baked to ordinary FK quaternion tracks at 30 Hz.
Coordinates: Blender +Z up, -Y forward. Runtime motion speed is in manifest.json.
"""
import bpy, bmesh, math, json, pathlib, shutil, datetime
from mathutils import Vector, Matrix, Quaternion

ROOT = pathlib.Path(__file__).resolve().parents[1]
BASE = ROOT / 'assets/models/feral_animation'
FPS = 30
CLIPS = {'idle':4.0, 'walk':1.6, 'run':0.7, 'attack':1.3, 'hit':0.6, 'death':2.2}
SPEEDS = {'walk':0.24/(.76*1.6), 'run':.42/(.43*.7)}
V = lambda p: Vector(p)
REST = {}
PARENT = {}
FRAME_REFERENCE = Matrix.Identity(4)

def bone(name,a,b,parent=None):
    REST[name]=(V(a),V(b));PARENT[name]=parent

def define_rig():
    bone('Root',(0,0,0),(0,0,.1))
    bone('Pelvis',(0,.36,.54),(0,.17,.57),'Root')
    bone('Spine',(0,.17,.57),(0,-.06,.59),'Pelvis')
    bone('Chest',(0,-.06,.59),(0,-.22,.59),'Spine')
    bone('Neck',(0,-.22,.59),(0,-.43,.635),'Chest')
    bone('Head',(0,-.43,.635),(0,-.68,.595),'Neck')
    bone('Jaw',(0,-.474,.584),(0,-.65,.526),'Head')
    bone('Tail_1',(0,.48,.548),(0,.61,.445),'Pelvis')
    bone('Tail_2',(0,.61,.445),(0,.648,.30),'Tail_1')
    for side,s in [('L',1),('R',-1)]:
        bone('Scapula_'+side,(s*.06,-.065,.70),(s*.108,-.225,.52),'Chest')
        for kind,pts,parent in [
            ('F',[(s*.108,-.225,.52),(s*.126,-.106,.343),(s*.12,-.141,.103),(s*.12,-.20,.022),(s*.12,-.24,.012)],'Scapula_'+side),
            ('H',[(s*.085,.37,.535),(s*.13,.262,.305),(s*.122,.47,.16),(s*.118,.398,.022),(s*.118,.36,.01)],'Pelvis')]:
            for i in range(4):
                name=f'{kind}{side}_{i}'
                bone(name,pts[i],pts[i+1],parent if i==0 else f'{kind}{side}_{i-1}')

def smooth(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)));return t*t*(3-2*t)

def mix_weights(a,b,t):
    out={k:v*(1-t) for k,v in a.items()}
    for k,v in b.items():out[k]=out.get(k,0)+v*t
    return out

def segment_weights(p,names,blend=.04):
    # Continuous anatomical bands: nearest-segment selection creates seams across
    # swollen muscle bellies, where two bones can be equally close to the skin.
    if names[0].startswith(('FL_', 'FR_', 'HL_', 'HR_')):
        front=names[0].startswith('F')
        joins=[(.343,.043),(.103,.024),(.024,.015)] if front else [(.305,.055),(.17,.038),(.028,.017)]
        result={names[0]:1.0}
        for i,(height,width) in enumerate(joins):
            result=mix_weights(result,{names[i+1]:1},1-smooth(height-width,height+width,p.z))
        return result
    if names[0]=='Tail_1':
        return mix_weights({'Tail_1':1},{'Tail_2':1},smooth(.57,.65,p.y))
    result={names[0]:1.0}
    for i,y in enumerate([.17,-.06,-.22]):
        result=mix_weights(result,{names[i+1]:1},1-smooth(y-blend,y+blend,p.y))
    return result


def weights(p,role):
    x,y,z=p;side='L' if x>=0 else 'R'
    if role=='Talon':return {('F' if y<.12 else 'H')+side+'_3':1}
    if role=='EyeWet':return {'Head':1}
    if role=='Tooth':return {'Jaw' if z<.554 else 'Head':1}
    if y<-.425:
        head={'Head':1}
        # Continuous cheek sheet transitions to the mandible, not a detached jaw strip.
        jaw=(1-smooth(.548,.585,z))*(1-smooth(-.535,-.455,y))
        return mix_weights(head,{'Jaw':1},jaw)
    if y<-.28:
        return mix_weights({'Neck':1},{'Head':1},1-smooth(-.445,-.35,y))
    torso=segment_weights(p,['Pelvis','Spine','Chest','Neck'],.075)
    if y<.12:
        limb=segment_weights(p,[f'F{side}_{i}' for i in range(4)],.035)
        # Shoulder tissue remains blended into chest over a broad, continuous attachment.
        attach=smooth(.38,.56,z)
        scap=smooth(.065,.095,abs(x))*(1-smooth(-.04,.08,y))
        upper=mix_weights(torso,{'Scapula_'+side:1},scap*.65)
        return mix_weights(upper,limb,(1-attach)*smooth(.045,.08,abs(x))*(1-smooth(-.01,.11,y)))
    limb=segment_weights(p,[f'H{side}_{i}' for i in range(4)],.035)
    out=mix_weights(torso,limb,(1-smooth(.39,.57,z))*smooth(.04,.075,abs(x))*smooth(.15,.25,y))
    tail=smooth(.48,.55,y)*(1-smooth(.022,.055,abs(x)))*smooth(.22,.29,z)
    return mix_weights(out,segment_weights(p,['Tail_1','Tail_2'],.035),tail)

def reduce_and_bind(arm,meshes):
    targets={'Hide':12000,'Tooth':900,'Talon':850,'EyeWet':160}
    for o in meshes:
        role=o.name.rsplit('_',1)[-1]
        bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
        o.data.calc_loop_triangles()
        dec=o.modifiers.new('D13B_reduced_copy','DECIMATE');dec.ratio=min(1,targets[role]/len(o.data.loop_triangles))
        if role=='Hide':
            vg=o.vertex_groups.new(name='Joint_density')
            for v in o.data.vertices:
                p=v.co
                joints=[REST[n][0] for n in REST if n.startswith(('FL_','FR_','HL_','HR_'))]
                d=min((p-j).length for j in joints)
                vg.add([v.index],max(0,1-d/.065),'REPLACE')
            # Shape-aware collapse keeps silhouette; region weights are assigned after reduction.
            # Do not protect the whole connected hide: that prevents reaching the budget.
        bpy.ops.object.modifier_apply(modifier=dec.name)
        o.vertex_groups.clear()
        groups={n:o.vertex_groups.new(name=n) for n in REST}
        # Teeth remain rigid by connected component, including long crossing canines.
        rigid={}
        if role=='Tooth':
            adjacency=[[] for _ in o.data.vertices]
            for e in o.data.edges:
                a,b=e.vertices;adjacency[a].append(b);adjacency[b].append(a)
            for vertex in o.data.vertices:
                if vertex.index in rigid:continue
                todo=[vertex.index];component=set(todo)
                while todo:
                    for other in adjacency[todo.pop()]:
                        if other not in component:component.add(other);todo.append(other)
                centre=sum((o.data.vertices[i].co for i in component),Vector())/len(component)
                n='Jaw' if centre.z<.556 else 'Head'
                for i in component:rigid[i]={n:1.0}
        for v in o.data.vertices:
            w={n:q for n,q in (rigid[v.index] if rigid else weights(v.co,role)).items() if q>1e-6}
            # Four influences maximum; the hierarchy and region assignment give <=4.
            w=dict(sorted(w.items(),key=lambda q:q[1],reverse=True)[:4]);total=sum(w.values())
            for n,q in w.items():groups[n].add([v.index],q/total,'REPLACE')
        if role=='Hide':
            # Relax attachment gradients over the actual surface, keeping distal feet
            # fixed. This avoids abrupt flank weights through a 90-degree collapse.
            adjacency=[[] for _ in o.data.vertices]
            for edge in o.data.edges:
                a,b=edge.vertices;adjacency[a].append(b);adjacency[b].append(a)
            ws=[{o.vertex_groups[g.group].name:g.weight for g in v.groups} for v in o.data.vertices]
            for iteration in range(8):
                relaxed=[]
                for v in o.data.vertices:
                    neighbours=adjacency[v.index];mean={}
                    for i in neighbours:
                        for n,q in ws[i].items():mean[n]=mean.get(n,0)+q/len(neighbours)
                    relaxed.append(mix_weights(ws[v.index],mean,.6*smooth(.34,.44,v.co.z)))
                ws=relaxed
            for v in o.data.vertices:
                for group_index in [g.group for g in v.groups]:o.vertex_groups[group_index].remove([v.index])
                w=dict(sorted(ws[v.index].items(),key=lambda x:x[1],reverse=True)[:4]);total=sum(w.values())
                for n,q in w.items():
                    if q>1e-6:groups[n].add([v.index],q/total,'REPLACE')
        mod=o.modifiers.new('Feral_skeletal_deformation','ARMATURE');mod.object=arm
        # Linear skinning matches glTF/Godot. No preserve-volume-only Blender illusion.
        mod.use_deform_preserve_volume=False;o.parent=arm;o.name='D13B_'+role
        for p in o.data.polygons:p.use_smooth=True


def frame_matrix(name,a,b,reference=None):
    ra,rb=REST[name]
    # Endpoints alone cannot define axial twist. Carry the body's full frame so a
    # sideways collapse rolls the ribcage as well as moving the ends of its spine.
    reference=FRAME_REFERENCE if reference is None else reference
    ref=reference.to_quaternion() if name!='Root' else Quaternion()
    q=(ref@(rb-ra)).rotation_difference(b-a) @ ref
    mat=q.to_matrix().to_4x4() @ ARM.data.bones[name].matrix_local.copy()
    mat.translation=a
    return mat

def ik(a,target,l1,l2,pole):
    d=target-a;length=d.length;direction=d.normalized()
    length=min(length,l1+l2-.0002)
    along=(l1*l1-l2*l2+length*length)/(2*length)
    height=math.sqrt(max(0,l1*l1-along*along))
    pole=V(pole);bend=(pole-direction*pole.dot(direction)).normalized()
    return a+direction*along+bend*height

def pose(clip,t):
    global FRAME_REFERENCE
    T=CLIPS[clip];u=t/T;tau=math.tau
    bob=-.009;shift=V((.005,0,bob));pitch=0;roll=.012;spine_flex=0;head_yaw=0;head_pitch=0;jaw=0;collapse=0
    if clip=='idle':
        breath=math.sin(tau*u)
        shift.z+=.002*breath
        roll+=.006*math.sin(tau*u)
        head_yaw=.025*math.sin(tau*u)+.035*math.exp(-((t-2.65)/.07)**2)
        head_pitch=.017*math.sin(tau*u+.3)
    elif clip=='walk':
        shift.z-=.009*(1-math.cos(tau*u*2))
        shift.x=.007*math.sin(tau*u)
        roll=.02*math.sin(tau*u);pitch=.012*math.sin(tau*u*2)
        spine_flex=.012*math.sin(tau*u);head_yaw=.017*math.sin(tau*u+.7)
    elif clip=='run':
        shift.z+=-.040+.032*math.cos(tau*(u-.18))
        pitch=.055*math.sin(tau*(u-.12));spine_flex=.055*math.sin(tau*(u+.1))
        roll=.012*math.sin(tau*u);head_pitch=-.035
    elif clip=='attack':
        anticip=smooth(0,.26,t)*(1-smooth(.29,.43,t))
        launch=smooth(.29,.45,t)*(1-smooth(.68,1.3,t))
        shift.y=.055*anticip-.22*launch;shift.z-=.055*anticip+.025*launch
        pitch=-.065*anticip+.085*launch;head_pitch=.10*anticip-.12*launch
        jaw=.11*anticip+.21*launch;spine_flex=.035*anticip-.035*launch
    elif clip=='hit':
        recoil=math.sin(math.pi*smooth(0,.60,t))*math.exp(-t*3)
        shift.x+=.045*recoil;shift.y+=.05*recoil
        roll=-.12*recoil;head_yaw=-.14*recoil;head_pitch=.10*recoil
    elif clip=='death':
        buckle=smooth(.10,.58,t);collapse=smooth(.32,1.16,t)
        roll=-1.46*collapse;shift.z-=.39*buckle
        shift.x+=.075*collapse;shift.y+=.035*buckle
        pitch=.09*buckle;head_pitch=.22*collapse;jaw=.07*collapse
        # Small damped impact, then a terminal hold (no automatic resurrection).
        shift.z+=.012*math.exp(-((t-1.20)/.10)**2)
    body=Matrix.Rotation(roll,4,'Y') @ Matrix.Rotation(pitch,4,'X')
    FRAME_REFERENCE=body
    pivot=V((0,.12,.52))
    def tr(p):return pivot+(body @ (p-pivot))+shift
    mats={}
    for name in ['Root','Pelvis','Spine','Chest','Neck','Head','Jaw','Tail_1','Tail_2']:
        a,b=REST[name];a=tr(a);b=tr(b)
        if name=='Root':a=shift.copy();b=a+V((0,0,.1))
        if name in ['Spine','Chest']:
            b.z+=spine_flex*(.6 if name=='Spine' else 1)
        if name in ['Neck','Head','Jaw']:
            angle=head_pitch*(.4 if name=='Neck' else 1)
            anchor=tr(REST['Neck'][0]);rot=Matrix.Rotation(angle,4,'X') @ Matrix.Rotation(head_yaw,4,'Z')
            a=anchor+rot@(a-anchor);b=anchor+rot@(b-anchor)
        if name=='Jaw':b=a+Matrix.Rotation(-jaw,4,'X')@(b-a)
        if name.startswith('Tail'):
            b.x+=.006*math.sin(tau*u-.5 if name=='Tail_2' else tau*u)
        mats[name]=frame_matrix(name,a,b)
        if clip=='idle' and name=='Chest':
            mats[name]=mats[name] @ Matrix.Diagonal((1+.009*math.sin(tau*u),1,1+.006*math.sin(tau*u),1))
    feet={};stance={}
    for side,s in [('L',1),('R',-1)]:
        for kind in ['F','H']:
            pre=kind+side;ns=[f'{pre}_{i}' for i in range(4)]
            origin=REST[ns[0]][0]
            a=tr(origin);foot=REST[ns[3]][0].copy();neutral=foot.copy()
            is_stance=True
            if clip in SPEEDS:
                duty=.76 if clip=='walk' else .43
                offsets={'HL':0,'FL':.25,'HR':.51,'FR':.77} if clip=='walk' else {'HL':0,'HR':.12,'FL':.47,'FR':.59}
                ph=(u+offsets[pre])%1;stride=.24 if clip=='walk' else .42
                if clip=='run' and kind=='F':foot.y-=.06
                if ph<duty:foot.y+=stride*(ph/duty-.5)
                else:
                    sw=(ph-duty)/(1-duty);foot.y+=stride*(.5-smooth(0,1,sw))
                    foot.z+=(.05 if clip=='walk' else .11)*math.sin(math.pi*sw)**1.3
                    is_stance=False
            elif clip=='attack':
                # Hindquarters brace for the push; forefeet lift and catch the lunge.
                if kind=='F':
                    lift=smooth(.27,.37,t)*(1-smooth(.46,.61,t))
                    foot.y-=.19*smooth(.33,.53,t)*(1-smooth(.8,1.3,t))
                    foot.z+=.085*lift
                else:
                    foot.y+=.035*smooth(.12,.3,t)*(1-smooth(.64,1.3,t))
            feet[pre]=foot.copy();stance[pre]=is_stance
            if kind=='F':
                sa,sb=REST['Scapula_'+side];sa=tr(sa);sb=a.copy()
                if clip in SPEEDS:
                    glide=.011*math.sin(tau*u+(0 if side=='L' else math.pi))
                    a.y+=glide;sb=a.copy()
                mats['Scapula_'+side]=frame_matrix('Scapula_'+side,sa,sb)
            # Keep the paw level throughout stance; a mild toe drop in flight.
            low=foot+(REST[ns[2]][0]-REST[ns[3]][0])
            if clip=='death':low=foot+(body@(REST[ns[2]][0]-REST[ns[3]][0]))
            l1=(REST[ns[0]][1]-origin).length;l2=(REST[ns[1]][1]-REST[ns[1]][0]).length
            knee=ik(a,low,l1,l2,(0,1 if kind=='F' else -1,0))
            paw_end=foot+(body@(REST[ns[3]][1]-REST[ns[3]][0]) if clip=='death' else REST[ns[3]][1]-REST[ns[3]][0])
            for i,(name,p,q) in enumerate(zip(ns,[a,knee,low,foot],[knee,low,foot,paw_end])):
                mats[name]=frame_matrix(name,p,q,Matrix.Identity(4) if i>=2 and clip!='death' else None)
            if clip=='death':
                # After support fails, release the legs into a folded FK pose carried
                # by the falling body. Keeping IK targets under a rolled torso forces
                # impossible shoulder twists and looks like a puppet held by its feet.
                release=smooth(.22,.66,t)
                points=[origin.copy()];rot=Matrix.Identity(4)
                angles=[.85,-1.10,.20,0] if kind=='F' else [-.85,1.35,-.40,0]
                for name,angle in zip(ns,angles):
                    rot=rot @ Matrix.Rotation(angle,4,'X')
                    points.append(points[-1]+rot@(REST[name][1]-REST[name][0]))
                for i,name in enumerate(ns):
                    fk=frame_matrix(name,tr(points[i]),tr(points[i+1]))
                    mats[name]=mats[name].lerp(fk,release)
                # Slerped frames and linearly interpolated endpoints do not describe
                # the same rigid chain. Rebuild the head of each child from its
                # parent's actual rotated tail, preserving every anatomical length.
                for i in range(1,4):
                    previous=ns[i-1]
                    mats[ns[i]].translation=mats[previous] @ V((0,ARM.data.bones[previous].length,0))

    return mats,feet,stance


def set_pose(mats):
    # Derive local basis directly from world-space solve. No dependency-graph lag.
    for name,m in mats.items():
        b=ARM.data.bones[name];parent=PARENT[name]
        if parent:
            local_rest=ARM.data.bones[parent].matrix_local.inverted()@b.matrix_local
            basis=local_rest.inverted()@mats[parent].inverted()@m
        else:basis=b.matrix_local.inverted()@m
        pb=ARM.pose.bones[name];pb.matrix_basis=basis
    bpy.context.view_layer.update()


def bake(meshes):
    ARM.animation_data_create()
    for clip,duration in CLIPS.items():
        action=bpy.data.actions.new(clip);action.use_fake_user=True;ARM.animation_data.action=action
        frames=round(duration*FPS)
        for f in range(frames+1):
            t=f/FPS;mats,_,_=pose(clip,t);set_pose(mats)
            if clip=='death':
                # Place the actual deformed skin on the floor, never guessing by root height.
                deps=bpy.context.evaluated_depsgraph_get()
                lowest=min(v.co.z for o in meshes for v in o.evaluated_get(deps).data.vertices)
                if t>.2 and lowest<.001:
                    for m in mats.values():m.translation.z+=.001-lowest
                    set_pose(mats)
            for pb in ARM.pose.bones:
                pb.rotation_mode='QUATERNION'
                # Quaternion continuity, including the loop seam.
                if f and pb.rotation_quaternion.dot(previous[pb.name])<0:pb.rotation_quaternion.negate()
                pb.keyframe_insert(data_path='location',frame=f,group=pb.name)
                pb.keyframe_insert(data_path='rotation_quaternion',frame=f,group=pb.name)
                pb.keyframe_insert(data_path='scale',frame=f,group=pb.name)
            previous={p.name:p.rotation_quaternion.copy() for p in ARM.pose.bones}
        # NLA strip names survive glTF export as six independent clips.
        track=ARM.animation_data.nla_tracks.new();track.name=clip
        track.strips.new(clip,0,action);track.mute=True
        print('BAKED',clip,frames+1)
    ARM.animation_data.action=None
    for p in ARM.pose.bones:p.matrix_basis=Matrix.Identity(4)
    bpy.context.view_layer.update()


def main():
    global ARM
    for p in ['source','export','review']:(BASE/p).mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/models/enemy_concepts/source/feral_a4.blend'))
    for o in list(bpy.data.objects):
        if o.type!='MESH':bpy.data.objects.remove(o,do_unlink=True)
    meshes=[o for o in bpy.data.objects if o.type=='MESH']
    define_rig()
    data=bpy.data.armatures.new('Feral_27_bones');ARM=bpy.data.objects.new('FeralRig',data);bpy.context.scene.collection.objects.link(ARM)
    bpy.context.view_layer.objects.active=ARM;ARM.select_set(True);bpy.ops.object.mode_set(mode='EDIT')
    for name,(a,b) in REST.items():
        eb=data.edit_bones.new(name);eb.head=a;eb.tail=b
        if PARENT[name]:eb.parent=data.edit_bones[PARENT[name]]
    bpy.ops.object.mode_set(mode='OBJECT');ARM.show_in_front=True
    reduce_and_bind(ARM,meshes);bake(meshes)
    bpy.context.scene.render.fps=FPS;bpy.context.scene.frame_start=0;bpy.context.scene.frame_end=120
    for o in meshes:o.data.calc_loop_triangles()
    manifest={'stage':'D13-B','source':'D13-A4 (read only)','triangles':sum(len(o.data.loop_triangles) for o in meshes),'meshes':{o.name:len(o.data.loop_triangles) for o in meshes},'bones':len(REST),'materials':len({m.name for o in meshes for m in o.data.materials}),'fps':FPS,'clips':CLIPS,'motion_m_per_second':SPEEDS,'max_influences':4,'skinning':'linear','root_motion':'walk/run in place, preview translation matched to stance; attack bounded lunge/recovery; death terminal'}
    (BASE/'export/manifest.json').write_text(json.dumps(manifest,indent=2))
    # Preserve every pre-existing prototype backup before Blender rotates .blend1.
    stamp=datetime.datetime.now().strftime('%Y%m%d_%H%M%S_%f')
    for filename in ['feral_d13b.blend','feral_d13b.blend1']:
        existing=BASE/'source'/filename
        if existing.exists():
            archive=BASE/'source/history';archive.mkdir(exist_ok=True)
            shutil.copy2(existing,archive/(stamp+'_'+filename))
    bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'source/feral_d13b.blend'))
    bpy.ops.object.select_all(action='DESELECT');ARM.select_set(True)
    for o in meshes:o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(BASE/'export/feral_d13b.glb'),export_format='GLB',use_selection=True,export_apply=False,export_animations=True,export_animation_mode='ACTIONS',export_skins=True,export_influence_nb=4,export_vertex_color='ACTIVE',export_cameras=False,export_lights=False,export_force_sampling=True,export_frame_range=False,export_optimize_animation_size=False)
    print('D13B_OK',json.dumps(manifest))

if __name__=='__main__':main()
