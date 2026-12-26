class_name DaggerSweep
extends MeshInstance3D
## Cosmetic one-shot. Add once; call begin_windup on a committed attack,
## release on actual hitbox activation, and cancel on interruption. Both LMB
## and auto share this route. Never attach it to hit/damage callbacks.
## Angles are Godot world yaw radians; yaw 0 points toward -Z.
## Position tracks an optional moving actor, but facing is locked at commit.
##
## Fixed mesh and GPU morph targets: only two blend weights and one fade
## uniform change per frame. No particles, timers, tweens, or damage calls.

const INK := preload("res://shaders/dagger_sweep.gdshader")
## Visual footprint, not a second representation of the box-shaped hurt volume.
const REACH_FRACTION := 0.74
const MIN_RADIUS := 0.68
const MAX_RADIUS := 2.4
const HAND_HEIGHT := 0.72
const CARRY_HEIGHT := 0.84
const CARRY_STRENGTH := 0.82
const STEPS := 56
const POISE_RISE := 0.070
const CUT := 0.075
const FADE := 0.095
const ROWS := [0.0, 0.13, 0.36, 0.69, 0.88, 1.0]
const PIGMENTS := ["a85632","bd6c39","e9a754","f7cd85","fff0bb","fff9df"]
const OPACITY := [0.04, 0.64, 0.86, 0.95, 1.0, 0.75]
const GLINT_PIGMENTS := ["976039","bf8146","dbab68","eed393","ffedb9","ffefc9"]
const GLINT_OPACITY := [0.01, 0.21, 0.38, 0.52, 0.61, 0.24]

@export_range(0.15, 2.5, 0.01) var radius := 1.4208
@export_range(0.05, 2.0, 0.01) var mount_height := HAND_HEIGHT
enum Phase { IDLE, WINDUP, CUTTING }
var phase := Phase.IDLE
var age := 0.0
var active := false
var intensity := 0.0
var compact := 1.0
var closing := 0.0
var follow: WeakRef
var ink: ShaderMaterial
var _resource_radius := -1.0
var _visual_strength := 1.0

func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink = ShaderMaterial.new()
	ink.shader = INK
	material_override = ink
	_ensure_mesh()
	stop()

func _ensure_mesh() -> void:
	if mesh != null and is_equal_approx(_resource_radius, radius):
		return
	mesh = make_mesh(radius)
	_resource_radius = radius
	# Includes the extreme of all poses; the origin isn't the stroke center.
	custom_aabb = AABB(Vector3(-1.35 * radius, -0.4, -1.35 * radius), Vector3(2.7 * radius, 0.8, 2.7 * radius))

## Set the next stroke's footprint from the existing stat. No build/range/animation
## feedback is ever sent to the player. A held cat keeps the dagger folded and
## the cradle intact: the warm supernatural slash still illustrates the attack.
func configure(reach: float, carrying: bool) -> void:
	radius = clampf(reach * REACH_FRACTION, MIN_RADIUS, MAX_RADIUS)
	mount_height = CARRY_HEIGHT if carrying else HAND_HEIGHT
	_visual_strength = CARRY_STRENGTH if carrying else 1.0

func begin_windup(origin: Vector3, yaw: float, follow_node: Node3D = null) -> void:
	assert(is_node_ready(), "Add the sweep to the scene before playing it")
	_ensure_mesh()
	follow = weakref(follow_node) if is_instance_valid(follow_node) else null
	global_transform = Transform3D(Basis(Vector3.UP, yaw), origin + Vector3.UP * mount_height)
	age = 0.0
	phase = Phase.WINDUP
	active = true
	visible = true
	set_process(true)
	_update_ink()

func release() -> void:
	# Observes the game, never opens a hitbox; stale/double releases do nothing.
	if phase != Phase.WINDUP:
		return
	phase = Phase.CUTTING
	age = 0.0
	_update_ink()

func cancel() -> void:
	stop()

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	if not active:
		return
	if follow:
		var actor := follow.get_ref() as Node3D
		if not is_instance_valid(actor) or not actor.is_inside_tree():
			stop()
			return
		global_position = actor.global_position + Vector3.UP * mount_height
	age += maxf(delta, 0.0)
	if phase == Phase.CUTTING and age >= CUT + FADE:
		stop()
	else:
		_update_ink()

func stop() -> void:
	phase = Phase.IDLE
	active = false
	visible = false
	intensity = 0.0
	compact = 1.0
	closing = 0.0
	age = 0.0
	follow = null
	set_process(false)

func _update_ink() -> void:
	# NORMALIZED blend shape semantics: each target is a full position.
	compact = 0.0
	closing = 0.0
	if phase == Phase.WINDUP:
		var p := minf(1.0, age / POISE_RISE)
		compact = 1.0
		intensity = lerpf(0.12, 0.52, smoothstep(0.0, 1.0, p))
	elif age < CUT:
		var p := clampf(age / CUT, 0.0, 1.0)
		compact = pow(1.0 - p, 2.3)
		intensity = lerpf(0.52, 1.0, smoothstep(0.0, 0.52, p))
	else:
		var p := clampf((age - CUT) / FADE, 0.0, 1.0)
		closing = smoothstep(0.0, 1.0, p)
		intensity = 1.0 - smoothstep(0.0, 0.95, p)
	set_blend_shape_value(0, compact)
	set_blend_shape_value(1, closing)
	# Keep the attack shape legible while lowering its brief peak.
	ink.set_shader_parameter("strength", intensity * _visual_strength * (0.65 if Accessibility.reduced else 1.0))

static func vertex_pos(u: float, row: float, rail: int, shape: int, size_m: float) -> Vector3:
	# An asymmetric cut: from the blade-hand side into the space before the boss.
	var path_u := u if rail == 0 else lerpf(0.10, 0.65, u)
	var start := 1.23
	var end := -0.42
	# The exported rig is turned by PI in CultistModel. Its right hand is on
	# game-local negative X; sweep from that side through the front, not the
	# other way around. The narrowing outer tip points ahead, where the
	# authored overhead cut lands. Expressive reach, not a sampled blade trail.
	var thick := 1.0
	if shape == 1: # waiting at the heel
		end = 0.95
		thick = 0.36
	elif shape == 2: # feathers vanish toward the same leading tip
		start = -0.27
		thick = 0.17
	var a := lerpf(start, end, path_u)
	var envelope := pow(maxf(0.0, sin(PI * u)), 0.73)
	var r := 0.76 + 0.24 * path_u
	var width := 0.235 * envelope * thick
	if rail == 1:
		r += 0.043
		width = 0.027 * envelope * thick
	r -= width * (1.0 - row)
	if shape == 1:
		r *= minf(1.0, 0.46 / size_m) # starts close to the hand on every build
	var y := -0.03 + 0.09 * sin(PI * path_u) + 0.055 * path_u + 0.05 * row * envelope * thick
	return Vector3(-sin(a) * r * size_m, y, -cos(a) * r * size_m)

static func make_mesh(size_m: float) -> ArrayMesh:
	var bases := PackedVector3Array()
	var tight := PackedVector3Array()
	var end_pose := PackedVector3Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()
	for rail in range(2):
		var base := bases.size()
		for s in range(STEPS + 1):
			var u := float(s) / STEPS
			for j in range(ROWS.size()):
				var v: float = ROWS[j]
				bases.append(vertex_pos(u, v, rail, 0, size_m))
				tight.append(vertex_pos(u, v, rail, 1, size_m))
				end_pose.append(vertex_pos(u, v, rail, 2, size_m))
				var c := Color.from_string(PIGMENTS[j] if rail == 0 else GLINT_PIGMENTS[j], Color.WHITE)
				# Linear-space preconversion: vertex colors do not use source_color.
				c = c.srgb_to_linear()
				c.a = OPACITY[j] if rail == 0 else GLINT_OPACITY[j]
				colors.append(c)
				if s < STEPS and j + 1 < ROWS.size():
					var n := base + s * ROWS.size() + j
					var b := n + ROWS.size()
					indices.append_array(PackedInt32Array([n, b, b + 1, n, b + 1, n + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = bases
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var shape_a := []
	var shape_b := []
	shape_a.resize(Mesh.ARRAY_MAX)
	shape_b.resize(Mesh.ARRAY_MAX)
	shape_a[Mesh.ARRAY_VERTEX] = tight
	shape_b[Mesh.ARRAY_VERTEX] = end_pose
	var result := ArrayMesh.new()
	result.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	result.add_blend_shape(&"Heel")
	result.add_blend_shape(&"Tip")
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape_a, shape_b])
	return result
