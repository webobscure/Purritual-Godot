extends RefCounted
## Compact only repeated *identical* ordinary opaque static render children
## under an explicitly authored scenery root. The mesh resource, override
## material, render settings, parent visibility, and original exact local
## transforms stay unchanged. No mesh rescale/normalisation, no collider,
## animation, script, light, route object or transparent effect is accepted.
## Spatial chunks keep the original small clearing from becoming one giant
## visibility box. Gameplay's world and RNG are not consulted.
const CHUNK := 14.0
const TRANSFORMS := &"static_decor_submitted_transforms"
const MICRO_KEEP := &"graphics_micro_low_keep"

static func _eligible(n:Node) -> bool:
	if not n is MeshInstance3D:return false
	var m:=n as MeshInstance3D
	if m.get_script()!=null or m.owner!=null or m.get_child_count()!=0 or not m.get_groups().is_empty() or m.top_level or not m.visible:
		return false
	# Restrict to exact ordinary authored primitive and opaque resource;
	# a shader may have a per-instance dependency, leave it untouched.
	if not m.mesh is PrimitiveMesh or not m.material_override is StandardMaterial3D or m.material_overlay!=null or m.skin!=null:
		return false
	var mat:=m.material_override as StandardMaterial3D
	if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.no_depth_test or mat.albedo_color.a<.999 or m.transparency!=0.0:
		return false
	for i in m.get_surface_override_material_count():
		if m.get_surface_override_material(i)!=null:return false
	# Copy exact shared cast/layers/GI state; the less common render states
	# must be defaults or remain unbatched. Never silently flatten a special
	# visibility range, sorting, culling or custom bounds.
	if not m.transform.is_finite() or m.transform.basis.determinant()<=0.0 or m.custom_aabb!=AABB() \
			or m.extra_cull_margin!=0.0 or m.lod_bias!=1.0 or m.ignore_occlusion_culling \
			or m.visibility_range_begin!=0.0 or m.visibility_range_end!=0.0 \
			or m.visibility_range_begin_margin!=0.0 or m.visibility_range_end_margin!=0.0 \
			or m.visibility_range_fade_mode!=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED \
			or m.sorting_offset!=0.0 or not m.sorting_use_aabb_center or m.visibility_parent!=NodePath():
		return false
	for meta in m.get_meta_list():
		if meta!=MICRO_KEEP:return false
	if m.has_meta(MICRO_KEEP) and not m.get_meta(MICRO_KEEP) is bool:return false
	return true

static func _key(m:MeshInstance3D) -> String:
	var p:=m.position
	var chunk:=Vector2i(floori(p.x/CHUNK),floori(p.z/CHUNK))
	# Existing graphics classification remains exact: tagged/untagged and
	# keep/drop classes are never mixed even if otherwise identical.
	return "%s|%s|%d|%d|%d|%s|%s|%s" % [
		m.mesh.get_instance_id(),m.material_override.get_instance_id(),
		m.cast_shadow,m.layers,m.gi_mode,chunk,m.has_meta(MICRO_KEEP),
		m.get_meta(MICRO_KEEP,true)]

static func compact(root:Node3D) -> int:
	if not is_instance_valid(root):return 0
	var groups:Dictionary={}
	for n in root.get_children():
		if not _eligible(n):continue
		var m:=n as MeshInstance3D
		var key:=_key(m)
		if not groups.has(key):groups[key]=[]
		groups[key].append(m)
	var saved:=0
	var serial:=0
	# Dictionary retains insertion order from the original authoring order.
	for key in groups:
		var members:Array=groups[key]
		if members.size()<2:continue
		var first:MeshInstance3D=members[0]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=first.mesh
		mm.instance_count=members.size()
		var submitted:Array[Transform3D]=[]
		var box:=AABB()
		for i in members.size():
			var source:MeshInstance3D=members[i]
			var tx:=source.transform
			submitted.append(tx)
			mm.set_instance_transform(i,tx)
			var extent:=tx*first.mesh.get_aabb()
			box=extent if i==0 else box.merge(extent)
		mm.custom_aabb=box
		var batch:=MultiMeshInstance3D.new()
		batch.name="StaticDecorBatch_%02d"%serial
		batch.multimesh=mm
		batch.material_override=first.material_override
		batch.layers=first.layers
		batch.cast_shadow=first.cast_shadow
		batch.gi_mode=first.gi_mode
		# The original exact transforms are also the retained authoritative
		# CPU geometry for the ground-support observer and headless tests.
		# Dummy rendering backends cannot read MultiMesh transforms back.
		batch.set_meta(TRANSFORMS,submitted)
		if first.has_meta(MICRO_KEEP):batch.set_meta(MICRO_KEEP,first.get_meta(MICRO_KEEP))
		root.add_child(batch)
		for source:MeshInstance3D in members:source.free()
		saved+=members.size()-1
		serial+=1
	return saved

static func _relative(root:Node3D, node:Node3D) -> Transform3D:
	var tx:=node.transform
	var ancestor:=node.get_parent()
	while ancestor!=root:
		if not ancestor is Node3D:return tx
		tx=ancestor.transform*tx
		ancestor=ancestor.get_parent()
	return tx

## CPU description of every original primitive, used only where existing
## callers already inspected scenery geometry (e.g. visual paw support).
## Include singles and submitted batched records, retaining exact resource
## identity/state and world-space transforms. Off-tree comparison uses
## relative transforms and doesn't attach a second arena or alter World.
static func records(root:Node3D,world_space:=true) -> Array[Dictionary]:
	var out:Array[Dictionary]=[]
	if not is_instance_valid(root):return out
	for child in root.find_children("*","MeshInstance3D",true,false):
		var n:=child as MeshInstance3D
		if n.mesh==null:continue
		var tx:Transform3D=n.global_transform if world_space and n.is_inside_tree() else _relative(root,n)
		out.append(_record(n,n.mesh,tx))
	for child in root.find_children("*","MultiMeshInstance3D",true,false):
		var n:=child as MultiMeshInstance3D
		if not n.has_meta(TRANSFORMS) or n.multimesh==null or n.multimesh.mesh==null:continue
		var tx:Transform3D=n.global_transform if world_space and n.is_inside_tree() else _relative(root,n)
		var submitted:Array=n.get_meta(TRANSFORMS)
		for instance:Transform3D in submitted:
			out.append(_record(n,n.multimesh.mesh,tx*instance))
	return out

static func _record(n:GeometryInstance3D,mesh:Mesh,tx:Transform3D) -> Dictionary:
	return {"node":n,"mesh":mesh,"material":n.material_override,"transform":tx,
		"layers":n.layers,"shadow":n.cast_shadow,"gi":n.gi_mode,
		"micro":n.has_meta(MICRO_KEEP),"keep":n.get_meta(MICRO_KEEP,true)}
