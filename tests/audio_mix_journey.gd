class_name AudioMixJourney
extends "res://tests/gamepad_menu_journey.gd"
## Separate disposable processes boot the real F5 project. Compare the same
## production Oracle encounter at default volume and master-muted. No audio
## capture in headless mode: verify the actual mixing graph, not the speakers.
const SOUND_IDS := [&"master", &"environment", &"effects", &"music"]
const SOUND_BUSES := [&"Master", &"Ritual Environment", &"Ritual Effects", &"Ritual Music"]
var mix: Node
var menu: Node
var stage: String

func _initialize() -> void:
	call_deferred("_journey")

func _levels() -> Array:
	return SOUND_IDS.map(func(id: StringName) -> int: return mix.volume(id))

func _buses_match() -> bool:
	for i in SOUND_IDS.size():
		var idx := AudioServer.get_bus_index(SOUND_BUSES[i])
		var p := int(mix.volume(SOUND_IDS[i]))
		if idx < 0 or AudioServer.is_bus_mute(idx) != (p == 0): return false
		if i != 0 and AudioServer.get_bus_send(idx) != &"Master": return false
		if p > 0 and not is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(idx)), p / 100.0): return false
	return true

func _journey() -> void:
	if not expect(_isolated(), "exact disposable profile"): return
	root.size = Vector2i(800,600)
	stage = OS.get_environment("PURRITUAL_AUDIO_STAGE")
	var main := await arrival(MAIN)
	if main == null or not await hunt(main): return
	menu = main.get_node("PauseMenu")
	mix = root.get_node("AudioManager")
	run_state = root.get_node("RunState")
	events = root.get_node("Events")
	var acc: Node = root.get_node("Accessibility")
	var raw_save := FileAccess.get_file_as_string(acc.FILE)
	var initial: Array = [0,60,80,70] if stage == "muted" else [100,100,100,100]
	if not expect(_levels() == initial and _buses_match(), "actual bus levels restored before the first sound"): return
	await press(START)
	if not await reach(menu._settings): return
	await press(A)
	var lang := root.get_node("Language")
	var ru: bool = stage in ["set","future","invalid"]
	if ru != (lang.current == "ru"):
		if not await click(menu._russian if ru else menu._english): return
	# Audio shares a horizontal row with Graphics and Local profile.
	# D-pad down now lands on the centre column; move left within that row.
	for j in 16:
		if menu._sound.has_focus() or menu._graphics_button.has_focus() or menu._profile_button.has_focus(): break
		await press(DOWN)
	if not await reach(menu._sound, LEFT, 3): return
	await press(A)
	var panel: Control = menu._sound_page
	var lower := []
	var raise := []
	var rows := []
	for id: StringName in SOUND_IDS:
		var row := panel.find_child(String(id).capitalize(), true, false)
		rows.append(row)
		lower.append(row.get_node("Lower"))
		raise.append(row.get_node("Raise"))
	if not expect(paused and panel.is_visible_in_tree() and lower[0].has_focus(), "audio subpage takes focus but no new pause"): return
	for size in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size = size
		await ticks(3)
		var fits := root.get_visible_rect().grow(1).encloses(panel.get_global_rect())
		for i in rows.size():
			var row: Control = rows[i]
			var title: Label = row.get_child(0)
			var value: Label = row.get_node("Value")
			var ink := title.get_theme_font("font").get_string_size(title.tr(title.text), HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
			var rect := row.get_global_rect().grow(1)
			fits = fits and title.size.x >= ink - 1 and rect.encloses(lower[i].get_global_rect()) and rect.encloses(raise[i].get_global_rect()) and not title.get_global_rect().intersects(lower[i].get_global_rect()) and value.text == "%d%%" % initial[i]
		var first: Label = rows[0].get_child(0)
		if not expect(fits and panel.tr("Music") == ("Музыка" if ru else "Music") and first.tr(first.text) == ("Общая громкость" if ru else "Master volume"), "localized rows, labels, buttons and figures fit %s" % size): return

	if stage == "corrupt":
		if not expect(raw_save==FileAccess.get_file_as_string(acc.FILE+".bak") and FileAccess.get_file_as_string(acc.FILE+".corrupt")=="partial", "corrupt audio current restored from previous exact valid bytes; original retained"):return
		await press(A)
		if not expect(_levels() == [90,100,100,100] and _buses_match() and not panel._note.visible and FileAccess.get_file_as_string(acc.FILE)!=raw_save and FileAccess.get_file_as_string(acc.FILE+".bak")==raw_save, "recovered settings remain writable and audio changes durably"): return
		_finish()
		return
	if stage in ["future","oversize"]:
		await press(A)
		if not expect(_levels() == [90,100,100,100] and _buses_match() and panel._note.is_visible_in_tree() and FileAccess.get_file_as_string(acc.FILE) == raw_save, "unwritable configuration preserved; audio still changes for this session"): return
		var music_error: int = mix.choose_volume(&"music",0)
		if not expect(music_error != OK and mix.volume(&"music")==0 and AudioServer.is_bus_mute(AudioServer.get_bus_index(SOUND_BUSES[3])) and FileAccess.get_file_as_string(acc.FILE)==raw_save, "music remains session-mutable without overwriting protected future/oversize profile bytes"): return
		_finish()
		return
	if stage == "invalid":
		await press(A)
		if not expect(_levels() == [90,100,100,100] and _buses_match() and not panel._note.visible, "invalid field uses safe default; valid v1 remains writable"): return
		_finish()
		return
	if stage == "set":
		for _i in 10: await press(A)
		if not expect(_levels() == [0,100,100,100] and lower[0].has_focus() and _buses_match(), "master mute keeps child levels, mute truly silences even while paused"): return
		await press(DOWN)
		if not expect(lower[1].has_focus(), "environment minus reached by D-pad"): return
		for _i in 4: await press(A)
		await press(DOWN)
		if not expect(lower[2].has_focus(), "effects minus reached by D-pad"): return
		for _i in 3: await press(A)
		await press(RIGHT); await press(A)
		await press(LEFT); await press(DOWN)
		if not expect(lower[3].has_focus(), "music minus reached by D-pad"): return
		for _i in 3: await press(A)
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(acc.FILE))
		if not expect(_levels() == [0,60,80,70] and _buses_match() and data.get("extras") == "keep" and not panel._note.visible, "independent bus gains saved without overwriting existing v1 options"): return
		await key(KEY_ESCAPE)
		if not expect(paused and menu._sound.has_focus() and menu._settings_page.visible, "Escape returns to the Audio launcher in Settings"): return
		_finish()
		return
	# Both branches exercise a per-channel hard mute, restoration and lower/raise
	# on an existing voice. Admission is not a proxy for audibility.
	await press(DOWN)
	if not expect(lower[1].has_focus(), "environment level selected"): return
	mix.stop_all()
	mix.play_environment("boss_summon")
	var player: AudioStreamPlayer = mix._players[0]
	var stream := player.stream
	var admissions := int(mix.admitted)
	for _i in int(initial[1] / 10): await press(A)
	if not expect(AudioServer.is_bus_mute(AudioServer.get_bus_index(SOUND_BUSES[1])) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(SOUND_BUSES[2])) and AudioServer.is_bus_mute(0) == (stage == "muted") and player.bus == SOUND_BUSES[1] and player.stream == stream and mix.admitted == admissions, "muting environment does not alter held voice or the effects bus"): return
	await press(RIGHT)
	for _i in int(initial[1]/10): await press(A)
	if not expect(_levels() == initial and _buses_match(), "unmute restores exactly the selected levels"): return
	await press(B)
	if not expect(menu._sound.has_focus() and menu._settings_page.visible and paused, "B returns to invoking button without resuming"): return
	await press(B); await press(B)
	if not expect(not paused and main == current_scene, "second and third Back return to the same live hunt"): return
	main.player.auto_attack = false
	mix.stop_all()
	# Cross one true altar stage (energy is a fixture). Its real stage event uses
	# the Environment bus; the Oracle's staff has a separate transient on Effects.
	main.pit.add_energy(ceili(float(main.pit.target_energy) * float(root.get_node("Balance").RITUAL_STAGES[0])))
	var voice := _find_voice("ritual_pulse")
	if not expect(voice != null and voice.bus == SOUND_BUSES[1] and main.pit._stage >= 1, "real altar stage fires its environmental pulse"): return
	if not expect(voice.stream == mix._bank["ritual_pulse"], "world pulse uses the original bank stream"): return
	mix.stop_all()
	# A production boss at this fixed, in-range spot avoids unrelated navigation.
	# Every warning, attack and accepted wound is still the actual controller.
	var boss: Node = load("res://scenes/entities/bosses/veiled_oracle.tscn").instantiate()
	main.add_child(boss)
	boss.global_position = main.player.global_position + Vector3(3.65,0,0)
	boss.set_fight_active(true)
	var hp := int(main.player.health.hp)
	var first_tick := -1
	var release := -1
	var end := -1
	var readable := true
	var actual_routing := false
	var tell: Node = boss.get_node("OracleSeal")
	for i in 550:
		await ticks(1)
		var state: String = boss.current_state_name()
		if state in ["pulse_windup","pulse_active"]:
			readable = readable and tell.is_visible_in_tree() and tell.get_node("InnerSeal").is_visible_in_tree() and not tell.get_node("OuterSeal").is_visible_in_tree() and tell.outer_radius == 4.1 and tell.inner_radius == 0 and tell._inks[0][1].albedo_color.a >= 0.8
		if state == "pulse_windup" and first_tick < 0: first_tick = i
		if state == "pulse_active" and release < 0:
			release = i
			var v := _find_voice("staff_plant")
			actual_routing = v != null and v.bus == SOUND_BUSES[2] and v.stream == mix._bank["staff_plant"]
		if state == "recovery":
			end = i
			break
	if not expect(actual_routing and _buses_match(), "Oracle pulse still uses Effects, even while Master is muted"): return
	if not expect(readable and end > release and release > first_tick and first_tick >= 0 and not tell.visible, "visible full warning and hit window; cleared in recovery"): return
	if not expect(main.player.health.hp == hp-1 and boss.pulse_accepted_hits == 1, "one actual wound; silence never changes gameplay"): return
	print("TRACE warning=%d active=%d damage=%d" % [release-first_tick,end-release,hp-main.player.health.hp])
	boss.set_fight_active(false)
	_finish()

func _find_voice(event: String) -> AudioStreamPlayer:
	for i in mix._voices.size():
		if mix._voices[i].get("event") == event: return mix._players[i]
	return null

func _finish() -> void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,stage])
	quit(0)
