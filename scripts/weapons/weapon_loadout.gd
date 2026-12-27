class_name WeaponLoadout
extends Node3D
## The player's extra weapons, beside the automatic basic attack. Each is created the
## first time its upgrade is taken (Events.upgrade_taken) and told its level after that.
## They fight only while the player can — alive, in control, in the hunt or the boss fight —
## and are put away otherwise (the ritual's set-pieces, DEFEAT, VICTORY).

const WEAPONS := {
	&"orbiting_sigil": "res://scripts/weapons/orbiting_sigil.gd",
	&"spirit_bolt": "res://scripts/weapons/spirit_bolt.gd",
	&"warding_pulse": "res://scripts/weapons/warding_pulse.gd",
	&"grave_seal": "res://scripts/weapons/grave_seal.gd",
	&"oathfang": "res://scripts/weapons/oathfang.gd",
	&"lunar_sickle": "res://scripts/weapons/lunar_sickle.gd",
	&"pilgrim_censer": "res://scripts/weapons/pilgrim_censer.gd",
	&"bell_of_the_vow": "res://scripts/weapons/bell_of_the_vow.gd",
}

const NEW_ARMAMENTS := [&"grave_seal", &"oathfang", &"lunar_sickle", &"pilgrim_censer", &"bell_of_the_vow"]

var player: CharacterBody3D
var level_state: String = ""
var _weapons: Dictionary = {}

func _ready() -> void:
	name = "Weapons"
	Events.upgrade_taken.connect(_on_upgrade_taken)
	Events.level_state_changed.connect(_on_level_state_changed)
	RunState.run_started.connect(_on_run_started)
	# Whatever this run has already taken (a player made mid-run, in tests).
	for id in WEAPONS:
		var level := RunState.upgrades.level_of(id)
		if level > 0:
			_on_upgrade_taken(id, level)

func weapon(id: StringName) -> Node:
	return _weapons.get(id)

## Whether weapons may fight right now.
func armed() -> bool:
	if player == null or not player.control_enabled or not player.health.is_alive():
		return false
	return level_state in ["HUNT", "BOSS_FIGHT", ""]

func _on_upgrade_taken(id: StringName, level: int) -> void:
	if not WEAPONS.has(id) or (id in NEW_ARMAMENTS and RunState.is_slice()):
		return
	if not _weapons.has(id):
		var w: Node = load(WEAPONS[id]).new()
		w.loadout = self
		add_child(w)
		_weapons[id] = w
	_weapons[id].set_level(level)

## The new armaments are strictly RUN/HUNT/BOSS, unlike the legacy fixture-friendly
## armed() contract. A paused choice suspends them, not cancels them.
func new_armaments_armed(ignore_pause: bool = false) -> bool:
	if RunState.is_slice() or not is_instance_valid(player) or not player.is_inside_tree() \
			or player.is_queued_for_deletion() or not armed() or level_state not in ["HUNT", "BOSS_FIGHT"]:
		return false
	return ignore_pause or (is_inside_tree() and not get_tree().paused)

func _on_level_state_changed(state: String) -> void:
	if state != level_state:
		_clear_new_context()
	level_state = state

func context_changed() -> void:
	if not new_armaments_armed(true):
		_clear_new_context()

func _clear_new_context() -> void:
	for id in NEW_ARMAMENTS:
		var w: Node = weapon(id)
		if is_instance_valid(w):
			w.clear_context()

func _on_run_started() -> void:
	# A real reload replaces the player. Also retire the two new run-owned
	# armaments in a same-player reset (e.g. diagnostic/test scene).
	for id in NEW_ARMAMENTS:
		var w: Node = weapon(id)
		if is_instance_valid(w):
			w.clear_context()
			w.set_physics_process(false)
			w.queue_free()
		_weapons.erase(id)

func begin_seal_dash(at: Vector3) -> void:
	var w: Node = weapon(&"grave_seal")
	if is_instance_valid(w):
		w.begin_dash(at)

func seal_tracking() -> bool:
	var w: Node = weapon(&"grave_seal")
	return is_instance_valid(w) and bool(w.tracking)

func observe_seal_dash(from: Vector3, to: Vector3, limit: float, blocked: bool) -> void:
	var w: Node = weapon(&"grave_seal")
	if is_instance_valid(w):
		w.observe_dash(from, to, limit, blocked)

func end_seal_dash() -> void:
	var w: Node = weapon(&"grave_seal")
	if is_instance_valid(w):
		w.end_dash()
