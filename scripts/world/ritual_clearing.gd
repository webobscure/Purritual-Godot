extends Node3D
## Wires the slice together and owns nothing else.
##
## The level's sequencing lives in LevelFlow, scoring in RitualPit, population in
## CatSpawner. This script only creates them, hands them to each other once, and fades in.

# Resolve locally: Project Manager Run can reuse a pre-update class cache.
const PilgrimJournal := preload("res://scripts/world/pilgrim_map_state.gd")
const PLAYER := preload("res://scenes/entities/player.tscn")

@export var arena_radius: float = 14.0

@onready var camera_rig: Node3D = $CameraRig
@onready var arena: Node3D = $Arena
@onready var pit: Node3D = $RitualPit
@onready var spawner: Node3D = $CatSpawner
@onready var flow: Node = $LevelFlow
@onready var debug_overlay: CanvasLayer = $DebugOverlay
@onready var fade: ColorRect = $Fade/Rect

var player: Node3D
## Enemies in and out of the world, and the waves that decide when (RUN's hunt only).
var enemy_spawner: EnemySpawner
var waves: WaveDirector
## Experience on the ground, and the level-up choice (Stage C1).
var xp_field: XpField
var level_up: LevelUpScreen
## What the Ritual Blessings do in the world (Stage D1).
var blessing_effects: BlessingEffects
## The Ritual Blessing choice, and the one rule it and the level-up share (Stage D1).
var blessing_screen: BlessingScreen
var modals: ModalDirector
var leash: SpectralLeash
var harmony: RitualHarmonyController
var _moon_energy: float = 0.7
var _fill_energy: float = 0.34
var _ambient_energy: float = 0.55
var _dim_requested := 1.0

# The rig is loaded on the first real cat birth. Keep only the resource,
# never a hidden cat/node or an AI/serial, and prepare it during an actual
# unpaused INTRO frame rather than the HUNT spawn tick.
var _intro_cat_scene: PackedScene
var _intro_asset_attempted := false

## A run is this scene: fresh stats and mode every time it starts, R-restart included.
## In _enter_tree, which runs before any child is ready, so the pit, the spawner and the
## player all see this run's mode from their first frame.
func _enter_tree() -> void:
	RunState.begin_clearing(scene_file_path)

func _ready() -> void:
	randomize()
	_moon_energy = ($Lighting/Moonlight as DirectionalLight3D).light_energy
	_fill_energy = ($Lighting/Fill as DirectionalLight3D).light_energy
	_ambient_energy = ($WorldEnvironment as WorldEnvironment).environment.ambient_light_energy
	arena.arena_radius = arena_radius

	player = PLAYER.instantiate()
	add_child(player)
	player.global_position = Vector3(0, 0, 7.5)

	enemy_spawner = EnemySpawner.new()
	enemy_spawner.name = "EnemySpawner"
	add_child(enemy_spawner)
	waves = WaveDirector.new()
	waves.name = "WaveDirector"
	add_child(waves)
	waves.bind(enemy_spawner, pit)
	xp_field = XpField.new()
	xp_field.name = "XpField"
	add_child(xp_field)
	add_child(EnemyProjectiles.new())
	var threats := CatThreats.new()
	threats.name = "CatThreats"
	add_child(threats)
	var intents := preload("res://scripts/presentation/enemy_intent_marks.gd").new()
	intents.name = "EnemyIntentMarks"
	add_child(intents)
	intents.bind(player)
	level_up = LevelUpScreen.new()
	level_up.name = "LevelUpScreen"
	add_child(level_up)
	blessing_effects = BlessingEffects.new()
	blessing_effects.name = "BlessingEffects"
	add_child(blessing_effects)
	blessing_screen = BlessingScreen.new()
	blessing_screen.name = "BlessingScreen"
	add_child(blessing_screen)
	# SceneTree sets current_scene after the new root enters; use the ordinary-run
	# predicate then, never a singleton carrying discovery into a replay or yard.
	_bind_pilgrim_map.call_deferred()
	var pause_menu := PauseMenu.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	# Last, so on each tick it sees what the pit and the fight did on that tick.
	modals = ModalDirector.new()
	modals.name = "ModalDirector"
	add_child(modals)
	modals.bind(level_up, blessing_screen)
	if not RunState.is_slice():
		leash = SpectralLeash.new()
		leash.name = "SpectralLeash"
		add_child(leash)
		leash.bind(player, pit, modals)
		var leash_hud := SpectralLeashHud.new()
		leash_hud.controller = leash
		$HUD.add_child(leash_hud)
		harmony = RitualHarmonyController.new()
		harmony.name = "RitualHarmony"
		add_child(harmony)
		harmony.bind(player, pit, modals)
		$HUD.add_harmony(harmony)

	camera_rig.bind_pit(pit)
	camera_rig.set_target(player)
	flow.bind(pit, spawner, player)
	var ambience:=preload("res://scripts/presentation/district_ambience.gd").new()
	ambience.name="DistrictAmbience"
	add_child(ambience)
	ambience.bind(player,flow)
	debug_overlay.bind(flow, pit)

	Events.boss_defeated.connect(_on_victory)
	ViewModes.lighting_changed.connect(_set_lighting)
	Events.world_dim.connect(_apply_world_dim)
	Accessibility.changed.connect(func() -> void: _apply_world_dim(_dim_requested))
	Accessibility.graphics_changed.connect(_sync_graphics_shadow)
	_sync_graphics_shadow()
	ViewModes.simplified_changed.connect(_set_simplified)
	# Bind after the scene-local discovery journal and its page are ready.
	_mount_waypoint.call_deferred(pause_menu)

	# Intro fade-in.
	fade.color = Color(0, 0, 0, 1)
	var tween := create_tween()
	tween.tween_property(fade, "color:a", 0.0, Balance.INTRO_MS / 1000.0)

	var guide := FirstRunGuide.new()
	guide.name = "FirstRunGuide"
	add_child(guide)

func _process(_delta: float) -> void:
	# Pausable node, explicit defense for guide/pause and test scenes.
	if get_tree().paused:
		return
	if not RunState.is_ordinary_clearing() or flow.state_name() != "INTRO":
		set_process(false)
		return
	_intro_asset_attempted=true
	var info := CatVisualModel.info(CatVisualModel.CAT_VISUAL_MODEL)
	var path: String = info.get("glb", "")
	if not path.is_empty() and ResourceLoader.exists(path, "PackedScene"):
		_intro_cat_scene=ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_REUSE) as PackedScene
	set_process(false)

func _bind_pilgrim_map() -> void:
	if get_tree().current_scene != self or not RunState.is_ordinary_clearing(): return
	var journal := PilgrimJournal.new()
	journal.name = "PilgrimMapState"
	add_child(journal)
	journal.bind(World.layout, player, pit)

## Dims everything except the pit, so the summon can make the pit the only light source.
func _apply_world_dim(factor: float) -> void:
	_dim_requested = factor
	if not ViewModes.lighting:
		return
	factor = lerpf(1.0, factor, Accessibility.flash_gain())
	var moon := $Lighting/Moonlight as DirectionalLight3D
	moon.light_energy = _moon_energy * factor
	var fill := $Lighting/Fill as DirectionalLight3D
	fill.light_energy = _fill_energy * factor
	var env := ($WorldEnvironment as WorldEnvironment).environment
	env.ambient_light_energy = _ambient_energy * factor

## Only the authored shadow pass, never the light, its energy or hazard cues.
func _sync_graphics_shadow()->void:
	($Lighting/Moonlight as DirectionalLight3D).shadow_enabled=Accessibility.graphics_enabled(&"graphics_shadows")

## Lighting off falls back to flat ambient, so shapes can be judged without the mood.
func _set_lighting(on: bool) -> void:
	var lighting := $Lighting as Node3D
	lighting.visible = on
	var env := ($WorldEnvironment as WorldEnvironment).environment
	env.ambient_light_energy = 0.55 if on else 2.2
	env.fog_enabled = on
	env.glow_enabled = on

## Simplified presentation strips decoration and effects in one keypress, so the
## gameplay-critical shapes can be compared against the dressed scene.
func _set_simplified(on: bool) -> void:
	ViewModes.props = not on
	ViewModes.props_changed.emit(not on)
	ViewModes.particles = not on
	ViewModes.particles_changed.emit(not on)

# --- victory ------------------------------------------------------------------------------
#
# The punchline, staged in about five seconds with the pieces that already exist: the
# camera rig's showcase, the HUD's banner, the cat scene. No cutscene system — a tween.
#
#   0.00  the god starts to fall; the camera holds it, pulled back, the whole way down
#         "THE RITUAL IS COMPLETE."                                        beat "fall"
#   0.98  it hits the ground: a very light shake through camera_shake
#   1.90  the fall has settled; a spot for the kitten is chosen clear of the body and the
#         player; the camera moves in on the edge of the pit where it will come up
#   2.30  the kitten starts to come up out of the pit         "YOU HAVE SUMMONED..."
#   2.90  out; hops over the rim, the camera following, and lands turned three-quarters
#         to the camera
#         (the pit's arcs fade for the close-up and come back after it)
#   3.20  meow                                                  "A CAT."    beat "kitten"
#   4.50  the close-up lets go; the player gets control back; the kitten is a cat again
#   5.30  the camera is back on the player          "VERTICAL SLICE COMPLETE / R"
#
# Gameplay is not involved: the boss, its collider and the defeat clip are untouched, and
# restart (R) is the debug overlay's at every moment.

const CAT_SCENE := preload("res://scenes/entities/cat.tscn")
## Hips hit the ground at 0.98 s of the 1.8 s collapse (tools/build_great_one.py,
## DEFEAT_CURVES), so the contact scales with BOSS_DEFEAT_COLLAPSE_MS.
const VICTORY_CONTACT_SHARE := 0.98 / 1.8
const VICTORY_CONTACT_SHAKE := 0.35       # the summon's landing is 1.3; this is a bump
const VICTORY_FALL_HOLD_S := 1.9          # the 1.8 s collapse and a beat of stillness
const VICTORY_FALL_FOCUS_HEIGHT := 1.6    # middle of the falling body, not its feet
const VICTORY_PAN_LEAD_S := 0.4           # the camera is most of the way there first
const VICTORY_RISE_S := 0.6
const VICTORY_HOP_S := 0.35
const VICTORY_HOP_HEIGHT := 0.65          # clears the rim stones
const VICTORY_CLOSEUP_S := 1.3
const VICTORY_RETURN_S := 0.8
## Chosen on real Godot frames (1600x900): the planned 0.8 at 6 m gave a 35 px kitten,
## seen from above as a head and nothing else. At 0.9 and 3 m, turned three-quarters to
## the camera, it stands ~75 px tall with its face, ears, body and tail all reading.
## (At 0.62 from the fight's framing it was ~10 px.)
const KITTEN_SCALE := 0.9
const KITTEN_CLOSEUP_BOOM_M := 3.0
const KITTEN_TURN := 0.7                  # rad off facing the camera: face AND silhouette
const KITTEN_FOCUS_HEIGHT := 0.22
## The banner sits at the middle of the screen; the shot is aimed this far in front of the
## kitten so the kitten stands above it, in the upper third, rather than under "A CAT."
const KITTEN_FRAME_LEAD := 0.65
const ARC_FADE := 0.05
const ARC_FADE_S := 0.4
const KITTEN_RISE_DEPTH := 0.9
const KITTEN_RISE_AT := 0.8               # of the pit's radius: inside, by the edge
## Beyond the rim stones and the first arc's circle (radius pit + 1.25): one arc fewer
## sweeps over it, and the pit light (energy 56 after the summon) is far enough off not
## to blow out the side it lights — at pit + 0.9 that side clipped 45 %.
const KITTEN_LAND_OUT := 1.4
const KITTEN_CLEARANCE := 0.35            # its own body and hop, beyond the god's skin
## The player is not to stand in front of the close-up camera: a 1.8 m figure a metre from
## the lens fills a third of the frame.
const PLAYER_LENS_CLEARANCE := 1.7

var _victory_started: bool = false
var _kitten: Node3D
var _kitten_layers := {}
const Unbinding := preload("res://scripts/presentation/unbinding/unbinding.gd")
const FreedGuardian := preload("res://scripts/presentation/unbinding/freed_guardian.gd")

## Only the genuine runtime clearing, actual actor and frozen victory snapshot can open
## this presentation. Practice, dev shortcuts, staged overrides and reported deaths
## of a still-living actor never opt in. Legacy slice staging remains untouched.
func _unbinding_eligible(boss: Node3D) -> bool:
	var result = flow.terminal_snapshot()
	return get_tree().current_scene == self and RunState.is_ordinary_clearing() and not flow.boss_roster_trial \
		and result != null and result.outcome == &"VICTORY" and result.run_seed == RunState.run_seed \
		and result.run_mode == RunState.Mode.RUN and result.boss_id == flow.selected_boss_id() \
		and Unbinding.Sheet.has(result.boss_id) and is_instance_valid(boss) and is_ancestor_of(boss) \
		and boss.has_node("Health") and not boss.get_node("Health").is_alive() and _boss_model(boss) != null

func _stage_unbinding(boss: Node3D) -> void:
	var result = flow.terminal_snapshot()
	_retire_unbound_collision(boss)
	var film := Unbinding.new()
	film.name = "UnbindingEpilogue"
	_prepare_unbinding_kitten(result.boss_id, boss)
	film.configure(result.boss_id, self, _boss_model(boss), _kitten)
	film.unveiled.connect(func() -> void: Events.victory_beat.emit("summoned"), CONNECT_ONE_SHOT)
	film.restored.connect(func() -> void: Events.victory_beat.emit("kitten"), CONNECT_ONE_SHOT)
	film.finished.connect(_return_from_unbinding.bind(boss), CONNECT_ONE_SHOT)
	add_child(film)

## The actual Health has already irreversibly entered the ordinary
## victory. The giant's empty body may no longer collide or tick its AI;
## its original visual child continues to animate until it is adopted.
func _retire_unbound_collision(boss:Node3D)->void:
	assert(_unbinding_eligible(boss))
	boss.set_physics_process(false)
	if boss is CharacterBody3D:
		boss.velocity=Vector3.ZERO
		boss.collision_layer=0;boss.collision_mask=0
	for area in boss.find_children("*","Area3D",true,false):
		area.monitoring=false;area.monitorable=false
		area.collision_layer=0;area.collision_mask=0
	for shape in boss.find_children("*","CollisionShape3D",true,false):shape.set_deferred("disabled",true)

func _prepare_unbinding_kitten(id: StringName, boss: Node3D) -> void:
	# Create the sole normal gameplay proxy as before. Its ordinary picture
	# stays invisible forever; the exact victorious BossModel is adopted
	# once, without respawning any visual animal or changing cat authority.
	var at: Vector3 = unbinding_land(boss.global_position)
	_kitten = CAT_SCENE.instantiate()
	_kitten.hide()
	add_child(_kitten)
	_kitten.set_physics_process(false)
	_kitten.global_position = at
	_kitten.scale = Vector3.ONE * KITTEN_SCALE
	_kitten.model_root.rotation.y = _boss_model(boss).global_rotation.y
	var presentation: Node = _kitten.model_root.get_node("Presentation")
	presentation.hide()
	var survivor := FreedGuardian.new()
	survivor.name = "FreedGuardian"
	survivor.configure(id,_kitten)
	_kitten.model_root.add_child(survivor)
	pit.fade_arcs(ARC_FADE, ARC_FADE_S)

## The freed same-world cat stays exactly where the curse is lifted unless
## a registered obstruction or the player's body makes that unsafe. Choose
## the nearest free, lens-clear point, well within a giant cat's footprint.
## Only the new presentation calls this; legacy trial kitten_spot is intact.
func unbinding_land(wanted: Vector3) -> Vector3:
	wanted.y = 0.
	var radius := maxf(.32, Balance.cat_radius() * KITTEN_SCALE) + .04
	var best := wanted
	var best_cost := INF
	var player_at := player.global_position
	for ring in 9:
		for step in (1 if ring==0 else 16):
			var a := TAU*float(step)/16.
			var p := wanted+Vector3(cos(a),0.,sin(a))*(.30*ring)
			# The ring of raised rim stones is decorative, so World.is_free
			# alone could place the rescued animal inside a stone.
			var pit_distance := Vector2(p.x-pit.global_position.x,p.z-pit.global_position.z).length()
			if absf(pit_distance-(pit.pit_radius+.38)) < radius+.39:continue
			if not World.is_free(p,radius):continue
			var separation := Vector2(p.x-player_at.x,p.z-player_at.z).length()
			if separation < radius+.44:continue
			var face := p+Vector3.UP*.28
			var camera: Vector3 = camera_rig.camera_position_for(face,Unbinding.KITTY_BOOM)
			var lens := _segment_distance(camera,face,player_at+Vector3.UP*.9)
			var cost := p.distance_to(wanted) + 2.6*maxf(0.,.76-lens)
			if cost<best_cost:best_cost=cost;best=p
		if best_cost < float(ring+1)*.30:break
	if is_finite(best_cost):return best
	# Defend against an externally configured crowded scene. The tested
	# ordinary clearing always has a near point; its legacy safe spot is
	# preferable to creating a living cat inside a solid obstacle.
	return kitten_spot().land

func _return_from_unbinding(_boss: Node3D) -> void:
	var survivor:Node3D = _kitten.model_root.get_node("FreedGuardian")
	assert(survivor.adopted and is_instance_valid(survivor.guardian))
	# The exact same visible model is now a child of the moving cat proxy.
	# No visibility switch to CatPresentation and no corpse remains visible.
	_kitten.show()
	_kitten.set_physics_process(true)
	camera_rig.release(Accessibility.reduced)
	pit.fade_arcs(1.0, VICTORY_RETURN_S)
	Events.victory_beat.emit("release")
	Events.victory_beat.emit("end")


func _on_victory() -> void:
	# The god can still be struck down after the player has fallen (nothing stops its HP
	# from reaching zero); a lost run stays lost. LevelFlow, which hears boss_defeated
	# first, only enters VICTORY from the fight.
	if _victory_started or flow.state_name() != "VICTORY":
		return
	_victory_started = true
	var boss: Node3D = flow.boss
	Events.victory_beat.emit("fall")
	if _unbinding_eligible(boss):
		_stage_unbinding.call_deferred(boss)
		return
	if boss != null and is_instance_valid(boss):
		camera_rig.showcase(Vector3(boss.global_position.x, VICTORY_FALL_FOCUS_HEIGHT, boss.global_position.z))
	var contact := Balance.BOSS_DEFEAT_COLLAPSE_MS / 1000.0 * VICTORY_CONTACT_SHARE
	var tween := create_tween()
	tween.tween_interval(contact)
	tween.tween_callback(func() -> void: Events.camera_shake.emit(VICTORY_CONTACT_SHAKE))
	tween.tween_interval(VICTORY_FALL_HOLD_S - contact)
	tween.tween_callback(_reveal_kitten)

## The kitten: the actual punchline. It climbs out of the pit once the god is gone.
func _reveal_kitten() -> void:
	var spot := kitten_spot()
	var rise: Vector3 = spot["rise"]
	var land: Vector3 = spot["land"]
	_kitten = CAT_SCENE.instantiate()
	add_child(_kitten)
	# Held while it is staged: no AI, no movement. Its view animates on its own, so it
	# still breathes and blinks. Ordinary cats are not touched.
	_kitten.set_physics_process(false)
	_kitten.global_position = rise + Vector3.DOWN * KITTEN_RISE_DEPTH
	_kitten.scale = Vector3.ONE * KITTEN_SCALE
	# Lit for the close-up as THE GREAT ONE's pale fur is: the pit light (56 after the
	# summon) reaches it through the pit's softer light from below the core, not the full
	# one a metre above the ground — which clipped up to 99 % of a cream kitten standing
	# across the pit from the camera. Its own layers come back when it is a cat again.
	for v in _kitten.find_children("*", "VisualInstance3D", true, false):
		_kitten_layers[v] = (v as VisualInstance3D).layers
	_set_kitten_layers(func(_v: VisualInstance3D) -> int: return GreatOneModel.FUR_LAYER)
	# The camera never rotates and always looks along -Z, so +Z (yaw PI) faces it.
	_kitten.model_root.rotation.y = PI + KITTEN_TURN
	camera_rig.showcase(kitten_shot_point(rise), KITTEN_CLOSEUP_BOOM_M)
	pit.fade_arcs(ARC_FADE, ARC_FADE_S)

	var tween := create_tween()
	tween.tween_interval(VICTORY_PAN_LEAD_S)
	tween.tween_callback(func() -> void: Events.victory_beat.emit("summoned"))
	tween.tween_property(_kitten, "global_position:y", 0.0, VICTORY_RISE_S) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: camera_rig.showcase(kitten_shot_point(land), KITTEN_CLOSEUP_BOOM_M))
	tween.tween_method(func(u: float) -> void:
		var at := rise.lerp(land, u)
		at.y = sin(u * PI) * VICTORY_HOP_HEIGHT
		_kitten.global_position = at, 0.0, 1.0, VICTORY_HOP_S)
	tween.tween_callback(func() -> void:
		AudioManager.play_kitten(flow.selected_boss_id())
		Events.victory_beat.emit("kitten"))
	tween.tween_interval(VICTORY_CLOSEUP_S)
	tween.tween_callback(func() -> void:
		camera_rig.release()
		pit.fade_arcs(1.0, VICTORY_RETURN_S)
		if is_instance_valid(_kitten):
			_kitten.set_physics_process(true)   # just a cat now
			_set_kitten_layers(func(v: VisualInstance3D) -> int: return _kitten_layers[v])
		Events.victory_beat.emit("release"))
	tween.tween_interval(VICTORY_RETURN_S)
	tween.tween_callback(func() -> void: Events.victory_beat.emit("end"))

## Moves the kitten's meshes between render layers. Done with the kitten hidden: changing
## the layers of a mesh a light is already lighting leaves the renderer's light pairing
## stale (Godot reports "indexing did not unpair geometries from light").
func _set_kitten_layers(layer_for: Callable) -> void:
	var was_visible := _kitten.visible
	_kitten.visible = false
	for v in _kitten_layers:
		if is_instance_valid(v):
			(v as VisualInstance3D).layers = layer_for.call(v)
	_kitten.visible = was_visible

## Where the kitten comes up ("rise", inside the pit by its edge) and where it lands
## ("land", outside the rim). Candidates go round the pit. One is refused if the kitten,
## its hop or the line from either close-up camera to its face would touch the fallen god.
## Of the rest, the camera's side of the pit comes first (within 60 degrees of facing the
## camera): there the pit light — 56 after the summon — falls on the kitten's back, while
## across or beside the pit it lights the side the camera sees, clipping 34-99 % of it.
## Within that, the most frontal spot wins; the player standing by the lens costs a spot
## points but does not rule it out. Public for tests.
func kitten_spot() -> Dictionary:
	var centre := pit.global_position
	centre.y = 0.0
	var r: float = pit.pit_radius
	var spheres: Array[Vector4] = []
	var model := _boss_model(flow.boss)
	if model != null:
		spheres.append_array(model.body_points())
	var player_at := Vector3(INF, INF, INF)
	if player != null and is_instance_valid(player):
		var p := player.global_position
		spheres.append(Vector4(p.x, p.y + 0.9, p.z, 0.9))
		player_at = p + Vector3.UP * 0.9
	var best := {}
	var best_score := -INF
	var fallback := {}
	var fallback_gap := -INF
	for i in 24:
		var a := TAU * float(i) / 24.0
		var dir := Vector3(sin(a), 0.0, cos(a))        # a = 0 points at the camera
		var rise := centre + dir * (r * KITTEN_RISE_AT)
		var land := centre + dir * (r + KITTEN_LAND_OUT)
		var gap := INF
		var blocked := false
		var player_in_lens := false
		# Both shots: on the pit's edge while it comes up, and where it lands.
		for at in [rise, land]:
			var face: Vector3 = at + Vector3.UP * KITTEN_FOCUS_HEIGHT
			var cam: Vector3 = camera_rig.camera_position_for(kitten_shot_point(at), KITTEN_CLOSEUP_BOOM_M)
			for s in spheres:
				if _segment_distance(cam, face, Vector3(s.x, s.y, s.z)) < s.w + 0.15:
					blocked = true
			if _segment_distance(cam, face, player_at) < PLAYER_LENS_CLEARANCE:
				player_in_lens = true
		for s in spheres:
			gap = minf(gap, _flat_segment_distance(rise, land, Vector3(s.x, s.y, s.z)) - s.w)
		var candidate := {"rise": rise, "land": land, "angle": a, "gap": gap}
		if gap > fallback_gap:
			fallback_gap = gap
			fallback = candidate
		if blocked or gap < KITTEN_CLEARANCE:
			continue
		var tier := 0 if cos(a) >= 0.5 else (1 if cos(a) >= 0.0 else 2)
		var score := -10.0 * tier + cos(a) + 0.4 * minf(gap, 3.0) - (1.5 if player_in_lens else 0.0)
		if score > best_score:
			best_score = score
			best = candidate
	return best if not best.is_empty() else fallback

## The point the close-up aims at for a kitten standing at `land`.
func kitten_shot_point(land: Vector3) -> Vector3:
	return land + Vector3(0.0, KITTEN_FOCUS_HEIGHT, KITTEN_FRAME_LEAD)

func _boss_model(boss: Node) -> BossModel:
	if boss == null or not is_instance_valid(boss):
		return null
	var root := boss.get_node_or_null("ModelRoot")
	if root == null:
		return null
	for child in root.get_children():
		if child is BossModel:
			return child
	return null

func _flat_segment_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var p2 := Vector2(p.x, p.z)
	var ab := b2 - a2
	var u := clampf((p2 - a2).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p2.distance_to(a2 + ab * u)

func _segment_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * u)

func _mount_waypoint(pause_menu: Node) -> void:
	if get_tree().current_scene != self or not RunState.is_ordinary_clearing() or not is_instance_valid(pause_menu): return
	var state := get_node_or_null("PilgrimMapState")
	if not state or not pause_menu.has_method("get_map_page"): return
	var page: Control = pause_menu.get_map_page()
	if not page: return
	var row := preload("res://scripts/ui/pilgrim_waypoint.gd").new()
	page.waypoint_host().add_child(row)
	row.bind(state, page)
	$HUD/PitCompass.bind_waypoint(row)
