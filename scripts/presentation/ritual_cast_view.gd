class_name RitualCastView
extends MeshInstance3D
## The cultist's directional rite. Presentation only: an accepted cast raises a small
## seal, and the actual gameplay release breaks it into a flight of moonlit strokes.
## Never reads an input, target, damage, random stream, or attack timer.
## The mesh is a polar surface. Its world footprint and thin runic marks are set in
## the shader, so no geometry or material has to be created during a cast.

const INK := preload("res://shaders/ritual_cast.gdshader")
const ANGULAR_STEPS := 32
const RADIAL_STEPS := 12
const RELEASE_S := 0.32
const DEFAULT_REACH := 5.0
const DEFAULT_HALF_ANGLE := PI * 0.15

enum Phase { IDLE, WINDUP, RELEASED }
var phase := Phase.IDLE
var active := false
var age := 0.0
var windup_duration := 0.18
var reach := DEFAULT_REACH
var half_angle := DEFAULT_HALF_ANGLE
var intensity := 0.0
var ink: ShaderMaterial
## Optional presentation callback: live during windup, sampled once more at release.
## The fan node itself stays locked to the gameplay's original ground origin and yaw.
var muzzle_source: Callable
var _footprint: AABB

func _ready() -> void:
	# The spell marks a committed piece of world space, not the animated/leaning model.
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _make_surface()
	ink = ShaderMaterial.new()
	ink.shader = INK
	material_override = ink
	_set_footprint(DEFAULT_REACH, DEFAULT_HALF_ANGLE)
	cancel()

func begin_windup(origin: Vector3, direction: Vector3, cast_reach: float, cast_half_angle: float, windup_s: float) -> void:
	if not _anchor(origin, direction):
		cancel()
		return
	_set_footprint(cast_reach, cast_half_angle)
	windup_duration = maxf(0.001, windup_s)
	phase = Phase.WINDUP
	_sample_muzzle()
	age = 0.0
	active = true
	visible = true
	set_process(true)
	_update_ink()

## Called only by the actual committed release. The lock belongs to gameplay: its
## release snapshot is authoritative. Duplicate or cancelled releases do nothing.
func release(origin: Vector3, direction: Vector3) -> void:
	if phase != Phase.WINDUP:
		return
	if not _anchor(origin, direction):
		cancel()
		return
	_sample_muzzle()
	phase = Phase.RELEASED
	age = 0.0
	_update_ink()

func cancel() -> void:
	phase = Phase.IDLE
	age = 0.0
	intensity = 0.0
	active = false
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	# Game delta is deliberately used, not shader TIME or a wall clock: a modal pause
	# holds the seal/stroke with the game and hit-stop slows it along with combat.
	age += maxf(0.0, delta)
	if phase == Phase.WINDUP:
		_sample_muzzle()
	if phase == Phase.RELEASED and age >= RELEASE_S:
		cancel()
		return
	_update_ink()

func _anchor(origin: Vector3, direction: Vector3) -> bool:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if not origin.is_finite() or not flat.is_finite() or flat.length_squared() < 0.000001:
		return false
	var yaw := atan2(-flat.x, -flat.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), origin)
	return true

func _set_footprint(cast_reach: float, cast_half_angle: float) -> void:
	# The actual damage volume is entirely separate. These only scale the shader's ink.
	reach = maxf(0.01, cast_reach)
	half_angle = clampf(cast_half_angle, 0.01, PI * 0.49)
	ink.set_shader_parameter("reach", reach)
	ink.set_shader_parameter("half_angle", half_angle)
	# Include the displacement in the vertex shader: culling must not use the unit mesh.
	_footprint = AABB(Vector3(-reach, -0.02, -reach), Vector3(2.0 * reach, 1.05, reach + 0.04))
	custom_aabb = _footprint

func refresh_windup_muzzle() -> void:
	if phase == Phase.WINDUP and is_inside_tree() and not is_queued_for_deletion():
		_sample_muzzle()

## RitualCast first locks the true release. Its already-connected visual
## signals then move the hand/staff to the release configuration before
## Health is touched. Resample exactly once, in that same synchronous beat.
func refresh_release_muzzle() -> void:
	if phase == Phase.RELEASED and age == 0.0:
		_sample_muzzle()

func _sample_muzzle() -> void:
	var local := Vector3(0.0, 0.72, 0.0)
	if muzzle_source.is_valid():
		var socket: Vector3 = muzzle_source.call()
		if socket.is_finite():
			local = to_local(socket)
	ink.set_shader_parameter("muzzle_local", local)
	# The proximal ribbon bends away from the floor footprint. Keep both ends
	# in the culling box, including when a dash happens during the windup.
	var pad := Vector3(reach * 0.55, 0.8, reach * 0.55)
	custom_aabb = _footprint.merge(AABB(local - pad, pad * 2.0))

func _update_ink() -> void:
	if phase == Phase.WINDUP:
		var charge := clampf(age / windup_duration, 0.0, 1.0)
		intensity = lerpf(0.18, 0.72, smoothstep(0.0, 1.0, charge))
		ink.set_shader_parameter("released", false)
		ink.set_shader_parameter("charge", charge)
		ink.set_shader_parameter("after_release", 0.0)
	else:
		intensity = 1.0 - smoothstep(0.11, RELEASE_S, age)
		ink.set_shader_parameter("released", true)
		ink.set_shader_parameter("after_release", age)
	# Keep the attack shape legible while lowering its brief peak.
	ink.set_shader_parameter("strength", intensity * (0.65 if Accessibility.reduced else 1.0))
	ink.set_shader_parameter("reduced", Accessibility.reduced)

## A fixed polar surface (one draw). UV.x is angle across the fan and UV.y is
## normalized distance. This base pose also gives a useful CPU geometry reference;
## the shader maps the UVs to the configured actual reach and angle on the GPU.
static func surface_point(u: float, v: float, extent: float, angle: float) -> Vector3:
	var a := lerpf(-angle, angle, u)
	var radial := v * extent
	# Elevated at the seal, descending toward the edge so the cast parts from
	# ground telegraphs without punching through enemy bodies or scenery.
	var y := 0.18 + 0.54 * exp(-4.5 * v) + 0.06 * sin(PI * v)
	return Vector3(-sin(a) * radial, y, -cos(a) * radial)

static func _make_surface() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for r in RADIAL_STEPS + 1:
		for a in ANGULAR_STEPS + 1:
			var here := Vector2(float(a) / ANGULAR_STEPS, float(r) / RADIAL_STEPS)
			vertices.append(surface_point(here.x, here.y, DEFAULT_REACH, DEFAULT_HALF_ANGLE))
			uv.append(here)
			if r < RADIAL_STEPS and a < ANGULAR_STEPS:
				var i := r * (ANGULAR_STEPS + 1) + a
				var j := i + ANGULAR_STEPS + 1
				indices.append_array(PackedInt32Array([i, j, j + 1, i, j + 1, i + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
