extends Node
## A run-local primary-weapon find, deliberately absent from the random upgrade deck.
## The real wave creates eligible actors. Its death can yield one physical relic;
## walking past never silently replaces the player's chosen knife.
const ID := &"ash_katana"
const STREAM := &"loot_ash_katana"
const Model := preload("res://scripts/presentation/ash_katana_mesh.gd")
const Hints := preload("res://scripts/ui/input_hints.gd")
var player: CharacterBody3D
var owned := false
var selected := false
var equipped := false
var offered := false
var drop: Node3D
var caption: Label3D
var rolls := 0

func _ready() -> void:
	Events.enemy_died.connect(_enemy_fell)
	Events.level_state_changed.connect(_phase_changed)
	RunState.run_started.connect(reset)
	Language.changed.connect(_refresh_label)
	Hints.watch_changes(_refresh_label)
	set_physics_process(false)

func reset() -> void:
	_remove_drop()
	owned = false
	selected = false
	equipped = false
	offered = false
	rolls = 0
	if is_instance_valid(player._view): player._view.set_katana_visible(false)

func _exit_tree() -> void:
	if is_instance_valid(drop) and not drop.is_queued_for_deletion(): drop.queue_free()

func _phase_changed(phase: String) -> void:
	if phase != "HUNT": _remove_drop()

static func winning_roll(stream: RandomNumberGenerator) -> bool:
	return stream.randi_range(1, Balance.KATANA_DROP_DENOMINATOR) == 1

func _enemy_fell(raw: Node3D, xp: int) -> void:
	var enemy := raw as Enemy
	if offered or not is_instance_valid(enemy) or enemy.wave_loot_run != RunState.run_number \
			or enemy.loot_checked or not enemy.is_dead() or xp <= 0 or enemy.is_queued_for_deletion() \
			or not RunState.is_ordinary_clearing() or not player._manual_aim_context() or player._level_state != "HUNT":
		return
	enemy.loot_checked = true
	rolls += 1
	# Identity, not death order or a draw from the wave/XP/offer streams.
	if not winning_roll(RunState.make_rng(STREAM,enemy.serial)): return
	offered = true
	drop = Node3D.new()
	drop.name = "AshKatanaRelic"
	get_tree().current_scene.add_child(drop)
	drop.global_position = landing_point(enemy.global_position,player.global_position)
	var mesh := MeshInstance3D.new()
	mesh.mesh = Model.geometry()
	mesh.rotation.z = .34
	mesh.position.y = .32
	drop.add_child(mesh)
	var ring := MeshInstance3D.new()
	var seal := TorusMesh.new()
	seal.inner_radius = .38; seal.outer_radius = .44
	seal.rings = 24; seal.ring_segments = 5
	seal.material = Resources.emissive(Color("c79bb6"),.85)
	ring.mesh = seal
	ring.position.y = .055
	drop.add_child(ring)
	caption = Label3D.new()
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	caption.font_size = 48
	caption.pixel_size = .014
	caption.no_depth_test = true # the prompt is visible only within pickup range and clear reach
	caption.modulate = Color("fff0d9")
	caption.outline_size = 7
	caption.position.y = 1.7
	drop.add_child(caption)
	set_physics_process(true)
	_refresh_label()
	var hud := get_tree().get_first_node_in_group("hud")
	if is_instance_valid(hud): hud.show_announcement("An ash katana fell nearby",2.4)

## A slim/phasing enemy can overlap scenery that the broader pilgrim cannot
## stand on. Prefer its death spot, then the closest clear ring, biased toward
## the pilgrim. No world RNG and never put the one rolled item inside stone.
static func landing_point(death: Vector3, pilgrim: Vector3) -> Vector3:
	var footprint := Scale.px(Balance.PLAYER_RADIUS_PX)+.04
	var centre := World.contain(Vector3(death.x,0,death.z),footprint)
	if World.is_free(centre,footprint): return centre
	var side := Vector3(pilgrim.x-centre.x,0,pilgrim.z-centre.z).normalized()
	if side.is_zero_approx(): side = Vector3.FORWARD
	for ring in range(1,11):
		for step in 16:
			var p := centre + side.rotated(Vector3.UP,TAU*step/16.0)*(.38*ring)
			if World.is_free(p,footprint):return p
	# Exceptionally dense/no walkable ground near a corpse. The living
	# pilgrim is known to have reached their own position; do not void a rare win.
	return Vector3(pilgrim.x,0,pilgrim.z)

func _remove_drop() -> void:
	if is_instance_valid(drop): drop.queue_free()
	drop = null
	caption = null
	set_physics_process(false)

func _can_take() -> bool:
	return is_instance_valid(drop) and not drop.is_queued_for_deletion() and not owned \
		and RunState.is_ordinary_clearing() and player._level_state == "HUNT" and player._manual_aim_context() \
		and not player.is_carrying() and not is_instance_valid(player.catch_target()) \
		and player.global_position.distance_squared_to(drop.global_position) <= Balance.KATANA_TAKE_RADIUS_M ** 2 \
		and World.segment_clear(player.global_position,drop.global_position,.05)

func _physics_process(_dt: float) -> void:
	if not is_instance_valid(caption):return
	caption.visible = _can_take()
	if caption.visible:
		# Normal game zoom made the original metre-scaled hint only a few
		# pixels tall. Preserve a legible 19 logical px (or Large Text setting).
		var cam := get_viewport().get_camera_3d()
		if is_instance_valid(cam):
			var at := caption.global_position
			var pixels := cam.unproject_position(at).distance_to(cam.unproject_position(at+cam.global_basis.y.normalized()))
			if pixels > 1.0: caption.pixel_size = float(Accessibility.type_px(19.0))/(caption.font_size*pixels)

func _refresh_label() -> void:
	if is_instance_valid(caption):
		caption.text = Hints.text("{interact}  Take ash katana")
		caption.visible = _can_take()

func try_take() -> bool:
	if not _can_take() or player._manual_aim_paused(): return false
	owned = true
	_remove_drop()
	choose(true)
	var hud := get_tree().get_first_node_in_group("hud")
	if is_instance_valid(hud): hud.show_toast("Ash katana acquired · Switch blades in Equipment",3.0)
	return true

func choose(want_katana: bool) -> void:
	if not owned: return
	selected = want_katana
	apply_selection()

func apply_selection() -> void:
	# Never change a swing already committed, re-open a window, or shorten its cooldown.
	if equipped == selected or player.is_swinging(): return
	equipped = selected
	player._apply_attack_stats()
	player._view.set_katana_visible(equipped)
