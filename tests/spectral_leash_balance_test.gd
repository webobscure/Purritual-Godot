extends Node3D
## Paired real-scene bot, same first-card policy and movement with/without Q. Audio is
## disabled in both arms for accelerated headless runs; gameplay hit-stop is unchanged.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
var main: Node
var player: CharacterBody3D
var enabled := false
var seed_value := 77
var assisted := false
var manual := 0
var spectral := 0
var spectral_energy := 0
var spectral_nominal_energy := 0
var golden_manual := 0
var golden_spectral := 0
var fat_uses := 0
var ghost_uses := 0
var seen: Dictionary = {}
var duplicate := false
var samples := 0
var charge_sum := 0.0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed_value = int(arg.get_slice("=", 1))
		if arg == "--leash=1": enabled = true
		if arg == "--assisted": assisted = true
	AudioManager.set_enabled(false)
	RunState.requested_seed = seed_value
	RunState.requested_mode = RunState.Mode.RUN
	main = MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT": await get_tree().physics_frame
	player = main.player
	if assisted:
		player.health.max_hp = 1000
		player.health.hp = 1000
	Events.offering_made.connect(_offering)
	var target: Node3D = null
	var ticks := 0
	var previous := player.global_position
	var stalled := 0
	var detour := Vector3.ZERO
	var detour_left := 0
	while main.flow.state_name() == "HUNT" and ticks < 60 * 600:
		if main.blessing_screen.is_open():
			main.blessing_screen.choose(0)
			await get_tree().process_frame
			continue
		if main.level_up.is_open():
			main.level_up.choose(0)
			await get_tree().process_frame
			continue
		if get_tree().paused:
			await get_tree().process_frame
			continue
		var p := player.global_position
		var want := Vector3.ZERO
		if player.is_carrying():
			Input.action_release("spectral_leash")
			var to: Vector3 = main.pit.global_position - p
			to.y = 0
			if to.length() > 2.6:
				want = to.normalized()
				if to.length() > 7 and _facing().dot(want) > 0.95 and player._dash_cooldown <= 0 and not player.is_swinging(): player._try_dash()
			elif _facing().dot(to.normalized()) > 0.95:
				player._throw_cat()
			else:
				want = to.normalized() * 0.05
		elif main.leash.target != null:
			# Continue the same locked target and hold Q; never issue E/dash during binding.
			var c: Node3D = main.leash.target
			if is_instance_valid(c):
				var to: Vector3 = c.global_position - p
				want = to.normalized() if to.length() > 1.0 else Vector3.ZERO
		else:
			Input.action_release("spectral_leash")
			if target == null or not is_instance_valid(target) or not target.is_available():
				target = null
				var best := INF
				for c in get_tree().get_nodes_in_group("cats"):
					if c.is_available():
						var d: float = p.distance_to(c.global_position)
						if d < best or (is_equal_approx(d, best) and (target == null or c.serial < target.serial)):
							best = d
							target = c
			if target != null:
				var to: Vector3 = target.global_position - p
				to.y = 0
				want = to.normalized() if to.length() > 0.6 else Vector3.ZERO
				# Save a meaningful return trip; do not spend near the pit, and do not bypass
				# hunting to wait for tired cats when an ordinary catch is already possible.
				if enabled and main.leash.target_reason(target) == "" and target.global_position.distance_to(main.pit.global_position) > 8.0:
					Input.action_press("spectral_leash")
					main.leash.begin_binding(target)
				elif to.length() <= RunState.value(RunState.CATCH_RANGE) * 0.95 and target.can_be_caught() and player._catch_windup <= 0:
					player._try_catch()
		if want.length_squared() > 0.01: want = World.steer(p, want.normalized(), 0.4, 1.4)
		if detour_left > 0:
			detour_left -= 1
			want = detour
		stalled += 1
		if stalled >= 36:
			if want.length_squared() > 0.01 and p.distance_to(previous) < 0.5 and detour_left <= 0:
				detour = want.rotated(Vector3.UP, PI * 0.5)
				detour_left = 36
			previous = p
			stalled = 0
		_press(want)
		samples += 1
		charge_sum += RunState.leash.charges
		await get_tree().physics_frame
		ticks += 1
	_press(Vector3.ZERO)
	Input.action_release("spectral_leash")
	var success: bool = main.pit.energy == 155
	print("LEASH_BALANCE " + JSON.stringify({"seed": seed_value, "leash": enabled, "assisted": assisted,
		"success": success, "state": main.flow.state_name(), "seconds": main.waves.run_time, "energy": main.pit.energy,
		"manual": manual, "spectral": spectral, "spectral_energy": spectral_energy,
		"spectral_nominal_energy": spectral_nominal_energy,
		"golden_manual": golden_manual, "golden_spectral": golden_spectral, "fat": fat_uses, "ghost": ghost_uses,
		"mean_charges": charge_sum / maxi(1, samples), "cancelled_windups": RunState.leash.cancelled_windups,
		"cancelled_flights": RunState.leash.cancelled_flights, "duplicates": duplicate}))
	var integrity := not duplicate and golden_spectral == 0 and (manual + spectral == RunState.ledger.offerings)
	print("checks: 1    failures: %d\nRESULT: %s" % [0 if integrity else 1, "ALL PASS" if integrity else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if integrity else 1)

func _offering(o: Dictionary) -> void:
	if seen.has(o["id"]): duplicate = true
	seen[o["id"]] = true
	if o["manual"]:
		manual += 1
		if o["species"] == CatRegistry.GOLDEN: golden_manual += 1
	else:
		spectral += 1
		spectral_energy += o["after"] - o["before"]
		spectral_nominal_energy += o["energy"]
		if o["species"] == CatRegistry.GOLDEN: golden_spectral += 1
		if o["species"] == CatRegistry.FAT: fat_uses += 1
		if o["species"] == CatRegistry.GHOST: ghost_uses += 1

func _facing() -> Vector3:
	var f: Vector3 = -player.model_root.global_transform.basis.z
	f.y = 0
	return f.normalized()

func _press(dir: Vector3) -> void:
	var local := dir.rotated(Vector3.UP, -player._camera_yaw)
	for a in ["move_left", "move_right", "move_up", "move_down"]: Input.action_release(a)
	if local.length_squared() < 1e-4: return
	local = local.normalized()
	if local.x > 0: Input.action_press("move_right", local.x)
	if local.x < 0: Input.action_press("move_left", -local.x)
	if local.z > 0: Input.action_press("move_down", local.z)
	if local.z < 0: Input.action_press("move_up", -local.z)
