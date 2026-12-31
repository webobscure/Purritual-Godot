extends Node3D
## The altar's slow, world-space respiration. It consumes only the pit's read
## fraction and authoritative Balance thresholds; no energy, effect, RNG, stat,
## ledger, physics or input authority. The pit calls advance once per frame.
## Six small metal inlays sit INSIDE the well's rim, not on the gift-glyph lane.
const CADENCE: Array[float] = [0.20, 0.31, 0.45, 0.45] # cycles/sec; never strobe
const FRACTION_RATE := 0.80
const STAGE_RATE := 1.45
const PALE := Color("9b7762")
const DORMANT := Color("49352e")
const EMBOSS := Color("27201f")
const MARKS := 6
var shown := 0.0
var stage := 0
var stage_mix := 0.0
var phase := PI * 0.5
var beat := 0.5
var frequency := CADENCE[0]
var motion_weight := 0.0
var _radius := 0.0
var _marks: Array[MeshInstance3D] = []
var _ink: Array[StandardMaterial3D] = []

static func authoritative_stage(fraction: float) -> int:
	var reached := 0
	for threshold in Balance.RITUAL_STAGES:
		if fraction >= threshold: reached += 1
	return reached

func build(radius: float) -> void:
	_radius = radius
	var mesh := ArrayMesh.new()
	# Six worn brass lancets set into the physical cap, not polygon gems
	# floating above it. The original controller and staged material cadence
	# remain. Both layers are thin, transparent and under .071 m absolute.
	_face(mesh,PackedVector2Array([Vector2(-.21,-.046),Vector2(-.083,-.059),Vector2(.041,-.027),Vector2(.188,-.040),Vector2(.206,.017),Vector2(.056,.044),Vector2(-.022,.025),Vector2(-.174,.051)]),0.)
	_face(mesh,PackedVector2Array([Vector2(-.167,-.018),Vector2(-.061,-.026),Vector2(.044,-.010),Vector2(.156,-.023),Vector2(.164,.008),Vector2(.057,.018),Vector2(-.043,.009),Vector2(-.143,.025)]),.00003)
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Color(.12,.095,.082,.95)
	rim.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	rim.render_priority=3
	rim.cull_mode = BaseMaterial3D.CULL_DISABLED
	rim.roughness = 0.78
	for i in 3:
		var mat := Stylized.unique_emissive(DORMANT, 0.10)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.70
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority=4
		_ink.append(mat)
	for i in MARKS:
		var mark := MeshInstance3D.new()
		mark.name = "RimInlay%d" % i
		mark.mesh = mesh
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.set_surface_override_material(0, rim)
		mark.set_surface_override_material(1, _ink[i % 3])
		add_child(mark)
		_marks.append(mark)
		mark.rotation.y = TAU * float(i) / MARKS + PI / 12.0
	_refresh_marks()

func _face(mesh: ArrayMesh, points: PackedVector2Array, y: float) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in Geometry2D.triangulate_polygon(points):
		var at := points[index]
		s.set_normal(Vector3.UP)
		s.add_vertex(Vector3(at.x, y, at.y))
	s.commit(mesh)

## A continuous integrator: changing tempo does not re-multiply all elapsed time
## or reset the phase. The actual stage is immediate; its presentation has a
## rate-limited approach. In reduced mode no pulse or transform motion occurs.
func advance(delta: float, actual_fraction: float, quiet: bool, animate: bool) -> void:
	var dt := maxf(0.0, delta)
	stage = authoritative_stage(actual_fraction)
	shown = move_toward(shown, clampf(actual_fraction, 0.0, 1.0), dt * FRACTION_RATE)
	stage_mix = move_toward(stage_mix, float(stage), dt * STAGE_RATE)
	var low := clampi(int(floor(stage_mix)), 0, CADENCE.size() - 1)
	frequency = lerpf(CADENCE[low], CADENCE[mini(low + 1, CADENCE.size() - 1)], stage_mix - float(low))
	var moving := animate and not quiet
	if moving:
		phase = fposmod(phase + TAU * frequency * dt, TAU)
	# A short continuous fade to a still neutral pose avoids snapping even
	# if the user switches reduced effects or completes the final offering in
	# the middle of a breath. No residual oscillation after the ease.
	motion_weight = move_toward(motion_weight, 1.0 if moving else 0.0, dt * 3.0)
	beat = lerpf(0.5, 0.5 - 0.5 * cos(phase), motion_weight)
	_refresh_marks()

func _activation(pair: int) -> float:
	return 1.0 if pair == 0 else smoothstep(float(pair - 1), float(pair), stage_mix)

func _refresh_marks() -> void:
	if _marks.is_empty(): return
	var strength := minf(stage_mix, 2.0) * 0.5
	var swell := (0.5 - 0.5 * cos(phase)) * motion_weight
	for pair in 3:
		var on := _activation(pair)
		var mat := _ink[pair]
		mat.albedo_color = DORMANT.lerp(PALE, on * (0.50 + 0.20 * strength))
		mat.albedo_color.a=.93
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 0.08 + on * (0.25 + 0.30 * strength + 0.17 * beat)
	for i in MARKS:
		var mark := _marks[i]
		var on := _activation(i % 3)
		var a := mark.rotation.y
		var r := _radius * .685 + on * swell * (.012 + .014 * strength)
		var y := .07094
		mark.position = Vector3(sin(a) * r, y, cos(a) * r)

## Light and movement share the same bounded breath. The actual world light
## never exceeds the old empty/full hunt envelope (7.5..18). No new light or
## particles, no emissive flash or sudden camera movement.
func light_energy() -> float:
	return clampf(7.5 + shown * 10.5 + (beat - 0.5) * (0.25 + minf(stage_mix, 2.0) * 0.45), 7.5, 18.0)

func core_energy() -> float:
	return (0.25 + shown * 2.4) * (0.75 + 0.25 * beat)

func ring_spin() -> float:
	return 0.12 + minf(stage_mix, 2.0) * 0.09 + (beat - 0.5) * 0.045

func rune_energy(index: int, count: int) -> float:
	return lerpf(0.15, 2.4, smoothstep(0.0, 1.0, shown * float(count) - float(index)))
