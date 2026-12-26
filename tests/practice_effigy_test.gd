extends "res://tests/run_recap_test.gd"
## Physical pause-menu navigation and real LMB/RMB on the shipped training prop.
## Only stand positions are arranged; no invocation of attack, fan, hit or mark code.
const YARD := "res://scenes/training/training_clearing.tscn"
var accepted: Array[int] = []
var casualties := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_test_effigy.call_deferred()

func _test_effigy() -> void:
	print("=== PRACTICE EFFIGY ===")
	var old_language := Language.current
	Language._apply("en")
	get_window().size = Vector2i(1280, 720)
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _until_phase("HUNT")
	# Deliberately offer the real player Health while in RUN; the practice seam refuses.
	main.player.ritual_cast.set_practice_receiver(main.player.health, 0.4)
	check("ordinary RUN cannot bind a practice receiver", main.player.ritual_cast._practice_health == null)
	await _tap(KEY_ESCAPE)
	var menu: Node = main.get_node("PauseMenu")
	var launch := menu.find_child("PracticeClearing", true, false) as Button
	check("F5 -> Esc offers a visible practice entry", launch != null and launch.is_visible_in_tree())
	if launch != null:
		await _click_recap(launch)
		var confirm := menu.find_child("PracticeStart", true, false) as Button
		check("entering a new clearing requires explicit confirmation", confirm != null and confirm.is_visible_in_tree())
		if confirm != null:
			await _click_recap(confirm)
	for i in 120:
		var sc := get_tree().current_scene
		if is_instance_valid(sc) and sc.scene_file_path == YARD: break
		await _frames(1)
	var yard := get_tree().current_scene
	var entered := is_instance_valid(yard) and yard.scene_file_path == YARD
	check("actual change_scene opened the isolated PRACTICE clearing", entered and RunState.mode == RunState.Mode.PRACTICE)
	if entered:
		await _ticks(3)
		var dummy := yard.get_node_or_null("PracticeEffigy") as StaticBody3D
		check("one inert target, neither hostile, boss, nor cat", is_instance_valid(dummy)
			and not dummy.is_in_group("cats") and not dummy.is_in_group("enemies") and not dummy.is_in_group("boss"))
		if is_instance_valid(dummy): await _range_checks(yard, dummy)
	get_tree().current_scene = self
	Pause.clear_all()
	if is_instance_valid(yard): yard.queue_free()
	await _ticks(3)
	Language._apply(old_language)
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _range_checks(yard: Node, dummy: StaticBody3D) -> void:
	var actor: CharacterBody3D = yard.get_node("Player")
	var slate: Health = dummy.get_node("Health")
	var loose: Node3D = yard.cat
	var start_hp: int = actor.health.hp
	var same_cat := loose.get_instance_id()
	var mark_count := dummy.find_children("*", "", true, false).size()
	slate.damaged.connect(func(amount: int, _hp: int, from: Node) -> void:
		if from == actor: accepted.append(amount))
	slate.died.connect(func() -> void: casualties += 1)
	Events.enemy_died.connect(func(_who: Node3D, _xp: int) -> void: casualties += 1)
	check("idle target does not invent a hit, score or attack", not actor.auto_attack and not dummy.cast_mark.visible
		and not dummy.dagger_mark.visible and accepted.is_empty() and not dummy.sign.visible)
	await _stand(actor, dummy.get_node("NearFooting").global_position)
	check("two-line EN/RU guidance updates live at a readable distance", dummy.sign.visible and dummy.sign.text.contains("dagger"))
	Language._apply("ru")
	check("native Russian weapon names plus both controls", dummy.sign.text == "ЛКМ · кинжал вблизи\nПКМ · магия издали")
	var at := dummy.global_position
	await _click_ground(MOUSE_BUTTON_LEFT, at)
	check("LMB windup is not an accepted hit", actor.is_swinging() and accepted.is_empty() and not dummy.dagger_mark.visible)
	await _ticks(28)
	check("close LMB hits the production physics area once; only twin notches light", accepted == [actor.attack_area.damage]
		and dummy.dagger_mark.visible and not dummy.cast_mark.visible and slate.hp == slate.max_hp)
	await _stand(actor, dummy.get_node("FarFooting").global_position)
	await _ticks(55)
	await _click_ground(MOUSE_BUTTON_LEFT, at)
	await _ticks(25)
	check("real distant dagger swings but misses the far station", accepted.size() == 1)
	await _click_ground(MOUSE_BUTTON_RIGHT, at)
	check("RMB's real commitment cannot paint a mark before release", actor.ritual_cast.pending and not dummy.cast_mark.visible)
	await _ticks(22)
	check("from the same distance magic lands once and adds a distinct diamond", accepted == [actor.attack_area.damage, Balance.RITUAL_CAST_DAMAGE]
		and dummy.dagger_mark.visible and dummy.cast_mark.visible and actor.ritual_cast.last_hit_count == 1)
	await _stand(actor, at + Vector3.BACK * 7.0)
	check("outside the training station its caption clears", not dummy.sign.visible)
	await _ticks(250)
	check("engravings clear in bounded game time without allocating new nodes", not dummy.cast_mark.visible and not dummy.dagger_mark.visible
		and mark_count == dummy.find_children("*", "", true, false).size())
	await _click_ground(MOUSE_BUTTON_RIGHT, at)
	await _ticks(22)
	check("beyond both reaches neither a charged release nor its VFX can mark the slate", actor.ritual_cast.last_hit_count == 0
		and accepted.size() == 2 and not dummy.cast_mark.visible)
	await _stand(actor, dummy.get_node("NearFooting").global_position)
	slate.grant_invulnerability(350.0)
	await _click_ground(MOUSE_BUTTON_LEFT, at)
	await _ticks(30)
	check("rejected real Health damage creates neither a notch nor a hit", accepted.size() == 2 and not dummy.dagger_mark.visible)
	await _ticks(40)
	await _click_ground(MOUSE_BUTTON_LEFT, at)
	await _ticks(26)
	check("another legal strike works after rejection/reset with full slate health", accepted.size() == 3 and dummy.dagger_mark.visible
		and slate.hp == slate.max_hp and slate.is_alive())
	check("non-hostile training never yields deaths, XP, ritual energy, upgrades, or bestiary events", casualties == 0
		and RunState.experience.total_xp == 0 and RunState.experience.pending == 0 and RunState.upgrades.owned().is_empty()
		and RunState.ledger.offerings == 0 and yard.get_node("RitualPit").energy == 0
		and yard.get_node_or_null("BestiaryRecorder") == null)
	check("the same real practice cat and player are unharmed", is_instance_valid(yard.cat) and yard.cat.get_instance_id() == same_cat
		and yard.cat.is_available() and actor.health.hp == start_hp)
	actor.ritual_cast.reset()
	check("run reset forgets the practice receiver", actor.ritual_cast._practice_health == null)

func _stand(actor: CharacterBody3D, at: Vector3) -> void:
	actor.global_position = Vector3(at.x, 0, at.z)
	actor.velocity = Vector3.ZERO
	await _ticks(3)

func _click_ground(button: MouseButton, at: Vector3) -> void:
	await _frames(1)
	var window_at := get_viewport().get_final_transform() * get_viewport().get_camera_3d().unproject_position(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = window_at
		e.global_position = window_at
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
