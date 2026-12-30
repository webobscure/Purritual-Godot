extends RefCounted
## One-shot bounds of the *visible* pose, including real imported skin and
## blend shapes. The physical collision/body_points remain authoritative.
## Evaluated only at the two terminal stills, not throughout the cinematic.
static func visible_meshes(root: Node3D) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		if m.mesh == null: continue
		var current: Node = m
		var drawn := true
		# The ancestor actor can intentionally be hidden during preparation.
		while current != root and current != null:
			if current is Node3D and not current.visible:
				drawn = false; break
			current = current.get_parent()
		if drawn: meshes.append(m)
	return meshes

static func bounds(root: Node3D, eyes: Array[Vector3] = [], eyes_only:=false, direction:=Vector3.ZERO, projected:Array[float]=[], support:Array[Vector3]=[]) -> AABB:
	var collect_support:=not support.is_empty()
	var eye_lo:=Vector3.INF;var eye_hi:=-Vector3.INF
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for m in visible_meshes(root):
		var sk := m.get_node_or_null(m.skeleton) as Skeleton3D if m.skin != null else null
		var world := sk.global_transform if is_instance_valid(sk) else m.global_transform
		var binds: Array[Transform3D] = []
		if is_instance_valid(sk):
			for i in m.skin.get_bind_count():
				var bone := m.skin.get_bind_bone(i)
				if bone < 0: bone = sk.find_bone(m.skin.get_bind_name(i))
				binds.append(sk.get_bone_global_pose(bone) * m.skin.get_bind_pose(i) if bone >= 0 else Transform3D.IDENTITY)
		for surface in m.mesh.get_surface_count():
			# Use the actual posed irises, not the resting head bone or tail.
			var name_key:=String(m.name).to_lower()
			var mat:=m.get_active_material(surface)
			var mark:=not eyes.is_empty() and (name_key.ends_with("_eyeball") or name_key in ["greenhuntereyes","ambereyes","eye_0","eye_1"] or (mat!=null and mat.resource_name=="OracleIris"))
			if eyes_only and not mark:continue
			var arrays := m.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			if points.is_empty(): continue
			var shapes := m.mesh.surface_get_blend_shape_arrays(surface) if m.mesh is ArrayMesh else []
			var relative: bool = m.mesh is ArrayMesh and m.mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_RELATIVE
			var stride := int(bones.size() / points.size())
			for i in points.size():
				var source := points[i]
				var pt := source
				for j in shapes.size():
					var verts: PackedVector3Array = shapes[j][Mesh.ARRAY_VERTEX]
					if verts.size() == points.size():
						pt += (verts[i] if relative else verts[i] - source) * m.get_blend_shape_value(j)
				if stride > 0 and not binds.is_empty():
					var sum := Vector3.ZERO
					var total := 0.
					for j in stride:
						var weight := weights[i * stride + j]
						var index := bones[i * stride + j]
						if weight <= 0.00001 or index < 0 or index >= binds.size(): continue
						sum += (binds[index] * pt) * weight
						total += weight
					if total > 0.: pt = sum / total
				var xyz := world * pt
				lo = lo.min(xyz); hi = hi.max(xyz)
				if collect_support:support.append(xyz)
				if projected.size()==2:
					var distance:=xyz.dot(direction)
					projected[0]=minf(projected[0],distance);projected[1]=maxf(projected[1],distance)
				if mark:eye_lo=eye_lo.min(xyz);eye_hi=eye_hi.max(xyz)
	if not eyes.is_empty() and eye_lo.is_finite():eyes[0]=(eye_hi+eye_lo)*.5
	if not lo.is_finite() or not hi.is_finite(): return AABB(root.global_position, Vector3.ZERO)
	return AABB(lo, hi-lo)

## True posed head-to-tail-base axis of the visible native model. A small
## curling tail is not used as the adult body's length or as a new model.
static func head_and_rump(root:Node3D)->Array[Vector3]:
	for mesh in visible_meshes(root):
		if mesh.skin==null:continue
		var sk:=mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if sk==null:continue
		var h:=sk.find_bone("Head")
		if h<0:continue
		for tail in ["Tail_01","TailRoot","Tail"]:
			var t:=sk.find_bone(tail)
			if t>=0:return [sk.global_transform*sk.get_bone_global_pose(h).origin,sk.global_transform*sk.get_bone_global_pose(t).origin]
	var head:Node3D
	var rump:Node3D
	for label in ["LowHead","HeadJoint","WedgeHeadJoint","Head"]:
		head=root.find_child(label,true,false) as Node3D
		if head!=null:break
	for label in ["RingTail0","Brush0","TailBase","TailJoint0"]:
		rump=root.find_child(label,true,false) as Node3D
		if rump!=null:break
	if head!=null and rump!=null:return [head.global_position,rump.global_position]
	return []
