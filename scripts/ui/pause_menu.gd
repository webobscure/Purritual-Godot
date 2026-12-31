class_name PauseMenu
extends CanvasLayer
const FolioStyle := preload("res://scripts/ui/field_ui_style.gd")
const MenuStyle := preload("res://scripts/ui/menu_liturgy.gd")
# Resolve locally: Project Manager Run can reuse a pre-update class cache.
const PilgrimJournal := preload("res://scripts/world/pilgrim_map_state.gd")
const PadMenu := preload("res://scripts/ui/pad_menu.gd")
const Hints := preload("res://scripts/ui/input_hints.gd")
## The player's pause (Stage D7-A): ESC during play stops the game under a small panel —
## PAUSED, RESUME, RESTART RUN — and ESC again, or RESUME, goes on.
##
## One pause model: this is one more reason held with Pause (&"player_pause"), so the tree
## is paused exactly as the level-up and the Ritual Blessing pause it — physics, the player,
## cats, enemies, shots, timers, tweens, particles and the sound players all stop — and it is
## clear again when this reason and every other is let go.
##
## With the level-up or the Blessing open, ESC is theirs: they take every key but R, F10 and
## F1, so it never reaches this panel, and the choice stays exactly as it was. The panel
## only opens in play (HUNT, the ritual completing, the summon, the boss fight), never over
## the victory or the defeat, nor during the intro's few seconds, and never while another
## pause is held. While it is up, the ModalDirector waits (it opens nothing in a paused
## tree); a choice that came due opens once play resumes. RESTART RUN is the restart R does (RunState.restart_run()).

const KeyBindings := preload("res://scripts/ui/key_bindings.gd")
const PilgrimMapPage := preload("res://scripts/ui/pilgrim_map_page.gd")
const Loadout := preload("res://scripts/ui/run_loadout.gd")
const OfferingHistory := preload("res://scripts/ui/offering_history.gd")
const RunHistoryPage := preload("res://scripts/ui/run_history_page.gd")
const TrialsPage := preload("res://scripts/ui/optional_challenges_page.gd")
const ReportCard := preload("res://scripts/ui/run_report_card.gd")
const Book := preload("res://scripts/bestiary/book.gd")
const AudioSettings := preload("res://scripts/ui/audio_settings.gd")
const GraphicsSettings := preload("res://scripts/ui/graphics_settings.gd")
const ProfilePage := preload("res://scripts/ui/profile_transfer_page.gd")
const CreditsPage := preload("res://scripts/ui/credits_page.gd")
const REASON := &"player_pause"
const PLAY_STATES := ["HUNT", "RITUAL_COMPLETE", "BOSS_SUMMON", "BOSS_FIGHT"]
const AMBER := Color(1.0, 0.64, 0.26)
const STONE := Color(0.1, 0.06, 0.13, 0.97)

var _sound: Button
var _sound_page: AudioSettings
var _graphics_button: Button
var _graphics_page: GraphicsSettings
var _profile_button: Button
var _profile_page: ProfilePage
var _credits_button: Button
var _credits_page: CreditsPage
var _state: String = ""
var _root: Control
var _resume: Button
var _guide: Button
var _equipment: Button
var _loadout: Loadout
var _history_button: Button
var _history: OfferingHistory
var _run_history_button: Button
var _run_history: RunHistoryPage
var _trials_button: Button
var _trials: TrialsPage
var _large_text: CheckButton
var _text_note: Label
var _motion: CheckButton
var _motion_note: Label
var _controls: Button
var _bindings: KeyBindings
var _settings: Button
var _settings_page: VBoxContainer
var _menu: VBoxContainer
var _english: CheckBox
var _russian: CheckBox
var _storage_hint: Label
const PRACTICE := "res://scenes/training/training_clearing.tscn"
var _practice: Button
var _practice_page: VBoxContainer
var _practice_cancel: Button
var _practice_error: Label
var _map_button: Button
var _map_page: PilgrimMapPage
var _bestiary: Button
var _book: Book
var _centre: CenterContainer
var _replay: Button
var _restart: Button
var _title: Label
var _hint: Label
var _phase_label: Label
var _health_line: Label
var _ritual_line: Label
var _health_meter: ProgressBar
var _ritual_meter: ProgressBar

## How often the panel was opened, for tests.
var opened: int = 0

func _ready() -> void:
	layer = 15                  # over the HUD and the fade (10), under the choice screens (20, 21)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("pause_menu")
	Events.level_state_changed.connect(_on_level_state)
	_build()
	_root.visible = false
	get_viewport().size_changed.connect(_layout)
	Accessibility.text_size_changed.connect(_sync_text)
	_sync_text()

func _exit_tree() -> void:
	if is_open():
		Pause.release(REASON)

func is_open() -> bool:
	return is_instance_valid(_root) and _root.visible

## Play is running and nothing else holds the game: the moment ESC may pause it.
func can_pause() -> bool:
	return _state in PLAY_STATES and not get_tree().paused

func _input(event: InputEvent) -> void:
	if not is_open(): return
	# A selectable read-only notice can consume Escape to clear its native
	# selection. The player-pause action must still close this folio first.
	if _credits_page.visible and not PadMenu.is_pad(event) and event.is_action_pressed("pause") and not event.is_echo():
		_close_credits()
		get_viewport().set_input_as_handled()
		return
	if not PadMenu.is_pad(event): return
	# A replayed grimoire is a sibling above this layer with its own pause.
	if Pause.holds(&"first_run_guide"): return
	if _map_page.visible: PadMenu.route(event, _map_page, _close_map)
	elif _book.visible: PadMenu.route(event, _book, _book.close)
	elif _run_history.visible: PadMenu.route(event, _run_history, _run_history.close)
	elif _trials.visible: PadMenu.route(event, _trials, _trials.close)
	elif _bindings.visible: PadMenu.route(event, _bindings, _bindings.pad_back)
	elif _loadout.visible: PadMenu.route(event, _loadout, _close_loadout)
	elif _history.visible: PadMenu.route(event, _history, _close_history)
	elif _profile_page.visible:
		if not _profile_page.picker_open(): PadMenu.route(event, _profile_page, _profile_page.request_back)
	elif _credits_page.visible: PadMenu.route(event, _credits_page, _close_credits)
	elif _sound_page.visible: PadMenu.route(event, _sound_page, _close_sound)
	elif _graphics_page.visible: PadMenu.route(event, _graphics_page, _close_graphics)
	elif _settings_page.visible: PadMenu.route(event, _settings_page, _close_settings)
	elif _practice_page.visible: PadMenu.route(event, _practice_page, _close_practice)
	else: PadMenu.route(event, _menu, resume)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause") or event.is_echo():
		return
	if is_open():
		if _map_page.visible: _close_map()
		elif _book.visible: _book.close()
		elif _run_history.visible: _run_history.close()
		elif _trials.visible: _trials.close()
		elif _loadout.visible: _close_loadout()
		elif _history.visible: _close_history()
		elif _bindings.visible: _close_controls()
		elif _profile_page.visible: _profile_page.request_back()
		elif _credits_page.visible: _close_credits()
		elif _sound_page.visible: _close_sound()
		elif _graphics_page.visible: _close_graphics()
		elif _settings_page.visible: _close_settings()
		elif _practice_page.visible: _close_practice()
		else: resume()
		get_viewport().set_input_as_handled()
	elif can_pause():
		open()
		get_viewport().set_input_as_handled()

func open() -> void:
	if is_open() or not can_pause():
		return
	opened += 1
	Pause.request(REASON)
	_root.visible = true
	_replay.visible = RunState.can_replay_clearing()
	_practice.visible = RunState.is_ordinary_clearing()
	_map_button.visible = _practice.visible and get_parent().has_node("PilgrimMapState")
	_history_button.visible = RunState.is_ordinary_clearing()
	var records:=get_parent().get_node_or_null("RunHistoryRecorder")
	_run_history_button.visible=records!=null and records.available()
	var challenges:=get_parent().get_node_or_null("ChallengeTracker")
	_trials_button.visible=challenges!=null and challenges.available()
	_map_button.focus_neighbor_right=_trials_button.get_path() if _trials_button.visible else NodePath("")
	_bestiary.focus_neighbor_right=(_map_button if _map_button.visible else _trials_button).get_path() if _map_button.visible or _trials_button.visible else NodePath("")
	_trials_button.focus_neighbor_left=(_map_button if _map_button.visible else _bestiary).get_path()
	_trials_button.focus_neighbor_bottom=(_run_history_button if _run_history_button.visible else (_history_button if _history_button.visible else _equipment)).get_path()
	_history_button.focus_neighbor_right=_run_history_button.get_path() if _run_history_button.visible else NodePath("")
	_run_history_button.focus_neighbor_top=(_trials_button if _trials_button.visible else (_map_button if _map_button.visible else _bestiary)).get_path()
	_equipment.focus_neighbor_right = _history_button.get_path() if _history_button.visible else NodePath("")
	_history_button.focus_neighbor_top = (_map_button if _map_button.visible else _bestiary).get_path()
	_guide.focus_neighbor_bottom = (_practice if _practice.visible else _bestiary).get_path()
	_bestiary.focus_neighbor_top = (_practice if _practice.visible else _guide).get_path()
	_restart.text = "NEW RUN" if _replay.visible else "RESTART RUN"
	_refresh_phase()
	_layout()
	_resume.grab_focus()

func resume() -> void:
	if not is_open():
		return
	if _map_page.visible: _close_map()
	if _book.visible: _book.close()
	if _run_history.visible: _run_history.close()
	if _trials.visible: _trials.close()
	if _loadout.visible: _close_loadout()
	if _history.visible: _close_history()
	if _bindings.visible: _close_controls()
	if _profile_page.visible: _close_profile()
	if _credits_page.visible: _close_credits()
	if _sound_page.visible: _close_sound()
	if _graphics_page.visible: _close_graphics()
	if _settings_page.visible: _close_settings()
	if _practice_page.visible: _close_practice()
	_root.visible = false
	Pause.release(REASON)

func restart_run() -> void:
	_root.visible = false
	Pause.release(REASON)
	RunState.restart_run()

func _on_level_state(s: String) -> void:
	_state = s
	if is_open() and not s in PLAY_STATES:
		resume()

## Use authored logical size independently of the 3D viewport. Rects and
## font size are native layout, not scaled texture or painted hit targets.
func _layout() -> void:
	var viewport_width := _root.get_viewport_rect().size.x
	_menu.custom_minimum_size.x = minf(1090.,viewport_width-100.)
	_settings_page.custom_minimum_size.x = minf(1040.,viewport_width-100.)
	_title.add_theme_font_size_override("font_size",Accessibility.type_px(47))
	_phase_label.add_theme_font_size_override("font_size",Accessibility.type_px(25))
	_health_line.add_theme_font_size_override("font_size",Accessibility.type_px(20))
	_ritual_line.add_theme_font_size_override("font_size",Accessibility.type_px(20))
	for b in [_resume, _guide, _practice, _bestiary, _map_button, _trials_button, _equipment, _history_button, _run_history_button, _settings, _restart, _replay]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_tile: bool = b in [_bestiary,_map_button,_trials_button,_equipment,_history_button,_run_history_button]
		b.custom_minimum_size = Vector2(0,80 if b==_resume else (72 if is_tile else 56))
		b.add_theme_font_size_override("font_size",Accessibility.type_px(32 if b==_resume else (23 if is_tile else 26)))
	_hint.add_theme_font_size_override("font_size",Accessibility.type_px(20))

func _refresh_phase() -> void:
	_phase_label.text = {"HUNT":"Hunt in progress","RITUAL_COMPLETE":"Ritual complete","BOSS_SUMMON":"Guardian approaches","BOSS_FIGHT":"Guardian fight"}.get(_state,"Hunt in progress")
	# Read-only snapshot of the actual paused player and ritual. No simulation
	# writes, fake values, extra pause reason or per-frame updates.
	var hero:=get_parent().get_node_or_null("Player")
	var health:=hero.get_node_or_null("Health") if hero!=null else null
	var altar:=get_parent().get_node_or_null("RitualPit")
	_health_line.get_parent().visible=health!=null and altar!=null
	if health==null or altar==null:return
	_health_meter.max_value=maxi(1,int(health.get("max_hp")))
	_health_meter.value=clampi(int(health.get("hp")),0,int(_health_meter.max_value))
	_health_line.text=tr("HP  %d / %d") % [int(_health_meter.value),int(_health_meter.max_value)]
	_ritual_meter.max_value=maxi(1,int(altar.get("target_energy")))
	_ritual_meter.value=clampi(int(altar.get("energy")),0,int(_ritual_meter.max_value))
	_ritual_line.text=tr("ENERGY  %d / %d") % [int(_ritual_meter.value),int(_ritual_meter.max_value)]

func _status_meter(col: VBoxContainer,title: Label,tint: Color)->ProgressBar:
	title.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	title.add_theme_color_override("font_color",MenuStyle.LOW)
	col.add_child(title)
	var meter:=ProgressBar.new()
	meter.show_percentage=false;meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	meter.custom_minimum_size.y=9.
	var rail:=StyleBoxFlat.new();rail.bg_color=Color("#14282d")
	var fill:=StyleBoxFlat.new();fill.bg_color=tint
	meter.add_theme_stylebox_override("background",rail)
	meter.add_theme_stylebox_override("fill",fill)
	col.add_child(meter)
	return meter

func _build() -> void:
	_root = Control.new()
	_root.name = "Pause"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dusk := ColorRect.new()
	dusk.set_anchors_preset(Control.PRESET_FULL_RECT)
	dusk.color = Color(MenuStyle.NIGHT,0.38)
	dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dusk)
	var centre := CenterContainer.new()
	_centre = centre
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	var col := VBoxContainer.new()
	_menu = col
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	centre.add_child(col)
	MenuStyle.mount_frame(col)
	_title = Label.new()
	_title.text = "PAUSED"
	_title.add_theme_color_override("font_color",MenuStyle.BONE)
	_phase_label = Label.new()
	_phase_label.add_theme_color_override("font_color",MenuStyle.GOLD)
	MenuStyle.header(col,_title,_phase_label)
	MenuStyle.separator(col)
	_resume = _button("RESUME")
	MenuStyle.paint(_resume,"Resume",true)
	_resume.pressed.connect(resume)
	col.add_child(_resume)
	_guide = _button("HOW TO PLAY")
	MenuStyle.paint(_guide,"Guide",false,true)
	_guide.pressed.connect(_open_guide)
	var dispatch:=HBoxContainer.new()
	dispatch.add_theme_constant_override("separation",16)
	col.add_child(dispatch)
	var field_actions:=VBoxContainer.new()
	field_actions.add_theme_constant_override("separation",6)
	field_actions.custom_minimum_size.x=530.
	dispatch.add_child(field_actions)
	field_actions.add_child(_guide)
	_practice = _button("PRACTICE CLEARING")
	MenuStyle.paint(_practice,"Practice",false,true)
	_practice.name = "PracticeClearing"
	_practice.pressed.connect(_open_practice)
	field_actions.add_child(_practice)
	var status:=VBoxContainer.new()
	status.name="PausedRunStatus"
	status.add_theme_constant_override("separation",7)
	status.alignment=BoxContainer.ALIGNMENT_CENTER
	status.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	dispatch.add_child(status)
	_health_line=Label.new()
	_health_line.name="HealthReadout"
	_health_meter=_status_meter(status,_health_line,Color("#d49c7a"))
	_ritual_line=Label.new()
	_ritual_line.name="RitualReadout"
	_ritual_meter=_status_meter(status,_ritual_line,Color("#81baa9"))
	_bestiary = _button("BESTIARY")
	MenuStyle.tile(_bestiary,"Bestiary")
	_bestiary.pressed.connect(_open_bestiary)
	MenuStyle.separator(col)
	var library := HBoxContainer.new()
	library.alignment = BoxContainer.ALIGNMENT_CENTER
	library.add_theme_constant_override("separation", 12)
	col.add_child(library)
	library.add_child(_bestiary)
	_map_button = _button("PILGRIM MAP")
	MenuStyle.tile(_map_button,"Map")
	_map_button.name = "PilgrimMapButton"
	_map_button.hide()
	_map_button.pressed.connect(_open_map)
	library.add_child(_map_button)
	# Three optional folio entries in this horizontal row; no extra menu height.
	_trials_button=_button("PERSONAL TRIALS")
	MenuStyle.tile(_trials_button,"Trials")
	_trials_button.name="PersonalTrialsButton"
	_trials_button.hide()
	_trials_button.pressed.connect(_open_trials)
	library.add_child(_trials_button)
	_map_button.focus_neighbor_left = _bestiary.get_path()
	_map_button.focus_neighbor_top = _practice.get_path()
	_trials_button.focus_neighbor_top = _practice.get_path()
	_bestiary.focus_neighbor_right = _map_button.get_path()
	_map_page = PilgrimMapPage.new()
	_centre.add_child(_map_page)
	_map_page.closed.connect(_close_map)
	_equipment = _button("EQUIPMENT")
	MenuStyle.tile(_equipment,"Equipment")
	_equipment.name = "Equipment"
	_equipment.pressed.connect(_open_loadout)
	# Keep pause as short as before: a second horizontal folio entry, not a
	# new vertical menu line or a gameplay HUD element.
	var folios := HBoxContainer.new()
	folios.alignment = BoxContainer.ALIGNMENT_CENTER
	folios.add_theme_constant_override("separation", 12)
	col.add_child(folios)
	folios.add_child(_equipment)
	_history_button = _button("LAST OFFERINGS")
	MenuStyle.tile(_history_button,"Offerings")
	_history_button.name = "OfferingHistoryButton"
	_history_button.hide()
	_history_button.pressed.connect(_open_history)
	folios.add_child(_history_button)
	_history_button.focus_neighbor_left = _equipment.get_path()
	# A third horizontal folio entry; no additional pause-menu line.
	_run_history_button = _button("RUN HISTORY")
	MenuStyle.tile(_run_history_button,"History")
	_run_history_button.name="RunHistoryButton"
	_run_history_button.hide()
	_run_history_button.pressed.connect(_open_run_history)
	folios.add_child(_run_history_button)
	_run_history_button.focus_neighbor_left=_history_button.get_path()
	MenuStyle.separator(col)
	_settings = _button("SETTINGS")
	MenuStyle.paint(_settings,"Settings",false,true)
	_settings.name = "Settings"
	_settings.pressed.connect(_open_settings)
	col.add_child(_settings)
	_restart = _button("RESTART RUN")
	MenuStyle.paint(_restart,"Restart",false,true)
	_restart.pressed.connect(restart_run)
	var run_actions:=HBoxContainer.new()
	run_actions.add_theme_constant_override("separation",12)
	col.add_child(run_actions)
	run_actions.add_child(_restart)
	_replay = _button("REPLAY THIS CLEARING")
	MenuStyle.paint(_replay,"Replay",false,true)
	_replay.name = "ReplayClearing"
	_replay.tooltip_text = "Same paths and seals. Start again with full health and no upgrades."
	_replay.pressed.connect(func() -> void: RunState.replay_clearing(RunState.run_seed))
	run_actions.add_child(_replay)
	_replay.hide()
	_hint = Label.new()
	_hint.text = Hints.text("{PAUSE} — resume")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color",MenuStyle.LOW)
	col.add_child(_hint)
	_resume.focus_neighbor_bottom = _guide.get_path()
	_guide.focus_neighbor_top = _resume.get_path()
	_guide.focus_neighbor_bottom = _bestiary.get_path()
	_bestiary.focus_neighbor_top = _guide.get_path()
	_practice.focus_neighbor_top = _guide.get_path()
	_practice.focus_neighbor_bottom = _bestiary.get_path()
	_bestiary.focus_neighbor_bottom = _equipment.get_path()
	_map_button.focus_neighbor_bottom = _equipment.get_path()
	_equipment.focus_neighbor_top = _bestiary.get_path()
	_equipment.focus_neighbor_bottom = _settings.get_path()
	_history_button.focus_neighbor_bottom = _settings.get_path()
	_run_history_button.focus_neighbor_bottom=_settings.get_path()
	_settings.focus_neighbor_top = _equipment.get_path()
	_settings.focus_neighbor_bottom = _restart.get_path()
	_restart.focus_neighbor_top = _settings.get_path()
	_replay.focus_neighbor_top = _settings.get_path()
	_replay.focus_neighbor_left = _restart.get_path()
	_restart.focus_neighbor_right = _replay.get_path()
	_loadout = Loadout.new()
	_centre.add_child(_loadout)
	_loadout.closed.connect(_close_loadout)
	_history = OfferingHistory.new()
	_centre.add_child(_history)
	_history.closed.connect(_close_history)
	_build_practice()
	_build_settings()
	Language.changed.connect(_sync_language)
	Hints.watch_changes(_refresh_hint)
	_book = Book.new()
	_root.add_child(_book)
	_book.closed.connect(_return_from_bestiary)
	_run_history=RunHistoryPage.new()
	_root.add_child(_run_history)
	_run_history.closed.connect(_return_from_run_history)
	_trials=TrialsPage.new()
	_root.add_child(_trials)
	_trials.closed.connect(_return_from_trials)

# An explicit second action before throwing away a live hunt. Escape and initial
# keyboard focus are the safe choice; this page never acquires another pause.
func _build_practice() -> void:
	_practice_page = VBoxContainer.new()
	_practice_page.custom_minimum_size.x = 570
	_practice_page.add_theme_constant_override("separation", 16)
	_centre.add_child(_practice_page)
	var title := Label.new()
	title.text = "PRACTICE CLEARING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(title, AMBER, 32)
	_practice_page.add_child(title)
	var note := Label.new()
	note.text = "Entering practice ends this run. Train without enemies or rewards; your bestiary stays unchanged."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(note, HudStyle.BONE, 24)
	_practice_page.add_child(note)
	_practice_cancel = _button("STAY IN THIS RUN")
	_practice_cancel.name = "PracticeCancel"
	_practice_cancel.custom_minimum_size.y = 58
	_practice_cancel.add_theme_font_size_override("font_size", 24)
	_practice_cancel.pressed.connect(_close_practice)
	_practice_page.add_child(_practice_cancel)
	var start := _button("END RUN · ENTER PRACTICE")
	start.name = "PracticeStart"
	start.custom_minimum_size.y = 58
	start.add_theme_font_size_override("font_size", 24)
	start.pressed.connect(_start_practice)
	_practice_page.add_child(start)
	_practice_error = Label.new()
	_practice_error.text = "The clearing could not be opened."
	_practice_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_practice_page.add_child(_practice_error)
	_practice_page.hide()

func _open_practice() -> void:
	if not is_open() or not RunState.is_ordinary_clearing(): return
	_menu.hide()
	_practice_error.hide()
	_practice_page.show()
	_practice_cancel.grab_focus()

func _close_practice() -> void:
	_practice_page.hide()
	_menu.show()
	_practice.grab_focus()

func _start_practice() -> void:
	if not is_open() or not _practice_page.visible or not RunState.is_ordinary_clearing() \
			or Pause.reasons().size() != 1 or not Pause.holds(REASON): return
	if get_tree().change_scene_to_file(PRACTICE) != OK:
		_practice_error.show()

func get_map_page() -> PilgrimMapPage:
	return _map_page

func _open_map() -> void:
	var state := get_parent().get_node_or_null("PilgrimMapState") as PilgrimJournal
	if not is_open() or state == null: return
	_menu.hide()
	_map_page.open(state)

func _close_map() -> void:
	_map_page.hide()
	_menu.show()
	_map_button.grab_focus()

func _open_bestiary() -> void:
	var recorder := get_parent().get_node_or_null("BestiaryRecorder")
	if not is_open() or recorder == null: return
	var regular: bool = recorder.prepare()
	_centre.hide()
	_book.open(recorder.profile, regular)

func _return_from_bestiary() -> void:
	_centre.show()
	_bestiary.grab_focus()

func _open_run_history() -> void:
	var recorder:=get_parent().get_node_or_null("RunHistoryRecorder")
	if not is_open() or recorder==null or not recorder.prepare():return
	_centre.hide()
	_run_history.open(recorder.profile)

func _return_from_run_history() -> void:
	_centre.show()
	_run_history_button.grab_focus()

func _open_trials() -> void:
	if not is_open():return
	var tracker:=get_parent().get_node_or_null("ChallengeTracker")
	if tracker==null or not tracker.prepare():return
	_centre.hide()
	_trials.open(tracker)

func _return_from_trials() -> void:
	_centre.show()
	_trials_button.grab_focus()

func _open_guide() -> void:
	var guide := get_tree().get_first_node_in_group("first_run_guide")
	if guide != null:
		guide.open_guide(true)

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	MenuStyle.paint(b)
	return b

# This is a page of the existing pause, never another reason that could unpause a run.
func _build_settings() -> void:
	_settings_page = VBoxContainer.new()
	_settings_page.name = "LanguageSettings"
	_settings_page.add_theme_constant_override("separation", 6)
	_settings_page.custom_minimum_size.x = 360
	_centre.add_child(_settings_page)
	MenuStyle.mount_frame(_settings_page)
	var title := Label.new()
	title.text = "SETTINGS"
	HudStyle.label(title, FolioStyle.BRASS, 38)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.header(_settings_page,title)
	MenuStyle.separator(_settings_page)
	var caption := Label.new()
	caption.text = "Interface language"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 22)
	_settings_page.add_child(caption)
	var group := ButtonGroup.new()
	_english = _language_choice("English", "en", group)
	_russian = _language_choice("Русский", "ru", group)
	var languages := HBoxContainer.new()
	languages.add_theme_constant_override("separation",12)
	_settings_page.add_child(languages)
	for language_button in [_english,_russian]:
		language_button.reparent(languages)
		language_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		MenuStyle.paint(language_button)
	_controls = _button("CONTROLS")
	MenuStyle.paint(_controls,"Controls",false,true)
	_controls.name = "Controls"
	_controls.custom_minimum_size.y = 54
	_controls.add_theme_font_size_override("font_size", 24)
	_controls.pressed.connect(_open_controls)
	_settings_page.add_child(_controls)
	_build_motion_setting()
	_build_large_text_setting()
	_bindings = KeyBindings.new()
	_centre.add_child(_bindings)
	_bindings.closed.connect(_close_controls)
	_storage_hint = Label.new()
	_storage_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_storage_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_page.add_child(_storage_hint)
	var flow := get_parent().get_node_or_null("LevelFlow")
	if flow != null and flow.has_method("report_line"):
		var report := ReportCard.new()
		_settings_page.add_child(report)
		report.setup(flow.report_line)
	# A compact, optional reference, off the gameplay HUD. Standard face positions
	# also apply to a pad with different symbols printed on its buttons.
	_sound = _button("Audio")
	MenuStyle.tile(_sound,"Audio")
	_sound.name = "AudioOptions"
	_sound.custom_minimum_size.y = 64
	_sound.add_theme_font_size_override("font_size", 24)
	_sound.pressed.connect(_open_sound)
	var local_row:=HBoxContainer.new()
	local_row.add_theme_constant_override("separation",12)
	_settings_page.add_child(local_row)
	_sound.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	local_row.add_child(_sound)
	_graphics_button=_button("Graphics")
	MenuStyle.tile(_graphics_button,"Graphics")
	_graphics_button.name="GraphicsOptions"
	_graphics_button.custom_minimum_size.y=64
	_graphics_button.add_theme_font_size_override("font_size",24)
	_graphics_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_graphics_button.pressed.connect(_open_graphics)
	local_row.add_child(_graphics_button)
	_graphics_page=GraphicsSettings.new()
	_centre.add_child(_graphics_page)
	_graphics_page.closed.connect(_close_graphics)
	_profile_button=_button("Local profile")
	MenuStyle.tile(_profile_button,"Profile")
	_profile_button.name="ProfileOptions"
	_profile_button.custom_minimum_size.y=64
	_profile_button.add_theme_font_size_override("font_size",24)
	_profile_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_profile_button.pressed.connect(_open_profile)
	local_row.add_child(_profile_button)
	# A translated long label must not sit against its border when this
	# three-button row reaches its minimum width with large text.
	for option:Button in local_row.get_children():
		for state in ["normal","hover","pressed","focus"]:
			var plate:=option.get_theme_stylebox(state)
			plate.set_content_margin(SIDE_LEFT,12.0)
			plate.set_content_margin(SIDE_RIGHT,12.0)
	_profile_page=ProfilePage.new()
	_centre.add_child(_profile_page)
	_profile_page.closed.connect(_close_profile)
	_sound_page = AudioSettings.new()
	_centre.add_child(_sound_page)
	_sound_page.closed.connect(_close_sound)
	var pad := Label.new()
	pad.name = "GamepadReference"
	pad.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(pad, HudStyle.BONE, 20)
	pad.text = "Gamepad · Left stick: move · Right stick: aim\nA: catch / throw · B: dash · RB: dagger · LB: magic\nX: leash · Y: decoy · Start: pause"
	_settings_page.add_child(pad)
	_build_cursor_choice()
	# Credits share the existing Return row; no extra menu height.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation",12)
	_settings_page.add_child(bottom)
	_credits_button = _button("Credits")
	MenuStyle.paint(_credits_button,"Credits")
	_credits_button.name = "CreditsOptions"
	_credits_button.custom_minimum_size.y = 56
	_credits_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_credits_button.add_theme_font_size_override("font_size",24)
	_credits_button.pressed.connect(_open_credits)
	bottom.add_child(_credits_button)
	var back := _button("RETURN TO PAUSE")
	MenuStyle.paint(back,"Back",false,true)
	back.name = "SettingsReturn"
	back.custom_minimum_size.y = 56
	back.add_theme_font_size_override("font_size",24)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(_close_settings)
	bottom.add_child(back)
	_credits_page = CreditsPage.new()
	_centre.add_child(_credits_page)
	_credits_page.closed.connect(_close_credits)
	MenuStyle.sheet(_settings_page)
	for sheet in [_bindings,_sound_page,_graphics_page]:
		MenuStyle.sheet(sheet)
	_settings_page.hide()

func _language_choice(native_name: String, code: String, group: ButtonGroup) -> CheckBox:
	var choice := CheckBox.new()
	choice.name = code
	choice.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	choice.text = native_name
	choice.button_group = group
	choice.custom_minimum_size.y = 56
	choice.add_theme_font_size_override("font_size", 26)
	choice.pressed.connect(func() -> void: Language.choose(code))
	_settings_page.add_child(choice)
	return choice

func _refresh_hint() -> void:
	_hint.text = Hints.text("{PAUSE} — resume")

func _sync_language() -> void:
	_refresh_hint()
	if is_open():_refresh_phase()
	_english.set_pressed_no_signal(Language.current == "en")
	_russian.set_pressed_no_signal(Language.current == "ru")
	_storage_hint.text = "Language changed for this session only." if Language.last_save_error != OK else ""
	_storage_hint.visible = Language.last_save_error != OK

func _open_loadout() -> void:
	if not is_open(): return
	_menu.hide()
	_loadout.open()

func _close_loadout() -> void:
	_loadout.hide()
	_menu.show()
	_equipment.grab_focus()

func _open_history() -> void:
	if not is_open() or not RunState.is_ordinary_clearing(): return
	_menu.hide()
	_history.open()

func _close_history() -> void:
	if _history.has_meta(&"pad_accept_owner"): _history.remove_meta(&"pad_accept_owner")
	_history.hide()
	_menu.show()
	_history_button.grab_focus()

func _open_settings() -> void:
	_menu.hide()
	_settings_page.show()
	_sync_language()
	(_russian if Language.current == "ru" else _english).grab_focus()

func _close_settings() -> void:
	_settings_page.hide()
	_menu.show()
	_settings.grab_focus()

func _open_controls() -> void:
	_settings_page.hide()
	_bindings.open()

func _close_controls() -> void:
	_bindings.dismiss()
	_settings_page.show()
	_controls.grab_focus()

func _build_cursor_choice() -> void:
	var choice := CheckButton.new()
	choice.name = "LargeCursor"
	choice.text = "Larger, high-contrast cursor"
	choice.tooltip_text = "A larger black-and-white pointer. The tip still aims and clicks."
	choice.custom_minimum_size.y = 48
	MenuStyle.paint(choice)
	choice.add_theme_font_size_override("font_size", 24)
	choice.set_pressed_no_signal(Accessibility.large_cursor)
	choice.toggled.connect(Accessibility.choose_large_cursor)
	Accessibility.cursor_changed.connect(func() -> void:
		choice.set_pressed_no_signal(Accessibility.large_cursor)
		_sync_display_notice())
	_settings_page.add_child(choice)

func _build_motion_setting() -> void:
	_motion = CheckButton.new()
	_motion.name = "MotionEffects"
	_motion.text = "Reduce shake and flashes"
	_motion.tooltip_text = "No camera shake. Softer effects. Attack warnings stay visible."
	_motion.add_theme_font_size_override("font_size", 24)
	_motion.custom_minimum_size.y = 48
	MenuStyle.paint(_motion)
	_motion.toggled.connect(Accessibility.choose_reduced)
	_settings_page.add_child(_motion)
	_motion_note = Label.new()
	_motion_note.text = "Effects changed for this session only."
	_motion_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_page.add_child(_motion_note)
	Accessibility.changed.connect(_sync_motion)
	_sync_motion()

func _sync_motion() -> void:
	_motion.set_pressed_no_signal(Accessibility.reduced)
	_sync_display_notice()

func _sync_display_notice() -> void:
	var motion_failed := Accessibility.last_save_error != OK
	var cursor_failed := Accessibility.cursor_save_error != OK
	_motion_note.visible = motion_failed or cursor_failed
	if Accessibility.boss_marks_save_error != OK:
		_motion_note.visible = true
		_motion_note.text = "Display settings changed for this session only."
	elif motion_failed and cursor_failed: _motion_note.text = "Display settings changed for this session only."
	elif cursor_failed: _motion_note.text = "Cursor changed for this session only."
	else: _motion_note.text = "Effects changed for this session only."

func _build_large_text_setting() -> void:
	_large_text = CheckButton.new()
	_large_text.name = "LargeText"
	_large_text.text = "Large text"
	_large_text.add_theme_font_size_override("font_size", 24)
	_large_text.custom_minimum_size.y = 48
	MenuStyle.paint(_large_text)
	_large_text.toggled.connect(Accessibility.choose_large_text)
	var aids := HBoxContainer.new()
	aids.add_theme_constant_override("separation", 12)
	_settings_page.add_child(aids)
	_large_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aids.add_child(_large_text)
	var marks := CheckButton.new()
	marks.name = "BossMarks"
	marks.text = "Boss attack markers"
	marks.custom_minimum_size.y = 48
	MenuStyle.paint(marks)
	marks.add_theme_font_size_override("font_size", 24)
	marks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	marks.set_pressed_no_signal(Accessibility.boss_marks)
	marks.toggled.connect(Accessibility.choose_boss_marks)
	Accessibility.boss_marks_changed.connect(func() -> void:
		marks.set_pressed_no_signal(Accessibility.boss_marks)
		_sync_display_notice())
	aids.add_child(marks)
	_text_note = Label.new()
	_text_note.text = "Text size changed for this session only."
	_text_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_page.add_child(_text_note)

func _sync_text() -> void:
	_large_text.set_pressed_no_signal(Accessibility.large_text)
	_text_note.visible = Accessibility.text_save_error != OK
	for panel in [_settings_page, _practice_page, _bindings, _loadout, _history, _sound_page, _graphics_page, _map_page, _profile_page]:
		Accessibility.fit_static_text(panel)
	_layout()

func _open_sound() -> void:
	if not _settings_page.visible: return
	_settings_page.hide()
	_sound_page.open()

func _close_sound() -> void:
	_sound_page.hide()
	_settings_page.show()
	_sound.grab_focus()

func _open_profile() -> void:
	if not _settings_page.visible:return
	_settings_page.hide()
	_profile_page.open()

func _close_profile() -> void:
	_profile_page.dismiss()
	_settings_page.show()
	_profile_button.grab_focus()

func _open_graphics()->void:
	if not _settings_page.visible:return
	_settings_page.hide()
	_graphics_page.open()

func _close_graphics()->void:
	_graphics_page.dismiss()
	_settings_page.show()
	_graphics_button.grab_focus()

func _open_credits() -> void:
	if not _settings_page.visible: return
	_settings_page.hide()
	_credits_page.open()

func _close_credits() -> void:
	_credits_page.dismiss()
	_settings_page.show()
	_credits_button.grab_focus()
