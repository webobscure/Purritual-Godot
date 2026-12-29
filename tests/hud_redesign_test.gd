extends Node
## D16 HUD readable hierarchy in the shipped RUN scene. The observer probes
## intentionally use known event/state values; existing integration suites own
## combat, catch, receipt and unlock gameplay. No presentation timer is a
## substitute for those authoritative events.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
var checks := 0
var failures := 0
var main: Node
var hud: Node

func check(title: String, yes: bool, detail := "") -> void:
	checks += 1
	if not yes: failures += 1
	print("  [%s] %s%s" % ["PASS" if yes else "FAIL", title, ("  " + detail) if not detail.is_empty() else ""])

func settle(n: int = 6) -> void:
	for i in n: await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 2026
	main = MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.waves.active = false
	main.enemy_spawner.clear()
	main.player.auto_attack = false
	hud = main.get_node("HUD")
	var leash: SpectralLeashHud = hud.get_node("SpectralLeashHUD")
	await settle()
	check("locked contextual tools and empty interaction cue occupy no screen space",
		not leash.visible and not hud._harmony_hud.visible and not hud._carry_plate.visible)
	Events.player_hp_changed.emit(3, 10)
	check("the urgent HP bar observes the health event, exact count and fill",
		hud.hp_label.text == "HP  3 / 10" and hud._hp_bar.value == 3.0
		and hud._hp_bar.max_value == 10.0 and hud.hp_label.get_theme_color("font_color") == HudStyle.BLOOD)
	Events.player_hp_changed.emit(8, 12)
	check("healing and a new maximum move the same bar and remove low-health urgency",
		hud.hp_label.text == "HP  8 / 12" and hud._hp_bar.value == 8.0
		and hud._hp_bar.max_value == 12.0 and hud.hp_label.get_theme_color("font_color") == HudStyle.BONE)
	# Presentation-fixture unlock only; actual charges and unlock rules are tested separately.
	main.leash.state.unlocked = true
	main.leash.state.charges = main.leash.state.config.maximum_charges
	main.leash.state.cooldown = 0.6
	main.harmony.state.unlock()
	# Full history, still uncharged: two species and three hand offerings.
	main.harmony.state.accept(CatRegistry.NORMAL, true)
	main.harmony.state.accept(CatRegistry.FAT, true)
	main.harmony.state.accept(CatRegistry.NORMAL, true)
	main.harmony.state.accept(CatRegistry.FAT, false)
	main.harmony.state.accept(CatRegistry.NORMAL, false)
	main.leash.set_physics_process(false)
	main.harmony.set_physics_process(false)
	main.leash.refusal = "Golden must be carried"
	main.harmony.refusal = "Offer 3 species, including 2 by hand"
	main.player.set_physics_process(false) # hold known observation events during layout
	await _ability_marks()
	Events.player_carry_changed.emit(true)
	Events.offering_aim_changed.emit(&"adjust")
	Events.dash_changed.emit(0.35, 0.9, false, true)
	Events.ritual_cast_changed.emit(0.7, 2.4, false)
	var first_vitals_width := 0.0
	for resolution in [Vector2i(800, 600), Vector2i(1280, 720), Vector2i(1600, 900)]:
		get_window().size = resolution
		# Let both secondary rows refresh and containers settle, even under a
		# fixed clock and without relying on actual keyboard/mouse input.
		await get_tree().create_timer(0.2).timeout
		await settle()
		var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var k: float = get_viewport().get_final_transform().get_scale().x
		if resolution.x == 800:
			first_vitals_width = hud._vitals.size.x
		elif resolution.x == 1600:
			check("vitals refit downward after a larger window", hud._vitals.size.x < first_vitals_width)
		var panels: Array[Control] = [hud._vitals, hud._clock_plate, hud._altar, hud._cast_plate,
			hud._carry_plate, leash, hud._harmony_hud]
		var separated := true
		var occupied := 0.0
		for a in panels:
			var ar := a.get_global_rect()
			separated = separated and a.visible and view.encloses(ar)
			occupied += ar.size.x * ar.size.y
			for b in panels:
				if a != b: separated = separated and not ar.intersects(b.get_global_rect())
		check("%s: seven live plates are entirely visible and mutually disjoint" % resolution, separated)
		var key_px := float(leash.label.get_theme_font_size("font_size")) * k
		var harmony_px := float(int(RitualHarmonyHud.TEXT_SIZE * hud.corner_scale())) * k
		var history_px := float(int(RitualHarmonyHud.HISTORY_SIZE * hud.corner_scale())) * k
		check("%s: essential Q/F status at >=12px, history >=10px" % resolution,
			key_px >= 12.0 and harmony_px >= 12.0 and history_px >= 10.0, "%.1f / %.1f / %.1f px" % [key_px, harmony_px, history_px])
		check("%s: Q clearly says HOLD; cooldown is not manual recharge" % resolution,
			leash.label.text.begins_with("HOLD Q") and leash.label.text.contains("Manual")
			and leash.label.text.contains("CD 0.6s"))
		var occupied_history: Array = main.harmony.state.snapshot()["window"]
		var history_font := RitualCard.serif()
		var history_fs := int(RitualHarmonyHud.HISTORY_SIZE * hud.corner_scale())
		var every_token_fits := true
		for token in RitualHarmonyHud.SHORT.values():
			every_token_fits = every_token_fits and history_font.get_string_size(token, HORIZONTAL_ALIGNMENT_LEFT, -1, history_fs).x <= 25.0 * hud.corner_scale()
		check("%s: five occupied history slots and all species marks fit" % resolution,
			occupied_history.size() == 5 and not main.harmony.state.ready and every_token_fits
			and RitualHarmonyHud.SHORT[CatRegistry.FAT] == "FT")
		var detail := " ".join(hud._harmony_hud._detail_lines)
		check("%s: longest F refusal wraps in full and Q's actual refusal is present" % resolution,
			detail == main.harmony.refusal and leash.detail_label.visible and leash.detail_label.text == main.leash.refusal)
		var cam := get_viewport().get_camera_3d()
		var at := cam.unproject_position(main.player.global_position)
		var player_zone := Rect2(at - Vector2(118, 118), Vector2(236, 236))
		check("%s: centre/player compass and beacon region stays clear" % resolution,
			view.encloses(player_zone) and panels.all(func(p: Control) -> bool: return not p.get_global_rect().intersects(player_zone)), str(player_zone))
		print("LAYOUT ", str(resolution), " total plate area %.1f%% PLAY: " % (occupied / view.get_area() * 100.0),
			JSON.stringify(panels.map(func(p: Control) -> Array: return [p.name, str(p.get_global_rect())])))
	main.harmony.refusal = ""
	# The sixth delivery makes three species while two hand entries remain.
	main.harmony.state.accept(CatRegistry.BLACK, false)
	main.player.global_position = main.pit.global_position + Vector3(12, 0, 0)
	await settle()
	check("charged F is not READY out of range; the actual approach requirement is shown",
		main.harmony.state.ready and hud._harmony_hud._ready_status == "GO TO PIT"
		and hud._harmony_hud._detail.begins_with("Return within"))
	main.player.global_position = main.pit.global_position + Vector3(0, 0, 2)
	await settle()
	check("charged F becomes READY only within the allowed pit range",
		main.harmony.gameplay_reason().is_empty() and hud._harmony_hud._ready_status == "READY")
	main.player.control_enabled = false
	await settle()
	check("charged F reads LOCKED with the actual control lock", hud._harmony_hud._ready_status == "LOCKED")
	main.player.control_enabled = true
	Pause.request(&"hud_redesign_test")
	await settle()
	check("pause immediately hides both unlocked contextual tools", not leash.visible and not hud._harmony_hud.visible)
	Pause.release(&"hud_redesign_test")
	await settle()
	Events.level_state_changed.emit("BOSS_FIGHT")
	Events.boss_spawned.emit(null)
	Events.boss_hp_changed.emit(11, 42)
	await settle()
	check("boss uses actual HP; hunt rhythm hides, abilities remain and Q/F are suppressed by their phase",
		hud.boss_panel.visible and hud.boss_bar.value == 11.0 and hud.boss_bar.max_value == 42.0
		and hud.wave_phase_text().is_empty() and hud._cast_plate.visible and not leash.visible and not hud._harmony_hud.visible)
	var boss_rect: Rect2 = hud.boss_panel.get_global_rect()
	check("boss plate leaves health and clock clear", not boss_rect.intersects(hud._vitals.get_global_rect())
		and not boss_rect.intersects(hud._clock_plate.get_global_rect()))
	print("checks: %d    failures: %d" % [checks, failures])
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES PRESENT"))
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)


## Verify colors are not the only cue and the geometry never bounces between
## available, recharging and unavailable. Exercise the real shipping HUD.
func _ability_marks() -> void:
	var checkpoint := get_window().size
	var previous_pad := GamepadControls.pad_active
	var previous_lang := Language.current
	var previous_large := Accessibility.large_text
	for px in [Vector2i(850, 480), Vector2i(1280, 720)]:
		get_window().size = px
		for lang in ["ru", "en"]:
			Language.choose(lang)
			for large in [false, true]:
				Accessibility.choose_large_text(large)
				for pad in [false, true]:
					GamepadControls.pad_active = pad
					await settle()
					var initial: Rect2 = hud._cast_plate.get_global_rect()
					var ok := true
					for choice in range(3):
						var available := choice == 2
						var t := 0.6 if choice == 1 else 0.0
						Events.ritual_cast_changed.emit(t, 2.4, available)
						Events.dash_changed.emit(t, 0.9, available, false)
						await settle(3)
						for meter: HudStyle.AbilityMeter in [hud._cast_bar, hud._dash_bar]:
							var bg := meter.get_theme_stylebox("background")
							var fill := meter.get_theme_stylebox("fill")
							ok = ok and meter.mark == choice and meter.is_visible_in_tree()
							if choice == 1:
								ok = ok and bg is StyleBoxFlat and fill is StyleBoxFlat and meter.value > 0 and meter.value < 1
							else:
								ok = ok and bg is HudStyle.AbilityEtching and bg.sealed == available and fill is StyleBoxEmpty
						for label: Label in [hud._cast_status, hud._dash_status, hud._cast_name, hud._dash_name]:
							var font := label.get_theme_font("font")
							var words := String(TranslationServer.translate(label.text))
							var needed := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
							ok = ok and label.is_visible_in_tree() and needed <= label.size.x + 1 and initial.encloses(label.get_global_rect())
						ok = ok and hud._cast_plate.get_global_rect().is_equal_approx(initial)
					check("%s %s large=%s pad=%s: three truthful meter shapes; stable bounds; four labels fit" % [px,lang,large,pad], ok)
	get_window().size = checkpoint
	GamepadControls.pad_active = previous_pad
	Accessibility.choose_large_text(previous_large)
	Language.choose(previous_lang)
	await settle()
