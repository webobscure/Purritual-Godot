class_name CatModelView
extends Node3D
## The rigged cat — one of the two views CatPresentation can show.
##
## Answers to the same calls as the procedural CatView: `set_pose(name, speed01)` while it
## is shown, `sync_pose()` when it is switched in, `set_active()` when it is switched out.
## No gameplay decision reads anything here, and nothing here reaches back into the cat:
## every clip is in place, the throw's spin belongs to cat.gd, and playback rate follows
## the speed cat.gd reports, never the other way round.
##
## Which model it draws — the C2 Expressive Hybrid or the Common Cat — is
## CatVisualModel.CAT_VISUAL_MODEL. Both play the same nine clips through the same graph;
## they differ only in the GLB, its size, and how a species is coloured.

## The model this view draws. Set before the view enters the tree to override the game's
## choice (tests and the Common Cat review scene); otherwise CatVisualModel decides.
var model: StringName = CatVisualModel.CAT_VISUAL_MODEL

## Playback rate range for locomotion, driven by speed01 from cat.gd.
const Footfalls: AnimationLibrary = preload("res://assets/models/cats/c2_cat/export/ground_footfalls.res")
static var _grounded_library: AnimationLibrary
var _original_library: AnimationLibrary
var _uses_footfalls := false
const SLOWEST := 0.75
const FASTEST := 1.45

## Cross-fades by transition, 80-180 ms. Short where the change is a reaction (the
## alert freeze, being grabbed, leaving the hands), longer where it is a change of pace.
const BLEND_DEFAULT := 0.14
const BLEND := {
	"idle>walk": 0.18, "walk>idle": 0.18,
	"walk>run": 0.12, "run>walk": 0.14,
	"idle>alert": 0.08, "walk>alert": 0.08, "run>alert": 0.08,
	"alert>flee": 0.08, "flee>tired": 0.16, "tired>flee": 0.12,
	"run>flee": 0.10, "flee>run": 0.12,
	"flee>carried": 0.10, "tired>carried": 0.10, "alert>carried": 0.10,
	"idle>carried": 0.10, "walk>carried": 0.10, "run>carried": 0.10,
	"carried>thrown": 0.08, "thrown>flee": 0.10,
}

## The capture startle, layered over the carried loop.
const REACT_FADE_IN := 0.03
const REACT_FADE_OUT := 0.08

var _tree: AnimationTree
var _switch: AnimationNodeTransition
var _player: AnimationPlayer
var _pose: String = CatPose.IDLE
# Only a live cat supplies metres travelled/second; studio pose previews
# and held/thrown animals must keep the authored clock.
var _ground_speed := -1.0
const STEP_LENGTH_M := {"walk":.43, "run":.79, "flee":.79, "tired":.37}
const MAX_HZ := {"walk":2.35, "run":3.55, "flee":3.65, "tired":1.55}
var _active: bool = true
const TemperamentModifier := preload("res://scripts/presentation/cat_temperament_modifier.gd")
const TemperamentStyle := preload("res://scripts/presentation/cat_temperament_style.gd")
const NaturalWhiskers := preload("res://scripts/presentation/feline_whiskers.gd")
var _temperament: TemperamentModifier

func _ready() -> void:
	_build()

# --- the view API -----------------------------------------------------------------------

func set_pose(pose: String, speed01: float = 0.0) -> void:
	if _tree == null:
		return
	if pose != _pose:
		var previous := _pose
		_pose = pose
		_switch.xfade_time = float(BLEND.get("%s>%s" % [previous, pose], BLEND_DEFAULT))
		_tree.set("parameters/pose/transition_request", pose)
		# Exactly once, on the transition. cat.gd asks for CARRIED every frame while the
		# cat is held; only the change from something else fires the startle.
		if pose == CatPose.CARRIED:
			_tree.set("parameters/react/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_set_rate(pose, speed01)

## Called when this view is switched in. Takes the cat's current pose WITHOUT reacting to
## it: a cat already being carried when F9 is pressed was not just caught.
func sync_pose(pose: String, speed01: float = 0.0) -> void:
	_pose = pose
	if _tree == null:
		return
	_switch.xfade_time = 0.0
	_tree.set("parameters/pose/transition_request", pose)
	_tree.set("parameters/react/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_set_rate(pose, speed01)

## Shown and animating, or hidden and costing nothing.
func set_active(on: bool) -> void:
	_active = on
	visible = on
	if _tree != null:
		_tree.active = on
	if is_instance_valid(_temperament):_temperament.active=on
	set_process(on and _hovers())

## This optional visual layer runs after the imported clip, never edits it.
## Standalone previews and unmodified temperaments allocate no modifier.
func set_temperament_pose(score:Dictionary,snap:=false)->void:
	if not is_instance_valid(_temperament):
		if score.cue==TemperamentStyle.NONE:return
		var rigs:=find_children("*","Skeleton3D",true,false)
		if rigs.is_empty():return
		var sk:=rigs[0] as Skeleton3D
		_temperament=TemperamentModifier.new()
		_temperament.name="TemperamentPose"
		sk.add_child(_temperament)
		_temperament.configure(sk,model)
		_temperament.active=_active
	_temperament.receive(score,snap)

## The pose the blend tree is actually in. For tests and review only.
func current_pose() -> String:
	return String(_tree.get("parameters/pose/current_state")) if _tree != null else ""

## True while the capture startle is playing. For tests and review only.
func is_reacting() -> bool:
	return _tree != null and bool(_tree.get("parameters/react/active"))

# --- construction -----------------------------------------------------------------------

func observe_floor_speed(metres_per_second: float) -> void:
	_ground_speed = metres_per_second

func _set_rate(pose: String, speed01: float) -> void:
	var rate := 1.0
	if pose in CatPose.LOCOMOTION:
		rate = lerpf(SLOWEST, FASTEST, clampf(speed01, 0.0, 1.0))
	var authored_rate := rate * _rate_multiplier
	_tree.set("parameters/speed/scale", authored_rate)
	var correction := 1.0
	if not STEP_LENGTH_M.has(pose): return
	if _uses_footfalls and _ground_speed >= 0.:
		var length_scale := maxf(.5, global_basis.z.length())
		var hz := minf(_ground_speed / (float(STEP_LENGTH_M[pose])*length_scale), float(MAX_HZ[pose]))
		# Keep the catch one-shot outside the distance correction. A slower,
		# heavier gait stays slower even when the cycle ceiling is reached.
		var clip := _player.get_animation(pose)
		if clip != null:
			correction = clampf(hz * clip.length / maxf(.01,rate), 0., 3.)
	_tree.set("parameters/"+pose+"_steps/scale", correction)

# --- species look ---------------------------------------------------------------------------
#
# A species is the same rig in other colours. For C2 see _apply_c2_look below. For the
# Common Cat, each of the model's material slots (Fur, FurGinger, Pink, Eye) can take the
# species' colour, the fur a faint glow, the eyes a brighter one, and the whole a
# transparency. Materials are made once per species and shared by every cat of it; a
# see-through species (whose transparency each cat changes on its own) gets its own. The
# Common Cat's look is empty and it keeps the imported materials untouched.

static var _species_materials: Dictionary = {}
var _rate_multiplier: float = 1.0
var _own_alpha_materials: Array[StandardMaterial3D] = []
var _base_alpha: float = 1.0

func apply_look(look: Dictionary, look_id: StringName) -> void:
	_rate_multiplier = float(look.get("anim_speed", 1.0))
	if model == CatVisualModel.C2:
		_apply_c2_look(look, look_id)
		if bool(look.get("mushroom_mantle", false)):
			MushroomMantle.mount_rig(self)
		return
	if look.is_empty():
		return
	_base_alpha = float(look.get("alpha", 1.0))
	var per_cat := _base_alpha < 1.0
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.name.begins_with("MushroomMantle") or mi.name=="FelineWhiskers": continue
		if not bool(look.get("shadow", true)):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if source == null:
				continue
			var slot := _slot(source.resource_name)
			if slot == "":
				continue
			var key := "%s:%s" % [look_id, source.resource_name]
			var mat: StandardMaterial3D
			if per_cat:
				mat = _recolour(source, slot, look)
				_own_alpha_materials.append(mat)
			else:
				if not _species_materials.has(key):
					_species_materials[key] = _recolour(source, slot, look)
				mat = _species_materials[key]
			mi.set_surface_override_material(i, mat)
	if bool(look.get("mushroom_mantle", false)):
		MushroomMantle.mount_rig(self)

func _slot(material_name: String) -> String:
	if material_name.ends_with("FurGinger"):
		return "marking"
	if material_name.ends_with("Fur"):
		return "fur"
	if material_name.ends_with("Pink"):
		return "pink"
	if material_name.ends_with("Eye"):
		return "eye"
	if material_name.ends_with("Pupil") or material_name.ends_with("Catchlight"):
		return "keep_alpha"
	return ""

func _recolour(source: StandardMaterial3D, slot: String, look: Dictionary) -> StandardMaterial3D:
	var mat := source.duplicate() as StandardMaterial3D
	if look.has(slot):
		mat.albedo_color = look[slot]
	if slot == "eye" and look.has("eye_glow"):
		mat.emission_enabled = true
		mat.emission = look.get("eye", mat.albedo_color)
		mat.emission_energy_multiplier = float(look["eye_glow"])
	if (slot == "fur" or slot == "marking") and look.has("glow"):
		mat.emission_enabled = true
		mat.emission = look["glow"]
		mat.emission_energy_multiplier = float(look.get("glow_energy", 0.3))
	if float(look.get("alpha", 1.0)) < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = float(look["alpha"])
		mat.disable_receive_shadows = true
	return mat

## 1 solid, 0 ethereal: a see-through species fades further while it phases.
func set_solidity(amount: float) -> void:
	for mat in _own_alpha_materials:
		mat.albedo_color.a = lerpf(_base_alpha * 0.22, _base_alpha, amount)
	if _own_coat != null:
		_own_coat.set_shader_parameter("solidity", amount)
	if _own_whiskers != null:
		_own_whiskers.albedo_color.a = lerpf(.12,.50,clampf(amount,0.,1.))

# --- C2 species look ------------------------------------------------------------------------
#
# One coat and one eye ShaderMaterial per species palette (CatC2Look), shared by every cat
# of it; a see-through species, whose solidity each cat changes on its own, gets its own
# coat. The Fat morph is a per-instance blend shape value, so it costs no material.
#
# The eyes stay on the shared eye material for every species, the Ghost included: while
# it phases its coat fades and its eyes keep glowing.

static var _c2_materials: Dictionary = {}
var _own_coat: ShaderMaterial
var _own_whiskers: StandardMaterial3D
var _hover: float = 0.0
var _hover_time: float = 0.0
var _lift: Node3D
var _lift_y: float = 0.0

func _apply_c2_look(look: Dictionary, look_id: StringName) -> void:
	var palette := CatC2Look.palette(look, look_id)
	var key := CatC2Look.palette_key(look, look_id)
	var feline := CatC2Look.feline_style(look, look_id)
	_select_ground_clips(not feline.is_empty())
	var cast_shadow := bool(palette.get("shadow", true)) and bool(look.get("shadow", true))
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.name.begins_with("MushroomMantle") or mi.name=="FelineWhiskers": continue
		if not cast_shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var eye := mi.name.begins_with("Eye")
		var mat: ShaderMaterial
		if not eye and palette.has("alpha_center"):
			if _own_coat == null:
				_own_coat = CatC2Look.make_coat(palette, feline)
			mat = _own_coat
		else:
			var slot := "%s:%s" % [key, "eye" if eye else "coat"]
			if not _c2_materials.has(slot):
				_c2_materials[slot] = CatC2Look.make_eye(palette, feline) if eye else CatC2Look.make_coat(palette, feline)
			mat = _c2_materials[slot]
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, mat)
		var fat := mi.find_blend_shape_by_name(&"fat")
		if fat >= 0:
			mi.set_blend_shape_value(fat, float(palette.get("fat", 0.0)))
		# The new body and BOTH eye meshes share one zero-default art target.
		# All original clips, weights, skeleton, collision, Fat and carry sockets
		# are untouched. Non-pilot species stay at the original art setting.
		var anatomy := mi.find_blend_shape_by_name(&"ritual_feline")
		if anatomy >= 0:
			mi.set_blend_shape_value(anatomy, 0.0 if feline.is_empty() else 1.0)
	if feline.is_empty():
		NaturalWhiskers.hide_whiskers(self)
		_own_whiskers=null
	else:
		_own_whiskers=NaturalWhiskers.mount(self,look_id,palette.has("alpha_center"))
	_hover = float(palette.get("hover", 0.0))
	# Each cat bobs on its own phase, from its identity rather than a gameplay stream.
	_hover_time = float(get_instance_id() % 997) * 0.1
	set_process(_active and _hovers())

## Select once per actor/look. No runtime edits to the immutable original GLB.
## The optional catalogue creature and Common Cat rollback keep their old takes.
func _select_ground_clips(enabled: bool) -> void:
	if _original_library == null or _uses_footfalls == enabled: return
	if enabled and _grounded_library == null:
		_grounded_library = AnimationLibrary.new()
		for clip_name in _original_library.get_animation_list():
			var source := Footfalls if Footfalls.has_animation(clip_name) else _original_library
			_grounded_library.add_animation(clip_name,source.get_animation(clip_name))
	_player.remove_animation_library(&"")
	_player.add_animation_library(&"", _grounded_library if enabled else _original_library)
	_uses_footfalls = enabled

func _hovers() -> bool:
	return _hover > 0.0 and _lift != null

## A hovering species bobs its visual child only; the cat's own position never moves.
func _process(delta: float) -> void:
	_hover_time += delta
	_lift.position.y = _lift_y + _hover * (0.6 + 0.4 * sin(_hover_time * 2.4))

func _build() -> void:
	set_process(false)
	var info := CatVisualModel.info(model)
	var glb: String = info["glb"]
	var packed := load(glb) as PackedScene
	if packed == null:
		push_error("CatModelView: %s failed to load" % glb)
		return
	var scene: Node3D = packed.instantiate()

	# Both models face +Z in their own space; this game faces -Z. Corrected here, at the
	# presentation root, never in gameplay. tests/rig_test.gd and tests/c2_cat_test.gd pin
	# each model's native facing and the corrected one.
	var facing := Node3D.new()
	facing.name = "Facing"
	facing.rotation.y = PI
	add_child(facing)

	# Model units to metres, feet on y = 0. C2 is authored in Blender units; the Common Cat
	# is built in metres on the ground and goes straight under Facing, as it always has.
	var unit := float(info["metres_per_unit"])
	if is_equal_approx(unit, 1.0) and is_zero_approx(float(info["ground_units"])):
		facing.add_child(scene)
	else:
		_lift = Node3D.new()
		_lift.name = "Lift"
		_lift.scale = Vector3.ONE * unit
		_lift_y = -float(info["ground_units"]) * unit
		_lift.position.y = _lift_y
		facing.add_child(_lift)
		_lift.add_child(scene)

	_player = _find_player(scene)
	if _player == null:
		push_error("CatModelView: no AnimationPlayer in %s" % glb)
		return

	if model == CatVisualModel.C2:
		_original_library = _player.get_animation_library(&"")

	# glTF carries no loop flag. Every pose loops; the capture startle plays once. Loop
	# mode is a property of the clip and the same for every cat, so the shared imported
	# clip is the right place for it — nothing per-cat is written into shared resources.
	for name in _player.get_animation_list():
		_player.get_animation(name).loop_mode = \
			Animation.LOOP_NONE if name == CatPose.CAPTURED else Animation.LOOP_LINEAR

	_tree = AnimationTree.new()
	_tree.name = "AnimTree"
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.tree_root = _build_graph()
	_tree.active = _active
	_tree.set("parameters/pose/transition_request", _pose)

	# Contact shadow, matching the procedural view's.
	var shadow := BlobShadow.create(0.30, 0.55)
	add_child(shadow)
	shadow.position = Vector3(0, 0.05, 0.03)

## pose clips -> Transition "pose" -> OneShot "react" (capture startle) -> TimeScale -> out.
## Every pose is exclusive and gameplay decides every change, so a transition node says
## what a state machine would need a transition per ordered pair to say.
func _build_graph() -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()

	_switch = AnimationNodeTransition.new()
	_switch.xfade_time = BLEND_DEFAULT
	_switch.allow_transition_to_self = false
	_switch.input_count = CatPose.ALL.size()
	for i in CatPose.ALL.size():
		_switch.set_input_name(i, CatPose.ALL[i])
	graph.add_node("pose", _switch, Vector2(420, 40))
	for i in CatPose.ALL.size():
		var clip := AnimationNodeAnimation.new()
		clip.animation = CatPose.ALL[i]
		graph.add_node(CatPose.ALL[i], clip, Vector2(80, 40 + i * 70))
		var id: String = CatPose.ALL[i]
		if STEP_LENGTH_M.has(id):
			# Time only the contact clip, not its crossfade, capture startle,
			# or any other input. Zero travel never traps the state switch.
			var step_clock := AnimationNodeTimeScale.new()
			graph.add_node(id+"_steps",step_clock,Vector2(245,40+i*70))
			graph.connect_node(id+"_steps",0,id)
			graph.connect_node("pose",i,id+"_steps")
		else:
			graph.connect_node("pose", i, id)

	var react := AnimationNodeOneShot.new()
	react.fadein_time = REACT_FADE_IN
	react.fadeout_time = REACT_FADE_OUT
	graph.add_node("react", react, Vector2(640, 40))
	var startle := AnimationNodeAnimation.new()
	startle.animation = CatPose.CAPTURED
	graph.add_node(CatPose.CAPTURED, startle, Vector2(420, 640))
	graph.connect_node("react", 0, "pose")
	graph.connect_node("react", 1, CatPose.CAPTURED)

	var rate := AnimationNodeTimeScale.new()
	graph.add_node("speed", rate, Vector2(860, 40))
	graph.connect_node("speed", 0, "react")
	graph.connect_node("output", 0, "speed")
	return graph

func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null
