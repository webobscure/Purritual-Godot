extends Node
## A scene-owned observer. No autoload or gameplay RNG; nothing is written in previews,
## SLICE, developer mode or ordinary automated tests. PauseMenu reads this same profile.
const Profile := preload("res://scripts/bestiary/profile.gd")
const Catalog := preload("res://scripts/bestiary/catalog.gd")
const Delivery := preload("res://scripts/achievements/delivery_observer.gd")
const MAIN := "res://scenes/world/ritual_clearing.tscn"
const CAT := "res://scenes/entities/cat.tscn"
const ENEMY := "res://scenes/entities/enemy.tscn"
var profile := Profile.new()
var _delivery: Delivery
var _test_session := false
var _trial_launch := false
var _loaded := false
var _until_scan := 0.0
var _hunt_complete := false
var _needs_flush := false
var _run := -1
var _pending_id := -1
var _pending_species := ""
# Scene-local, immutable observation of this run's accepted terminal victory.
# Captured before stamping; a duplicate notification cannot turn a first into a repeat.
var _victory_page := ""
var _repeat_victory := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_run = RunState.run_number
	_trial_launch = OS.get_cmdline_user_args().has("--route-trial")
	Events.cat_captured.connect(_caught)
	Events.cat_sacrificed.connect(_sacrificed)
	Events.offering_made.connect(_offered)
	Events.enemy_died.connect(_defeated)
	Events.level_state_changed.connect(_state)
	Events.boss_defeated.connect(_godfall)
	Events.player_district_crossed.connect(_district_crossed)

## Only the explicitly isolated test driver may opt in headless; never permits the player file.
func use_test_profile(path: String) -> bool:
	if DisplayServer.get_name() != "headless" or _loaded or path != "user://" + path.get_file() \
			or not path.get_file().begins_with("bestiary_test_") or not path.ends_with(".json"):
		return false
	_test_session = true
	profile = Profile.new(path)
	return true

func _genuine() -> bool:
	return not _trial_launch and not DevMode.enabled() and RunState.mode == RunState.Mode.RUN and _run == RunState.run_number \
		and (_test_session or DisplayServer.get_name() != "headless") and get_tree().current_scene == get_parent() \
		and get_parent().scene_file_path == MAIN and not get_parent().is_queued_for_deletion()

func prepare() -> bool:
	if not _genuine(): return false
	if not _loaded:
		profile.load_local()
		_loaded = true
		# Separate device-local simulator, never the default player file in headless.
		var base: String = profile._path if _test_session else ""
		_delivery = Delivery.new(base + ".delivery.json", base + ".sink.json") if _test_session else Delivery.new()
		_delivery.attach(profile, _genuine)
	return true

func _can_record() -> bool:
	return not get_tree().paused and prepare() and not profile.read_only

func _species(n: Node3D, scene: String, prefix: String) -> String:
	if not is_instance_valid(n) or not n.is_inside_tree() or n.is_queued_for_deletion() or n.scene_file_path != scene \
			or not get_parent().is_ancestor_of(n) or n.definition == null: return ""
	return prefix + String(n.definition.id)

func _mark(id: String, flag: int) -> void:
	if profile.stamp(id, flag) and not _needs_flush:
		_needs_flush = true
		_flush.call_deferred()

func _flush() -> void:
	_needs_flush = false
	if not _loaded: return
	var previous := profile.last_error
	var e := profile.flush()
	if e != OK and previous == OK: push_warning("The field bestiary could not be saved: %s." % error_string(e))
	var prior_regions := profile.regions.last_error
	var region_error := profile.flush_v2()
	if region_error != OK and prior_regions == OK: push_warning("Field region visits could not be saved: %s." % error_string(region_error))

func _exit_tree() -> void:
	if _loaded: _flush()
	if _delivery != null: _delivery.detach()

func _process(delta: float) -> void:
	if _delivery != null: _delivery.tick(delta)
	_until_scan -= delta
	if _until_scan > 0.0: return
	_until_scan = 0.35
	if _hunt_complete or not _can_record() or get_parent().flow.state_name() != "HUNT": return
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	for group in ["cats", "enemies"]:
		for n in get_tree().get_nodes_in_group(group):
			if n is Node3D and n.is_visible_in_tree() and camera.is_position_in_frustum(n.global_position + Vector3.UP * 0.5):
				var cat: bool = group == "cats"
				_mark(_species(n, CAT if cat else ENEMY, "cat/" if cat else "enemy/"), Catalog.SEEN)
	_hunt_complete = profile.seen_count(0) + profile.seen_count(1) == profile.catalog.shelves[0].size() + profile.catalog.shelves[1].size()

func _caught(cat: Node3D) -> void:
	if not _can_record() or get_parent().flow.state_name() != "HUNT": return
	var id := _species(cat, CAT, "cat/")
	if not id.is_empty() and cat.state == cat.State.CAPTURED: _mark(id, Catalog.CAUGHT)

func _sacrificed(cat: Node3D, _energy: int) -> void:
	_pending_id = -1
	_pending_species = ""
	if not _can_record() or not _publishing_offering(): return
	var id := _species(cat, CAT, "cat/")
	if not id.is_empty() and cat.state == cat.State.GONE:
		_pending_id = cat.serial if cat.serial >= 0 else cat.get_instance_id()
		_pending_species = id

func _publishing_offering() -> bool:
	return get_parent().flow.state_name() == "HUNT" and get_parent().pit.is_scoring_offering()

func _offered(receipt: Dictionary) -> void:
	var expected := _pending_id
	var species := _pending_species
	_pending_id = -1
	_pending_species = ""
	if expected < 0 or receipt.get("id") != expected or species != "cat/" + String(receipt.get("species", "")): return
	if not _can_record() or not _publishing_offering() or receipt.get("run") != _run or not receipt.get("id") is int \
			or not RunState.ledger.has_offering(receipt.id) or not receipt.get("source") in [&"manual_throw", &"spectral_leash"]: return
	_mark(species, Catalog.OFFERED)

func _defeated(enemy: Node3D, _xp: int) -> void:
	if not _can_record() or get_parent().flow.state_name() != "HUNT": return
	var id := _species(enemy, ENEMY, "enemy/")
	if not id.is_empty() and enemy.state == Enemy.State.DEAD and enemy.health.hp == 0:
		_mark(id, Catalog.DEFEATED)

func _state(state: String) -> void:
	if state == "BOSS_FIGHT" and _can_record():
		_mark(_boss_id(), Catalog.SEEN)

func _boss_id() -> String:
	var boss: Variant = get_parent().flow.boss
	if not is_instance_valid(boss) or not boss is Node or boss.is_queued_for_deletion() or not get_parent().is_ancestor_of(boss): return ""
	# A roster may reuse a packed rig. An explicit but unregistered variant must not
	# silently acquire the legacy rig's identity or grant The Great One's achievement.
	if boss.has_method("boss_id"):
		var id := "boss/" + String(boss.call("boss_id"))
		return id if profile.catalog.pages.has(id) else ""
	return profile.catalog.boss_id(boss.scene_file_path)

func _godfall() -> void:
	# LevelFlow subscribes first; by the time we hear the accepted defeat the state is VICTORY.
	if not _can_record() or get_parent().flow.state_name() != "VICTORY": return
	var id := _boss_id()
	if not id.is_empty() and get_parent().flow.boss.health.hp == 0:
		if _victory_page.is_empty():
			_victory_page = id
			_repeat_victory = profile.guardian_freed(id)
		_mark(id, Catalog.DEFEATED)

func was_freed_before_this_victory(id: String) -> bool:
	return _repeat_victory and id == _victory_page and _run == RunState.run_number

## The Player publishes just after move_and_slide. Check the source, run,
## actual resolved displacement and map ID again before any durable mark.
## A direct teleport or a selected gate is not a recorded region visit.
func _district_crossed(player: CharacterBody3D, origin: Vector3, destination: Vector3, run: int) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree() or player != get_parent().player \
			or run != _run or not _can_record() or get_parent().flow.state_name() != "HUNT" \
			or not player.control_enabled or not player.health.is_alive() or not World.layout.expanded_run:
		return
	if not origin.is_finite() or not destination.is_finite() or not player.global_position.is_equal_approx(destination) \
			or origin.distance_squared_to(destination) <= 0.000001 \
			or player.get_position_delta().distance_squared_to(destination-origin) > 0.000025 \
			or not World.is_inside(destination, Balance.player_radius()):
		return
	var before := World.zone_at(origin)
	var after := World.zone_at(destination)
	if before == after:return
	if profile.mark_region_visited(after) and not _needs_flush:
		_needs_flush=true
		_flush.call_deferred()
