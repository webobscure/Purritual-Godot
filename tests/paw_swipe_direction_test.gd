extends Node3D
## PawSwipe direction.
##
## The swipe must land where it is aimed, whichever side of THE GREAT ONE the player is
## on. Until this test existed the hitbox and telegraph stayed on the body's -Z while the
## model turned toward the player, and the only existing check — "the hitbox opened" —
## could not see it.
##
## For each direction a real boss swipes at a target standing 5 m away on that side:
##   - the attack direction locked at wind-up points at the target
##   - the telegraph and the hitbox both point along it, and the model turns to face it
##   - the target, inside the wedge, actually loses health
##   - a control body at the same distance on the OPPOSITE side does not
## A last case moves the target round to the boss's side after the wind-up starts: the
## telegraph and hitbox must stay where they were aimed, the target that left the wedge
## must not be hit, and a stand-in left on the original spot must be.

const BOSS := preload("res://scenes/entities/great_one.tscn")
const HEALTH := preload("res://scripts/combat/health.gd")
const DISTANCE := 5.0        # inside the hitbox's 3.0-7.2 m reach, on its centre line
const TOLERANCE_DEG := 1.0

var CASES := [
	["front", Vector3(0, 0, -1)],
	["behind", Vector3(0, 0, 1)],
	["left", Vector3(-1, 0, 0)],
	["right", Vector3(1, 0, 0)],
	["diagonal front-right", Vector3(1, 0, -1).normalized()],
	["diagonal behind-left", Vector3(-1, 0, 1).normalized()],
]

var checks: int = 0
var failures: int = 0

var _case: int = 0
var _moving_case: bool = false
var _world: Node3D
var _boss: Node
var _target: CharacterBody3D
var _control: CharacterBody3D
var _stand_in: CharacterBody3D
var _frames: int = 0
var _locked_frame: int = -1
var _open_frame: int = -1
var _locked_yaw: float = 0.0
var _locked_telegraph := Vector3.ZERO
var _locked_hitbox := Vector3.ZERO
var _gap: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== PAWSWIPE DIRECTION ===")
	_start(CASES[0][1])

func _start(direction: Vector3) -> void:
	_world = Node3D.new()
	add_child(_world)
	_boss = BOSS.instantiate()
	_world.add_child(_boss)
	_target = _dummy("Target", direction * DISTANCE, true)
	_control = _dummy("Control", -direction * DISTANCE, false)
	_stand_in = null
	_frames = 0
	_locked_frame = -1
	_open_frame = -1

## A body on the player's collision layer with a real Health node. Only the target is
## in the player group, so it is the one the boss aims at.
func _dummy(label: String, at: Vector3, is_player: bool) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = label
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0, 0.85, 0)
	body.add_child(shape)
	var health := Node.new()
	health.name = "Health"
	health.set_script(HEALTH)
	health.set("max_hp", 10)
	body.add_child(health)
	if is_player:
		body.add_to_group("player")
	_world.add_child(body)
	body.global_position = at
	return body

func _physics_process(_delta: float) -> void:
	if _gap > 0:
		_gap -= 1
		if _gap == 0:
			_begin_next()
		return
	if _world == null:
		return
	_frames += 1
	var hitbox: AttackHitbox = _boss.get_node("PawAttackArea")

	if _locked_frame < 0 and _boss.current_state_name() == "paw_swipe":
		_locked_frame = _frames
		_locked_yaw = _boss.attack_yaw
		_locked_telegraph = (_boss.get_node("TelegraphDecal") as Node3D).global_position
		_locked_hitbox = (_boss.get_node("PawAttackArea/CollisionShape3D") as Node3D).global_position
		if _moving_case:
			# Leave a stand-in on the spot the swipe was aimed at, then walk the target
			# round to the boss's side, out of the wedge, during the wind-up.
			_stand_in = _dummy("StandIn", _target.global_position, false)
	if _moving_case and _locked_frame > 0 and _frames == _locked_frame + 5:
		_target.global_position = Vector3(DISTANCE, 0, 0)

	if _open_frame < 0 and hitbox.is_open():
		_open_frame = _frames
	if _open_frame > 0 and _frames == _open_frame + 8:
		if _moving_case:
			_report_moving()
		else:
			_report(CASES[_case][0], CASES[_case][1])
		_world.queue_free()
		_world = null
		_gap = 3          # let the old world leave the tree before the next boss looks
	if _frames > 60 * 10:
		check("a swipe happens within 10 s", false, CASES[_case][0] if not _moving_case else "moving")
		_finish()

func _report(label: String, direction: Vector3) -> void:
	var want := atan2(-direction.x, -direction.z)
	var telegraph_dir := _flat(_locked_telegraph - _boss.global_position)
	var hitbox_dir := _flat(_locked_hitbox - _boss.global_position)
	var model_yaw: float = (_boss._model as Node3D).rotation.y
	var hit_target := _hp(_target) < 10
	var hit_control := _hp(_control) < 10
	check("[%s] locked direction points at the player" % label,
		_deg(angle_difference(_locked_yaw, want)) < TOLERANCE_DEG,
		"locked %.1f deg, want %.1f deg" % [rad_to_deg(_locked_yaw), rad_to_deg(want)])
	check("[%s] telegraph and hitbox point along it, model faces it" % label,
		_deg(telegraph_dir.angle_to(direction)) < TOLERANCE_DEG
		and _deg(hitbox_dir.angle_to(direction)) < TOLERANCE_DEG
		and _deg(angle_difference(model_yaw, _locked_yaw)) < 3.0,
		"telegraph %.1f, hitbox %.1f, model %.1f deg off" % [_deg(telegraph_dir.angle_to(direction)),
			_deg(hitbox_dir.angle_to(direction)), _deg(angle_difference(model_yaw, _locked_yaw))])
	check("[%s] the player in the wedge is hit, the opposite side is not" % label,
		hit_target and not hit_control,
		"player hp %d, opposite hp %d" % [_hp(_target), _hp(_control)])

func _report_moving() -> void:
	var telegraph_now := (_boss.get_node("TelegraphDecal") as Node3D).global_position
	var hitbox_now := (_boss.get_node("PawAttackArea/CollisionShape3D") as Node3D).global_position
	check("[player moves after wind-up] the wedge stays where it was aimed",
		_deg(angle_difference(_boss.attack_yaw, _locked_yaw)) < 0.01
		and telegraph_now.distance_to(_locked_telegraph) < 0.001
		and hitbox_now.distance_to(_locked_hitbox) < 0.001,
		"yaw moved %.3f deg, telegraph moved %.4f m, hitbox moved %.4f m" % [
			_deg(angle_difference(_boss.attack_yaw, _locked_yaw)),
			telegraph_now.distance_to(_locked_telegraph), hitbox_now.distance_to(_locked_hitbox)])
	check("[player moves after wind-up] the player who left is not hit, the spot is",
		_hp(_target) == 10 and _hp(_stand_in) < 10,
		"moved player hp %d, stand-in on the aimed spot hp %d" % [_hp(_target), _hp(_stand_in)])

func _begin_next() -> void:
	if not _moving_case:
		_case += 1
		if _case < CASES.size():
			_start(CASES[_case][1])
			return
		_moving_case = true
		_start(Vector3(0, 0, -1))
		return
	_finish()

func _finish() -> void:
	set_physics_process(false)
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _hp(body: Node) -> int:
	return (body.get_node("Health") as Health).hp

func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized()

func _deg(radians: float) -> float:
	return absf(rad_to_deg(radians))
