extends Node3D
## Production procedural triangles at the actual game rig's fully pulled-back
## boss camera. The CPU z-buffer below evaluates projected geometry and the
## imported coat's real UV pigment; this is not a GPU screenshot/subjective art test.
const BENGAL := preload("res://scripts/bosses/bengal_huntress_model.gd")
const REGENT := preload("res://scripts/bosses/briar_regent_model.gd")
const ORACLE := preload("res://scripts/bosses/veiled_oracle_model.gd")
const ROSTER := preload("res://scripts/bosses/boss_roster.gd")
const CATALOG := preload("res://scripts/bestiary/catalog.gd")
const ACTUAL_STAGE := preload("res://scenes/world/ritual_clearing.tscn")
var checks:=0
var failures:=0
var camera:Camera3D
var coat_pixels:Image

func check(label:String,ok:bool,detail:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("[PASS] " if ok else "[FAIL] ",label," ",detail)

func _ready()->void:
	_run.call_deferred()

func _run()->void:
	var m:=BENGAL.new();add_child(m);m.set_process(false)
	var regent:=REGENT.new();add_child(regent);regent.set_process(false)
	var oracle:=ORACLE.new();add_child(oracle);oracle.set_process(false)
	var stage:=ACTUAL_STAGE.instantiate()
	var rig:Node3D=stage.get_node("CameraRig");stage.remove_child(rig);stage.free();add_child(rig);rig.set_process(false)
	rig.global_position=Vector3(0,rig.focus_height,0);rig._mode=rig.Mode.BOSS;rig._tick_framing(10.0)
	camera=rig.camera;camera.make_current()
	check("actual unchanged arena boss camera: fov, complete pullback",is_equal_approx(camera.fov,rig.fov) and rig.current_boom()>28.9 and rig.current_boom()<29.2,[camera.fov,rig.current_boom()])
	var meshes:=m.find_children("*","MeshInstance3D",true,false)
	var base:=_vertices(m);var bounds:=_bounds(base)
	var reg_bounds:=_bounds(_vertices(regent));var oracle_bounds:=_bounds(_vertices(oracle))
	check("independent closed joint sculpture budget, one surface per part",meshes.size()>=24 and meshes.size()<=30 and base.size()/3>=2100 and base.size()/3<9500 and meshes.all(func(x:MeshInstance3D)->bool:return x.layers==BENGAL.FUR_LAYER and x.mesh.get_surface_count()==1),[meshes.size(),base.size()/3])
	check("athletic low stance and longer silhouette than upright Regent/Oracle",bounds.size.y+0.75<minf(reg_bounds.size.y,oracle_bounds.size.y) and bounds.size.z>maxf(reg_bounds.size.z,oracle_bounds.size.z)*1.12,[bounds,reg_bounds,oracle_bounds])
	var body_width:float=(m.find_child("RosetteCoat",true,false) as MeshInstance3D).mesh.get_aabb().size.x
	var paw_floor:Array[float]=[]
	for leg in m._legs:paw_floor.append(_bounds(_vertices(leg.pad)).position.y)
	check("all four actual paws touch near floor, slim tapered trunk and long tail",absf(bounds.position.y)<.045 and body_width<1.60 and bounds.size.x<2.2 and m._legs.size()==4 and m._tail.size()>=5 and paw_floor.all(func(y:float)->bool:return absf(y)<.045),[body_width,paw_floor,bounds])
	check("model contains no collision, health or attack/controller; independently released catalogue references the actor",m.find_children("*","CollisionObject3D",true,false).is_empty() and m.find_children("*","Health",true,false).is_empty() and ROSTER.eligible(false).size()==5 and ROSTER.definition(&"bengal_huntress").scene=="res://scenes/entities/bosses/bengal_huntress.tscn" and CATALOG.new().pages.has("boss/bengal_huntress"))
	check("actual segmented victory spheres cover every upright mesh vertex",_covered(m,base),m.body_points().size())
	var body:MeshInstance3D=m.find_child("RosetteCoat",true,false)
	var arrays:Array=body.mesh.surface_get_arrays(0);coat_pixels=(body.material_override as StandardMaterial3D).albedo_texture.get_image()
	if coat_pixels.is_compressed():coat_pixels.decompress()
	check("actual closed body owns periodic UVs and original imported texture",arrays[Mesh.ARRAY_TEX_UV].size()==arrays[Mesh.ARRAY_VERTEX].size() and coat_pixels.get_size()==Vector2i(768,512) and (body.material_override as StandardMaterial3D).albedo_texture!=null,[arrays[Mesh.ARRAY_TEX_UV].size(),coat_pixels.get_size()])
	# Compare actual full-resolution projected silhouettes and readable dark
	# ring pigment, with occlusion from head/limbs. Angles include flank,
	# oblique facing and rear; same camera for all three real sculptures.
	var standing:Dictionary={}
	for size:Vector2i in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
		for yaw:float in [0.,PI*.5,PI*.78,PI]:
			m.rotation.y=yaw;regent.rotation.y=yaw;oracle.rotation.y=yaw
			var bengal:=_raster(m,size,true)
			if yaw==PI*.78:standing[size]=bengal
			var r:=_raster(regent,size,false);var o:=_raster(oracle,size,false)
			var overlap_r:=_iou(bengal,r);var overlap_o:=_iou(bengal,o)
			var b:Rect2i=bengal.bounds;var ratio:float=float(bengal.dark)/maxf(1.,bengal.coat)
			var detail:=[size,snappedf(yaw,.01),b,bengal.coat,bengal.dark,bengal.components,bengal.eyes,bengal.tail,snappedf(overlap_r,.01),snappedf(overlap_o,.01)]
			print("BENGAL_PROJECT ",detail)
			check("actual camera contour fully on frame, distinct from both other bosses",Rect2i(Vector2i.ZERO,size).encloses(b) and b.size.x>=33 and b.size.y>=39 and overlap_r<.78 and overlap_o<.78,detail)
			check("readable separated rosette pigment on real visible coat, not an overlay",bengal.coat>=200 and bengal.dark>=26 and ratio>=.045 and ratio<.48 and bengal.components>=3,detail)
			if yaw==PI*.5:
				check("long segmented dark-ring tail reads beyond flank",bengal.tail>=30,detail)
			if yaw==PI:
				check("face retains visible hunter eyes under real camera",bengal.eyes>=3,detail)
	m.rotation.y=0.;regent.queue_free();oracle.queue_free()
	var paw:Vector3=m.paw_tip_position();var old_left:Vector3=m._legs[0].pad.position
	m.play_state(BossModel.STATE_CHASE);m._process(.11)
	check("real diagonal gait moves long limbs in opposing phases",m.paw_tip_position().distance_to(paw)>.10 and m._legs[0].pad.position.distance_to(old_left)>.10 and m._legs[0].pad.position.y>m._legs[1].pad.position.y+.10 and m._legs[0].pad.position.z>old_left.z and m.paw_tip_position().z<paw.z,[old_left,m._legs[0].pad.position,paw,m.paw_tip_position()])
	m.play_state(BossModel.STATE_WINDUP,900.);m._process(.9)
	var low:float=m._body.position.y;var brace:Vector3=m.paw_tip_position();var bracket:=_bounds(_vertices(m))
	check("committed windup visibly crouches and plants the paws at true duration",low<-.33 and bracket.size.y<bounds.size.y-.25 and absf(bracket.position.y)<.06,[low,bracket])
	var braced_screen:=_pose_screens(m,"brace",standing,.94)
	m.play_state(BossModel.STATE_WINDUP,900.);m._process(.1)
	check("repeated windup notice does not reset or stand up",m._body.position.y==low and m._age>.99)
	m.play_state(BossModel.STATE_RELEASE,600.);m._process(.30)
	var stretch:=_bounds(_vertices(m));var reaching:Vector3=m.paw_tip_position()
	check("mid-release actual articulated forepaws reach far beyond brace, hind legs extend",reaching.z<brace.z-.58 and m._legs[2].pad.position.z>PAW_BACK_LIMIT() and reaching.y>brace.y+.22,[brace,reaching,stretch])
	check("leap pose never moves actor/model root or introduces damage geometry",m.position.is_zero_approx() and m._rig.position.is_zero_approx() and m.find_children("*","CollisionObject3D",true,false).is_empty())
	check("every animated airborne vertex remains covered by actual model clearance",_covered(m,_vertices(m)))
	var air_screen:=_pose_screens(m,"air stretch",braced_screen,.90)
	m.play_state(BossModel.STATE_RECOVERY,720.);m._process(.17)
	var left:Vector3=m._legs[0].pad.position;var right:Vector3=m._legs[1].pad.position
	check("asymmetric landed recovery shows front-right leading paw, both plant",m._body.position.y<-.17 and right.z<left.z-.12 and absf(left.y-.16)<.03 and absf(right.y-.16)<.03,[left,right,m._body.position.y])
	_pose_screens(m,"landed recovery",air_screen,.90)
	m._process(.55)
	check("recovery resolves exactly at caller duration without physical root motion",absf(m._body.position.y)<.015 and m.position.is_zero_approx())
	var original_tex:Texture2D=m._coat.albedo_texture;var original_col:Color=m._coat.albedo_color
	m.play_state(BossModel.STATE_WINDUP,800.);m._process(.3);m.set_phase_aura(Color("#9a69cf"));m.flash_hit();m._process(.01)
	check("phase tint only eyes and independent hit flash, committed stance and coat stay true",m.current_state()==BossModel.STATE_WINDUP and m._coat.albedo_texture==original_tex and m._coat.albedo_color==original_col and m._coat.emission_enabled)
	m._process(1.0);check("hit flash cleans both body and limb materials",not m._coat.emission_enabled and not m._fur.emission_enabled)
	m.set_facing(.85,.5);check("facing rotates view only",m.rotation.y>.80 and m.position.is_zero_approx())
	m.play_state(BossModel.STATE_DEFEAT,980.)
	for i in 16:m._process(.065)
	var fallen:=_bounds(_vertices(m))
	check("actual fallen triangles touch ground; silhouette becomes low and terminal",absf(fallen.position.y)<.013 and fallen.size.y<bounds.size.y*.80,[fallen,bounds])
	check("every fallen vertex covered by actual animated victory clearance",_covered(m,_vertices(m)))
	_pose_screens(m,"fallen",standing,.85)
	m.play_state(BossModel.STATE_CHASE);m.set_facing(0.,2.);m.flash_hit();m._process(1.)
	check("defeat cannot be overridden, no stale flash or change to frozen body",m.current_state()==BossModel.STATE_DEFEAT and m.rotation.y>.8 and _bounds(_vertices(m)).is_equal_approx(fallen) and not m._coat.emission_enabled)
	print("checks: %d    failures: %d"%[checks,failures]);print("RESULT: %s"%("ALL PASS" if failures==0 else "FAILURES PRESENT"))
	TestExit.quit(get_tree(),0 if failures==0 else 1)

func PAW_BACK_LIMIT()->float:return 2.03

func _pose_screens(m:Node3D,label:String,compare:Dictionary,max_iou:float)->Dictionary:
	var yaw:=m.rotation.y;m.rotation.y=PI*.78
	var out:Dictionary={}
	for size:Vector2i in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
		var projection:=_raster(m,size,true);out[size]=projection
		var overlap:=_iou(projection,compare[size]);var b:Rect2i=projection.bounds
		var detail:=[label,size,b,projection.pixels.size(),projection.dark,snappedf(overlap,.01)]
		print("BENGAL_POSE_SCREEN ",detail)
		check("%s is a separate projected pose at %s"%[label,size],Rect2i(Vector2i.ZERO,size).encloses(b) and projection.pixels.size()>1000 and projection.dark>=20 and overlap<max_iou,detail)
	m.rotation.y=yaw;return out

func _indices(arrays:Array)->PackedInt32Array:
	if typeof(arrays[Mesh.ARRAY_INDEX])==TYPE_PACKED_INT32_ARRAY and not arrays[Mesh.ARRAY_INDEX].is_empty():return arrays[Mesh.ARRAY_INDEX]
	var a:=PackedInt32Array();a.resize(arrays[Mesh.ARRAY_VERTEX].size())
	for i in a.size():a[i]=i
	return a

func _vertices(model:Node3D)->PackedVector3Array:
	var out:=PackedVector3Array()
	for m:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for s in m.mesh.get_surface_count():
			var arrays:Array=m.mesh.surface_get_arrays(s);var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			for index in _indices(arrays):out.append(m.global_transform*vertices[index])
	return out

func _bounds(vs:PackedVector3Array)->AABB:
	var box:=AABB(vs[0],Vector3.ZERO)
	for v in vs:box=box.expand(v)
	return box

func _covered(m:Node3D,vs:PackedVector3Array)->bool:
	var spheres:Array[Vector4]=m.body_points()
	for v in vs:
		var hit:=false
		for s in spheres:
			if v.distance_squared_to(Vector3(s.x,s.y,s.z))<=s.w*s.w+.001:hit=true;break
		if not hit:return false
	return true

## Geometry-only software projection of the camera's actual world transform.
## Pixels classify final closest triangle as other/coat-light/coat-dark/eye/tail.
func _raster(model:Node3D,size:Vector2i,pigment:bool)->Dictionary:
	var pixels:Dictionary={};var depth:Dictionary={}
	var inv:=camera.global_transform.affine_inverse()
	var focal:=float(size.y)*.5/tan(deg_to_rad(camera.fov)*.5)
	for m:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var tr:=inv*m.global_transform
		for surface in m.mesh.get_surface_count():
			var arr:Array=m.mesh.surface_get_arrays(surface);var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var inds:=_indices(arr);var qs:=PackedVector2Array();var zs:=PackedFloat32Array();qs.resize(vs.size());zs.resize(vs.size())
			for i in vs.size():
				var p:Vector3=tr*vs[i];zs[i]=-p.z;qs[i]=Vector2(size)*.5+Vector2(p.x,-p.y)*focal/maxf(.001,-p.z)
			var textured:=pigment and m.name==&"RosetteCoat";var kind:=4 if pigment and m.name==&"GreenHunterEyes" else (5 if pigment and m.name==&"RingedWhip" else 1)
			var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV] if textured else PackedVector2Array()
			for i in range(0,inds.size(),3):
				var a:int=inds[i];var b:int=inds[i+1];var c:int=inds[i+2]
				var p:=qs[a];var q:=qs[b];var r:=qs[c]
				if minf(zs[a],minf(zs[b],zs[c]))<=0.:continue
				var area:float=(q-p).cross(r-p)
				if absf(area)<.00001:continue
				var x0:=clampi(floori(minf(p.x,minf(q.x,r.x))),0,size.x-1);var x1:=clampi(ceili(maxf(p.x,maxf(q.x,r.x))),0,size.x-1)
				var y0:=clampi(floori(minf(p.y,minf(q.y,r.y))),0,size.y-1);var y1:=clampi(ceili(maxf(p.y,maxf(q.y,r.y))),0,size.y-1)
				for y in range(y0,y1+1):
					for x in range(x0,x1+1):
						var pixel:=Vector2(x+.5,y+.5);var wb:float=(pixel-p).cross(r-p)/area;var wc:float=(q-p).cross(pixel-p)/area;var wa:float=1.-wb-wc
						if minf(wa,minf(wb,wc))<-.00001:continue
						var iz:=wa/zs[a]+wb/zs[b]+wc/zs[c];var d:=1./iz;var address:=y*size.x+x
						if d>=float(depth.get(address,INF)):continue
						depth[address]=d;var k:=kind
						if textured:
							var t:Vector2=(uv[a]*(wa/zs[a])+uv[b]*(wb/zs[b])+uv[c]*(wc/zs[c]))/iz
							var color:=coat_pixels.get_pixel(clampi(int(fposmod(t.x,1.)*float(coat_pixels.get_width())),0,coat_pixels.get_width()-1),clampi(int(t.y*float(coat_pixels.get_height())),0,coat_pixels.get_height()-1))
							k=3 if color.r<.34 and color.g<.27 else 2
						pixels[address]=k
	var dark:Dictionary={};var coat:=0;var eyes:=0;var tail:=0
	var lo:=Vector2i(size);var hi:=Vector2i.ZERO
	for address:int in pixels:
		var xy:=Vector2i(address%size.x,int(address/size.x));lo=lo.min(xy);hi=hi.max(xy)
		var k:int=pixels[address]
		if k in [2,3]:coat+=1
		if k==3:dark[address]=true
		if k==4:eyes+=1
		if k==5:tail+=1
	var dark_count:=dark.size();var components:=_components(dark,size)
	return {"pixels":pixels,"bounds":Rect2i(lo,hi-lo+Vector2i.ONE),"coat":coat,"dark":dark_count,"eyes":eyes,"tail":tail,"components":components}

func _components(dark:Dictionary,size:Vector2i)->int:
	var count:=0
	while not dark.is_empty():
		var start:int=dark.keys()[0];var todo:Array[int]=[start];dark.erase(start);var n:=0
		while not todo.is_empty():
			var index:int=todo.pop_back();n+=1
			for p in [index-1,index+1,index-size.x,index+size.x]:
				if dark.has(p):dark.erase(p);todo.append(p)
		if n>=3:count+=1
	return count

func _iou(a:Dictionary,b:Dictionary)->float:
	var overlap:=0
	for p in a.pixels:
		if b.pixels.has(p):overlap+=1
	return float(overlap)/maxf(1.,a.pixels.size()+b.pixels.size()-overlap)
