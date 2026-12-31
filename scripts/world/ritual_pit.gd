extends Node3D
## The Ritual Pit: the visual centre of the arena and the only scoring object in the slice.
##
## Owns the energy total. A cat that lands inside is consumed exactly once — the guard
## lives on the cat (`consume()` flips a one-way flag), so even if two frames of overlap
## fire, the second is refused.

signal energy_changed(energy: int, target: int)

@export var pit_radius: float = 1.84
@export var target_energy: int = 30

var energy: int = 0
var _stage: int = 0
var _accepting: bool = true
var _level_state := "INTRO"
var _scoring := false
var _completion_sent := false
var _rings: Array[MeshInstance3D] = []
var _runes: Array[MeshInstance3D] = []
var _core: MeshInstance3D
var _core_material: StandardMaterial3D
var _pit_light: OmniLight3D
var _embers: GPUParticles3D
var _column: GPUParticles3D
var _pulse: float = 0.0
var _intensity: float = 1.0
var _summoning: bool = false
var _summon_t: float = 0.0
var _rune_materials: Array[StandardMaterial3D] = []
var _inrush: GPUParticles3D
## The pit's light on THE GREAT ONE's fur. The pit light itself reaches everything except
## the boss's fur layer; this one reaches only that layer, from below the glowing core at
## the bottom of the shaft and at a share of the pit light's energy. The arena, the cats and
## the player are lit exactly as before. Measured: with one light for all, the cream fur
## blew out — 7-14 % of its pixels clipped on the side facing the pit once the boss
## stood 3-8 m away, 45 % when it fell over the pit — because the pit light sits a metre
## above the ground and the boss is the only large pale surface that comes that close.
## From under the core it still lights the fur warm and follows the ritual's colour and
## strength; fur clipping is 0.7 % at worst in the fight and under 3 % in the defeat.
var _fur_light: OmniLight3D
const FUR_LIGHT_SHARE := 0.25
## During the fight the arcs stand lower, so they no longer cross the boss's face: at full
## height they passed in front of it on 49 % of fight frames, at 0.6 on none. They keep
## their spin and glow. HUNT and the summon see them at full height.
const FIGHT_ARC_HEIGHT := 0.6
const ARC_BLEND_S := 0.8
var _arc_tween: Tween
var _arc_fade_tween: Tween
var _rng: RandomNumberGenerator
## How the ritual reads — sigils, offering, Blessing, Harmony and summon moments (Stage
## D5-B). It only listens; see RitualPresentation.
var presentation: RitualPresentation
const AltarBreath := preload("res://scripts/presentation/altar_breathing.gd")
var breathing: AltarBreath
const Stonework:=preload("res://scripts/presentation/altar_stonework.gd")
var _stonework:Stonework

func _ready() -> void:
	add_to_group("ritual_pit")
	pit_radius = Balance.pit_radius()
	target_energy = RunState.ritual_target()
	_rng = World.layout.rng_for("pit")    # the rim stones come from the world's seed
	_stonework=Stonework.new()
	_stonework.name="AltarStonework"
	add_child(_stonework)
	_build()
	_stonework.build(pit_radius)
	breathing = AltarBreath.new()
	breathing.name = "AltarBreathing"
	add_child(breathing)
	breathing.build(pit_radius)
	_apply_stage_visuals(0.0)
	_refresh_breathing(0.0)
	presentation = RitualPresentation.new()
	presentation.name = "RitualPresentation"
	presentation.pit = self
	add_child(presentation)
	Events.level_state_changed.connect(_on_level_state)
	Accessibility.graphics_changed.connect(_sync_graphics_shadow)
	_sync_graphics_shadow()
	Accessibility.changed.connect(func() -> void:
		_sync_hunt_embers()
		_stonework.advance(0.,_pre_summon())
		if _summoning: set_summon_progress(_summon_t)
		elif _pre_summon(): _refresh_breathing(0.0))

func _sync_graphics_shadow()->void:
	if is_instance_valid(_pit_light):_pit_light.shadow_enabled=Accessibility.graphics_enabled(&"graphics_shadows")

func _on_level_state(state_name: String) -> void:
	_level_state = state_name
	_sync_hunt_embers()
	if is_instance_valid(breathing): breathing.visible = _pre_summon()
	var height := FIGHT_ARC_HEIGHT if state_name in ["BOSS_FIGHT", "VICTORY"] else 1.0
	if _arc_tween != null:
		_arc_tween.kill()
	_arc_tween = create_tween().set_parallel(true)
	for ring in _rings:
		_arc_tween.tween_property(ring, "scale:z", height, ARC_BLEND_S) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Fades the arcs to `factor` of their own opacity over `seconds`, and back with 1.0. The
## victory's close-up on the kitten is the one caller: the kitten stands inside the arcs'
## circles, so as they spin they cross it; faded for those few seconds they stay in the
## picture without covering the punchline. Height, spin and glow colour are untouched.
func fade_arcs(factor: float, seconds: float) -> void:
	if _arc_fade_tween != null:
		_arc_fade_tween.kill()
	_arc_fade_tween = create_tween().set_parallel(true)
	for i in range(_rings.size()):
		var mat := _rings[i].material_override as StandardMaterial3D
		if mat != null:
			_arc_fade_tween.tween_property(mat, "albedo_color:a", _ring_alpha(i) * factor, seconds)

func _ring_alpha(i: int) -> float:
	return 0.55 - float(i) * 0.12

## Height of the arcs as a share of full; for tests.
func arc_height() -> float:
	return _rings[0].scale.z if not _rings.is_empty() else 1.0

func _physics_process(_delta: float) -> void:
	if not _accepting:
		return
	# Cats are checked by proximity rather than an Area3D so a fast ballistic cat cannot
	# tunnel through the trigger between physics frames.
	for cat in get_tree().get_nodes_in_group("cats"):
		if not (cat is Node3D):
			continue
		var c := cat as Node3D
		if not c.has_method("is_thrown") or not c.is_thrown():
			continue
		var flat := c.global_position - global_position
		flat.y = 0.0
		if flat.length() <= pit_radius and c.global_position.y <= 1.6:
			_swallow(c)

## Public arrival boundary. A token must also belong to the controller's live flight;
## merely putting a cat in LEASHED is insufficient to offer it.
func accept_spectral_delivery(cat: Node3D, token: Dictionary) -> bool:
	if RunState.is_slice() or _level_state != "HUNT" or not _accepting or _scoring \
			or cat == null or not is_instance_valid(cat) or not cat.is_inside_tree() or cat.is_queued_for_deletion():
		return false
	var player := get_tree().get_first_node_in_group("player")
	var controller := get_tree().get_first_node_in_group("spectral_leash")
	if player == null or not player.health.is_alive() or controller == null or not controller.owns_delivery(cat, token):
		return false
	if not cat.matches_leash(token) or cat.ownership() != cat.Ownership.LEASH:
		return false
	var flat := Vector2(cat.global_position.x - global_position.x, cat.global_position.z - global_position.z)
	if flat.length() > pit_radius or cat.global_position.y > global_position.y + 1.6 \
			or cat.global_position.y < global_position.y - 0.5:
		return false
	return _swallow(cat, &"spectral_leash")

func is_accepting() -> bool:
	return _accepting and not _scoring

## Read-only witness for observers of the paired cat_sacrificed / offering_made signals.
## A historical ledger ID alone does not mean a new receipt is being published now.
func is_scoring_offering() -> bool:
	return _scoring

## Shared internal scoring transaction (manual scan / validated spectral arrival).
## Kept callable by the existing isolated ritual fixtures, with acceptance still checked.
func _swallow(cat: Node3D, source: StringName = &"manual_throw") -> bool:
	if not _accepting or _scoring or cat == null or not is_instance_valid(cat) or cat.is_queued_for_deletion() \
			or not cat.has_method("consume"):
		return false
	var serial: int = cat.get("serial") if cat.get("serial") != null else -1
	var offering_id := serial if serial >= 0 else cat.get_instance_id()
	# Refuse an identity already recorded before *any* effect or energy, even if a buggy
	# spawner/fixture supplied a different node with the same serial.
	if RunState.ledger.has_offering(offering_id) or not cat.consume():
		return false
	_scoring = true
	var value: int = cat.energy_value if "energy_value" in cat else Balance.ENERGY_PER_COMMON_CAT
	_sacrifice_effect(cat.global_position)
	# The species' own sacrifice effect, then the energy: base plus any bonus, times the
	# player's energy gain — the 2D order ("the bonus rides the same multipliers").
	var bonus := 0
	# Presentation receipt only: snapshot actual awarded labels before any
	# listeners can mutate their arrays. Do not recalculate/re-roll effects.
	var reward_labels: Array = []
	var definition: CatDefinition = cat.get("definition")
	if definition != null and definition.sacrifice_effect != &"":
		var result := SacrificeEffects.apply(definition.sacrifice_effect, get_tree().get_first_node_in_group("player"))
		bonus = int(result.get("bonus_energy", 0))
		var labels: Array = result.get("labels", [])
		if not labels.is_empty():
			reward_labels.append_array(labels.duplicate())
			Events.sacrifice_effect.emit(result["labels"])
	value = roundi(float(value + bonus) * RunState.value(RunState.RITUAL_ENERGY_GAIN))
	var before := energy
	add_energy(value, true)
	# Stage D1: the offering, whole, to the RitualLedger — once, here, the one place energy
	# comes in — then to whoever shows or answers it. The public signals keep their order.
	var offering := {
		"id": offering_id,
		"species": definition.id if definition != null else &"",
		"effect": definition.sacrifice_effect if definition != null else &"",
		"energy": value, "before": before, "after": energy, "manual": source == &"manual_throw",
		"source": source, "run": RunState.run_number,
	}
	var result := RunState.ledger.record(offering)
	# Direct hand-off of the accepted identity, BEFORE the echo and public
	# signal callbacks. The presentation never interprets an echo as another
	# donated cat, even if its stat effect is genuinely repeated.
	if not result["duplicate"] and presentation != null:
		presentation.accept_gift_receipt(RunState.run_number, offering_id,
			offering["species"], offering["effect"], source, RunState.ledger.offerings)
		_stonework.receipt(self,RunState.run_number,offering_id,RunState.ledger.offerings,source)
	if result["echo"] != &"":
		reward_labels.append_array(_echo(result["echo"]))
	# The ledger and legacy signals retain their original ordering and values.
	# Only the already-completed offering receipt gets these result words.
	offering["reward_labels"] = reward_labels
	Events.cat_sacrificed.emit(cat, value)
	Events.offering_made.emit(offering)
	cat.queue_free()
	_scoring = false
	# Completion is announced after the entire final offering, so scene listeners cannot
	# cancel its flight between energy and Ledger/events. Debug gains retain immediate completion.
	if energy >= target_energy:
		_announce_complete()
	return true

## THE PIT REMEMBERS (Stage D1): the previous offering's effect again — its labels, its
## stats — and never its energy: bonus_energy is dropped here, and nothing is offered,
## counted or recorded, so it cannot echo itself or reach a threshold.
func _echo(effect_id: StringName) -> Array:
	var r := SacrificeEffects.apply(effect_id, get_tree().get_first_node_in_group("player"))
	var labels: Array = (r.get("labels", []) as Array).duplicate()
	if not labels.is_empty():
		labels[0] = "THE PIT REMEMBERS: " + String(labels[0])
	var snapshot := labels.duplicate()
	if not labels.is_empty():
		Events.sacrifice_effect.emit(labels)
	return snapshot

func add_energy(amount: int, defer_completion: bool = false) -> void:
	if not _accepting:
		return
	energy = mini(target_energy, energy + amount)
	energy_changed.emit(energy, target_energy)
	Events.ritual_energy_changed.emit(energy, target_energy)
	_check_stage()
	if energy >= target_energy:
		_accepting = false
		if not defer_completion:
			_announce_complete()

func _announce_complete() -> void:
	if _completion_sent:
		return
	_completion_sent = true
	Events.ritual_complete.emit()

## Drives the pit through the summon. `t` runs 0..1 across the cinematic.
##
## The pit is the hero object of the scene, so the summon is expressed here rather than in
## the level flow: rings spin up, the core floods, and particles reverse direction to be
## drawn inward before the boss erupts.
func set_summon_progress(t: float) -> void:
	_summoning = true
	if is_instance_valid(breathing): breathing.hide()
	_summon_t = clampf(t, 0.0, 1.0)
	var e := _summon_t
	var glow := e * Accessibility.flash_gain()
	if _pit_light != null:
		_pit_light.light_energy = 14.0 + glow * 42.0
		_pit_light.omni_range = 18.0 + e * 14.0
		_pit_light.light_color = Palette.RITUAL_CHARGED.lerp(Palette.MAGIC_VIOLET, e * 0.55)
	_sync_fur_light()
	if _core_material != null:
		_core_material.emission_energy_multiplier = 2.6 + glow * 9.0
	for mat in _rune_materials:
		mat.emission_energy_multiplier = 2.4 + glow * 6.0
	if _column != null:
		_column.emitting = true
		var pm := _column.process_material as ParticleProcessMaterial
		if pm != null:
			# Particles are pulled toward the centre as the god comes up.
			pm.gravity = Vector3(0, 1.2 + e * 16.0, 0)
			pm.radial_accel_min = -18.0 * e
			pm.radial_accel_max = -6.0 * e
	if _inrush != null:
		_inrush.emitting = e > 0.12

func summon_finished() -> void:
	_summoning = false
	if _inrush != null:
		_inrush.emitting = false
	if _column != null:
		var pm := _column.process_material as ParticleProcessMaterial
		if pm != null:
			pm.radial_accel_min = 0.0
			pm.radial_accel_max = 0.0

func _sync_fur_light() -> void:
	if _fur_light == null or _pit_light == null:
		return
	_fur_light.light_color = _pit_light.light_color
	_fur_light.light_energy = _pit_light.light_energy * FUR_LIGHT_SHARE
	_fur_light.omni_range = _pit_light.omni_range

func fraction() -> float:
	return 0.0 if target_energy <= 0 else clampf(float(energy) / float(target_energy), 0.0, 1.0)

func set_accepting(on: bool) -> void:
	_accepting = on

func _check_stage() -> void:
	var f := fraction()
	for i in range(Balance.RITUAL_STAGES.size()):
		if f >= Balance.RITUAL_STAGES[i] and _stage <= i:
			_stage = i + 1
			Events.ritual_stage_reached.emit(_stage)
			Events.camera_shake.emit(0.2 + 0.18 * float(_stage))
	_apply_stage_visuals(f)

## Receipt-time particle population and the legacy summon/fight spin scale.
## Visual light, core and runtime rune transitions are applied separately from
## the authoritative meter and cannot affect any receipt or threshold signal.
func _sync_hunt_embers()->void:
	if not is_instance_valid(_embers):return
	_embers.emitting=not Accessibility.reduced
	_embers.visible=not Accessibility.reduced

func _apply_stage_visuals(f: float) -> void:
	if _summoning:
		return
	_intensity = 1.0 + f * 3.0
	if _embers != null:
		_embers.amount = int(12 + f * 18.0)
		_sync_hunt_embers()
	if _column != null:
		_column.emitting = f >= 1.0

func _pre_summon() -> bool:
	return not _summoning and _level_state in ["INTRO", "HUNT", "RITUAL_COMPLETE"]

func _refresh_breathing(delta: float) -> void:
	if not is_instance_valid(breathing): return
	breathing.advance(delta, fraction(), Accessibility.reduced, _level_state == "HUNT")
	if _pit_light != null:
		_pit_light.light_energy = breathing.light_energy()
		_pit_light.light_color = Palette.RITUAL_WARM.lerp(Palette.RITUAL_CHARGED, breathing.shown)
	_sync_fur_light()
	if _core_material != null:
		_core_material.emission_energy_multiplier = breathing.core_energy()
	for i in _rune_materials.size():
		_rune_materials[i].emission_energy_multiplier = breathing.rune_energy(i, _rune_materials.size())
	for ring in _rings:
		var mat := ring.material_override as StandardMaterial3D
		if mat != null: mat.emission_energy_multiplier = 0.8 + breathing.shown * 2.6

func _process(delta: float) -> void:
	_stonework.advance(delta,_pre_summon())
	# During ordinary play the rim, light and upright arcs breathe together.
	# At the final hold the signal is steady; the existing cinematic and fight
	# continue owning the legacy materials after the summon starts.
	if _pre_summon():
		_refresh_breathing(delta)
		if _level_state == "HUNT" and not Accessibility.reduced:
			for i in _rings.size():
				var dir := 1.0 if i % 2 == 0 else -1.0
				_rings[i].rotation.y += delta * breathing.ring_spin() * dir
		return
	_pulse += delta
	var spin_boost := 1.0 + _summon_t * 14.0 if _summoning and not Accessibility.reduced else 1.0
	for i in range(_rings.size()):
		var dir := 1.0 if i % 2 == 0 else -1.0
		if not Accessibility.reduced:_rings[i].rotation.y += delta * 0.12 * dir * _intensity * spin_boost
	if _core_material != null and not _summoning:
		var f := fraction()
		var beat := 0.5 if Accessibility.reduced else 0.5 + 0.5 * sin(_pulse * (1.4 + f * 3.0))
		_core_material.emission_energy_multiplier = (0.25 + f * 2.4) * (0.75 + 0.25 * beat)

# --- construction -----------------------------------------------------------------------

func _build() -> void:
	# The hole: a deep dark well, several stacked rings so it reads as having depth rather
	# than being a black disc painted on the ground.
	var depth := 3.2
	for i in range(5):
		var t := float(i) / 4.0
		var r := pit_radius * (1.0 - t * 0.45)
		var shade := Palette.RITUAL_DEEP.lerp(Color(0.10, 0.05, 0.06), 1.0 - t)
		var ring := Stylized.cylinder(r, r * 0.92, depth / 5.0, shade)
		Stylized.place(self, ring, Vector3(0, -0.25 - t * (depth / 5.0), 0))
		if i==0:ring.material_override=_stonework.cap_material()

	# The glowing core at the bottom.
	_core = Stylized.cylinder(pit_radius * 0.55, pit_radius * 0.55, 0.05, Palette.RITUAL_WARM)
	# Pulsed every frame, so it cannot be shared.
	_core_material = Stylized.unique_emissive(Palette.RITUAL_WARM, 0.3)
	_core.material_override = _core_material
	Stylized.place(self, _core, Vector3(0, -depth * 0.75, 0))

	# Rim stones.
	for i in range(14):
		var a := TAU * float(i) / 14.0
		var stone := _stonework.rim_stone(
			Vector3(_rng.randf_range(0.30, 0.48), _rng.randf_range(0.34, 0.60), _rng.randf_range(0.30, 0.48)),i)
		Stylized.place(self, stone,
			Vector3(cos(a) * (pit_radius + 0.38), 0.12, sin(a) * (pit_radius + 0.38)),
			Vector3.ONE, Vector3(0, a + _rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.12, 0.12)))

	# Concentric rings, counter-rotating.
	for i in range(3):
		var rr := pit_radius + 1.25 + float(i) * 1.15
		var ring_mesh:=MeshInstance3D.new()
		ring_mesh.name="WornRitualArc%d"%i
		ring_mesh.mesh=_stonework.arc_mesh(rr,i)
		ring_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Each ring brightens independently with ritual progress.
		var rmat := Stylized.unique_emissive(Color("6c4a3b"), 1.0)
		rmat.cull_mode=BaseMaterial3D.CULL_DISABLED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color.a = _ring_alpha(i)
		ring_mesh.material_override = rmat
		Stylized.place(self, ring_mesh, Vector3(0, 0.03 + float(i) * 0.01, 0), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
		_rings.append(ring_mesh)

	# Rune marks that light up as the ritual fills.
	for i in range(12):
		var a2 := TAU * float(i) / 12.0 + 0.16
		var r2 := pit_radius + 3.7
		var rune := Stylized.box(Vector3(0.16, 0.02, 0.70), Palette.RITUAL_RUNE)
		# Runes light in groups as energy rises, so each needs its own material.
		var rune_mat := Stylized.unique_emissive(Color("695347"), 0.15)
		rune_mat.albedo_texture=Stonework.GRAIN
		rune_mat.uv1_triplanar=true
		rune_mat.uv1_world_triplanar=true
		rune_mat.uv1_scale=Vector3(1.7,1.7,1.7)
		rune_mat.roughness=.92
		rune.material_override = rune_mat
		_rune_materials.append(rune_mat)
		Stylized.place(self, rune, Vector3(cos(a2) * r2, 0.04, sin(a2) * r2), Vector3.ONE, Vector3(0, -a2, 0))
		_runes.append(rune)

	# Warm key light rising out of the hole.
	_pit_light = OmniLight3D.new()
	_pit_light.light_color = Palette.RITUAL_WARM
	# Raised alongside the scene's new ambient and fill so the pit keeps its lead as the
	# brightest object on screen — point 7 of the readability pass.
	_pit_light.light_energy = 7.5
	_pit_light.omni_range = 19.0
	_pit_light.shadow_enabled = true
	_pit_light.light_cull_mask = 0xFFFFF & ~GreatOneModel.FUR_LAYER
	# The forest and the zones around the clearing do not cast this light's shadow: each
	# would be drawn into all six faces of its cube map, for shadows falling outward into
	# the dark beyond the clearing. The clearing's own stones, the cats, the player and
	# the god still cast it.
	_pit_light.shadow_caster_mask = 0xFFFFFFFF & ~WorldBuilder.DECOR_LAYER
	add_child(_pit_light)
	_pit_light.position = Vector3(0, 1.0, 0)

	_fur_light = OmniLight3D.new()
	_fur_light.name = "PitFurLight"
	_fur_light.light_cull_mask = GreatOneModel.FUR_LAYER
	_fur_light.shadow_enabled = false
	add_child(_fur_light)
	# Below the core, so the boss never comes within a couple of metres of it — not even
	# lying across the rim; at the core itself a body fallen beside the pit still clipped
	# 7 % of the fur.
	_fur_light.position = Vector3(0, -depth * 1.4, 0)
	_sync_fur_light()

	_embers = _make_particles(Color("784938"), 12, 3.0, pit_radius * 0.72, 0.68, 0.10)
	add_child(_embers)
	_embers.position = Vector3(0, 0.3, 0)
	_sync_hunt_embers()

	# The column only runs when the ritual is full.
	_column = _make_particles(Palette.RITUAL_CHARGED, 160, 2.2, pit_radius * 0.5, 9.0, 1.2)
	add_child(_column)
	_column.position = Vector3(0, 0.4, 0)
	_column.emitting = false

	# Wide ring of motes that rush inward during the summon.
	_inrush = _make_particles(Palette.MAGIC_VIOLET, 140, 1.6, 9.0, 1.2, 0.6)
	var ipm := _inrush.process_material as ParticleProcessMaterial
	ipm.radial_accel_min = -14.0
	ipm.radial_accel_max = -22.0
	ipm.spread = 6.0
	add_child(_inrush)
	_inrush.position = Vector3(0, 0.6, 0)
	_inrush.emitting = false

func _make_particles(colour: Color, amount: int, life: float, radius: float,
		speed: float, gravity_up: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 18.0
	mat.initial_velocity_min = speed * 0.35
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, gravity_up, 0)
	mat.scale_min = 0.03
	mat.scale_max = 0.10
	mat.color = colour
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = radius
	p.process_material = mat
	var mesh := SphereMesh.new()
	mesh.radius = 0.05
	mesh.height = 0.1
	mesh.radial_segments = 6
	mesh.rings = 4
	p.draw_pass_1 = mesh
	p.material_override = Stylized.emissive(colour, 3.0)
	p.amount = amount
	p.lifetime = life
	return p

## Stylized, bloodless: a meow, a jolt, and the cat is gone. The light — the ring, the
## pillar, the motes falling into the hole, the flash — is RitualPresentation's, started by
## Events.cat_sacrificed once the offering is in (Stage D5-B; before, a new ring, particle
## system and light were made for every offering).
func _sacrifice_effect(_at: Vector3) -> void:
	AudioManager.play_environment("cat_meow")
	Events.camera_shake.emit(0.30)
	Events.hit_stop.emit(Balance.HIT_STOP_SMALL_MS)
