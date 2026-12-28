class_name FirstRunGuide
extends CanvasLayer
const PadMenu := preload("res://scripts/ui/pad_menu.gd")
const Hints := preload("res://scripts/ui/input_hints.gd")
const CoverProfile := preload("res://scripts/ui/grimoire_cover_profile.gd")
const CoverArt := preload("res://scripts/ui/grimoire_cover_art.gd")
## A short, first-run grimoire. Presentation only: one named pause reason, no run data.
## Saved only after Skip / Finish; replay never consumes another modal's pause.
## Headless tests suppress it unless running the disposable first-launch journey.

signal closed
const REASON := &"first_run_guide"
const CONFIG_PATH := "user://first_run_guide.cfg"
const CONFIG_CAP := 16384
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const MAIN_SCENE := "res://scenes/world/ritual_clearing.tscn"
const PAGES := [
	{
		"chapter": "I  /  THE CLEARING", "title": "The stolen dawn.",
		"body": "Five cats once guarded this land. When demons possessed them, morning never came. Now people call them gods.\n\nBring cats to the pit to draw a demon out. Break all five seals to bring back the dawn.",
		"key": "{move_spaced}", "action": "Explore the four districts",
		"note": "Stand still on an omen seal to choose a hunt. Your last choice tips the odds of which god wakes.",
		"caption": "FIVE GUARDIANS. FIVE SEALS."
	},
	{
		"chapter": "II  /  THE OFFERING", "title": "Catch. Carry. Offer.",
		"body": "When the catch prompt appears, press {interact} and stay close. Carry the cat to the central pit; the compass points home.\n\nFace the pit and line up the dotted arc. Press {interact} to throw. A miss frees the cat; land the offering to feed the ritual and summon the boss.",
		"key": "{interact}", "action": "Catch nearby  /  throw at the pit",
		"note": "Carrying slows you and shortens dashes. An amber ring warns a thief may knock your cat loose.",
		"caption": "A SMALL PASSENGER. A LARGE RESPONSIBILITY."
	},
	{
		"chapter": "III  /  THE HUNT", "title": "Keep moving. Strike back.",
		"body": "In RUN, the dagger attacks nearby foes automatically. Aim at the cursor with {attack_mouse} (dagger) or {cast_mouse} (staff). Strike straight ahead with {attack_key} or {cast_key}.\n\nUse {dash} to dash clear of marked attacks.",
		"key": "{attack_mouse} / {ATTACK_KEY}  ·  {cast_mouse} / {CAST_KEY}", "action": "Dagger  ·  Ritual cast  ·  {DASH} dash",
		"note": "District foes differ. Pale chevrons: retreat. Amber ears: hunting your carried cat.",
		"caption": "BLADE AND RITE. KEEP MOVING."
	},
	{
		"chapter": "IV  /  THE GRIMOIRE", "title": "Shape your own build.",
		"body": "Collect the green XP left by enemies. Level up and choose from a random offer of upgrade cards: lean into damage, speed, or a mixture.\n\nHealth does not regenerate on its own. Some cat offerings and max-health upgrades can restore it. Protect what you have; recovery is not guaranteed.",
		"key": "GREEN XP", "action": "Collect  →  level up  →  choose a card",
		"note": "A fast ritual and a powerful fighter are different builds. Your choices change how the run feels.",
		"caption": "NO TWO PILGRIMAGES NEED BE ALIKE"
	},
	{
		"chapter": "V  /  THE AWAKENING", "title": "Break the seal.",
		"body": "Avoid the paw. Leave a filled disc, enter a hollow ring or sidestep a charge. Strike when the mark fades. A fallen demon leaves a living cat.\n\nFor a second hunt, offer your marked cat and earn the first blessing.",
		"key": "YOU ARE READY", "action": "Find the freed guardians in the Bestiary.",
		"note": "During a hunt, press {pause}. Choose Practice Clearing to train or How to Play to reread the grimoire.",
		"caption": "BROKEN SEALS LEAVE ECHOES"
	}
]

## Instance-local path makes test/capture preferences independent of the player's file.
var config_path: String = CONFIG_PATH
var page_index: int = 0
var last_save_error: Error = OK
var _root: Control
var _book: Panel
var _chapter: Label
var _title: Label
var _body: Label
var _key: Label
var _action: Label
var _note: Label
var _caption: Label
var _counter: Label
var _help: Label
var _previous: Button
var _next: Button
var _language: Button
var _skip: Button
var _art: Engraving
var _rule: ColorRect
var _body_source := ""
var _return_focus: Control
var _replay := false
var _cover_profile := CoverProfile.new()
var _cover_tracker: Node
var _cover_test_session := false
var _cover_art: CoverArt
var _cover_button: Button

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("first_run_guide")
	_build()
	_root.hide()
	get_viewport().size_changed.connect(_layout)
	Accessibility.text_size_changed.connect(_layout)
	Language.changed.connect(_refresh_hints)
	Hints.watch_changes(_refresh_hints)
	_bind_cover.call_deferred()
	_auto_open.call_deferred()

func _exit_tree() -> void:
	Pause.release(REASON)

## An actual ordinary challenge observer, not a second run model. The helper
## is scene-local; test opt-in must use both independently named sidecars in
## the disposable headless journey (never the player's profile).
func use_test_cover_profile(path: String) -> bool:
	var sandbox := OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	if DisplayServer.get_name() != "headless" or _cover_profile.loaded or sandbox.is_empty() or sandbox == "." \
			or OS.get_user_data_dir().simplify_path() != sandbox or not FileAccess.file_exists("user://.disposable-journey") \
			or path != "user://" + path.get_file() or not path.get_file().begins_with("grimoire_cover_test_") or not path.ends_with(".json"):
		return false
	_cover_test_session = true
	_cover_profile = CoverProfile.new(path)
	return true

func _bind_cover() -> void:
	if not is_inside_tree() or not is_instance_valid(get_parent()): return
	var tracker := get_parent().get_node_or_null("ChallengeTracker")
	if not is_instance_valid(tracker) or not tracker.has_signal("changed") or not tracker.has_method("available") or not tracker.has_method("snapshot"): return
	_cover_tracker = tracker
	if not tracker.changed.is_connected(_sync_cover): tracker.changed.connect(_sync_cover)
	_sync_cover()

func _cover_context() -> bool:
	return is_inside_tree() and (_cover_test_session or DisplayServer.get_name() != "headless") and is_instance_valid(_cover_tracker) \
		and get_tree().current_scene == get_parent() and RunState.is_ordinary_clearing() and _cover_tracker.available()

func _sync_cover() -> void:
	if not _cover_context():
		_refresh_cover_ui()
		return
	if not _cover_profile.loaded: _cover_profile.load_local()
	# Only the tracker's validated, durably saved terminal last result. Its
	# live per-run results may already say completed, but that is not eligible.
	var snapshot: Dictionary = _cover_tracker.snapshot()
	if not _cover_profile.is_unlocked() and not _cover_profile.read_only and not snapshot.get("read_only", true) and snapshot.get("error", ERR_UNAVAILABLE) == OK:
		var last: Variant = snapshot.get("last")
		if last is Dictionary: _cover_profile.unlock_from_last(last)
	_refresh_cover_ui()
	if is_open(): _layout()

func _toggle_cover() -> void:
	if not is_open() or not _replay or not _cover_context() or not _cover_profile.is_unlocked(): return
	var style := CoverProfile.ORIGINAL if _cover_profile.selected() == CoverProfile.MOONBOUND else CoverProfile.MOONBOUND
	_cover_profile.choose(style)
	_refresh_cover_ui()
	_layout()

func _refresh_cover_ui() -> void:
	if not is_instance_valid(_cover_art) or not is_instance_valid(_cover_button): return
	var context := _cover_context() and _cover_profile.loaded
	var active := context and _cover_profile.selected() == CoverProfile.MOONBOUND
	_cover_art.visible = active
	_cover_button.visible = _replay and context
	_cover_button.disabled = not context or not _cover_profile.is_unlocked()
	if not context or _cover_profile.read_only:
		_cover_button.text = "Cover unavailable"
		_cover_button.tooltip_text = "Cover settings are read-only."
	elif not _cover_profile.is_unlocked():
		_cover_button.text = "Cover locked"
		_cover_button.tooltip_text = "Complete the Three hand offerings trial in a finished run to unlock the Moonbound binding."
	else:
		_cover_button.text = "Cover: Moonbound" if active else "Cover: Original"
		_cover_button.tooltip_text = "Return to the original binding. Cosmetic only." if active else "Equip the Moonbound binding. Cosmetic only."
	if context and _cover_profile.last_error != OK and not _cover_profile.read_only:
		_cover_button.tooltip_text = "Could not save your cover choice. The previous cover remains."
	# Preserve the old focus chain exactly when this optional control is absent
	# or disabled; otherwise insert one native focusable button in footer order.
	var enabled := _cover_button.visible and not _cover_button.disabled
	_previous.focus_next = _cover_button.get_path() if enabled else _next.get_path()
	_next.focus_previous = _cover_button.get_path() if enabled else _previous.get_path()
	_cover_button.focus_previous = _previous.get_path()
	_cover_button.focus_next = _next.get_path()
	_cover_art.queue_redraw()

func is_open() -> bool:
	return is_instance_valid(_root) and _root.visible

func _decode_config(text: String) -> Dictionary:
	var parsed:=SafeFile.decode_config(text,1)
	if parsed.state!=SafeFile.VALID:return parsed
	var cfg:ConfigFile=parsed.data
	if not cfg.has_section_key("guide","seen") or not cfg.get_value("guide","seen") is bool:
		return {"state":SafeFile.CORRUPT}
	return parsed

func has_seen_guide() -> bool:
	var loaded := SafeFile.load_file(config_path,CONFIG_CAP,_decode_config)
	var config:Variant=loaded.data
	return config is ConfigFile and bool(config.get_value("guide","seen",false))

func should_auto_open() -> bool:
	# The isolated test tree stands in for a display in the first-launch journey. An ordinary
	# headless suite still never opens the book or writes a player preference.
	var interactive: bool = DisplayServer.get_name() != "headless" or get_tree().get_meta(&"disposable_first_launch_display", false) == true
	if not interactive or DevMode.enabled() or RunState.is_slice() or get_tree().current_scene!=get_parent() or get_parent().scene_file_path!=MAIN_SCENE:return false
	var loaded:=SafeFile.load_file(config_path,CONFIG_CAP,_decode_config)
	# A newer/unreadable preference must not cause an older build to nag
	# and attempt to write it every launch. The manual guide still works.
	if loaded.read_only and loaded.error==ERR_UNAVAILABLE and loaded.data==null:return false
	var config:Variant=loaded.data
	return not (config is ConfigFile and bool(config.get_value("guide","seen",false)))

func _auto_open() -> void:
	if should_auto_open():
		open_guide()

func open_guide(replay: bool = false) -> void:
	if is_open():
		return
	_return_focus = get_viewport().gui_get_focus_owner()
	_replay = replay
	_sync_cover()
	page_index = 0
	Pause.request(REASON)
	_root.show()
	_show_page()
	_next.grab_focus()

func previous_page() -> void:
	if not is_open():
		return
	page_index = maxi(0, page_index - 1)
	_show_page()

func next_page() -> void:
	if not is_open():
		return
	if page_index == PAGES.size() - 1:
		finish()
	else:
		page_index += 1
		_show_page()

## Both explicit exit routes remember the choice, unlike closing the application early.
func finish() -> void:
	if not is_open():
		return
	var loaded := SafeFile.load_file(config_path,CONFIG_CAP,_decode_config)
	if loaded.read_only:
		last_save_error=ERR_UNAVAILABLE
	else:
		var config:ConfigFile=loaded.data if loaded.data is ConfigFile else ConfigFile.new()
		config.set_value("profile","version",1)
		config.set_value("guide","seen",true)
		last_save_error=SafeFile.commit(config_path,config.encode_to_text(),CONFIG_CAP,_decode_config,loaded.sha).error
	if last_save_error != OK:
		push_warning("First-run guide could not save its preference (%s). It may appear next launch." % error_string(last_save_error))
	_root.hide()
	Pause.release(REASON)
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	closed.emit()

func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if PadMenu.is_pad(event):
		PadMenu.route(event, _book, finish)
		return
	GamepadControls.note_device(event)
	# GUI handles mouse clicks and Tab/Enter focus. All other game keys are swallowed.
	# Space must not turn pages: it is the attack key the player may still be holding.
	if event is InputEventKey:
		if event.keycode in [KEY_TAB, KEY_ENTER, KEY_KP_ENTER]:
			return
		if event.is_action_pressed("pause") and not event.echo:
			finish()
		elif event.pressed and not event.echo:
			match event.keycode:
				KEY_ESCAPE: finish()
				KEY_LEFT: previous_page()
				KEY_RIGHT: next_page()
		get_viewport().set_input_as_handled()
	elif event is InputEventAction:
		if event.action == &"ui_accept": return # synthetic native GUI gesture from PadMenu
		if event.is_action_pressed("pause"):
			finish()
		get_viewport().set_input_as_handled()

func _show_page() -> void:
	var p: Dictionary = PAGES[page_index]
	_chapter.text = p.chapter
	_title.text = p.title
	_caption.text = p.caption
	_counter.text = "%02d  /  %02d" % [page_index + 1, PAGES.size()]
	_previous.disabled = page_index == 0
	_next.text = ("RETURN TO PAUSE" if _replay else "BEGIN THE RITUAL") if page_index == PAGES.size() - 1 else "NEXT  →"
	_skip.text = "CLOSE" if page_index == PAGES.size() - 1 else "SKIP GUIDE"
	_art.page = page_index
	_art.queue_redraw()
	_refresh_hints()
	if _previous.disabled and _previous.has_focus():
		_next.grab_focus()

func _refresh_hints() -> void:
	var p: Dictionary = PAGES[page_index]
	_body.text = Hints.text(p.body) if "{" in p.body else String(p.body)
	_key.text = Hints.text(p.key)
	_action.text = Hints.text(p.action) if "{" in p.action else String(p.action)
	_note.text = Hints.text(p.note) if "{" in p.note else String(p.note)
	if page_index == 2 and Hints.using_pad():
		_body.text = Hints.text("In RUN, the dagger attacks nearby foes automatically. Aim with the right stick: {attack_mouse} strikes with the dagger, {cast_mouse} fires the staff. Keep moving with the left stick.\n\nUse {dash} to dash clear of marked attacks.")
		_key.text = Hints.text("{attack_mouse}  ·  {cast_mouse}")
	_body_source = _body.text
	_help.text = tr("D-pad / LS · Move    A · Select    B / Start · Close") if Hints.using_pad() else Hints.text("GAME PAUSED   ·   ← →  pages   ·   {pause}  close   ·   Tab / Enter  select")
	_layout()

func _label(parent: Node, serif: bool = false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", RitualCard.INK)
	if serif:
		label.add_theme_font_override("font", RitualCard.serif())
	parent.add_child(label)
	return label

func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("352719") if state in ["hover", "pressed"] else Color("1e1711")
		box.border_color = RitualCard.GOLD_BRIGHT if state in ["focus", "hover"] else Color(RitualCard.GOLD_DIM, 0.6)
		box.set_border_width_all(1)
		box.set_corner_radius_all(2)
		button.add_theme_stylebox_override(state, box)
	button.add_theme_color_override("font_color", RitualCard.INK)
	button.add_theme_color_override("font_hover_color", RitualCard.GOLD_BRIGHT)
	button.add_theme_color_override("font_focus_color", RitualCard.GOLD_BRIGHT)
	button.add_theme_color_override("font_disabled_color", Color(RitualCard.INK_SOFT, 0.3))
	_book.add_child(button)
	return button

func _build() -> void:
	_root = Control.new()
	_root.name = "Grimoire"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dusk := ColorRect.new()
	dusk.set_anchors_preset(Control.PRESET_FULL_RECT)
	dusk.color = Color("100d16")
	dusk.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dusk)
	_book = Panel.new()
	_book.name = "Book"
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("211a13")
	paper.border_color = RitualCard.GOLD_DIM
	paper.set_border_width_all(1)
	paper.shadow_color = Color(0, 0, 0, 0.65)
	paper.shadow_size = 24
	_book.add_theme_stylebox_override("panel", paper)
	_root.add_child(_book)
	_cover_art = CoverArt.new()
	_cover_art.name = "MoonboundBinding"
	_cover_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover_art.hide()
	_book.add_child(_cover_art) # below all original text, diagram and buttons
	_chapter = _label(_book, true)
	_chapter.add_theme_color_override("font_color", RitualCard.GOLD)
	_title = _label(_book, true)
	_body = _label(_book)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_constant_override("line_spacing", 4)
	_key = _label(_book, true)
	_key.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_key.add_theme_color_override("font_color", RitualCard.GOLD_BRIGHT)
	_action = _label(_book)
	_action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note = _label(_book)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_color_override("font_color", RitualCard.INK_SOFT)
	_caption = _label(_book, true)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override("font_color", RitualCard.GOLD)
	_counter = _label(_book, true)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_color_override("font_color", RitualCard.GOLD)
	_help = _label(_book)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help.add_theme_color_override("font_color", RitualCard.INK_SOFT)
	_art = Engraving.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(_art)
	_rule = ColorRect.new()
	_rule.color = Color(RitualCard.GOLD_DIM, 0.6)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(_rule)
	_previous = _button("←  BACK")
	_previous.pressed.connect(previous_page)
	_next = _button("NEXT  →")
	_next.pressed.connect(next_page)
	# Native names stay readable even if the system initially chose the wrong language.
	_language = _button("English / Русский")
	_language.name = "LanguageSwitch"
	_language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_language.pressed.connect(func() -> void: Language.choose("en" if Language.current == "ru" else "ru"))
	_skip = _button("SKIP GUIDE")
	_skip.pressed.connect(finish)
	_cover_button = _button("Cover locked")
	_cover_button.name = "GrimoireCoverToggle"
	_cover_button.pressed.connect(_toggle_cover)
	_cover_button.hide()
	_previous.focus_next = _next.get_path()
	_next.focus_next = _skip.get_path()
	_skip.focus_next = _language.get_path()
	_language.focus_next = _previous.get_path()
	_language.focus_previous = _skip.get_path()
	_previous.focus_previous = _language.get_path()
	_next.focus_previous = _previous.get_path()
	_skip.focus_previous = _next.get_path()

func _place(control: Control, rect: Rect2, k: float) -> void:
	control.position = rect.position * k
	control.size = rect.size * k

## Work in window pixels, then convert to the project's stretched canvas. The text stays
## readable at 800x600 rather than being halved by the 1600px design viewport.
func _layout() -> void:
	_arrange()
	# Wrapping Labels recalculate their minimum height after a width/font change.
	# Shrink their rects to the authored size after the deferred minimum has settled.
	# One bounded pass (not a frame loop) also covers a live locale or DPI change.
	_arrange.call_deferred()

func _arrange() -> void:
	if not is_inside_tree() or not is_instance_valid(_book):
		return
	var scale_x := maxf(get_viewport().get_final_transform().get_scale().x, 0.01)
	var k := 1.0 / scale_x
	var screen := get_viewport().get_visible_rect().size / k
	var w := minf(1060.0, screen.x - 40.0)
	var h := minf(640.0, screen.y - 36.0)
	_book.position = (screen - Vector2(w, h)) * 0.5 * k
	_book.size = Vector2(w, h) * k
	var small := w < 850.0
	var pad := 28.0 if small else 44.0
	var left_w := w * (0.18 if Accessibility.large_text else 0.31)
	var text_x := pad + left_w + 30.0
	var compact_type := small and Accessibility.large_text
	if compact_type: text_x = pad
	var text_w := w - text_x - pad
	# Keep both paragraphs, but omit a full empty line at the compact font size.
	var displayed := tr(_body_source).replace("\n\n", "\n") if compact_type else _body_source
	if _body.text != displayed: _body.text = displayed
	for label in [_body, _action]:
		label.add_theme_font_size_override("font_size", Accessibility.type_px((17 if small else 19) * k))
	_title.add_theme_font_size_override("font_size", Accessibility.type_px((32 if small else 39) * k))
	_chapter.add_theme_font_size_override("font_size", Accessibility.type_px(14 * k))
	_key.add_theme_font_size_override("font_size", Accessibility.type_px(18 * k))
	_note.add_theme_font_size_override("font_size", Accessibility.type_px((14 if small else 16) * k))
	_caption.add_theme_font_size_override("font_size", Accessibility.type_px(12 * k))
	_counter.add_theme_font_size_override("font_size", Accessibility.type_px(17 * k))
	_help.add_theme_font_size_override("font_size", Accessibility.type_px(11 * k))
	for button in [_previous, _next]:
		button.add_theme_font_size_override("font_size", Accessibility.type_px(15 * k))
	_language.add_theme_font_size_override("font_size", Accessibility.type_px(13 * k))
	_skip.add_theme_font_size_override("font_size", Accessibility.type_px(11 * k))
	var chapter_x := pad + 54 if compact_type else pad
	# Reserve genuine breathing room around both native language names at large text.
	_place(_chapter, Rect2(chapter_x, 24, w - chapter_x - pad - 291, 24), k)
	_place(_language, Rect2(w - pad - 280, 19, 152, 32), k)
	_place(_skip, Rect2(w - pad - 120, 19, 120, 32), k)
	_place(_title, Rect2(pad, 62, w - pad * 2, 48), k)
	_place(_art, Rect2(pad, 13, 44, 44) if compact_type else Rect2(pad, 133, left_w, h - 300), k)
	# In a narrow large-type book the engraving becomes a chapter seal.
	# Its decorative motto yields the full column to actionable text.
	_caption.visible = not compact_type
	_key.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if compact_type else TextServer.AUTOWRAP_OFF
	_place(_caption, Rect2(pad, h - 157, left_w, 48), k)
	_place(_body, Rect2(text_x, 133, text_w, h - 365), k)
	_place(_key, Rect2(text_x, h - 224, text_w, 28), k)
	_place(_action, Rect2(text_x, h - (196 if Accessibility.large_text else 192), text_w, 38), k)
	# The two-line hunt legend needs a few extra physical pixels above the footer.
	var note_offset := 143 if Accessibility.large_text else 149
	if page_index == 2 and Accessibility.large_text and not compact_type: note_offset = 152
	_place(_note, Rect2(text_x, h - note_offset, text_w, 54), k)
	if compact_type:
		_place(_title, Rect2(pad, 57, text_w, 48), k)
		var key_pixels := _key.get_theme_font("font").get_string_size(tr(_key.text), HORIZONTAL_ALIGNMENT_LEFT, -1, _key.get_theme_font_size("font_size")).x / k
		var key_w := clampf(ceilf(key_pixels + 4), text_w * 0.23, text_w * 0.49)
		_place(_key, Rect2(pad, h - 201, key_w, 42), k)
		_place(_action, Rect2(pad + key_w + 12, h - 201, text_w - key_w - 12, 42), k)
		_place(_note, Rect2(pad, h - 145, text_w, 42), k)
		# Anchor the footer; shape each localized row at its final width, then
		# allocate the remaining area to the body. The second pass handles wrap.
		var note_h := ceilf(_note.get_combined_minimum_size().y / k)
		var note_y := h - 88 - 5 - note_h
		var row_h := ceilf(maxf(_key.get_combined_minimum_size().y, _action.get_combined_minimum_size().y) / k)
		var row_y := note_y - 6 - row_h
		_place(_key, Rect2(pad, row_y, key_w, row_h), k)
		_place(_action, Rect2(pad + key_w + 12, row_y, text_w - key_w - 12, row_h), k)
		_place(_note, Rect2(pad, note_y, text_w, note_h), k)
		_place(_body, Rect2(pad, 119, text_w, maxf(1, row_y - 124)), k)
	_place(_rule, Rect2(pad, h - 88, w - 2 * pad, 1), k)
	_place(_previous, Rect2(pad, h - 72, 136, 42), k)
	_place(_next, Rect2(w - pad - 205, h - 72, 205, 42), k)
	_place(_counter, Rect2(w * 0.5 - 55, h - 66, 110, 30), k)
	# A single optional toggle fits in the unused footer gap; it never reflows
	# the instructional pages or moves their primary Back/Next controls.
	if _cover_button.visible:
		var cover_x := pad + 144.0
		var cover_w := maxf(1.0, minf(180.0, w * 0.5 - 63.0 - cover_x))
		_cover_button.add_theme_font_size_override("font_size", Accessibility.type_px(11 * k))
		var font := _cover_button.get_theme_font("font")
		var fs := _cover_button.get_theme_font_size("font_size")
		while fs > 1 and font.get_string_size(tr(_cover_button.text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > (cover_w - 12) * k:
			fs -= 1
		_cover_button.add_theme_font_size_override("font_size", fs)
		_place(_cover_button, Rect2(cover_x, h - 72, cover_w, 42), k)
	_cover_art.position = Vector2.ZERO
	_cover_art.size = _book.size
	_cover_art.configure(k, Rect2(_art.position, _art.size))
	_place(_help, Rect2(pad, h - 24, w - pad * 2, 19), k)
	_art.queue_redraw()

## Original line engravings, drawn in a 240px square. No external images or assets.
class Engraving extends Control:
	var page := 0
	var ink := RitualCard.GOLD
	var faint := Color(RitualCard.GOLD_DIM, 0.55)
	func _draw() -> void:
		var s := minf(size.x, size.y) / 240.0
		draw_set_transform((size - Vector2.ONE * 240 * s) * 0.5, 0, Vector2.ONE * s)
		draw_arc(Vector2(120, 120), 110, 0, TAU, 120, faint, 1.0, true)
		draw_arc(Vector2(120, 120), 102, 0, TAU, 120, faint, 1.0, true)
		for i in 16:
			var angle := TAU * i / 16.0
			var v := Vector2.from_angle(angle)
			draw_line(Vector2(120, 120) + v * 104, Vector2(120, 120) + v * 109, ink, 1, true)
		match page:
			0:
				_cat(Vector2(120, 78), 0.65)
				_pit(Vector2(120, 157))
				for x in [99, 120, 141]:
					draw_line(Vector2(x, 112), Vector2(x, 134), faint, 1, true)
			1:
				_cat(Vector2(82, 100), 0.65)
				_pit(Vector2(142, 164))
				_line([Vector2(128, 77), Vector2(164, 96), Vector2(177, 123)], ink)
				_line([Vector2(168, 115), Vector2(177, 123), Vector2(180, 111)], ink)
			2:
				_blade()
				draw_arc(Vector2(116, 117), 69, -1.0, 1.7, 40, ink, 2, true)
				draw_arc(Vector2(116, 117), 78, -0.85, 1.45, 40, faint, 1, true)
				for i in 4:
					draw_line(Vector2(56 + i * 7, 156), Vector2(82 + i * 7, 156), faint, 1, true)
			3:
				for x in [60, 99, 138]:
					draw_rect(Rect2(x, 62, 44, 71), Color("241d15"))
					draw_rect(Rect2(x, 62, 44, 71), ink, false, 1.5)
					_line([Vector2(x + 9, 118), Vector2(x + 35, 118)], faint)
				_line([Vector2(75, 86), Vector2(81, 77), Vector2(89, 86), Vector2(81, 103), Vector2(75, 86)], ink)
				_line([Vector2(109, 101), Vector2(128, 80)], ink)
				_heart(Vector2(159, 89), 0.7)
				for i in 5:
					var pos := Vector2(82 + i * 20, 169 + sin(i) * 8)
					draw_circle(pos, 3, Color("a9c986"))
			4:
				_cat(Vector2(120, 109), 1.17)
				for i in 7:
					var angle := PI + PI * i / 6.0
					var v := Vector2.from_angle(angle)
					draw_line(Vector2(120, 94) + v * 66, Vector2(120, 94) + v * 79, ink, 1, true)
				_pit(Vector2(120, 186))
		# Tiny registration diamonds and an engraved baseline unify all five plates.
		for x in [15, 225]:
			_line([Vector2(x, 116), Vector2(x + 4, 120), Vector2(x, 124), Vector2(x - 4, 120), Vector2(x, 116)], ink)
	func _line(points: Array, color: Color) -> void:
		draw_polyline(PackedVector2Array(points), color, 1.5, true)
	func _cat(c: Vector2, s: float) -> void:
		var outline := [Vector2(-45, -7), Vector2(-45, -47), Vector2(-20, -29), Vector2(20, -29), Vector2(45, -47), Vector2(45, -7), Vector2(38, 21), Vector2(19, 36), Vector2(0, 41), Vector2(-19, 36), Vector2(-38, 21), Vector2(-45, -7)]
		var pts: Array = []
		for point in outline: pts.append(c + point * s)
		_line(pts, ink)
		for side in [-1, 1]:
			_line([c + Vector2(10 * side, 1) * s, c + Vector2(29 * side, -5) * s], RitualCard.GOLD_BRIGHT)
			for i in 3:
				draw_line(c + Vector2(26 * side, 15 + i * 3) * s, c + Vector2(55 * side, 8 + i * 10) * s, faint, 1, true)
		_line([c + Vector2(-5, 13) * s, c + Vector2(0, 18) * s, c + Vector2(5, 13) * s, c + Vector2(-5, 13) * s], ink)
		_line([c + Vector2(-12, 26) * s, c + Vector2(0, 30) * s, c + Vector2(12, 26) * s], faint)
	func _pit(c: Vector2) -> void:
		var pts := PackedVector2Array()
		for i in 49:
			var a := TAU * i / 48.0
			pts.append(c + Vector2(cos(a) * 59, sin(a) * 17))
		draw_polyline(pts, ink, 2, true)
		for i in 9:
			var x := -52.0 + i * 13
			draw_line(c + Vector2(x, 10), c + Vector2(x, 23), faint, 1, true)
		draw_arc(c + Vector2(0, -22), 6, 0, TAU, 24, ink, 1, true)
	func _blade() -> void:
		_line([Vector2(91, 145), Vector2(147, 63), Vector2(157, 48), Vector2(157, 71), Vector2(105, 156), Vector2(91, 145)], ink)
		draw_line(Vector2(101, 146), Vector2(153, 60), faint, 1, true)
		_line([Vector2(78, 140), Vector2(113, 163)], ink)
		_line([Vector2(90, 151), Vector2(75, 172), Vector2(83, 179), Vector2(99, 157)], ink)
	func _heart(c: Vector2, s: float) -> void:
		var pts: Array = []
		for p in [Vector2(0, -8), Vector2(-9, -15), Vector2(-18, -10), Vector2(-19, 0), Vector2(0, 20), Vector2(19, 0), Vector2(18, -10), Vector2(9, -15), Vector2(0, -8)]:
			pts.append(c + p * s)
		_line(pts, ink)
