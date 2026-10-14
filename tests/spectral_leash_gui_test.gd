extends Node3D
## Interactive fixture for real-window validation (not a human playtest). Existing game
## input is unchanged. F11 supplies two manual fixture offerings; F12 opens a level-up.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
var main: Node
var demo_demon: Enemy
var demo_cat: Node3D
var demon_demo := false
var demo_busy := false

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--demo-demon": demon_demo = true
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 515
	main = MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT": await get_tree().physics_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	main.player.health.grant_invulnerability(1e12)
	for c in get_tree().get_nodes_in_group("cats"): c.queue_free()
	await get_tree().physics_frame
	var player_at := Vector3(0, 0, 37)
	for x in range(-12, 13, 2):
		var p := Vector3(x, 0, 34)
		if World.is_free(p, 3.5):
			player_at = p
			break
	main.player.global_position = player_at
	for id in [CatRegistry.GHOST, CatRegistry.FAT, CatRegistry.NORMAL]: _offer(id)
	for entry in [[CatRegistry.NORMAL, Vector3(0, 0, -2)], [CatRegistry.FAT, Vector3(-2, 0, -1)],
		[CatRegistry.GHOST, Vector3(2, 0, -1)], [CatRegistry.GOLDEN, Vector3(0, 0, -6)]]:
		var c: Node3D = CAT.instantiate()
		c.definition = CatRegistry.get_species(entry[0])
		main.add_child(c)
		c.global_position = player_at + entry[1]
		c.state = c.State.TIRED
		c._tired_ms = 100000.0
		c.set_physics_process(false)
	print("LEASH_GUI fixture player=%s; choose blessing with 1; Q binding; F11 manual recharge; F12 level-up" % player_at)
	Events.offering_made.connect(func(o: Dictionary) -> void: print("LEASH_GUI offering " + JSON.stringify(o)))
	if demon_demo:
		Events.cat_stolen.connect(func(c: Node3D, by: Node3D) -> void:
			if c == demo_cat:
				by.set_physics_process(false)
				c.set_physics_process(true)
				print("LEASH_GUI stolen: ownership=%d charges=%d" % [c.ownership(), RunState.leash.charges]))
		Events.cat_freed.connect(func(c: Node3D, _by: Node3D) -> void:
			if c == demo_cat: c.set_physics_process(false))
		_prepare_demon_demo()

func _prepare_demon_demo() -> void:
	while not RunState.leash.unlocked or get_tree().paused: await get_tree().process_frame
	# The normal 1/2/3 choice has already happened; later XP cannot interrupt this demo.
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	for c in get_tree().get_nodes_in_group("cats"):
		if c.is_available() and c.definition.id == CatRegistry.NORMAL: demo_cat = c
		else: c.queue_free()
	_offer(CatRegistry.NORMAL)
	_offer(CatRegistry.NORMAL)
	demo_demon = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON), demo_cat.global_position)
	demo_demon.health.grant_invulnerability(1e12) # allow a visible theft despite autoattack
	demo_demon.state = demo_demon.State.CHASE
	demo_demon._cooldown = 0.0
	print("LEASH_GUI demon demo: Q rejects STOLEN; T frees it; G scripted moving Q + autoattack; B pending-grab race")

func _new_demo_cat() -> Node3D:
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(CatRegistry.NORMAL)
	main.add_child(c)
	c.global_position = main.player.global_position + Vector3(0, 0, -2)
	c.state = c.State.TIRED
	c._tired_ms = 100000.0
	c.set_physics_process(false)
	return c

func _wait_demo_idle() -> void:
	while RunState.leash.cooldown > 0.0 or not main.leash.flights.is_empty(): await get_tree().physics_frame

func _moving_demo() -> void:
	if demo_busy: return
	demo_busy = true
	await _wait_demo_idle()
	var c := _new_demo_cat()
	var shadow: Enemy = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.SHADOW_CREATURE), main.player.global_position + Vector3.RIGHT)
	shadow.health.grant_invulnerability(1e12)
	var attacks := [0]
	var on_attack := func(_yaw: float, _target: Node3D) -> void:
		if main.leash.target == c: attacks[0] += 1
	main.player.attack_started.connect(on_attack)
	var at: Vector3 = main.player.global_position
	Input.action_press("move_up")
	Input.action_press("spectral_leash")
	var began: bool = main.leash.begin_binding(c)
	for i in 14: await get_tree().physics_frame
	Input.action_release("move_up")
	print("LEASH_GUI motion: began=%s displacement=%.3fm still_binding=%s autoattacks=%d" % [began, main.player.global_position.distance_to(at), main.leash.target == c, attacks[0]])
	for i in 35: await get_tree().physics_frame
	Input.action_release("spectral_leash")
	main.player.attack_started.disconnect(on_attack)
	demo_busy = false

func _race_demo() -> void:
	if demo_busy: return
	demo_busy = true
	await _wait_demo_idle()
	_offer(CatRegistry.NORMAL)
	_offer(CatRegistry.NORMAL)
	demo_cat = _new_demo_cat()
	demo_demon = main.enemy_spawner.spawn(EnemyRegistry.get_enemy(EnemyRegistry.TINY_DEMON), demo_cat.global_position)
	demo_demon.health.grant_invulnerability(1e12)
	demo_demon.set_physics_process(false)
	var threats := CatThreats.of(get_tree())
	threats._left = 0.0
	threats.claim_nearest(demo_demon, demo_cat.global_position, 3.0, demo_demon.definition.steal_max_rarity)
	demo_demon._goal_cat = demo_cat
	demo_demon.goal = demo_demon.Goal.LOOSE_CAT
	Input.action_press("spectral_leash")
	main.leash.begin_binding(demo_cat)
	# Begin the real demon windup after the player's head start, without changing its timing.
	for i in 20: await get_tree().physics_frame
	demo_demon.state = demo_demon.State.WINDUP
	demo_demon._windup_kind = &"grab"
	demo_demon._timer = demo_demon.definition.steal_windup_ms
	demo_demon.set_physics_process(true)
	for i in 35: await get_tree().physics_frame
	Input.action_release("spectral_leash")
	print("LEASH_GUI race: leashed=%s demon_holds=%s claim_cleared=%s goal_cleared=%s" % [demo_cat.ownership() == demo_cat.Ownership.LEASH, demo_demon.is_holding(), threats.claimant_of(demo_cat) == null, demo_demon.goal_cat() == null])
	demo_busy = false

func _offer(id: StringName) -> void:
	var c: Node3D = CAT.instantiate()
	c.definition = CatRegistry.get_species(id)
	main.add_child(c)
	c.global_position = main.pit.global_position
	main.pit._swallow(c)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F11:
			_offer(CatRegistry.NORMAL)
			_offer(CatRegistry.NORMAL)
		if event.physical_keycode == KEY_F12:
			RunState.experience.add_xp(100)
		if demon_demo and event.physical_keycode == KEY_T and is_instance_valid(demo_demon):
			demo_demon.health._invuln_left = 0.0
			demo_demon.health.apply_damage(999, self)
		if demon_demo and event.physical_keycode == KEY_G: _moving_demo()
		if demon_demo and event.physical_keycode == KEY_B: _race_demo()
