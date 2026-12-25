extends Node3D
## An estimated offering path, never a throw controller. Read the actual held
## cat, current hand anchor and facing; illustrate the same nominal ballistic
## step without moving a cat, changing an input, querying obstacle blockers, or
## promising a score. Retained world-space dots, no mesh/material/node per tick.

const DOT_POOL := 14
const MAX_STEPS := 256
const DOT_SPACING := 0.60
const DOT_SIZE := 0.17
const RIM_INSET := 0.12
const AIRBORNE_MARGIN := 0.08
# Manual pit scoring checks absolute world y <= 1.6 while still THROWN.
const SAFE_HEIGHT := 1.6 - 0.05

var state: StringName = &"hidden"
var launch_origin := Vector3.ZERO
var launch_direction := Vector3.FORWARD
var throw_multiplier := 1.0
var nominal_step := 0.0
var nominal_reach := 0.0
## Valid prefix of the reused nominal-step buffer. The last sample is an
## estimated landing (neutral) or a conservative opportunity (amber).
var samples := PackedVector3Array()
var sample_count := 0
var opportunity_index := -1
var dots: Array[MeshInstance3D] = []
var dot_samples := PackedInt32Array()
var dot_count := 0

var _pit: Node3D
var _slate: StandardMaterial3D
var _amber: StandardMaterial3D
var _bone: StandardMaterial3D
var _published_state: StringName = &""
var _blocked_cat_id := -1

func _ready() -> void:
	samples.resize(MAX_STEPS + 1)
	dot_samples.resize(DOT_POOL)
	var geometry := SphereMesh.new()
	geometry.radius = 0.5
	geometry.height = 1.0
	geometry.radial_segments = 8
	geometry.rings = 4
	_slate = _ink(Color("959eaf"))
	_amber = _ink(Color("f0c27b"))
	_bone = _ink(Color("fff0cc"))
	for i in DOT_POOL:
		var dot := MeshInstance3D.new()
		dot.name = "OfferingDot%d" % i
		dot.mesh = geometry
		dot.material_override = _slate
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.top_level = true
		dot.visible = false
		add_child(dot)
		dots.append(dot)

## Called after the actor's real physics/facing update, and by the existing
## carry, control, phase and pause observers. The ordinary no-carry path is cheap.
func refresh(player: Node3D) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree() or player.is_queued_for_deletion():
		clear()
		return
	var cat: Variant = player._carried_cat
	if not is_instance_valid(cat) or not cat.is_inside_tree() or cat.is_queued_for_deletion() \
			or not cat.has_method("is_carried") or not cat.is_carried() or cat.get_parent() != player.carry_anchor:
		_blocked_cat_id = -1
		clear()
		return
	if cat.get_instance_id() == _blocked_cat_id:
		clear()
		return
	_blocked_cat_id = -1
	if player._level_state != "HUNT" or not player.control_enabled or not player.health.is_alive() \
			or player._manual_aim_paused():
		clear()
		return
	if not is_instance_valid(_pit) or not _pit.is_inside_tree() or _pit.is_queued_for_deletion() \
			or not _pit.is_in_group("ritual_pit"):
		_pit = get_tree().get_first_node_in_group("ritual_pit") as Node3D
	if not is_instance_valid(_pit) or _pit.is_queued_for_deletion() or not _pit.has_method("is_accepting") \
			or not _pit.is_accepting() or not ("pit_radius" in _pit):
		clear()
		return
	var definition := cat.get("definition") as CatDefinition
	if definition == null:
		clear()
		return
	var origin: Vector3 = player.carry_anchor.global_transform.origin
	var direction: Vector3 = -player.model_root.global_transform.basis.z
	direction.y = 0.0
	var multiplier := definition.throw_multiplier
	var radius := float(_pit.get("pit_radius"))
	var pit_at := _pit.global_position
	if not origin.is_finite() or origin.y < 0.0 or not direction.is_finite() \
			or direction.length_squared() <= 0.000001 or not pit_at.is_finite() \
			or not is_finite(multiplier) or multiplier <= 0.0 or not is_finite(radius) or radius <= 0.0:
		clear()
		return

	launch_origin = origin
	launch_direction = direction.normalized()
	throw_multiplier = multiplier
	nominal_step = 1.0 / maxf(1.0, Engine.physics_ticks_per_second)
	var speed := Balance.THROW_SPEED * throw_multiplier
	# Semi-implicit Euler at a fixed h exactly gives y(t) = y_continuous(t)
	# - gravity*h*t/2 at sample times. Bound the calculation even in dev scenes.
	var up_eff := Balance.THROW_ARC_UP - 0.5 * Balance.THROW_GRAVITY * nominal_step
	var landing_time := (up_eff + sqrt(up_eff * up_eff + 2.0 * Balance.THROW_GRAVITY * origin.y)) / Balance.THROW_GRAVITY
	if not is_finite(landing_time) or landing_time / nominal_step > MAX_STEPS or not is_finite(speed):
		clear()
		return
	var landing_step := maxi(1, ceili(landing_time / nominal_step))
	nominal_reach = speed * float(landing_step) * nominal_step
	if not is_finite(nominal_reach):
		clear()
		return
	var distance := Vector2(pit_at.x - origin.x, pit_at.z - origin.z).length()
	# Beyond even the continuous flight's maximum airborne range, turning
	# cannot help. Say move closer, not adjust aim. The existing far compass
	# remains responsible for pointing the player home.
	var continuous_time := (Balance.THROW_ARC_UP + sqrt(Balance.THROW_ARC_UP * Balance.THROW_ARC_UP \
		+ 2.0 * Balance.THROW_GRAVITY * origin.y)) / Balance.THROW_GRAVITY
	if distance > speed * continuous_time + radius:
		_hide_dots()
		sample_count = 0
		opportunity_index = -1
		_set_state(&"distant")
		return
	_predict(speed, pit_at, radius)

func _predict(speed: float, pit_at: Vector3, radius: float) -> void:
	sample_count = 1
	opportunity_index = -1
	samples[0] = launch_origin
	var inner := maxf(0.0, radius - RIM_INSET)
	var prev_safe := _eligible(launch_origin, 0.0, pit_at, inner)
	var reached_end := false
	for i in range(1, MAX_STEPS + 1):
		var time := float(i) * nominal_step
		var point := launch_origin + launch_direction * (speed * time)
		point.y = _continuous_height(time) - 0.5 * Balance.THROW_GRAVITY * nominal_step * time
		sample_count = i + 1
		if point.y <= 0.0:
			# The real cat changes to FLEE on this tick, before it can score as
			# THROWN at y=0. This neutral endpoint is only a nominal landing.
			point.y = 0.0
			samples[i] = point
			reached_end = true
			break
		samples[i] = point
		var safe := _eligible(point, time, pit_at, inner)
		# A full nominal-step window, not a single lucky boundary sample.
		# Horizontal distance along a line is convex; both endpoints inset
		# means the interval is inset. Check the continuous vertical apex too.
		if safe and prev_safe and _interval_height_safe(time - nominal_step, time):
			opportunity_index = i
			reached_end = true
			break
		prev_safe = safe
	if not reached_end:
		clear()
		return
	var aligned := opportunity_index >= 0
	_show_dots(speed, aligned)
	_set_state(&"lined_up" if aligned else &"adjust")

func _continuous_height(time: float) -> float:
	return launch_origin.y + Balance.THROW_ARC_UP * time - 0.5 * Balance.THROW_GRAVITY * time * time

func _eligible(point: Vector3, time: float, pit_at: Vector3, inner: float) -> bool:
	# With smaller hit-stop steps the continuous arc is an upper height bound;
	# the nominal discrete arc supplies the lower airborne margin. Neither a
	# high pass over the rim nor a grounded cat is a conservative opportunity.
	return inner > 0.0 and point.y > AIRBORNE_MARGIN and _continuous_height(time) <= SAFE_HEIGHT \
		and Vector2(point.x - pit_at.x, point.z - pit_at.z).length_squared() <= inner * inner

func _interval_height_safe(from_time: float, to_time: float) -> bool:
	var apex := Balance.THROW_ARC_UP / Balance.THROW_GRAVITY
	if apex > from_time and apex < to_time:
		return _continuous_height(apex) <= SAFE_HEIGHT
	return true

func _show_dots(speed: float, aligned: bool) -> void:
	var length := speed * float(sample_count - 1) * nominal_step
	# Spread the fixed dots over the actual estimated arc, but don't pile a
	# chain of overlapping spheres into a very short inside-pit opportunity.
	var wanted := 1 if length < 0.25 else ceili(length / DOT_SPACING) + 1
	dot_count = mini(sample_count, clampi(wanted, 1, DOT_POOL))
	for i in DOT_POOL:
		var dot := dots[i]
		if i >= dot_count:
			dot.visible = false
			continue
		var index := sample_count - 1 if dot_count == 1 else roundi(float(i) / float(dot_count - 1) * float(sample_count - 1))
		dot_samples[i] = index
		var point := samples[index]
		if point.y <= 0.0:
			point.y = 0.08 # keep the small neutral last dot out of the floor
		dot.global_position = point
		var last := i == dot_count - 1
		dot.scale = Vector3.ONE * (0.21 if aligned and last else DOT_SIZE)
		var ink := (_bone if last else _amber) if aligned else _slate
		if dot.material_override != ink:
			dot.material_override = ink
		dot.visible = true

func _hide_dots() -> void:
	for i in dot_count:
		dots[i].visible = false
	dot_count = 0

func clear() -> void:
	_hide_dots()
	sample_count = 0
	opportunity_index = -1
	launch_origin = Vector3.ZERO
	launch_direction = Vector3.FORWARD
	throw_multiplier = 1.0
	nominal_step = 0.0
	nominal_reach = 0.0
	_set_state(&"hidden")

## Same-player test resets keep their old gameplay objects; do not resurrect that
## run's old estimation on the next visual tick. New/released holds are normal.
func reset(player: Node3D) -> void:
	var cat: Variant = player._carried_cat
	_blocked_cat_id = cat.get_instance_id() if is_instance_valid(cat) else -1
	_pit = null
	clear()

func _set_state(next: StringName) -> void:
	state = next
	if next != _published_state:
		_published_state = next
		Events.offering_aim_changed.emit(next)

static func _ink(colour: Color) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = colour
	return ink
