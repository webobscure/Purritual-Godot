extends MeshInstance3D
## The cultist's procedural moon reliquary. A rigid one-mesh prop, not another
## weapon/hitbox. Local origin is the grip, +Y the shaft, +Z the front of the
## three-dimensional crown. The view supplies its world attachment from the rig;
## actual RitualCast signals supply the cosmetic crystal's charge lifecycle.

const BOTTOM_Y := -0.245
const TIP_Y := 0.945
const RELEASE_S := 0.28
const BASE_EMISSION := 0.48
const WINDUP_EMISSION := 1.65
const RELEASE_EMISSION := 2.65
const WOOD := Color("61404a")
const GOLD := Color("c59b55")
const TEAL := Color("62e4cf")
const INK := Color("37262f")
enum Mode { HELD, STOWED, HIDDEN }
enum Phase { IDLE, WINDUP, RELEASED }

var mode := Mode.HIDDEN
var phase := Phase.IDLE
var charge: float = 0.0
var age: float = 0.0
var aim := Vector3.ZERO
var _windup_s: float = 0.18
var _glow_enabled := true
var _crystal: StandardMaterial3D
static var _geometry: ArrayMesh
static var _wood_mat: StandardMaterial3D
static var _gold_mat: StandardMaterial3D
static var _grip_mat: StandardMaterial3D
static var _crystal_template: StandardMaterial3D

func _ready() -> void:
	name = "RitualStaff"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _geometry == null:
		_geometry = _build_staff()
		_wood_mat = _mat(WOOD, 0.92, 0.0)
		_gold_mat = _mat(GOLD, 0.58, 0.28)
		# Warm matte gold remains a lit material, not another emissive/light source.
		_grip_mat = _mat(INK, 0.90, 0.0)
		_crystal_template = _mat(TEAL, 0.32, 0.08)
		_crystal_template.emission_enabled = true
		_crystal_template.emission = TEAL
		_crystal_template.emission_energy_multiplier = BASE_EMISSION
		# Install real surface defaults as well as the per-instance overrides.
		# This avoids null-material shader parameter queries when views are
		# freed/resized (including the compatibility/headless renderer).
		_geometry.surface_set_material(0, _wood_mat)
		_geometry.surface_set_material(1, _gold_mat)
		_geometry.surface_set_material(2, _grip_mat)
		_geometry.surface_set_material(3, _crystal_template)
	mesh = _geometry
	set_surface_override_material(0, _wood_mat)
	set_surface_override_material(1, _gold_mat)
	set_surface_override_material(2, _grip_mat)
	# Only the crystal changes charge; two players never share that value.
	_crystal = _crystal_template.duplicate() as StandardMaterial3D
	set_surface_override_material(3, _crystal)
	visible = false
	_apply_charge()

func _exit_tree() -> void:
	mode = Mode.HIDDEN
	visible = false
	# The mutable crystal belongs only to this prop. Restore the retained
	# template before the renderer disposes the instance, so it cannot ask
	# for a just-freed unique material RID during scene teardown.
	if mesh != null and is_instance_valid(_crystal_template):
		set_surface_override_material(3, _crystal_template)
	_crystal = null

func place(at: Transform3D, next_mode: Mode) -> void:
	# A deferred rig update must not show a prop that has already exited.
	if not is_inside_tree() or not is_instance_valid(_crystal):
		mode = Mode.HIDDEN
		visible = false
		return
	mode = next_mode
	if next_mode == Mode.HIDDEN:
		visible = false
		return
	if not at.is_finite():
		visible = false
		mode = Mode.HIDDEN
		return
	global_transform = at
	visible = true

func grip_position() -> Vector3:
	return global_position if is_inside_tree() else Vector3.ZERO

func tip_position() -> Vector3:
	return global_transform * Vector3(0, TIP_Y, 0) if is_inside_tree() else Vector3.ZERO

func bottom_position() -> Vector3:
	return global_transform * Vector3(0, BOTTOM_Y, 0) if is_inside_tree() else Vector3.ZERO

func crystal_energy() -> float:
	return _crystal.emission_energy_multiplier if is_instance_valid(_crystal) else 0.0

func set_glow_enabled(on: bool) -> void:
	_glow_enabled = on
	_apply_charge()

func begin_cast(windup_s: float, committed_aim: Vector3) -> void:
	if not is_finite(windup_s) or windup_s <= 0.0:
		return
	phase = Phase.WINDUP
	_windup_s = windup_s
	age = 0.0
	charge = 0.0
	var planar := committed_aim * Vector3(1, 0, 1)
	aim = planar.normalized() if planar.is_finite() and planar.length_squared() > 0.00001 else Vector3.ZERO
	_apply_charge()

func release_cast() -> void:
	# Never self-release from the age of an animation or a held model.
	if phase != Phase.WINDUP:
		return
	phase = Phase.RELEASED
	age = 0.0
	charge = 1.0
	_apply_charge()

func cancel_cast() -> void:
	phase = Phase.IDLE
	age = 0.0
	charge = 0.0
	aim = Vector3.ZERO
	_apply_charge()

func advance_cast(delta: float) -> void:
	if phase == Phase.IDLE or not is_finite(delta) or delta <= 0.0 \
			or not is_inside_tree() or get_tree().paused:
		return
	age += delta
	if phase == Phase.WINDUP:
		charge = smoothstep(0.0, _windup_s * 0.78, age)
	elif age >= RELEASE_S:
		cancel_cast()
		return
	else:
		charge = 1.0 - smoothstep(0.035, RELEASE_S, age)
	_apply_charge()

func _apply_charge() -> void:
	if not is_instance_valid(_crystal):
		return
	var peak := RELEASE_EMISSION if phase == Phase.RELEASED else WINDUP_EMISSION
	_crystal.emission_energy_multiplier = lerpf(BASE_EMISSION, peak, charge) if _glow_enabled else 0.0

static func _mat(colour: Color, roughness: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = roughness
	mat.metallic = metal
	mat.metallic_specular = 0.35
	# The mesh has explicit flat lighting normals. Double sided is a small
	# compatibility-safe guard for the open negative spaces in the crown.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

## Geometry builders emit one normal per triangle (faceted carved shaft and
## prismatic crystal). No collision shape, custom shader, texture or external mesh.
static func _tri(vertices: PackedVector3Array, normals: PackedVector3Array,
		a: Vector3, b: Vector3, c: Vector3, outside: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	if normal.dot(outside) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	for p in [a, b, c]:
		vertices.append(p)
		normals.append(normal)

static func _quad(vertices: PackedVector3Array, normals: PackedVector3Array,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3, outside: Vector3) -> void:
	_tri(vertices, normals, a, b, c, outside)
	_tri(vertices, normals, a, c, d, outside)

## A closed tapered polygon section whose centre lies on the shaft axis.
static func _shaft(vertices: PackedVector3Array, normals: PackedVector3Array,
		y0: float, y1: float, r0: float, r1: float, sides: int = 8, twist: float = 0.0) -> void:
	for i in sides:
		var a := TAU * float(i) / float(sides)
		var b := TAU * float(i + 1) / float(sides)
		var low_a := Vector3(cos(a) * r0, y0, sin(a) * r0)
		var low_b := Vector3(cos(b) * r0, y0, sin(b) * r0)
		var high_a := Vector3(cos(a + twist) * r1, y1, sin(a + twist) * r1)
		var high_b := Vector3(cos(b + twist) * r1, y1, sin(b + twist) * r1)
		var normal := Vector3(cos((a+b)*0.5), 0.0, sin((a+b)*0.5))
		_quad(vertices, normals, low_a, low_b, high_b, high_a, normal)
		_tri(vertices, normals, low_a, Vector3(0,y0,0), low_b, Vector3.DOWN)
		_tri(vertices, normals, high_a, high_b, Vector3(0,y1,0), Vector3.UP)

## Three rounded-outer, sharply faceted antique-metal petals make an open
## reliquary around the crystal; the cap is recognisable from any camera azimuth.
static func _petal(vertices: PackedVector3Array, normals: PackedVector3Array, angle: float) -> void:
	var radial := Vector3(cos(angle), 0, sin(angle))
	var tangent := Vector3(-sin(angle), 0, cos(angle))
	var centres := [radial*0.044 + Vector3.UP*0.590,
		radial*0.115 + Vector3.UP*0.651,
		radial*0.153 + Vector3.UP*0.745,
		radial*0.140 + Vector3.UP*0.823,
		radial*0.096 + Vector3.UP*0.893]
	var widths := [0.026, 0.041, 0.046, 0.034, 0.009]
	var thickness := [0.023, 0.026, 0.025, 0.022, 0.006]
	var rings: Array[PackedVector3Array] = []
	for i in centres.size():
		var c: Vector3 = centres[i]
		var direction: Vector3 = (centres[mini(i+1,centres.size()-1)] - centres[maxi(0,i-1)]).normalized()
		var across := tangent.cross(direction).normalized()
		var ring := PackedVector3Array()
		for k in 6:
			var a := TAU*float(k)/6.0
			ring.append(c + tangent*(cos(a)*float(widths[i])) + across*(sin(a)*float(thickness[i])))
		rings.append(ring)
	for i in rings.size()-1:
		for k in 6:
			var n := (k+1)%6
			var outside: Vector3 = (rings[i][k]+rings[i][n])*0.5 - centres[i]
			_quad(vertices,normals,rings[i][k],rings[i][n],rings[i+1][n],rings[i+1][k],outside)
	for k in 6:
		var n := (k+1)%6
		_tri(vertices,normals,rings[0][k],centres[0],rings[0][n],Vector3.DOWN)
		_tri(vertices,normals,rings[-1][k],rings[-1][n],centres[-1],Vector3.UP)

static func _surface(out: ArrayMesh, vertices: PackedVector3Array, normals: PackedVector3Array) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

static func _build_staff() -> ArrayMesh:
	var out := ArrayMesh.new()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	# Octagonal dark wood; width 6–8 cm, readable at a pulled-back battle camera.
	_shaft(v,n,-0.233,-0.065,0.030,0.037)
	_shaft(v,n,0.065,0.565,0.034,0.040)
	_shaft(v,n,0.565,0.625,0.040,0.048)
	_surface(out,v,n)
	v.clear(); n.clear()
	# Oxidised collars, a small ferrule and three independent curved gold petals.
	_shaft(v,n,BOTTOM_Y,-0.206,0.025,0.040,8)
	_shaft(v,n,-0.082,-0.058,0.043,0.043,8)
	_shaft(v,n,0.058,0.084,0.043,0.043,8)
	_shaft(v,n,0.507,0.527,0.048,0.048,8)
	_shaft(v,n,0.560,0.615,0.054,0.070,8)
	_shaft(v,n,0.615,0.651,0.070,0.042,8)
	for k in 3:
		_petal(v,n,TAU*float(k)/3.0+PI/6.0)
	_surface(out,v,n)
	v.clear(); n.clear()
	# The mitten sits around the dark bound grip, separated by the warm collars.
	_shaft(v,n,-0.067,-0.045,0.038,0.027,8)
	_shaft(v,n,-0.045,0.045,0.027,0.027,8)
	_shaft(v,n,0.045,0.067,0.027,0.038,8)
	_surface(out,v,n)
	v.clear(); n.clear()
	# Hexagonal, elongated teal stone with pointed facets, suspended within the crown.
	# Tiny nonzero tips avoid degenerate triangles in the mesh/aabb audit.
	_shaft(v,n,0.642,0.728,0.008,0.071,6,0.10)
	_shaft(v,n,0.728,0.842,0.071,0.067,6)
	_shaft(v,n,0.842,TIP_Y,0.067,0.004,6,-0.10)
	_surface(out,v,n)
	return out
