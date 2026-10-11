extends Node3D
## The player dies holding a cat — every built species — or mid-catch, or empty-handed, on
## the shipped scene in RUN: the cat ends up on the ground beside the body as a loose cat,
## the hands and the carry anchor are empty, nothing reaches the pit, nothing scores, and
## the cats calm down once the cultist is gone. Then a restart after it all.
##
## run_all_tests.sh counts this test's log errors too (freeing a player or a scene with a
## cat on it is where a stale reference would show).

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")

var checks: int = 0
var failures: int = 0

func check(name: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", name, ("   " + detail) if detail != "" else ""])

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	print("=== PLAYER DEATH WITH A CAT ===")
	RunState.requested_mode = RunState.Mode.RUN
	await _empty_handed()
	for id in [CatRegistry.NORMAL, CatRegistry.FAT, CatRegistry.BLACK, CatRegistry.GHOST, CatRegistry.GOLDEN]:
		await _holding(id)
	await _mid_catch()
	await _restart_after()
	print("\n=================================")
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	print("=================================")
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _level() -> Node:
	var main := MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.spawner.set_enabled(false)
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	await get_tree().process_frame
	main.player.control_enabled = false
	main.player.global_position = Vector3(0, 0, 9)
	return main

func _kill(player: Node) -> void:
	var h: Health = player.get_node("Health")
	h.hp = 1
	h.apply_damage(1)

func _empty_handed() -> void:
	var main: Node = await _level()
	_kill(main.player)
	await _frames(5)
	check("empty-handed: the run is lost cleanly", main.flow.state_name() == "DEFEAT" and not main.player.is_carrying())
	main.queue_free()
	await get_tree().process_frame

func _holding(id: StringName) -> void:
	var main: Node = await _level()
	var player: CharacterBody3D = main.player
	var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(id))
	cat.global_position = player.global_position + Vector3(0.5, 0, 0)
	await _frames(2)
	cat.capture()
	cat.attach_to(player.carry_anchor)
	player._carried_cat = cat
	await _frames(10)
	var energy_before: int = main.pit.energy
	var sacrificed := []
	var on_sac := func(c: Node3D, _e: int) -> void: sacrificed.append(c)
	Events.cat_sacrificed.connect(on_sac)
	var carry_events := []
	var on_carry := func(c: bool) -> void: carry_events.append(c)
	Events.player_carry_changed.connect(on_carry)
	_kill(player)
	await _frames(2)
	var beside := Vector2(cat.global_position.x - player.global_position.x, cat.global_position.z - player.global_position.z).length()
	check("%s: dropped beside the body, not held, not thrown" % id,
		not player.is_carrying() and player.carry_anchor.get_child_count() == 0 and cat.get_parent() == get_tree().current_scene
		and cat.is_available() and not cat.is_thrown() and is_equal_approx(cat.global_position.y, 0.0) and beside < 1.2
		and cat.get_collision_layer_value(3) and carry_events == [false],
		"state %s, %.2f m from the body" % [cat.State.keys()[cat.state], beside])
	await get_tree().create_timer(2.5).timeout
	Events.cat_sacrificed.disconnect(on_sac)
	Events.player_carry_changed.disconnect(on_carry)
	check("%s: no energy, no sacrifice, and it is calm — not fleeing a dead cultist" % id,
		main.pit.energy == energy_before and sacrificed.is_empty() and not cat.has_scored()
		and not (cat.state in [cat.State.FLEE, cat.State.ALERT, cat.State.TIRED]),
		"state %s" % cat.State.keys()[cat.state])
	if id == CatRegistry.GHOST:
		check("the Ghost lands solid", cat.can_be_caught() and cat.get_collision_mask_value(1))
	main.queue_free()
	await get_tree().process_frame

func _mid_catch() -> void:
	var main: Node = await _level()
	var player: CharacterBody3D = main.player
	var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.GOLDEN))
	cat.global_position = player.global_position + Vector3(0.6, 0, 0)
	await _frames(2)
	player._try_catch()
	var winding: bool = player._catch_windup > 0.0
	_kill(player)
	await get_tree().create_timer(0.8).timeout
	check("dying mid-catch: the catch never closes and the cat stays loose",
		winding and not player.is_carrying() and cat.is_available() and player._catch_target == null)
	main.queue_free()
	await get_tree().process_frame

func _restart_after() -> void:
	var main: Node = await _level()
	var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.FAT))
	await _frames(2)
	cat.capture()
	cat.attach_to(main.player.carry_anchor)
	main.player._carried_cat = cat
	_kill(main.player)
	await _frames(10)
	main.queue_free()
	await get_tree().process_frame
	var again: Node = MAIN.instantiate()
	add_child(again)
	while again.flow.state_name() != "HUNT":
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	check("a new run after it starts clean: hunting, empty hands, energy 0",
		again.flow.state_name() == "HUNT" and not again.player.is_carrying() and again.pit.energy == 0)
	again.queue_free()
	await get_tree().process_frame
