extends Node
const Film := preload("res://scenes/presentation/intro_cinematic.tscn")
var checks := 0
var failures := 0
var endings: Array[bool] = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[PASS] " if ok else "[FAIL] ", label)
func _profile() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at("user://"):
		if not f.ends_with(".log"): out[f] = FileAccess.get_sha256("user://"+f)
	return out
func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	get_viewport().push_input(e)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var original := [RunState.run_number,RunState.run_seed,RunState.ledger,RunState.experience,RunState.upgrades,RunState._streams.duplicate()]
	var files := _profile()
	var film = Film.instantiate()
	add_child(film)
	film.finished.connect(func(skipped: bool): endings.append(skipped))
	check(not film.visible and not film.running,"instantiating never starts gameplay or plays unattended")
	film.start(false)
	check(film.cinema.own_world_3d and film.cinema.world_3d != get_viewport().world_3d,"rendered actors occupy a private 3D world")
	check(film.stage.find_children("*","CollisionObject3D",true,false).is_empty(),"no hitbox, pickup or gameplay bodies in the cinematic")
	check(film.stage.right_socket.bone_name=="dagger" and film.stage.left_socket.bone_name=="arm_L" and film.stage.right_socket!=film.stage.left_socket,"two different native rig sockets")
	check(film.stage.blade.is_visible_in_tree() and film.stage.staff.is_visible_in_tree(),"katana and staff visible together in the opening run")
	var old_x: float = film.stage.hero.position.x
	film._process(2.01)
	check(film.stage.hero.position.x>old_x+2.0 and film.stage._players[film.stage.foes[0]].assigned_animation=="death","forward travel plus contact death, first Feral")
	film._process(2.07)
	check(film.stage.bolt.visible and film.stage.bolt.position.distance_to(film.stage.staff.tip_position())>.03,"second attack travels from the real staff-tip socket")
	film._process(.24)
	check(film.stage._players[film.stage.foes[1]].assigned_animation=="death","second Feral falls after magic reaches it")
	film._process(2.48)
	check(not film.stage.blade.visible and not film.stage.staff.visible and film.stage.cats[0].visible,"weapons put away while carrying the living cat")
	film._process(3.2)
	check(film.stage.cats[0].position.distance_to(film.stage.ALTAR)<.36 and film.stage.cats[1].position.distance_to(film.stage.ALTAR)<.40 and film.stage.sigil.visible,"both cats reach the lit altar")
	check(not film.stage.boss.visible,"boss is withheld until the reverse shot")
	film._process(2)
	check(film.stage.boss.visible and film.stage.blade.visible and film.stage.staff.visible,"real Great One model revealed opposite the armed hero")
	film._process(5)
	check(endings == [false] and not film.running and not film.visible,"natural completion reports once and hides the film")
	film.skip()
	check(endings.size()==1,"double completion cannot route twice")
	for k in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]:
		film.start(true)
		_key(k)
		check(not film.running and endings.back(),"immediate keyboard skip: %s"%k)
	for b in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_START]:
		film.start(false)
		var event := InputEventJoypadButton.new()
		event.button_index = b
		event.pressed = true
		get_viewport().push_input(event)
		check(not film.running and endings.back(),"immediate controller skip: %s"%b)
	film.start(true)
	film._process(1.9)
	check(not film.stage.slash.visible,"reduced mode suppresses contact streak")
	film.skip_button.pressed.emit()
	check(not film.running,"pointer skip button uses same dismissal")
	Pause.request(&"intro_cinematic_test_hold")
	film.start(false)
	var before: float = film.elapsed
	await get_tree().process_frame
	await get_tree().process_frame
	check(film.elapsed>before and get_tree().paused,"host pause remains; visual clock still advances")
	_key(KEY_ESCAPE)
	check(not film.running and Pause.holds(&"intro_cinematic_test_hold"),"skip never releases another system's pause")
	Pause.release(&"intro_cinematic_test_hold")
	check(original==[RunState.run_number,RunState.run_seed,RunState.ledger,RunState.experience,RunState.upgrades,RunState._streams.duplicate()] and files == _profile(),"no run start, seed stream, progression object, or durable profile mutation")
	print("checks: ", checks)
	print("RESULT: ", "ALL PASS" if failures==0 else "FAIL")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
