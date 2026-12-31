extends Node3D
## 065 -- actual authored vertices, colors & standard BossModel poses. No
## hitboxes/AI/attack or pixel-render claim. The sampled visible floor ring is
## an independent presentation witness before 066's real wave mechanics.
const MODEL:=preload("res://scripts/bosses/lunar_guardian_model.gd")
const ORACLE:=preload("res://scripts/bosses/veiled_oracle_model.gd")
const REGENT:=preload("res://scripts/bosses/briar_regent_model.gd")
const ACTUAL_STAGE:=preload("res://scenes/world/ritual_clearing.tscn")
var checks:=0
var failures:=0
var model:Node3D
var cam:Camera3D
var meshes:Array[Node]
var extents:Dictionary={}
var snapshots:Dictionary={}
var masks:Dictionary={}
var wide_masks:Dictionary={}
var sizes:=[Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]

func check(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label," ",str(detail))

func _vertices(obj:Node3D)->PackedVector3Array:
	var pts:=PackedVector3Array()
	for m:MeshInstance3D in obj.find_children("*","MeshInstance3D",true,false):
		var vs:PackedVector3Array=m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var tr:Transform3D=m.global_transform
		pts.append_array(tr*vs)
	return pts

func _bounds(vs:PackedVector3Array)->AABB:
	var box:=AABB(vs[0],Vector3.ZERO)
	for v in vs:box=box.expand(v)
	return box

func _covered(vs:PackedVector3Array)->bool:
	var samples:Array[Vector4]=model.body_points()
	for p in vs:
		var yes:=false
		for s in samples:
			if p.distance_squared_to(Vector3(s.x,s.y,s.z))<=s.w*s.w+.002:yes=true;break
		if not yes:return false
	return not samples.is_empty()

func _local_bounds(obj:Node3D)->AABB:
	var vs:=_vertices(obj)
	return _bounds(obj.global_transform.affine_inverse()*vs)

func _palette()->bool:
	var dark:=1.;var light:=0.;var count:=0;var blue:=0
	for m:MeshInstance3D in meshes:
		if m.material_override!=model._fur:continue
		var c:PackedColorArray=m.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		for a in c:
			count+=1;dark=minf(dark,a.get_luminance());light=maxf(light,a.get_luminance())
			if a.b>a.r+.02 and a.g>a.r:blue+=1
	print("COAT_VERTEX_COLOR ",count," cool ",blue," luminance ",dark," → ",light)
	return count>500 and blue>count*.85 and light-dark>.13 and model._fur.roughness>.6

func _eyes_visible()->bool:
	var lens:MeshInstance3D=model.find_child("JadeAlmondEyes",true,false)
	if not is_instance_valid(lens):return false
	var opaque:=PackedVector3Array()
	for m:MeshInstance3D in meshes:
		if m==lens:continue
		opaque.append_array(m.global_transform*m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	var pts:PackedVector3Array=lens.global_transform*lens.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var colors:PackedColorArray=lens.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var seen:=[0,0]
	var eye_origin:=model.global_position+Vector3(0,5.5,-12)
	for k in range(0,pts.size(),3):
		var mid:Vector3=(pts[k]+pts[k+1]+pts[k+2])/3.
		# Distinguish luminous green iris from pale catchlight.
		if colors[k].g<=colors[k].r*1.25 or colors[k].g<colors[k].b:continue
		var clear:=true
		for i in range(0,opaque.size(),3):
			if Geometry3D.segment_intersects_triangle(mid,eye_origin,opaque[i],opaque[i+1],opaque[i+2])!=null:
				clear=false;break
		if clear:seen[0 if mid.x<model.global_position.x else 1]+=1
	print("VISIBLE_JADE_FACETS ",seen)
	return seen[0]>=3 and seen[1]>=3

func _project(p:Vector3,size:Vector2i)->Vector2:
	var local:Vector3=cam.global_transform.affine_inverse()*p
	var focal:float=float(size.y)*.5/tan(deg_to_rad(cam.fov)*.5)
	return Vector2(size)*.5+Vector2(local.x,-local.y)*focal/maxf(.001,-local.z)

func _screen(vs:PackedVector3Array,size:Vector2i)->Rect2:
	var box:=Rect2(_project(vs[0],size),Vector2.ZERO)
	for v in vs:box=box.expand(_project(v,size))
	return box

## Half-resolution union of actual projected triangles. Does visible shape
## materially change at a fixed heading? No GPU/canvas-scale workaround.
func _silhouette(vs:PackedVector3Array,size:Vector2i)->Dictionary:
	var scaled:=Vector2i(size.x/2,size.y/2)
	var pixels:Dictionary={}
	for i in range(0,vs.size(),3):
		var a:=_project(vs[i],scaled)
		var b:=_project(vs[i+1],scaled)
		var c:=_project(vs[i+2],scaled)
		var denom:float=(b-a).cross(c-a)
		if absf(denom)<.00001:continue
		var lo:=Vector2i(floori(minf(a.x,minf(b.x,c.x))),floori(minf(a.y,minf(b.y,c.y))))
		var hi:=Vector2i(ceili(maxf(a.x,maxf(b.x,c.x))),ceili(maxf(a.y,maxf(b.y,c.y))))
		lo=lo.max(Vector2i.ZERO);hi=hi.min(scaled-Vector2i.ONE)
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var at:=Vector2(x+.5,y+.5)
				var u:float=(at-a).cross(c-a)/denom
				var v:float=(b-a).cross(at-a)/denom
				if u>=0. and v>=0. and u+v<=1.:pixels[y*scaled.x+x]=true
	return pixels

func _iou(a:Dictionary,b:Dictionary)->float:
	var shared:=0
	for k in a:
		if b.has(k):shared+=1
	return float(shared)/maxf(1.,a.size()+b.size()-shared)

func _visible_floor(vs:PackedVector3Array,radius:float)->int:
	# Presentation-only witness: a ring 4.7m away (beyond the designed
	# core/body tail), sample 24 views of the actual triangle cloud, not
	# the later 066 attack gaps. Does the boss obscure this whole region?
	var count:=0
	for j in 24:
		var a:=TAU*float(j)/24.
		var point:=Vector3(cos(a)*radius,.04,sin(a)*radius)
		var clear:=true
		for i in range(0,vs.size(),3):
			if Geometry3D.segment_intersects_triangle(cam.global_position,point,vs[i],vs[i+1],vs[i+2])!=null:
				clear=false;break
		if clear:count+=1
	return count

func _snapshot(label:String) -> void:
	if not OS.get_cmdline_user_args().has("--lunar-preview"):return
	# Explicit private software-preview data. Regular regression writes no file.
	var out:Array=[]
	for m:MeshInstance3D in meshes:
		var a:Array=m.mesh.surface_get_arrays(0)
		var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var cs:PackedColorArray=a[Mesh.ARRAY_COLOR]
		var verts:Array=[];var norms:Array=[];var cols:Array=[]
		for i in vs.size():
			var p:Vector3=m.global_transform*vs[i]
			var n:Vector3=(m.global_transform.basis.inverse().transposed()*ns[i]).normalized()
			verts.append([p.x,p.y,p.z]);norms.append([n.x,n.y,n.z])
			var c:Color=cs[i].linear_to_srgb();cols.append([c.r,c.g,c.b])
		out.append({"name":String(m.name),"v":verts,"n":norms,"c":cols})
	snapshots[label]=out

func _pose(label:String,mode:String,duration:float,advance:float)->void:
	model.play_state(mode,duration)
	# Exact fixed steps, matching shipped physics-view sampling cadence.
	for i in ceili(advance*60.):model._process(1./60.)
	var b:=_bounds(_vertices(model))
	extents[label]=b
	check(label+" has covered actual vertices, ground contact and unchanged model origin",_covered(_vertices(model)) and absf(b.position.y)<.045 and model.position.is_zero_approx(),b)
	_snapshot(label)

func _projection(label:String,require_distinct:bool=true)->void:
	var yaws:Array=[model.rotation.y] if model.current_state()==model.STATE_DEFEAT else [PI-.20,PI*.50+.18,-.34]
	for i in yaws.size():
		var yaw:float=yaws[i]
		if model.current_state()!=model.STATE_DEFEAT:model.set_facing(yaw,3.0)
		var vs:=_vertices(model)
		var outside:=_visible_floor(vs,4.7)
		var near:=_visible_floor(vs,3.35)
		check(label+" representative floor rings not swallowed by model",outside>=16 and near>=12,"outer %d/24, inner %d/24"%[outside,near])
		for size:Vector2i in sizes:
			var rect:=_screen(vs,size)
			var view:=Rect2(Vector2.ZERO,Vector2(size))
			var visible:=view.encloses(rect) and rect.size.x>size.x*.032 and rect.size.y>size.y*.073 and rect.size.x<view.size.x*.37 and rect.size.y<view.size.y*.42
			check("%s %.2f rad projects at physical %s"%[label,yaw,size],visible,rect.size)
			if i!=0 or model.current_state()==model.STATE_DEFEAT:continue
			var mask:=_silhouette(vs,size)
			if label=="idle":masks[size]=mask
			elif masks.has(size) and require_distinct:
				var overlap:=_iou(mask,masks[size])
				# Read actual triangles, not a padded bounding box. Idle vs
				# movement/brace/release/narrow charge has a real outline change.
				check(label+" actual projected outline differs from idle at "+str(size),mask.size()>100 and overlap<.985,"half-resolution %d pixels, IoU %.3f"%[mask.size(),overlap])
			if label=="wide windup":wide_masks[size]=mask
			elif label=="narrow windup" and wide_masks.has(size):
				var difference:=_iou(mask,wide_masks[size])
				check("wide and narrow visible brace silhouettes differ at "+str(size),difference<.985,difference)


func _run()->void:
	model=MODEL.new()
	# This legacy segmented model inventory/geometry contract remains exact.
	# New actual continuous native visual shell has its own strict test.
	model._enable_continuous_skin=false
	add_child(model);model.set_process(false)
	meshes=model.find_children("*","MeshInstance3D",true,false)
	var upright:=_vertices(model)
	var b:=_bounds(upright)
	var count:int=upright.size()/3
	check("joint-baked geometry, distinct elongated footprint",meshes.size()>=12 and meshes.size()<=16 and count>1200 and count<4500,"%d meshes %d triangles"%[meshes.size(),count])
	check("slender original wedge ears & long tapered tail, not giant bulk",b.size.x<1.90 and b.size.x>1.3 and b.size.z>5.1 and b.size.z<6.0 and b.end.y>3.32 and b.end.y<3.86 and absf(b.position.y)<.02,b)
	check("no physics/attack/nav authority",model.find_children("*","CollisionObject3D",true,false).is_empty() and model.find_children("*","NavigationAgent3D",true,false).is_empty())
	var layered:=true
	for m:MeshInstance3D in meshes:
		layered=layered and m.layers==MODEL.FUR_LAYER and m.mesh.get_surface_count()==1 and m.material_override is StandardMaterial3D and m.material_override.vertex_color_use_as_albedo
		if m.material_override==model._fur or m.material_override==model._mask:
			layered=layered and m.material_override.albedo_texture!=null and m.material_override.albedo_texture.resource_name=="lunar_original_coat_atlas"
		else:layered=layered and m.material_override.albedo_texture==null
	check("single boss-layer surface per joint, original grade and authored embedded pigment only",layered)
	check("Russian Blue cool silver-tipped actual pigment",_palette())
	check("both jade almond lenses visible to frontal observer",_eyes_visible())
	check("vertex-derived clearance spheres cover upright anatomy",_covered(upright))
	var oracle:=ORACLE.new();var regent:=REGENT.new();add_child(oracle);add_child(regent)
	oracle.set_process(false);regent.set_process(false);oracle.position=Vector3(30,0,0);regent.position=Vector3(-30,0,0)
	var ob:=_local_bounds(oracle);var rb:=_local_bounds(regent)
	print("BREED_BOUNDS lunar=",b," oracle=",ob," regent=",rb)
	check("different silhouette from actual tall bare Oracle and broad-maned Regent",b.size.x<ob.size.x*.90 and b.size.x<rb.size.x*.82 and b.end.y<rb.end.y-.30)
	oracle.queue_free();regent.queue_free()
	var stage:=ACTUAL_STAGE.instantiate()
	var rig:Node3D=stage.get_node("CameraRig")
	stage.remove_child(rig);stage.free();add_child(rig);rig.set_process(false)
	rig.global_position=Vector3(0,rig.focus_height,0);rig._mode=rig.Mode.BOSS;rig._tick_framing(10.)
	cam=rig.camera;cam.make_current()
	await get_tree().process_frame
	check("actual unmodified arena boss camera full pullback and FOV",is_equal_approx(cam.fov,rig.fov) and rig.current_boom()>28.9 and rig.current_boom()<29.2,[cam.fov,rig.current_boom()])
	_snapshot("idle")
	await _projection("idle")
	model.set_facing(0.,3.)
	var paw:Vector3=model.paw_tip_position()
	_pose("chase",model.STATE_CHASE,0.,.20)
	check("diagonal gait visibly displaces a real paw and remains presentation-only",model.paw_tip_position().distance_to(paw)>.12 and model.position.is_zero_approx())
	await _projection("chase")
	model.set_facing(0.,3.)
	model.set_wave_variant(&"wide")
	_pose("wide_windup",model.STATE_WINDUP,800.,.70)
	var brace:Vector3=model.paw_tip_position()
	var wide_pose:Vector3=model._upper[0].rotation
	check("wide charge distinct recognizable low chest and planted stance",model._rig.scale.y<.94 and model._head.rotation.x<-.13 and wide_pose.z>.08)
	model.set_wave_variant(&"narrow")
	check("changing future variant cannot alter active warning",model.wave_variant()==&"wide")
	await _projection("wide windup")
	model.set_facing(0.,3.)
	_pose("wide_release",model.STATE_RELEASE,500.,.23)
	check("release sweeps from the committed brace",model.paw_tip_position().distance_to(brace)>.24 and model.wave_variant()==&"wide")
	await _projection("release")
	model.set_facing(0.,3.)
	_pose("recover",model.STATE_RECOVERY,500.,.25)
	check("recovery actually settles the stretched coat",model._rig.scale.y>.955)
	await _projection("recovery",false)
	model.set_facing(0.,3.)
	_pose("narrow_windup",model.STATE_WINDUP,570.,.49)
	check("narrow charge latches next only at new state; asymmetric paw",model.wave_variant()==&"narrow" and absf(model._upper[0].rotation.z)<wide_pose.z*.4 and absf(model._upper[1].rotation.x-model._upper[0].rotation.x)>.12)
	await _projection("narrow windup")
	model.set_facing(0.,3.)
	_pose("hit",model.STATE_HIT,300.,.10)
	await _projection("hit")
	model.set_facing(0.,3.)
	var coat:Color=model._fur.albedo_color
	model.set_phase_aura(Color("#7f34c8"));model.flash_hit();model._process(.01)
	check("auras and hit flash do not dye actual coat or change state",model._fur.albedo_color==coat and model._fur.emission_enabled and model.current_state()==model.STATE_HIT and model._eyes.emission.g>model._eyes.emission.r)
	model._process(.8)
	check("brief hit clears",not model._fur.emission_enabled)
	model.set_facing(.72,1.)
	check("turn faces model only, no body displacement",model.rotation.y>.68 and model.position.is_zero_approx())
	_pose("fall",model.STATE_DEFEAT,980.,1.05)
	var fallen:=_bounds(_vertices(model))
	check("terminal grounded fall, clearance covers actual fallen model",absf(fallen.position.y)<.012 and fallen.size.y<b.size.y*.76 and _covered(_vertices(model)),fallen)
	await _projection("defeat")
	model.play_state(model.STATE_CHASE);model.set_facing(0.,3.);model.flash_hit();model._process(2.)
	var final:=_bounds(_vertices(model))
	check("terminal cannot be overwritten by movement, hit or facing",model.current_state()==model.STATE_DEFEAT and model.rotation.y>.68 and final.is_equal_approx(fallen) and not model._fur.emission_enabled)
	if not snapshots.is_empty():
		var file:=FileAccess.open("user://lunar_guardian_pose_sample.json",FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(snapshots));file.close()
	_continuous_contract()
	print("checks: %d    failures: %d"%[checks,failures])
	print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
func _ready()->void:_run.call_deferred()

# Retain the complete legacy geometry coverage test above. A new actual
# continuous skin has its own native weighted and fail-closed checks instead
# of weakening old triangle/vertex or silhouette requirements.
func _actual_skin_floor(cat:Node3D)->float:
	var low:=INF;var sk:Skeleton3D=cat._continuous.skeleton
	for mesh:MeshInstance3D in cat._continuous.art.find_children("*","MeshInstance3D",true,false):
		var skin:=mesh.skin;var transforms:Array[Transform3D]=[]
		for bind in skin.get_bind_count():
			var b:=skin.get_bind_bone(bind)
			if b<0:b=sk.find_bone(skin.get_bind_name(bind))
			transforms.append(sk.global_transform*sk.get_bone_global_pose(b)*skin.get_bind_pose(bind))
		for surface in mesh.mesh.get_surface_count():
			var a:Array=mesh.mesh.surface_get_arrays(surface)
			var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var joints:PackedInt32Array=a[Mesh.ARRAY_BONES];var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			var stride:int=joints.size()/points.size()
			for i in points.size():
				var p:=Vector3.ZERO
				for k in stride:
					var v:=i*stride+k
					if weights[v]!=0.:p+=(transforms[joints[v]]*points[i])*weights[v]
				low=minf(low,p.y-cat.global_position.y)
	return low

func _continuous_contract()->void:
	var script:=MODEL.ContinuousSkin
	var raw:Node3D=(load(script.ASSET) as PackedScene).instantiate()
	add_child(raw)
	var sk:Skeleton3D=raw.find_children("*","Skeleton3D",true,false)[0]
	var signature:String=script.native_signature(raw,sk)
	check("current actual native Lunar art matches fitted signature",signature==script.EXPECTED_NATIVE_SIGNATURE and sk.get_bone_count()==12)
	var original:Transform3D=sk.get_bone_rest(2);var drift:=original;drift.origin.x+=.021
	sk.set_bone_rest(2,drift)
	check("fitted Lunar signature rejects unrelated changed rest",script.native_signature(raw,sk)!=signature)
	sk.set_bone_rest(2,original)
	var mesh:MeshInstance3D=raw.find_children("*","MeshInstance3D",true,false)[0]
	var old_skin:=mesh.skin;var altered_skin:=old_skin.duplicate() as Skin
	var bind:=altered_skin.get_bind_pose(0);bind.origin.y+=.018
	altered_skin.set_bind_pose(0,bind);mesh.skin=altered_skin
	check("fitted Lunar signature rejects unrelated changed skin bind",script.native_signature(raw,sk)!=signature)
	mesh.skin=old_skin
	var material:StandardMaterial3D=mesh.get_active_material(0)
	var altered:=material.duplicate() as StandardMaterial3D
	altered.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA if altered.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED else BaseMaterial3D.TRANSPARENCY_DISABLED
	mesh.set_surface_override_material(0,altered)
	check("fitted Lunar signature rejects altered material opacity",script.native_signature(raw,sk)!=signature)
	mesh.set_surface_override_material(0,null)
	raw.free()
	var scene:=load("res://scenes/entities/bosses/lunar_guardian.tscn") as PackedScene
	var a:CharacterBody3D=scene.instantiate();var b:CharacterBody3D=scene.instantiate()
	var old:Node3D=a.get_node("ModelRoot").get_child(0);var new:Node3D=b.get_node("ModelRoot").get_child(0)
	old._enable_continuous_skin=false
	add_child(a);add_child(b);a.set_physics_process(false);b.set_physics_process(false);old.set_process(false);new.set_process(false)
	check("actual ordinary actor selects continuous skin, explicit fallback still original",new._using_continuous and not old._using_continuous)
	if not new._using_continuous:a.free();b.free();return
	var hidden:=true
	for item in new._supports:hidden=hidden and not item[0].visible
	var shell:Node3D=b.get_node("ModelRoot/MonsterShell")
	check("the fighting guardian conceals the native skin",shell.visible and new._continuous.art.find_children("*","MeshInstance3D",true,false).all(func(m):return m.layers==0))
	shell.direct_release()
	shell.separate(1.,true)
	var n_surfaces:=0;var layered:=true
	for me:MeshInstance3D in new._continuous.art.find_children("*","MeshInstance3D",true,false):
		hidden=hidden and me.is_visible_in_tree()
		layered=layered and me.layers==MODEL.FUR_LAYER and me.skin!=null and me.get_node_or_null(me.skeleton)==new._continuous.skeleton
		n_surfaces+=me.mesh.get_surface_count()
		for si in me.mesh.get_surface_count():
			var array:Array=me.mesh.surface_get_arrays(si)
			if array[Mesh.ARRAY_COLOR]!=null and not (array[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty():
				var owned:=me.get_active_material(si) as StandardMaterial3D
				layered=layered and owned!=null and owned.vertex_color_use_as_albedo and not owned.vertex_color_is_srgb
	check("after release only the native Lunar skin and coat render on the original layer",hidden and layered and n_surfaces==13)
	check("actual native coat and guard per-instance flash, iris-only phase",new._continuous.flash_materials.size()==2 and new._continuous.phase_materials.size()==1)
	for i in 12:old._process(1./60.);new._process(1./60.)
	check("initial actual full weighted floor",absf(_actual_skin_floor(new)-.006)<.002)
	old.play_state(BossModel.STATE_CHASE);new.play_state(BossModel.STATE_CHASE)
	var exact:=true;var contacts:=4
	for i in 72:
		var step:=Vector3(0.,0.,-.82/60.)
		a.position+=step;b.position+=step
		old._process(1./60.);new._process(1./60.)
		exact=exact and old.body_points()==new.body_points() and old.paw_tip_position()==new.paw_tip_position() and a.health.hp==b.health.hp and a.collision_layer==b.collision_layer
		var m:RefCounted=new._continuous.motion
		if m.active:
			var planted:=0
			for k in 4:
				if new._continuous.pad_y(k,m.lower[k].global_transform)+new._continuous.last_floor_shift-new.global_position.y<=.035:planted+=1
			contacts=mini(contacts,planted)
	check("independent true approach advances with two planted paws and original hidden authority exact",exact and new._continuous.motion.active and contacts>=2)
	check("actual imported full weighted skin stays grounded on approach",absf(_actual_skin_floor(new)-.006)<.02)
	new.set_phase_aura(Color("#8152c1"));new.flash_hit();old.flash_hit();old._process(.01);new._process(.01)
	var flashed:=true
	for m in new._continuous.flash_materials:flashed=flashed and m.emission_enabled
	check("new actual body and short fibres flash together, not base atlas mutation",flashed)
	old.play_state(BossModel.STATE_DEFEAT);new.play_state(BossModel.STATE_DEFEAT)
	for i in 84:old._process(1./60.);new._process(1./60.)
	check("actual whole native shell terminal grounded, original marker/support and host transform intact",absf(_actual_skin_floor(new)-.006)<.002 and old.body_points()==new.body_points() and old.paw_tip_position()==new.paw_tip_position() and a.position==b.position)
	a.free();b.free()
