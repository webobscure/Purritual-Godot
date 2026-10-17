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
}

var player: CharacterBody3D
var level_state: String = ""
var _weapons: Dictionary = {}

func _ready() -> void:
	name = "Weapons"
	Events.upgrade_taken.connect(_on_upgrade_taken)
	Events.level_state_changed.connect(func(s: String) -> void: level_state = s)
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
	if not WEAPONS.has(id):
		return
	if not _weapons.has(id):
		var w: Node = load(WEAPONS[id]).new()
		w.loadout = self
		add_child(w)
		_weapons[id] = w
	_weapons[id].set_level(level)
