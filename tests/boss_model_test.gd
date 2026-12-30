extends Node3D
## THE GREAT ONE — model contract test.
##
## Two halves. The first checks the asset Godot actually receives: skeleton, bone list,
## spine chain, skins, one clip per BossModel state at the gameplay lengths, loop modes,
## facing and size. The second drives GreatOneModel through the BossModel seam the way
## the state machine does — stretched telegraphs, the strike, the hit flash, the phase
## tint, the defeat hold — and checks what each one did.
##
## Animation is advanced by hand with AnimationPlayer.advance(), so the timing checks are
## exact and do not depend on how fast a headless run spins its frames.

const GLB := "res://assets/models/great_one/export/great_one.glb"
const FREEZE := "res://assets/models/great_one/source/SHAPE_FREEZE.json"

const EXPECTED_BONES: Array[String] = [
	"Root", "Hips", "Spine_01", "Spine_02", "Neck", "Head", "Jaw",
	"Ear_L", "Ear_R", "Eye_L", "Eye_R", "Cheek_L", "Cheek_R",
	"Leg_FrontL_Upper", "Leg_FrontL_Lower", "Leg_FrontL_Paw",
	"Leg_FrontR_Upper", "Leg_FrontR_Lower", "Leg_FrontR_Paw", "PawTip_R",
	"Tail_01", "Tail_02", "Tail_03", "Tail_04", "Tail_05",
]
const CHAIN: Array[String] = ["Root", "Hips", "Spine_01", "Spine_02", "Neck", "Head", "Jaw"]

var checks: int = 0
var failures: int = 0
var _dread_raw: BaseMaterial3D
var _dread_raw_flags := Vector2i(-1, -1)
var _dread_raw_albedo := Color.BLACK

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== THE GREAT ONE — MODEL TEST ===")
	var packed := load(GLB) as PackedScene
	check("GLB loads as a scene", packed != null, GLB)
	if packed == null:
		_report()
		return
	var asset: Node3D = packed.instantiate()
	add_child(asset)
	_check_asset(asset)
	asset.queue_free()
	_check_seam()
	_report()

# --- the asset ------------------------------------------------------------------------

func _check_asset(asset: Node3D) -> void:
	var skeleton := _find(asset, "Skeleton3D") as Skeleton3D
	check("scene contains a Skeleton3D", skeleton != null)
	if skeleton == null:
		return

	var present: Array[String] = []
	for i in skeleton.get_bone_count():
		present.append(skeleton.get_bone_name(i))
	var missing: Array[String] = []
	for name in EXPECTED_BONES:
		if not present.has(name):
			missing.append(name)
	check("every contract bone is present", missing.is_empty(),
		"missing=%s" % str(missing) if not missing.is_empty() else "bones=%d" % present.size())
	check("no unexpected bones", present.size() == EXPECTED_BONES.size(),
		"found=%d expected=%d" % [present.size(), EXPECTED_BONES.size()])

	var broken: Array[String] = []
	for i in range(1, CHAIN.size()):
		var child := skeleton.find_bone(CHAIN[i])
		var parent := skeleton.find_bone(CHAIN[i - 1])
		if child < 0 or parent < 0 or skeleton.get_bone_parent(child) != parent:
			broken.append("%s<-%s" % [CHAIN[i - 1], CHAIN[i]])
	check("spine chain is parented Root..Jaw", broken.is_empty(), str(broken) if not broken.is_empty() else "")
	var tip := skeleton.find_bone("PawTip_R")
	check("PawTip_R rides the striking paw",
		tip >= 0 and skeleton.get_bone_parent(tip) == skeleton.find_bone("Leg_FrontR_Paw"))

	var meshes: Array[MeshInstance3D] = []
	_collect(asset, meshes)
	var unskinned := 0
	for mesh in meshes:
		if mesh.skin == null or mesh.get_node_or_null(mesh.skeleton) != skeleton:
			unskinned += 1
	check("every mesh is skinned to the skeleton", unskinned == 0 and not meshes.is_empty(),
		"meshes=%d unskinned=%d" % [meshes.size(), unskinned])

	# The build reads these from Palette; what arrives in the game must be those colours,
	# which also proves the sRGB-to-linear conversion on the way out of Blender.
	var want := {
		"GreatOne_Cream": Palette.GREAT_ONE_BODY,
		"GreatOne_Apricot": Palette.GREAT_ONE_ACCENT,
		"GreatOne_Pale": Palette.GREAT_ONE_MUZZLE,
		"GreatOne_Nose": Palette.GREAT_ONE_NOSE,
		"GreatOne_Eye": Palette.GREAT_ONE_EYES,
	}
	var seen := {}
	for mesh in meshes:
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null and want.has(mat.resource_name):
				seen[mat.resource_name] = mat.albedo_color
	var off: Array[String] = []
	for name in want:
		var expected: Color = want[name]
		if not seen.has(name):
			off.append("%s missing" % name)
		elif absf(seen[name].r - expected.r) > 0.01 or absf(seen[name].g - expected.g) > 0.01 \
				or absf(seen[name].b - expected.b) > 0.01:
			off.append("%s %s want %s" % [name, seen[name], expected])
	check("material colours arrive as the Palette colours", off.is_empty(),
		str(off) if not off.is_empty() else "%d materials" % seen.size())

	# D15-Q: a GLTF can import COLOR_0 correctly while its material flag is
	# disabled in Godot 4.7.2. Verify the actual body pigment, not just names.
	var body_pigment := false
	for mesh in meshes:
		if mesh.name != &"GreatOne_Body": continue
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if mat == null or mat.resource_name != "GreatOne_Cream": continue
			var arrays := mesh.mesh.surface_get_arrays(i)
			if typeof(arrays[Mesh.ARRAY_COLOR]) != TYPE_PACKED_COLOR_ARRAY: continue
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var dark := 1.0
			var light := 0.0
			for c in colors:
				dark = minf(dark, c.get_luminance())
				light = maxf(light, c.get_luminance())
			body_pigment = colors.size() == verts.size() and colors.size() > 1000 and light - dark > 0.2
			_dread_raw = mat
			_dread_raw_flags = Vector2i(int(mat.vertex_color_use_as_albedo), int(mat.vertex_color_is_srgb))
			_dread_raw_albedo = mat.albedo_color
	check("the colored Cream body imports a real varied COLOR_0 array", body_pigment,
		"raw flags %s" % _dread_raw_flags)


	# One clip per BossModel state, at the gameplay lengths. The windup is authored at
	# phase 1's telegraph; gameplay stretches it for the later phases.
	var expected := {
		BossModel.STATE_IDLE: TAU / (Balance.BOSS_BREATH_RATE_PER_MS * 1000.0),
		BossModel.STATE_CHASE: 28.0 / 24.0,     # two heavy steps; presentation, not a gameplay number
		BossModel.STATE_WINDUP: float(Balance.PHASES[0]["telegraph_ms"]) / 1000.0,
		BossModel.STATE_RELEASE: Balance.PAW_RELEASE_MS / 1000.0,
		BossModel.STATE_RECOVERY: Balance.PAW_RECOVERY_MS / 1000.0,
		BossModel.STATE_HIT: Balance.BOSS_HIT_REACTION_MS / 1000.0,
		BossModel.STATE_DEFEAT: Balance.BOSS_DEFEAT_COLLAPSE_MS / 1000.0,
	}
	var player := _find(asset, "AnimationPlayer") as AnimationPlayer
	check("GLB carries an AnimationPlayer", player != null)
	if player != null:
		var wrong: Array[String] = []
		for state in expected:
			if not player.has_animation(state):
				wrong.append("%s missing" % state)
			elif absf(player.get_animation(state).length - float(expected[state])) > 0.01:
				wrong.append("%s=%.3fs want %.3fs" % [state, player.get_animation(state).length, expected[state]])
		check("one clip per BossModel state, at the gameplay lengths", wrong.is_empty(),
			str(wrong) if not wrong.is_empty() else "clips=%d" % player.get_animation_list().size())

	# Native facing, which GreatOneModel's 180-degree turn depends on.
	var jaw := skeleton.get_bone_global_rest(skeleton.find_bone("Jaw")).origin
	var hips := skeleton.get_bone_global_rest(skeleton.find_bone("Hips")).origin
	check("the model itself faces +Z", jaw.z > 1.0 and hips.z < jaw.z,
		"jaw z=%.2f  hips z=%.2f" % [jaw.z, hips.z])

	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for mesh in meshes:
		var box := mesh.mesh.get_aabb()
		for corner in 8:
			var point := mesh.global_transform * box.get_endpoint(corner)
			lo = lo.min(point)
			hi = hi.max(point)
	var record = JSON.parse_string(FileAccess.get_file_as_string(FREEZE))
	var frozen_height := 0.0
	if typeof(record) == TYPE_DICTIONARY:
		frozen_height = float(record["bounds_m"]["z_max"]) - float(record["bounds_m"]["z_min"])
	check("height matches the freeze record", absf((hi.y - lo.y) - frozen_height) < 0.01,
		"%.3f m, frozen %.3f m" % [hi.y - lo.y, frozen_height])
	check("feet on y = 0", absf(lo.y) < 0.01, "y_min=%.4f" % lo.y)
	# The body must sit inside the gameplay cylinder (radius 3 m); only the tail may
	# reach past it, and only behind.
	check("body width fits the 3 m collider", maxf(absf(lo.x), absf(hi.x)) <= Balance.boss_body_radius(),
		"half-width %.2f m" % maxf(absf(lo.x), absf(hi.x)))

# --- the seam, driven the way gameplay drives it --------------------------------------

func _check_seam() -> void:
	# Preserve all original legacy asset checks above. Snapshot the actually
	# installed presentation asset's imported raw material BEFORE any live
	# model constructs overrides. The new authored asset has its own import
	# flags/textures, so do not mistakenly compare it to the old raw asset;
	# the shared-source identity and mutation check below remains exact.
	var raw_body := _dread_raw
	var raw_flags := _dread_raw_flags
	var raw_albedo := _dread_raw_albedo
	var standing_expected := ResourceLoader.exists(GreatOneModel.STANDING_GLB) and ResourceLoader.exists(GreatOneModel.STANDING_CLIPS)
	if standing_expected:
		var standing := load(GreatOneModel.STANDING_GLB) as PackedScene
		var raw := standing.instantiate() if standing != null else null
		var standing_meshes: Array[MeshInstance3D] = []
		if raw != null:_collect(raw, standing_meshes)
		raw_body = null
		for mesh in standing_meshes:
			if mesh.name != &"GreatOne_Body":continue
			for i in mesh.mesh.get_surface_count():
				var material := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if material != null and material.resource_name == "GreatOne_Cream":raw_body = material
		if raw_body != null:
			raw_flags = Vector2i(int(raw_body.vertex_color_use_as_albedo), int(raw_body.vertex_color_is_srgb))
			raw_albedo = raw_body.albedo_color
		check("installed standing art has actual original body albedo and normal/roughness maps",raw_body != null and raw_body.albedo_texture != null and raw_body.normal_texture != null and raw_body.roughness_texture != null and raw_albedo.is_equal_approx(Palette.GREAT_ONE_BODY))
		if raw != null:
			var standing_sk := _find(raw, "Skeleton3D") as Skeleton3D
			var library := load(GreatOneModel.STANDING_CLIPS) as AnimationLibrary
			check("installed imported rig/skin and native seven fits match exact signature",GreatOneModel._standing_asset_compatible(raw,standing_sk,library))
			if standing_sk != null and library != null:
				# Local negative witnesses: a same-named 35-bone candidate or
				# same-shaped clip library cannot silently borrow the fit.
				var bone := standing_sk.find_bone("Leg_FrontR_Lower")
				var exact_rest := standing_sk.get_bone_rest(bone)
				var altered := exact_rest;altered.origin.y += .02
				standing_sk.set_bone_rest(bone, altered)
				check("native standing signature refuses changed bone rest",not GreatOneModel._standing_asset_compatible(raw,standing_sk,library))
				standing_sk.set_bone_rest(bone,exact_rest)
				var skin_mesh := raw.find_child("GreatOne_Body",true,false) as MeshInstance3D
				if skin_mesh != null and skin_mesh.skin != null:
					var actual_skin := skin_mesh.skin
					var changed_skin := actual_skin.duplicate() as Skin
					var bind := changed_skin.get_bind_pose(0);bind.origin.y += .02;changed_skin.set_bind_pose(0,bind)
					skin_mesh.skin=changed_skin
					check("native standing signature refuses changed skin bind",not GreatOneModel._standing_asset_compatible(raw,standing_sk,library))
					skin_mesh.skin=actual_skin
				var wrong := AnimationLibrary.new()
				for name in library.get_animation_list():
					var clip := library.get_animation(name)
					if name == BossModel.STATE_DEFEAT:
						clip = clip.duplicate() as Animation
						var key: Vector3 = clip.track_get_key_value(0,0);key.y += .03;clip.track_set_key_value(0,0,key)
					wrong.add_animation(name,clip)
				check("native standing signature refuses changed fitted defeat key",not GreatOneModel._standing_asset_compatible(raw,standing_sk,wrong))
				check("signature restored exactly after local negative witnesses",GreatOneModel._standing_asset_compatible(raw,standing_sk,library))
			raw.free()
	var model := GreatOneModel.new()
	add_child(model)
	var other := GreatOneModel.new()
	add_child(other)
	other.position = Vector3(20, 0, 0)
	check("installed standing presentation or known fallback is selected explicitly",model._using_standing == standing_expected and other._using_standing == standing_expected and model._skeleton != null and model._skeleton.get_bone_count() == (35 if standing_expected else EXPECTED_BONES.size()))

	# Both live models must opt in on their own duplicate, without leaking
	# that flag, texture references or palette to the actual imported source.
	var owned_body: Array[BaseMaterial3D] = []
	var shared_untouched := raw_body != null
	for live in [model, other]:
		var live_meshes: Array[MeshInstance3D] = []
		_collect(live.get_node("Facing"), live_meshes)
		for mesh in live_meshes:
			if mesh.name != &"GreatOne_Body": continue
			for i in mesh.mesh.get_surface_count():
				var source := mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if source == null or source.resource_name != "GreatOne_Cream": continue
				var active := mesh.get_active_material(i) as BaseMaterial3D
				shared_untouched = shared_untouched and source == raw_body and source != active \
					and Vector2i(int(source.vertex_color_use_as_albedo), int(source.vertex_color_is_srgb)) == raw_flags \
					and source.albedo_color == raw_albedo
				if active != null and active.vertex_color_use_as_albedo and not active.vertex_color_is_srgb \
					and active.albedo_color == raw_albedo and active.albedo_texture == source.albedo_texture \
					and active.normal_texture == source.normal_texture and active.roughness_texture == source.roughness_texture \
					and live._fur_materials.has(active):
					owned_body.append(active)
	check("both colored bodies use own linear COLOR_0 material; raw shared material is unchanged",
		shared_untouched and owned_body.size() == 2 and owned_body[0] != owned_body[1],
		"owned=%d actual raw flags=%s" % [owned_body.size(), raw_flags])

	check("the model builds an AnimationPlayer and skeleton", model._anim != null and model._skeleton != null)
	if model._anim == null or model._skeleton == null:
		return

	var looping := true
	for name in model._anim.get_animation_list():
		var loops := name in [BossModel.STATE_IDLE, BossModel.STATE_CHASE]
		var want := Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
		if model._anim.get_animation(name).loop_mode != want:
			looping = false
	check("idle and chase loop; every other state holds its last pose", looping)

	var jaw := model._skeleton.global_transform * model._skeleton.get_bone_global_rest(
		model._skeleton.find_bone("Jaw")).origin
	check("the model turns the boss to face -Z", jaw.z < -1.0, "jaw z=%.2f" % jaw.z)

	_step(model, 0.5)
	var rest_tip := model.paw_tip_position()
	var hips_id := model._skeleton.find_bone("Hips")
	var standing_hip_y := model._skeleton.get_bone_global_pose(hips_id).origin.y

	# Phase 3's telegraph: the same clip, played faster, must finish in exactly 560 ms.
	var fast := float(Balance.PHASES[2]["telegraph_ms"])
	model.play_state(BossModel.STATE_WINDUP, fast)
	var speed := model._anim.get_playing_speed()
	var want_speed := (float(Balance.PHASES[0]["telegraph_ms"]) / 1000.0) / (fast / 1000.0)
	check("a stretched telegraph plays at clip length / telegraph", absf(speed - want_speed) < 0.01,
		"speed %.3f, want %.3f" % [speed, want_speed])
	_step(model, fast / 1000.0 - 0.02)
	check("the windup is still running just before the telegraph ends",
		model._anim.is_playing() and model._anim.current_animation == BossModel.STATE_WINDUP)
	_step(model, 0.06)
	var cocked_tip := model.paw_tip_position()
	check("the windup ends exactly at the telegraph", not model._anim.is_playing() or
		model._anim.current_animation_position >= model._anim.current_animation_length - 0.001)
	check("the paw is raised at the end of the windup", cocked_tip.y > rest_tip.y + 0.4,
		"tip y %.2f -> %.2f" % [rest_tip.y, cocked_tip.y])

	model.play_state(BossModel.STATE_RELEASE, Balance.PAW_RELEASE_MS)
	_step(model, 0.10)
	var contact_tip := model.paw_tip_position()
	check("the strike moves the paw tip by contact time", contact_tip.distance_to(cocked_tip) > 0.5,
		"moved %.2f m in 0.10 s" % contact_tip.distance_to(cocked_tip))

	# The hit flash and the phase tint change materials; they must change THIS boss only.
	model.flash_hit()
	model._process(0.01)
	var flashed := not model._fur_materials.is_empty() and model._fur_materials[0].emission_enabled
	var bled := not other._fur_materials.is_empty() and other._fur_materials[0].emission_enabled
	check("flash_hit lights this boss's fur", flashed, "fur materials=%d" % model._fur_materials.size())
	check("flash_hit leaves another boss untouched", not bled)
	model._process(Balance.BOSS_HIT_REACTION_MS / 1000.0 + 0.05)
	check("the flash clears after the hit window", not model._fur_materials[0].emission_enabled)

	var before: Color = other._eye_materials[0].emission if not other._eye_materials.is_empty() else Color.BLACK
	model.set_phase_aura(Color(1, 0, 0))
	check("set_phase_aura tints this boss's eyes",
		not model._eye_materials.is_empty() and model._eye_materials[0].emission.r > model._eye_materials[0].emission.g)
	check("set_phase_aura leaves another boss's eyes alone",
		other._eye_materials.is_empty() or other._eye_materials[0].emission == before)
	check("set_phase_aura recolours the aura lights",
		not model._aura_lights.is_empty() and model._aura_lights[0].light_color == Color(1, 0, 0))

	model.play_state(BossModel.STATE_DEFEAT, Balance.BOSS_DEFEAT_COLLAPSE_MS)
	_step(model, Balance.BOSS_DEFEAT_COLLAPSE_MS / 1000.0 + 0.3)
	var down_a := model.paw_tip_position()
	_step(model, 0.5)
	var down_b := model.paw_tip_position()
	check("the defeat collapse holds its final pose", down_a.distance_to(down_b) < 0.001,
		"drift %.4f m" % down_a.distance_to(down_b))
	if model._using_standing:
		var rest_step := model.to_local(down_a) - model.to_local(rest_tip)
		# A quiet, deliberate reaching step is required for the lowered
		# sternum; the old entirely planted stance hid both forepaws.
		# The separate native full-skin fixture checks actual floor contact.
		check("the standing boss reaches a forepaw into the lowered rest and stays quiet", standing_hip_y-model._skeleton.get_bone_global_pose(hips_id).origin.y>1.3 and rest_step.z < -.25 and rest_step.z > -.62 and absf(rest_step.x)<.12 and absf(rest_step.y)<.22, "local step %s" % rest_step)
	else: check("legacy collapse actually moved the boss", down_a.distance_to(rest_tip) > 0.5,
		"%.2f m from rest" % down_a.distance_to(rest_tip))

func _step(model: GreatOneModel, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		model._anim.advance(dt)
		left -= dt
	model._skeleton.force_update_all_bone_transforms()

# --- helpers ----------------------------------------------------------------------------

func _find(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for child in node.get_children():
		var found := _find(child, type_name)
		if found != null:
			return found
	return null

func _collect(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect(child, out)

func _report() -> void:
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)
