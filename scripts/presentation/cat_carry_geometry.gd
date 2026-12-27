extends RefCounted
## Two real contact samples from the carried picture: chest underside and rear
## lower flank. Select vertices once from the approved rest anatomy, then evaluate
## only their skin influences and blend shapes in the current pose. No CPU skin
## of the entire cat per frame and no writes to cat bones, collision or locomotion.
## Everything returned is in CatPresentation's unscaled LOCAL coordinates.
const C2_CHEST := Vector3(0.024,0.102,0.010)
const C2_HIND := Vector3(-0.043,0.243,0.120)
const COMMON_CHEST := Vector3(0.034,0.132,-0.085)
const COMMON_HIND := Vector3(-0.039,0.137,0.100)
static var _samples: Dictionary = {}
var _visual: CatPresentation
var _active: Node3D
var _mesh: MeshInstance3D
var _sk: Skeleton3D
var _points: Array[Dictionary] = []
var _procedural: Array[MeshInstance3D] = []

func clear() -> void:
	_visual = null
	_active = null
	_mesh = null
	_sk = null
	_points.clear()
	_procedural.clear()

func supports(visual: CatPresentation) -> PackedVector3Array:
	if not is_instance_valid(visual) or not visual.is_inside_tree():return PackedVector3Array()
	if _visual != visual or _active != visual.active_view():_bind(visual)
	if _points.size() == 2 and is_instance_valid(_sk) and _sk.is_inside_tree():
		var points := PackedVector3Array()
		for sample in _points:points.append(_pose_sample(sample))
		if points[0].is_finite() and points[1].is_finite():return points
	elif _procedural.size() == 2 and is_instance_valid(_procedural[0]) and is_instance_valid(_procedural[1]):
		# The procedural cat builds two actual stretched spheres, torso then
		# haunch. Take lower-side surface points from their transformed bounds.
		var points := PackedVector3Array()
		for i in 2:
			var m := _procedural[i]
			var b := m.mesh.get_aabb()
			var direction := Vector3(0.33,-0.83,-0.45).normalized() if i == 0 else Vector3(-0.38,-0.90,0.17).normalized()
			points.append(visual.to_local(m.global_transform * (b.get_center()+b.size*0.5*direction)))
		return points
	return PackedVector3Array()

## Head and four real paw landmarks for the silhouette clearance choice.
## Include the new dorsal mantle's actual bounds when that model is present.
func landmarks(visual: CatPresentation) -> PackedVector3Array:
	if not is_instance_valid(visual) or not visual.is_inside_tree():return PackedVector3Array()
	if _visual != visual or _active != visual.active_view():_bind(visual)
	var points := PackedVector3Array()
	if is_instance_valid(_sk) and _sk.is_inside_tree():
		var names := ["Head","Foot_front_L","Foot_front_R","Foot_Back_L","Foot_Back_R"] if _active.model == CatVisualModel.C2 else ["Head","Leg_FrontL_Paw","Leg_FrontR_Paw","Leg_BackL_Paw","Leg_BackR_Paw"]
		for name in names:
			var bone := _sk.find_bone(name)
			if bone >= 0:points.append(visual.to_local(_sk.global_transform*_sk.get_bone_global_pose(bone).origin))
	elif _active is CatView:
		if is_instance_valid(_active._head):points.append(visual.to_local(_active._head.global_position))
		for paw in _active._legs:
			points.append(visual.to_local(paw.to_global(Vector3(0,-0.13,0))))
	# Only the accessory's actual visible bound, never a fake collision pad.
	if visual.look_id == &"mushroom_cat":
		for m:MeshInstance3D in _active.find_children("MushroomMantle*","MeshInstance3D",true,false):
			if m.mesh == null or not m.is_visible_in_tree():continue
			for i in 8:points.append(visual.to_local(m.to_global(m.mesh.get_aabb().get_endpoint(i))))
	return points

func _bind(visual: CatPresentation) -> void:
	clear()
	_visual = visual
	_active = visual.active_view()
	if _active is CatModelView:
		for m:MeshInstance3D in _active.find_children("*","MeshInstance3D",true,false):
			if m.skin != null and m.mesh is ArrayMesh and (m.name == "Body" or m.name == "CommonCat_Body"):
				_mesh = m
				break
		if _mesh == null:return
		_sk = _mesh.get_node_or_null(_mesh.skeleton) as Skeleton3D
		if _sk == null:return
		var model_id: StringName = _active.model
		var key := _mesh.mesh.get_instance_id()
		if not _samples.has(key):_samples[key] = _select(model_id,_mesh.mesh)
		_points = _samples[key].duplicate()
	elif _active is CatView:
		var body := _active.get_node_or_null("Body")
		if body == null:return
		for child in body.get_children():
			if child is MeshInstance3D and child.mesh != null:
				_procedural.append(child)
				if _procedural.size() == 2:break

static func _select(model: StringName, mesh: ArrayMesh) -> Array[Dictionary]:
	var info := CatVisualModel.info(model)
	var unit: float = info.metres_per_unit
	var floor_y: float = info.ground_units
	var wanted := [C2_CHEST,C2_HIND] if model == CatVisualModel.C2 else [COMMON_CHEST,COMMON_HIND]
	var best := [INF,INF]
	var chosen: Array[Dictionary] = [{},{}]
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if vertices.is_empty() or bones.is_empty() or weights.is_empty():continue
		var stride := bones.size()/vertices.size()
		var shapes := mesh.surface_get_blend_shape_arrays(surface)
		for i in vertices.size():
			var p := vertices[i]
			# All approved glTFs face +Z; their Facing child turns PI. Use
			# original asset units and ground offset, NOT the current hover.
			var local := Vector3(-p.x,p.y-floor_y,-p.z)*unit
			for h in 2:
				var distance: float = local.distance_squared_to(wanted[h])
				if distance >= float(best[h]):continue
				best[h] = distance
				var morphs := PackedVector3Array()
				for shape in shapes:
					var a: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
					morphs.append(a[i]-p if mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED else a[i])
				chosen[h] = {"position":p,"bones":bones.slice(i*stride,(i+1)*stride),"weights":weights.slice(i*stride,(i+1)*stride),"morphs":morphs}
	# A new, unknown asset should fall back to the original cradle rather than
	# treat a paw, ear or unrelated mesh as if it were the torso.
	if float(best[0])>0.045*0.045 or float(best[1])>0.045*0.045:return []
	return chosen

func _pose_sample(sample: Dictionary) -> Vector3:
	var p: Vector3 = sample.position
	var morphs: PackedVector3Array = sample.morphs
	for i in morphs.size():p += morphs[i]*_mesh.get_blend_shape_value(i)
	var sum := Vector3.ZERO
	var total := 0.0
	var bones: PackedInt32Array = sample.bones
	var weights: PackedFloat32Array = sample.weights
	for i in bones.size():
		var w := weights[i]
		if w <= 0.00001:continue
		var bind := bones[i]
		var bone := _mesh.skin.get_bind_bone(bind)
		if bone < 0:bone = _sk.find_bone(_mesh.skin.get_bind_name(bind))
		if bone < 0:continue
		sum += (_sk.get_bone_global_pose(bone)*_mesh.skin.get_bind_pose(bind)*p)*w
		total += w
	if total <= 0.99:return Vector3.INF
	return _visual.to_local(_sk.global_transform*(sum/total))
