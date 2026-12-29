extends Node3D
## C2 EXPRESSIVE HYBRID — model contract and the seven species (D5-M3B).
##
## Like rig_test.gd for the Common Cat, this checks what Godot actually imported, not what
## Blender believed it exported: the 47-bone skeleton, the skins, the nine clips at 24 fps
## with every track landing on a bone, the Fat morph, the zone colours, the LODs and the
## size. Then it builds the C2 view once per implemented species, as CatPresentation does,
## and checks the look, the shared materials, the Ghost's phase and hover, and that every
## pose drives the skeleton. The C2 views are built explicitly, so the suite still holds
## the C2 contract after a rollback to the Common Cat; the one model-dependent check is that
## the game builds whichever model CatVisualModel selects.
##
## Nothing is spawned into the clearing; gameplay is not loaded.

const MODEL := CatVisualModel.C2
const GLB := "res://assets/models/cats/c2_cat/export/c2_cat.glb"

## Rig A, D5-M3A.1. A dropped or renamed bone must fail here, not in a clip later.
const EXPECTED_BONES: Array[String] = [
	"Hip", "Thigh_Back_L", "Calf_back_L", "Foot_Back_L", "Foot_Back_L2", "Toe_back_L_Pointer",
	"toe_connector_L_back.001", "toe_connector_L_back.002", "Thigh_Back_R", "Calf_back_R",
	"Foot_Back_R", "Foot_Back_L2.002", "Toe_back_L_Pointer.002", "toe_connector_L_back.003",
	"toe_connector_L_back.006", "Neck", "Neck.001", "Neck.002", "Ear", "Ear.001", "Ear.002",
	"Ear.006", "Ear.003", "Ear.004", "Head", "Shoulder_front_L", "Spine", "Spine.001",
	"Spine.002", "Spine.003", "Spine.004", "Thigh_front_L", "Calf_Front_L", "Foot_front_L2",
	"Foot_front_L", "Thigh_front_R", "Calf_Front_R", "Foot_front_L2.002", "Foot_front_R",
	"Tail", "Tail.001", "Tail.002", "Tail.003", "Tail.004", "Tail.005", "Tail.006", "Tail.007",
]

## Parent -> child chains the clips lean on.
const CHAINS: Array = [
	["Spine", "Spine.001", "Spine.002", "Spine.003", "Spine.004"],
	["Neck", "Neck.001", "Neck.002", "Head"],
	["Tail", "Tail.001", "Tail.002", "Tail.003", "Tail.004", "Tail.005", "Tail.006", "Tail.007"],
	["Thigh_front_L", "Calf_Front_L"],
	["Thigh_Back_L", "Calf_back_L", "Foot_Back_L"],
]

const EXPECTED_CLIP_SECONDS := {
	"idle": 4.0, "walk": 1.125, "run": 0.625, "flee": 0.625, "alert": 2.5,
	"tired": 1.792, "carried": 1.5, "thrown": 1.0, "captured": 0.333,
}
const FPS := 24.0

## The approved size: the Common Cat's overall length with the tail (SHAPE_FREEZE), at
## 0.0554 m per model unit. Height and width as measured in D5-M3A.1 (scale.json).
const LENGTH_M := 0.4913
const HEIGHT_M := 0.467
const WIDTH_M := 0.205
const SIZE_TOLERANCE_M := 0.006
const TRIANGLES := 6900

const SPECIES: Array[StringName] = [&"normal_cat", &"fat_cat", &"black_cat", &"ghost_cat", &"golden_cat", &"orange_cat", &"mushroom_cat"]

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== C2 CAT — MODEL CONTRACT AND SPECIES ===")
	check("the view's model table points at this GLB", CatVisualModel.info(MODEL)["glb"] == GLB)
	check("approved scale: 0.0554 m per model unit",
		is_equal_approx(float(CatVisualModel.info(MODEL)["metres_per_unit"]), 0.0554))
	var packed := load(GLB) as PackedScene
	check("GLB loads as a scene", packed != null, GLB)
	if packed == null:
		_report()
		return
	var scene: Node3D = packed.instantiate()
	add_child(scene)
	var skeleton := scene.find_children("*", "Skeleton3D", true, false)
	check("scene contains one Skeleton3D", skeleton.size() == 1)
	if skeleton.size() != 1:
		_report()
		return
	var sk := skeleton[0] as Skeleton3D
	_check_bones(sk)
	_check_meshes(scene, sk)
	_check_clips(scene, sk)
	_check_facing(sk)
	scene.queue_free()
	await get_tree().process_frame
	_check_view_size()
	await _check_species()
	_report()

func _check_bones(sk: Skeleton3D) -> void:
	var present: Array[String] = []
	for i in sk.get_bone_count():
		present.append(sk.get_bone_name(i))
	check("bone count is 47 (Rig A)", sk.get_bone_count() == EXPECTED_BONES.size(),
		"found=%d" % sk.get_bone_count())
	var missing := EXPECTED_BONES.filter(func(n: String) -> bool: return not present.has(n))
	var extra := present.filter(func(n: String) -> bool: return not EXPECTED_BONES.has(n))
	check("every Rig A bone is present", missing.is_empty(), "missing=%s" % str(missing))
	check("no unexpected bones", extra.is_empty(), "extra=%s" % str(extra))
	var broken: Array[String] = []
	for chain in CHAINS:
		for i in range(1, chain.size()):
			var c := sk.find_bone(chain[i])
			var p := sk.find_bone(chain[i - 1])
			if c < 0 or p < 0 or sk.get_bone_parent(c) != p:
				broken.append("%s<-%s" % [chain[i - 1], chain[i]])
	check("spine, neck, tail and leg chains are parented", broken.is_empty(), str(broken))

func _check_meshes(scene: Node3D, sk: Skeleton3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		meshes.append(n as MeshInstance3D)
	var names := meshes.map(func(m: MeshInstance3D) -> String: return String(m.name))
	names.sort()
	check("meshes are Body, Eye_0, Eye_1", names == ["Body", "Eye_0", "Eye_1"], str(names))
	var unbound: Array[String] = []
	for m in meshes:
		if m.skin == null or m.get_node_or_null(m.skeleton) != sk:
			unbound.append(String(m.name))
	check("every mesh is skinned to the skeleton", unbound.is_empty(), str(unbound))

	var tris := 0
	var lod_surfaces := 0
	var surfaces := 0
	var influences_ok := true
	for m in meshes:
		for s in m.mesh.get_surface_count():
			var arrays := m.mesh.surface_get_arrays(s)
			tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			surfaces += 1
			var rs: Dictionary = RenderingServer.mesh_get_surface(m.mesh.get_rid(), s)
			if rs.has("lods") and (rs["lods"] as Array).size() > 0:
				lod_surfaces += 1
			# The body deforms with up to 8 influences; the rigid eyes carry 4.
			var per_vertex := 8 if m.name == "Body" else 4
			var bones = arrays[Mesh.ARRAY_BONES]
			if bones == null or (bones as PackedInt32Array).size() != (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * per_vertex:
				influences_ok = false
	check("LOD0 is the optimized mesh (~6 900 triangles)", absi(tris - TRIANGLES) <= 100, "triangles=%d" % tris)
	check("Godot generated LODs for the body", lod_surfaces >= 1, "%d of %d surfaces" % [lod_surfaces, surfaces])
	check("skin influences: 8 per body vertex, 4 per eye vertex", influences_ok)

	var body := scene.find_child("Body", true, false) as MeshInstance3D
	if body == null:
		check("Body mesh found", false)
		return
	check("Body carries the Fat morph", body.find_blend_shape_by_name(&"fat") >= 0)
	var colours = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var zoned := 0
	if colours != null:
		for c: Color in colours:
			if c.r > 0.5 or c.g > 0.5 or c.b > 0.5:
				zoned += 1
	check("Body carries the Zones vertex colours (socks, muzzle, chest)", zoned > 100, "zoned vertices=%d" % zoned)
	var eye := scene.find_child("Eye_0", true, false) as MeshInstance3D
	check("eyes carry the EyePlane UV2 the eye shader reads",
		eye != null and eye.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] != null)
	var mats: Array[String] = []
	for m in meshes:
		var mat := m.mesh.surface_get_material(0)
		mats.append(mat.resource_name if mat != null else "<none>")
	check("imported materials are CatCoat and CatEye",
		mats.has("CatCoat") and mats.has("CatEye"), str(mats))

func _check_clips(scene: Node3D, sk: Skeleton3D) -> void:
	var player := scene.find_children("*", "AnimationPlayer", true, false)
	check("GLB carries an AnimationPlayer", player.size() == 1)
	if player.size() != 1:
		return
	var ap := player[0] as AnimationPlayer
	var present := ap.get_animation_list()
	var wanted: Array[String] = CatPose.ALL.duplicate()
	wanted.append(CatPose.CAPTURED)
	var missing := wanted.filter(func(n: String) -> bool: return not present.has(n))
	check("nine clips: every pose plus the capture startle", missing.is_empty() and present.size() == 9,
		"clips=%d missing=%s" % [present.size(), str(missing)])
	var wrong_len: Array[String] = []
	var unresolved := 0
	var scale_tracks := 0
	var off_grid := 0
	var not_bones := 0
	var root := sk.get_parent()
	for name in present:
		var anim := ap.get_animation(name)
		if EXPECTED_CLIP_SECONDS.has(name) and absf(anim.length - float(EXPECTED_CLIP_SECONDS[name])) > 0.01:
			wrong_len.append("%s=%.3f" % [name, anim.length])
		for t in anim.get_track_count():
			var path := anim.track_get_path(t)
			if anim.track_get_type(t) == Animation.TYPE_SCALE_3D:
				scale_tracks += 1
			if path.get_subname_count() == 0:
				not_bones += 1
				continue
			var target := ap.get_node(ap.root_node).get_node_or_null(NodePath(path.get_concatenated_names()))
			if target != sk or sk.find_bone(path.get_concatenated_subnames()) < 0:
				unresolved += 1
			for k in anim.track_get_key_count(t):
				var frame := anim.track_get_key_time(t, k) * FPS
				if absf(frame - roundf(frame)) > 0.01:
					off_grid += 1
	check("clip lengths match what was authored", wrong_len.is_empty(), str(wrong_len))
	check("every track lands on a skeleton bone", unresolved == 0 and not_bones == 0,
		"unresolved=%d node tracks=%d" % [unresolved, not_bones])
	check("no scale tracks", scale_tracks == 0, "scale tracks=%d" % scale_tracks)
	check("keys sit on the 24 fps grid (animation/fps=24)", off_grid == 0, "off-grid keys=%d" % off_grid)
	check("the skeleton's parent node is not animated", root != null and not_bones == 0)

## Native facing +Z (head forward of the tail); the view turns it to -Z.
func _check_facing(sk: Skeleton3D) -> void:
	var head := sk.get_bone_global_rest(sk.find_bone("Head")).origin
	var tail := sk.get_bone_global_rest(sk.find_bone("Tail.004")).origin
	check("the model itself faces +Z", head.z > 0.0 and tail.z < head.z,
		"head z=%.3f tail z=%.3f" % [head.z, tail.z])

## The C2 view at its authored rest: the bind-pose vertices through the view's transforms
## (Facing, Lift), in metres — feet on the ground, nose to -Z.
func _check_view_size() -> void:
	var view := CatModelView.new()
	view.model = MODEL
	add_child(view)
	view.set_active(false)
	var found := view.find_children("*", "Skeleton3D", true, false)
	check("the C2 view builds a skeleton", found.size() == 1)
	if found.size() != 1:
		view.queue_free()
		return
	var sk := found[0] as Skeleton3D
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for n in view.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		var arrays := m.mesh.surface_get_arrays(0)
		var xf := m.global_transform
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var p := xf * v
			lo = lo.min(p)
			hi = hi.max(p)
	var size := hi - lo
	check("length is the approved 0.4913 m", absf(size.z - LENGTH_M) < SIZE_TOLERANCE_M, "z=%.4f m" % size.z)
	check("height is %.3f m" % HEIGHT_M, absf(size.y - HEIGHT_M) < SIZE_TOLERANCE_M, "y=%.4f m" % size.y)
	check("width is %.3f m" % WIDTH_M, absf(size.x - WIDTH_M) < SIZE_TOLERANCE_M, "x=%.4f m" % size.x)
	check("feet sit on y = 0", absf(lo.y) < 0.005, "y_min=%.4f m" % lo.y)
	var head := sk.global_transform * sk.get_bone_global_rest(sk.find_bone("Head")).origin
	check("the view turns the cat to face -Z", head.z < -0.05, "head z=%.3f" % head.z)
	view.queue_free()

func _check_species() -> void:
	# The game's own wiring: every cat's presentation builds the view of the model the
	# switch selects. True whichever model is chosen, so a rollback keeps this suite green.
	var wired := CatPresentation.new()
	add_child(wired)
	var shown := wired.active_view() as CatModelView
	check("the presentation builds the model CatVisualModel selects",
		shown != null and shown.model == CatVisualModel.CAT_VISUAL_MODEL,
		"CAT_VISUAL_MODEL=%s" % CatVisualModel.CAT_VISUAL_MODEL)
	wired.queue_free()

	# The C2 views of the seven species, built exactly as CatPresentation builds them.
	var views := {}
	for id in SPECIES:
		var def := CatRegistry.get_species(id)
		views[id] = _c2_view(def.look, def.id, Vector3(1.2 * views.size(), 0, 0))
	var normal_twin := _c2_view({}, &"", Vector3(0, 0, 2))
	await get_tree().process_frame

	var untextured: Array[String] = []
	var attached:=0
	var whiskered:=0
	var whisker_mesh: Mesh
	for id in SPECIES:
		for n:MeshInstance3D in (views[id] as Node).find_children("*", "MeshInstance3D", true, false):
			if id==&"mushroom_cat" and n.name.begins_with("MushroomMantle"):
				var mat:=n.mesh.surface_get_material(0) as StandardMaterial3D
				if mat!=null and mat.vertex_color_use_as_albedo and n.get_parent() is BoneAttachment3D:
					attached+=1
				else:untextured.append("bad attached fungus %s"%n.name)
			elif n.name=="FelineWhiskers":
				var whisker_mat:=n.material_override as StandardMaterial3D
				if whisker_mesh==null:whisker_mesh=n.mesh
				if whisker_mat!=null and n.get_parent() is BoneAttachment3D and n.get_parent().bone_name=="Head" and n.mesh==whisker_mesh and n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					whiskered+=1
				else:untextured.append("bad true whiskers %s"%id)
			elif not (n.get_surface_override_material(0) is ShaderMaterial):
				untextured.append("%s/%s" % [id, n.name])
	check("all seven species retain C2 coat/eye shaders; two original fungi and seven shared materialled Head whiskers", untextured.is_empty() and attached==2 and whiskered==7, str(untextured))

	var normal := _body(views[&"normal_cat"])
	var twin := _body(normal_twin)
	check("cats of one species share one mesh and one coat material",
		normal.mesh == twin.mesh and normal.get_surface_override_material(0) == twin.get_surface_override_material(0))
	check("Fat: the Fat morph is on", is_equal_approx(_fat(views[&"fat_cat"]), 1.0))
	check("Fat: animation plays at the species rate",
		is_equal_approx((views[&"fat_cat"] as CatModelView)._rate_multiplier, 0.78))
	var lean := 0
	for id in [&"normal_cat", &"black_cat", &"ghost_cat", &"golden_cat", &"orange_cat", &"mushroom_cat"]:
		if is_zero_approx(_fat(views[id])):
			lean += 1
	check("the other six species have no Fat morph", lean == 6)
	# Species scale and motes belong to CatPresentation, above whichever model is shown.
	var fat_host := _presentation(&"fat_cat")
	var gold_host := _presentation(&"golden_cat")
	check("Fat: the species scale still applies at the presentation",
		fat_host.scale.is_equal_approx(Vector3(1.32, 0.94, 1.2)))
	check("Golden: sparkle and trail motes kept",
		gold_host.find_child("Sparkle", true, false) != null and gold_host.find_child("Trail", true, false) != null)
	fat_host.queue_free()
	gold_host.queue_free()

	var orange := _body(views[&"orange_cat"]).get_surface_override_material(0) as ShaderMaterial
	var tabby: Texture2D = orange.get_shader_parameter("coat_mask")
	check("Orange: its own UV-baked tabby bars, not the Common Cat patch mask", tabby != null and tabby.resource_path.ends_with("orange_tabby_grounded.png") and orange.get_shader_parameter("fur_color") == Color("d08a50") and orange.get_shader_parameter("marking_color") == Color("a66233") and CatC2Look.PALETTE[&"orange_cat"]["fur"] == Color("f08a3c") and CatC2Look.PALETTE[&"orange_cat"]["marking"] == Color("c25c1b") and tabby != normal.get_surface_override_material(0).get_shader_parameter("coat_mask"))

	var black := _body(views[&"black_cat"]).get_surface_override_material(0) as ShaderMaterial
	check("Black: graphite coat with its rim and glow",
		black.get_shader_parameter("fur_color") == CatC2Look.PALETTE[&"black_cat"]["fur"]
		and float(black.get_shader_parameter("glow_energy")) > 0.0)
	var golden := _body(views[&"golden_cat"]).get_surface_override_material(0) as ShaderMaterial
	check("Golden: metallic gold coat",
		float(golden.get_shader_parameter("metallic_value")) > 0.0
		and golden.get_shader_parameter("fur_color") == Color("c59a46") and CatC2Look.PALETTE[&"golden_cat"]["fur"] == Color(1.0,0.76,0.24))

	var ghost := views[&"ghost_cat"] as CatModelView
	var ghost_body := _body(ghost)
	var coat := ghost_body.get_surface_override_material(0) as ShaderMaterial
	check("Ghost: its own see-through coat", coat != null and coat == ghost._own_coat
		and coat.shader.resource_path == CatC2Look.COAT_ALPHA_SHADER)
	check("Ghost: casts no shadow", ghost_body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if coat != null:
		ghost.set_solidity(0.0)
		var phased := float(coat.get_shader_parameter("solidity"))
		ghost.set_solidity(1.0)
		check("Ghost: phasing fades its coat, solidifying restores it",
			is_zero_approx(phased) and is_equal_approx(float(coat.get_shader_parameter("solidity")), 1.0))
	var lift := ghost.find_child("Lift", true, false) as Node3D
	check("Ghost: the view has a Lift node", lift != null)
	if lift != null:
		var y0 := lift.position.y
		var root_y := ghost.global_position.y
		for i in 20:
			await get_tree().process_frame
		check("Ghost: hovers on the visual child only", absf(lift.position.y - y0) > 0.0001
			and ghost.global_position.y == root_y, "lift moved %.4f m" % absf(lift.position.y - y0))
		ghost.set_active(false)
		check("Ghost: a hidden view stops hovering", not ghost.is_processing())
		ghost.set_active(true)
	check("non-hovering species do not process every frame",
		not (views[&"normal_cat"] as CatModelView).is_processing())

	# Every pose drives the skeleton, and the startle fires once on the way into CARRIED.
	var view := views[&"normal_cat"] as CatModelView
	var sk := view.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var frozen: Array[String] = []
	for pose in CatPose.ALL:
		view.set_pose(pose, 0.7)
		for i in 12:
			await get_tree().process_frame
		var a := _pose_sample(sk)
		for i in 8:
			await get_tree().process_frame
		if view.current_pose() != pose or a.distance_to(_pose_sample(sk)) < 0.0005:
			frozen.append(pose)
	check("all eight poses play and move the skeleton", frozen.is_empty(), str(frozen))
	view.set_pose(CatPose.IDLE)
	for i in 10:
		await get_tree().process_frame
	view.set_pose(CatPose.CARRIED)
	await get_tree().process_frame
	await get_tree().process_frame
	check("the capture startle fires on entering CARRIED", view.is_reacting())

	for v in views.values():
		v.queue_free()
	normal_twin.queue_free()

## A C2 view with a species look, as CatPresentation._ensure_rigged makes one.
func _c2_view(look: Dictionary, look_id: StringName, at: Vector3) -> CatModelView:
	var v := CatModelView.new()
	v.model = MODEL
	add_child(v)
	v.position = at
	v.apply_look(look, look_id)
	v.set_active(true)
	return v

func _presentation(id: StringName) -> CatPresentation:
	var def := CatRegistry.get_species(id)
	var host := CatPresentation.new()
	host.look = def.look
	host.look_id = def.id
	add_child(host)
	return host

func _fat(view: CatModelView) -> float:
	var b := _body(view)
	var i := b.find_blend_shape_by_name(&"fat") if b != null else -1
	return b.get_blend_shape_value(i) if i >= 0 else -1.0

func _pose_sample(sk: Skeleton3D) -> Vector3:
	var s := Vector3.ZERO
	for b in ["Head", "Calf_Front_L", "Calf_back_R", "Tail.005"]:
		s += sk.get_bone_global_pose(sk.find_bone(b)).origin
	return s

func _body(view: CatModelView) -> MeshInstance3D:
	return view.find_child("Body", true, false) as MeshInstance3D

func _report() -> void:
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
