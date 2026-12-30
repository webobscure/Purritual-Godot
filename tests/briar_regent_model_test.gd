extends Node3D
## Inspect the actual procedural triangles, not hand-entered envelope markers.
const MODEL := preload("res://scripts/bosses/briar_regent_model.gd")
const CAMERA_RIG := preload("res://scripts/camera/camera_rig.gd")
var checks := 0
var failures := 0


func check(label: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok: failures += 1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL",label,detail])


func _ready() -> void:
	var model := MODEL.new()
	add_child(model); model.set_process(false)
	var meshes := model.find_children("*","MeshInstance3D",true,false)
	var vertices := _vertices(meshes)
	var bounds := _bounds(vertices)
	check("compact authored joint meshes",meshes.size() >= 10 and meshes.size() <= 16,str(meshes.size()))
	check("closed faceted detail budget",vertices.size()/3 >= 1700 and vertices.size()/3 < 6500,str(vertices.size()/3))
	check("upright tufts keep the marker clear",bounds.end.y > 4.25 and bounds.end.y < 4.65,str(bounds.end.y))
	check("weight on four paws at rest",absf(bounds.position.y) < 0.08,str(bounds.position.y))
	check("coat cannot change gameplay collision",model.find_children("*","CollisionObject3D",true,false).is_empty())
	var all_layered := true
	for skin: MeshInstance3D in meshes:
		all_layered = all_layered and skin.layers == MODEL.FUR_LAYER and skin.mesh.get_surface_count() == 1
	check("all joint meshes use one boss-only surface",all_layered)
	check("every upright vertex covered by victory clearance",_covered(model,vertices))
	check("both eyes face the field without opaque fur covering them",_eyes_visible(meshes))
	# Project a true vertex cloud with the actual game rig's FOV and full boss pullback.
	var cam := CAMERA_RIG.new()
	var offset := Vector3(0,cam.height+cam.boss_extra_height,cam.distance+cam.boss_extra_distance)
	var origin := Vector3(0,cam.focus_height,0)
	var rot := Basis(Vector3.UP,PI-0.42)
	for size: Vector2i in [Vector2i(800,600),Vector2i(1280,720)]:
		var screen := Rect2(); var first := true
		var forward := -offset.normalized(); var right := forward.cross(Vector3.UP).normalized()
		var up := right.cross(forward).normalized()
		for p in vertices:
			var ray := rot*p-origin-offset
			var focal := float(size.y)*0.5/tan(deg_to_rad(cam.fov)*0.5)
			var q := Vector2(size)*0.5+Vector2(ray.dot(right),-ray.dot(up))*focal/ray.dot(forward)
			if first: screen = Rect2(q,Vector2.ZERO); first = false
			else: screen = screen.expand(q)
		check("camera silhouette clear at %s"%size,screen.size.x > 50 and screen.size.y > 75 and Rect2(Vector2.ZERO,Vector2(size)).encloses(screen),str(screen.size))
	cam.free()
	var head: Node3D = model.find_child("HeadJoint",true,false)
	var paw := model.paw_tip_position()
	model.play_state(model.STATE_CHASE); model._process(0.16)
	check("diagonal gait displaces the paw",model.paw_tip_position().distance_to(paw) > 0.1)
	model.play_state(model.STATE_WINDUP,600.0); model._process(0.55)
	var brace := model.paw_tip_position()
	check("brace lowers chest and tips head",model._rig.scale.y < 0.94 and head.rotation.x < -0.1)
	model.play_state(model.STATE_RELEASE,400.0); model._process(0.14)
	check("a separate release reaches past the brace",model.paw_tip_position().distance_to(brace)>0.20)
	var fur := model._fur.albedo_color
	model.set_phase_aura(Color("#7f34c8")); model.flash_hit(); model._process(0.01)
	check("phase never dyes fur; flash coexists with cast",model._fur.albedo_color == fur and model._fur.emission_enabled and model.current_state()==model.STATE_RELEASE)
	model._process(1.0)
	check("flash clears cleanly",not model._fur.emission_enabled)
	model.set_facing(0.85,0.5)
	check("yaw moves only the visual",model.rotation.y > 0.70 and model.position.is_zero_approx())
	model.play_state(model.STATE_DEFEAT)
	for ignored in 16: model._process(0.065)
	var fallen := _vertices(meshes); var bottom := _bounds(fallen)
	check("sternum lowers over the four paws, without body roll",absf(bottom.position.y)<0.012 and bottom.size.y < bounds.size.y*0.78 and absf(model._rig.rotation.z)<.001,str(bottom))
	check("every fallen vertex covered by animated clearance",_covered(model,fallen))
	model.play_state(model.STATE_CHASE); model.set_facing(0.0,1.0); model._process(1.0)
	check("terminal pose cannot be overridden",model.current_state()==model.STATE_DEFEAT and model.rotation.y>0.70 and _bounds(_vertices(meshes)).is_equal_approx(bottom))
	print("checks: %d    failures: %d" % [checks,failures])
	print("RESULT: %s"%("ALL PASS" if failures==0 else "FAILURES PRESENT"))
	TestExit.quit(get_tree(),0 if failures==0 else 1)


func _vertices(meshes: Array[Node]) -> PackedVector3Array:
	var points := PackedVector3Array()
	for skin: MeshInstance3D in meshes:
		var vs: PackedVector3Array = skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var sk:=skin.get_node_or_null(skin.skeleton) as Skeleton3D if skin.skin!=null else null
		if sk==null:
			points.append_array(skin.global_transform*vs)
			continue
		var bones:PackedInt32Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]
		var weights:PackedFloat32Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
		var n:=int(bones.size()/vs.size())
		var matrix:Array[Transform3D]=[]
		for j in skin.skin.get_bind_count():
			var joint:=skin.skin.get_bind_bone(j)
			if joint<0:joint=sk.find_bone(skin.skin.get_bind_name(j))
			matrix.append(sk.global_transform*sk.get_bone_global_pose(joint)*skin.skin.get_bind_pose(j))
		for i in vs.size():
			var v:=Vector3.ZERO;var tw:=0.
			for j in n:
				var k:=i*n+j;var weight:=weights[k]
				if weight>0.:
					v+=(matrix[bones[k]]*vs[i])*weight;tw+=weight
			points.append(v/tw if tw>0. else skin.global_transform*vs[i])
	return points


func _bounds(vs: PackedVector3Array) -> AABB:
	var box := AABB(vs[0],Vector3.ZERO)
	for v in vs: box = box.expand(v)
	return box


func _covered(model: Node3D, vs: PackedVector3Array) -> bool:
	var spheres: Array[Vector4] = model.body_points()
	for v in vs:
		var inside := false
		for s in spheres:
			if v.distance_squared_to(Vector3(s.x,s.y,s.z)) <= s.w*s.w+0.001:
				inside = true; break
		if not inside: return false
	return true


func _eyes_visible(meshes: Array[Node]) -> bool:
	# Two eye facets have a clear line out to a slightly elevated frontal observer.
	# Ray test the skull, muzzle/whiskers/pupils, mane and bronze, not just their boxes.
	var eyes: MeshInstance3D
	var opaque := PackedVector3Array()
	for skin: MeshInstance3D in meshes:
		if skin.name == "AmberEyes": eyes = skin
		else: opaque.append_array(_vertices([skin]))
	if not eyes: return false
	var lenses := _vertices([eyes])
	var seen := [0,0]
	for k in range(0,lenses.size(),3):
		var mid := (lenses[k]+lenses[k+1]+lenses[k+2])/3.0
		var end := Vector3(0,5.9,-12)
		var clear := true
		for i in range(0,opaque.size(),3):
			if Geometry3D.segment_intersects_triangle(mid,end,opaque[i],opaque[i+1],opaque[i+2]) != null:
				clear = false; break
		if clear: seen[0 if mid.x < 0 else 1] += 1
	return seen[0] >= 2 and seen[1] >= 2
