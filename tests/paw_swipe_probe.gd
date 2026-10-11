extends Node3D
## Headless probe for the prototype's success criteria. Not shipped with the slice —
## it exists so the PawSwipe contract can be checked without a display.

const GREAT_ONE := preload("res://scenes/entities/great_one.tscn")
const PLAYER := preload("res://scenes/entities/player.tscn")

var boss: Node3D
var player: Node3D
var log_lines: Array[String] = []
var hitbox_open_frames: int = 0
var hitbox_open_events: int = 0
var was_open: bool = false
var states_seen: Array[String] = []
var frames: int = 0

func _ready() -> void:
	player = PLAYER.instantiate(); add_child(player)
	player.global_position = Vector3(0, 0, -4.0)
	boss = GREAT_ONE.instantiate(); add_child(boss)
	boss.global_position = Vector3(0, 0, -9.0)
	boss.state_changed.connect(func(s: String) -> void:
		states_seen.append(s)
		log_lines.append("frame %4d  state -> %s" % [frames, s]))
	boss.phase_changed.connect(func(i: int, n: String) -> void:
		log_lines.append("frame %4d  PHASE %d -> %s" % [frames, i + 1, n]))

func _physics_process(_delta: float) -> void:
	frames += 1
	var hb: AttackHitbox = boss.get_node("PawAttackArea")
	if hb.is_open():
		hitbox_open_frames += 1
		if not was_open:
			hitbox_open_events += 1
			log_lines.append("frame %4d  HITBOX OPEN" % frames)
		was_open = true
	elif was_open:
		log_lines.append("frame %4d  HITBOX CLOSED (open for %d frames = %d ms)"
			% [frames, hitbox_open_frames, int(hitbox_open_frames * 1000.0 / 60.0)])
		was_open = false
		hitbox_open_frames = 0

	# Drive the fight: chip the boss so phases advance, then kill it.
	var bh: Health = boss.get_node("Health")
	if frames == 200:
		bh.apply_damage(1500)
	if frames == 330:
		bh.apply_damage(1600)
	if frames == 460:
		bh.apply_damage(5000)   # lethal
	if frames == 520:
		# Defeat must be terminal: this attempt has to be refused.
		log_lines.append("frame %4d  attempting forced transition out of defeat" % frames)
		boss._enter("idle")
		log_lines.append("frame %4d  state after attempt: %s" % [frames, boss.current_state_name()])

	if frames >= 560:
		# Non-zero when any of the three facts is false (Stage D0: the runner trusts exit codes).
		TestExit.quit(get_tree(), 0 if _report() else 1)

func _report() -> bool:
	print("\n===== PAW SWIPE PROBE =====")
	for line in log_lines:
		print(line)
	print("---------------------------")
	print("distinct states seen: ", states_seen)
	print("hitbox open events:   ", hitbox_open_events)
	var ok_cycle: bool = states_seen.has("paw_swipe") and states_seen.has("idle")
	var current: String = boss.current_state_name()
	var ok_defeat: bool = current == "defeat"
	var ok_hitbox: bool = hitbox_open_events >= 1
	print("PawSwipe cycle ran:   ", ok_cycle)
	print("hitbox opened:        ", ok_hitbox)
	print("defeat is terminal:   ", ok_defeat)
	print("===========================")
	return ok_cycle and ok_hitbox and ok_defeat

## How to run this probe:
##   ./run_tests.sh res://tests/probe.tscn
## (Godot --headless --path . --scene res://tests/probe.tscn; project.godot is never edited.)
##
## The large --quit-after is deliberate: headless runs idle frames uncapped while physics
## ticks on a 60 Hz clock, so a small frame budget ends the run after a fraction of a
## second of simulated time and the probe never reaches its assertions.
