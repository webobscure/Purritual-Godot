extends Node3D
## The VICTORY staging, run for real on the shipped scene: the boss is killed where it
## stands after being placed (in this test only) at the pit's centre, 3 m and 6 m out,
## each with a different fall direction. Checks that the fall stays in frame, that the
## kitten's spot is clear of the fallen god and the player as seen from the close-up
## camera, that the lines land on their events in order, and that control, the camera and
## the kitten are handed back. Whether it looks right is checked on real frames.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CASES := [
	{"dist": 0.5, "side": 0.0, "yaw": 0.0},
	{"dist": 3.0, "side": 90.0, "yaw": 90.0},
	{"dist": 6.0, "side": 180.0, "yaw": 270.0},
]
const BEATS := ["fall", "summoned", "kitten", "release", "end"]
const LINES := {
	"fall": "THE RITUAL IS COMPLETE.",
	"summoned": "YOU HAVE SUMMONED...",
	"kitten": "A CAT.",
	"end": "VERTICAL SLICE COMPLETE",
}

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name,
		("   " + detail) if detail != "" else ""])

func _ready() -> void:
	# The vertical slice's economy and its one Common Cat: what this test was written for.
	RunState.requested_mode = RunState.Mode.SLICE
	RunState.begin_run()
	print("=== VICTORY PRESENTATION ===")
	check("R is bound to restart", InputMap.has_action("restart")
		and InputMap.action_get_events("restart").size() > 0)
	for c in CASES:
		await _case(c)
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _case(c: Dictionary) -> void:
	var tag := "dies %.1f m out, falls %d deg:" % [c["dist"], int(c["yaw"])]
	var main := MAIN.instantiate()
	add_child(main)
	var flow: Node = main.flow
	var rig: Node = main.camera_rig
	var hud: Node = main.find_children("*", "CanvasLayer", true, false).filter(
		func(n: Node) -> bool: return n.has_method("banner_text"))[0]
	while flow.state_name() != "HUNT":
		await get_tree().process_frame
	var player: Node3D = main.player
	flow.debug_force_summon()
	while flow.state_name() != "BOSS_FIGHT":
		await get_tree().process_frame
	var boss: Node3D = flow.boss
	var model: BossModel = main._boss_model(boss)
	boss.set_physics_process(false)
	var side := deg_to_rad(c["side"])
	boss.global_position = Vector3(sin(side), 0, cos(side)) * float(c["dist"])
	player.global_position = boss.global_position + Vector3(0, 0, 5.0)
	model.rotation.y = PI + deg_to_rad(c["yaw"])
	await _frames(30)
	boss.set_physics_process(true)

	var beats := []
	var lines := {}
	var start := Time.get_ticks_msec()
	var on_beat := func(b: String) -> void:
		beats.append([b, (Time.get_ticks_msec() - start) / 1000.0])
	Events.victory_beat.connect(on_beat)
	flow.debug_damage_boss(999999)

	# The fall: every sphere of the body inside the screen, every frame.
	var cam := get_viewport().get_camera_3d()
	var vp := get_viewport().get_visible_rect().size
	var worst := INF
	await get_tree().process_frame
	check("%s control is taken for the staging" % tag, not player.control_enabled)
	while (Time.get_ticks_msec() - start) < 1800:
		await get_tree().process_frame
		for s: Vector4 in model.body_points():
			var p := cam.unproject_position(Vector3(s.x, s.y, s.z))
			var rr := p.distance_to(cam.unproject_position(Vector3(s.x, s.y, s.z) + cam.global_transform.basis.x * s.w))
			worst = minf(worst, minf(minf(p.x - rr, vp.x - p.x - rr), minf(p.y - rr, vp.y - p.y - rr)))
	check("%s the whole fall stays on screen" % tag, worst > 0.0, "closest to an edge %.0f px" % worst)

	var kitten_checked := false
	var released_checked := false
	while not beats.any(func(b: Array) -> bool: return b[0] == "end"):
		await get_tree().process_frame
		var last: String = beats[-1][0] if not beats.is_empty() else ""
		if not lines.has(last):
			lines[last] = hud.banner_text()
		if last == "kitten" and not kitten_checked:
			kitten_checked = true
			var k: Node3D = main._kitten
			check("%s the kitten is held still for the close-up" % tag, not k.is_physics_processing())
			check("%s and lit through the pit's soft light, as the god's fur is" % tag,
				k.find_children("*", "VisualInstance3D", true, false).all(
					func(v: Node) -> bool: return (v as VisualInstance3D).layers == GreatOneModel.FUR_LAYER))
			check("%s the close-up is the camera's" % tag, rig.is_showcasing())
			_check_spot(tag, main, model, player, k)
		if last == "release" and not released_checked:
			released_checked = true
			check("%s on release, control is back and the kitten is a cat again" % tag,
				player.control_enabled and main._kitten.is_physics_processing() and not rig.is_showcasing()
				and main._kitten.find_children("*", "VisualInstance3D", true, false).all(
					func(v: Node) -> bool: return (v as VisualInstance3D).layers != GreatOneModel.FUR_LAYER))
		if Time.get_ticks_msec() - start > 9000:
			break
	Events.victory_beat.disconnect(on_beat)

	var order: Array = beats.map(func(b: Array) -> String: return b[0])
	check("%s the beats come in order, once each" % tag, order == BEATS, str(order))
	var times := {}
	for b in beats:
		times[b[0]] = b[1]
	check("%s the kitten line follows the kitten, and the last line the camera's return" % tag,
		times.get("kitten", 0.0) - times.get("summoned", 0.0) >= 0.9
		and times.get("end", 0.0) - times.get("release", 0.0) >= 0.75
		and times.get("end", 99.0) < 6.0,
		"summoned %.2f, kitten %.2f, release %.2f, end %.2f s" % [times.get("summoned", -1.0),
			times.get("kitten", -1.0), times.get("release", -1.0), times.get("end", -1.0)])
	var right_lines := true
	for b in LINES:
		right_lines = right_lines and String(lines.get(b, "")).begins_with(LINES[b])
	check("%s each line shows on its beat" % tag, right_lines, str(lines))
	await get_tree().process_frame
	var off := Vector2(rig.global_position.x - player.global_position.x, rig.global_position.z - player.global_position.z)
	check("%s by the last line the camera is back on the player" % tag,
		off.length() < 1.0 and absf(rig.current_boom() - 17.58) < 0.6,
		"%.2f m off, boom %.2f m" % [off.length(), rig.current_boom()])
	main.queue_free()
	await _frames(2)

## Clear of the god and the player on the ground, and nothing between the close-up camera
## and the kitten — checked here against the skeleton, independently of the director.
func _check_spot(tag: String, main: Node, model: BossModel, player: Node3D, kitten: Node3D) -> void:
	var land := kitten.global_position
	var face := land + Vector3.UP * 0.22
	var cam: Vector3 = main.camera_rig.camera_position_for(main.kitten_shot_point(land), main.KITTEN_CLOSEUP_BOOM_M)
	var spheres: Array[Vector4] = model.body_points()
	var gap := INF
	var blocked := 0
	for s in spheres:
		var c := Vector3(s.x, s.y, s.z)
		gap = minf(gap, Vector2(land.x - c.x, land.z - c.z).length() - s.w)
		if _segment_distance(cam, face, c) < s.w:
			blocked += 1
	var pp := player.global_position
	var player_gap := Vector2(land.x - pp.x, land.z - pp.z).length()
	check("%s the kitten lands clear of the fallen god and the player" % tag,
		gap > 0.3 and player_gap > 1.2, "%.2f m from the body's skin, %.2f m from the player" % [gap, player_gap])
	check("%s nothing of the god between the close-up camera and the kitten" % tag, blocked == 0,
		"%d spheres on the line" % blocked)
	var screen := get_viewport().get_camera_3d().unproject_position(face)
	var vp := get_viewport().get_visible_rect().size
	check("%s on screen, above the banner" % tag,
		screen.y < vp.y * 0.45 and screen.y > vp.y * 0.1 and absf(screen.x - vp.x * 0.5) < vp.x * 0.2,
		"at %.0f%% across, %.0f%% down" % [100.0 * screen.x / vp.x, 100.0 * screen.y / vp.y])

func _segment_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * u)
