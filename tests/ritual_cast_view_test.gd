extends Node3D
## The real RitualCastView in isolation: the seal waits for gameplay, the release and
## cleanup are bounded, the footprint is fixed in world space, and the same resources
## serve repeated casts. The camera checks are mathematical projections, not renders.
const FX := preload("res://scripts/presentation/ritual_cast_view.gd")

var checks := 0
var failures := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", label])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== RITUAL CAST VIEW ===")
	var actor := Node3D.new()
	actor.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(actor)
	var view := FX.new()
	actor.add_child(view)
	var mesh_id := view.mesh.get_instance_id()
	var material_id := view.material_override.get_instance_id()
	check("idle on construction: invisible, no frame work", not view.visible and not view.active and not view.is_processing())
	check("one mesh surface and its own material", view.mesh.get_surface_count() == 1 and view.ink == view.material_override)
	var origin := Vector3(3.1, 0.3, -1.7)
	var direction := Vector3.LEFT
	var angle := deg_to_rad(27.0)
	view.begin_windup(origin, direction, 5.0, angle, 0.18)
	check("accepted windup shows a compact seal at the committed origin", view.phase == FX.Phase.WINDUP
		and view.visible and view.global_position.is_equal_approx(origin) and view.is_processing())
	check("committed direction maps to the view's negative Z", (-view.global_basis.z).is_equal_approx(direction))
	view._process(0.09)
	check("the seal rises gently as it charges", view.intensity > 0.35 and view.intensity < 0.65)
	view._process(5.0)
	check("windup never self-releases, even after its nominal duration", view.phase == FX.Phase.WINDUP and view.intensity < 0.75
		and not bool(view.ink.get_shader_parameter("released")))
	actor.position += Vector3(9, 0, 3)
	actor.rotation.y = 1.0
	check("moving and turning the parent cannot shift the spell", view.global_position.is_equal_approx(origin)
		and (-view.global_basis.z).is_equal_approx(direction))
	view.release(origin, direction)
	check("actual release immediately lights the directional marks", view.phase == FX.Phase.RELEASED and view.age == 0.0
		and view.intensity > 0.9 and bool(view.ink.get_shader_parameter("released")))
	view._process(0.16)
	check("the rippling stroke remains visible", view.visible and view.intensity > 0.6)
	view.release(origin, direction)
	check("duplicate release leaves the time untouched", is_equal_approx(view.age, 0.16))
	view._process(0.17)
	check("finite release expires without ongoing frame work", not view.active and not view.visible and not view.is_processing())
	view.release(origin, direction)
	check("stale release is ignored", not view.active)
	view.begin_windup(origin, direction, 5.0, angle, 0.18)
	view.cancel()
	view.release(origin, direction)
	check("cancelled windup never releases", not view.visible and view.phase == FX.Phase.IDLE)
	view.begin_windup(origin, direction, 5.0, angle, 0.18)
	var before: float = view.age
	get_tree().paused = true
	for i in 12:
		await get_tree().process_frame
	check("tree pause holds windup", is_equal_approx(view.age, before))
	get_tree().paused = false
	view.release(origin, direction)
	before = view.age
	get_tree().paused = true
	for i in 12:
		await get_tree().process_frame
	check("tree pause holds the released cut", is_equal_approx(view.age, before))
	get_tree().paused = false
	view.cancel()
	var repeats_ok := true
	for i in 256:
		var radius := 3.0 + float(i % 5)
		var aim_angle := deg_to_rad(18.0 + float(i % 4) * 9.0)
		view.begin_windup(origin, direction, radius, aim_angle, 0.18)
		view.release(origin, direction)
		view._process(0.15)
		repeats_ok = repeats_ok and view.phase == FX.Phase.RELEASED \
			and is_equal_approx(float(view.ink.get_shader_parameter("reach")), radius) \
			and is_equal_approx(float(view.ink.get_shader_parameter("half_angle")), aim_angle)
		view.cancel()
	check("256 varied casts use the configured footprint every time", repeats_ok)
	check("256 varied casts create no new node, mesh or material", view.mesh.get_instance_id() == mesh_id
		and view.material_override.get_instance_id() == material_id and actor.get_child_count() == 1)
	var geometry_ok := true
	for r in FX.RADIAL_STEPS + 1:
		for a in FX.ANGULAR_STEPS + 1:
			var point := FX.surface_point(float(a) / FX.ANGULAR_STEPS, float(r) / FX.RADIAL_STEPS, view.reach, view.half_angle)
			geometry_ok = geometry_ok and point.is_finite() and point.z <= 0.0001 and view.custom_aabb.has_point(point)
	check("all polar vertices finite, forward and inside culling bounds", geometry_ok)
	var left_edge := FX.surface_point(0.0, 1.0, 5.0, angle)
	var right_edge := FX.surface_point(1.0, 1.0, 5.0, angle)
	check("far mark lies at the configured actual range", is_equal_approx(Vector2(left_edge.x, left_edge.z).length(), 5.0)
		and is_equal_approx(Vector2(right_edge.x, right_edge.z).length(), 5.0))
	check("fan matches configured 54-degree span", is_equal_approx(left_edge.x - right_edge.x, 10.0 * sin(angle)))
	for fps in [24, 30, 60, 120]:
		view.begin_windup(origin, direction, 5.0, angle, 0.18)
		view.release(origin, direction)
		var strong_frames := 0
		for i in ceili(fps * FX.RELEASE_S) + 1:
			if view.active:
				view._process(1.0 / fps)
			if view.visible and view.intensity > 0.6:
				strong_frames += 1
		check("release has multiple luminous frames at %d Hz" % fps, strong_frames >= 3)
	await _camera_projection()
	actor.free()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

## Project the outer ripple at its furthest position using the shipping camera's FOV
## and both its hunt and fully pulled-back boss boom lengths. No viewport imagery is
## generated or asserted; this only estimates the nominal mark size from coordinates.
func _camera_projection() -> void:
	var viewport := SubViewport.new()
	add_child(viewport)
	var cam := Camera3D.new()
	viewport.add_child(cam)
	cam.fov = 46.0
	cam.current = true
	var pitch := atan2(11.6, 13.2)
	var boom := Vector3(0, 11.6, 13.2).length()
	cam.rotation.x = -pitch - deg_to_rad(1.8)
	for res in [Vector2i(800, 600), Vector2i(1280, 720)]:
		viewport.size = res
		await get_tree().process_frame
		for boss in [false, true]:
			var distance := boom + Vector2(7.4, 8.6).length() if boss else boom
			var smallest := INF
			for heading in 8:
				var yaw := heading * PI / 4.0
				var focus := Vector3.UP * 1.05
				if boss:
					# Approximate 34% framing bias toward a boss centred about 4.4m away.
					focus += Vector3(0, 0, -1.5).rotated(Vector3.UP, yaw)
				cam.position = focus + Vector3(0, sin(pitch), cos(pitch)) * distance
				var min_px := Vector2(INF, INF)
				var max_px := Vector2(-INF, -INF)
				for i in 33:
					var u := lerpf(0.07, 0.93, float(i) / 32.0)
					var at := FX.surface_point(u, 0.961, 5.0, deg_to_rad(27.0)).rotated(Vector3.UP, yaw)
					var px := cam.unproject_position(at)
					min_px = min_px.min(px)
					max_px = max_px.max(px)
				smallest = minf(smallest, (max_px - min_px).length())
			check("nominal ripple spans >35px: %s %s (minimum %.1fpx across eight headings)" % [res,
				"boss" if boss else "hunt", smallest], smallest > 35.0)
	viewport.free()
