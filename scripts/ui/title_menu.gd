extends Control
## Cold boot is its own scene: no invisible clearing ticking under the menu.
## The cinematic is presentation only. This owner persists its first viewing
## independently of the gameplay grimoire and knows where to return on replay.
const CLEARING := "res://scenes/world/ritual_clearing.tscn"
const INTRO := "res://scenes/presentation/intro_cinematic.tscn"
const SEEN_FILE := "user://procession_intro_v1.json"
const SEEN_SESSION := &"procession_intro_seen"
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const Pad := preload("res://scripts/ui/pad_menu.gd")
const Engraving := preload("res://scripts/ui/title_engraving.gd")
const SHEETS := {
	"Audio":preload("res://scripts/ui/audio_settings.gd"),
	"Graphics":preload("res://scripts/ui/graphics_settings.gd"),
	"Controls":preload("res://scripts/ui/key_bindings.gd"),
	"Credits":preload("res://scripts/ui/credits_page.gd"),
	"Profile":preload("res://scripts/ui/profile_transfer_page.gd"),
}
const BRASS := Color("#d2a778")
const IVORY := Color("#f0e2cb")
const MUTED := Color("#bfb0ad")

var _book: VBoxContainer
var _home: CenterContainer
var _settings: PanelContainer
var _center: CenterContainer
var _veil: ColorRect
var _active_sheet: Control
var _settings_focus: Button
var _portrait: SystemFont
var _page := "home"
var _play: Button
var _settings_button: Button
var _replay: Button
var _quit: Button
var _english: Button
var _russian: Button
var _motion: CheckButton
var _large_text: CheckButton
var _cursor: CheckButton
var _save_note: Label
var _alert: Label
var _cinematic: Node
var _busy := false

func _ready() -> void:
	# Explicit command-line seeded runs / developer missions still open the
	# actual clearing. Never identify ordinary players by headless renderer.
	if DevMode.enabled():
		_enter_clearing.call_deferred()
		return
	for arg in OS.get_cmdline_user_args():
		if (arg.begins_with("--run-seed=") and arg.get_slice("=",1).is_valid_int()) or arg=="--route-trial":
			_enter_clearing.call_deferred()
			return
	_book = VBoxContainer.new()
	_home = CenterContainer.new()
	_settings = PanelContainer.new()
	_center = CenterContainer.new()
	_veil = ColorRect.new()
	_portrait = SystemFont.new()
	_portrait.font_names = PackedStringArray(["Georgia","Noto Serif","DejaVu Serif","Times New Roman"])
	_portrait.font_weight = 500
	var art := Engraving.new()
	art.name = "NightEngraving"
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_home)
	_home.name = "Threshold"
	_home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home.anchor_left = .079
	_home.anchor_right = .495
	_home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_theme_constant_override("separation",10)
	_home.add_child(_book)
	var folio := _label(_book,"The midnight grimoire",23,BRASS)
	folio.uppercase = true
	var wordmark := _label(_book,"PURRITUAL",99,IVORY)
	wordmark.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	wordmark.add_theme_font_override("font",_portrait)
	var tagline := _label(_book,"The altar waits. The shadows are already hunting.",30,MUTED)
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_space(_book,17)
	_play = _choice(_book,"Play","Begin the ritual",_begin.bind(false),true)
	_settings_button = _choice(_book,"Settings","Settings",_show_settings)
	_replay = _choice(_book,"ReplayIntro","Watch the prologue",_begin.bind(true))
	_quit = _choice(_book,"Quit","Quit game",_quit_game)
	_quit.flat = true
	_quit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_quit.custom_minimum_size = Vector2(155,46)
	_quit.add_theme_font_size_override("font_size",22)
	_quit.add_theme_color_override("font_color",MUTED)
	_quit.add_theme_color_override("font_focus_color",IVORY)
	_quit.add_theme_stylebox_override("normal",_plate(Color.TRANSPARENT,Color.TRANSPARENT,0))
	_alert = _label(_book,"",22,BRASS)
	_alert.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_alert.hide()
	_veil.name = "SettingVeil"
	_veil.color = Color(.05,.037,.058,.90)
	add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.hide()
	_center.name = "Desk"
	add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_settings()
	_settings.hide()
	Language.changed.connect(_sync)
	Accessibility.changed.connect(_sync)
	Accessibility.cursor_changed.connect(_sync)
	Accessibility.text_size_changed.connect(_fit)
	resized.connect(_layout)
	_sync()
	_fit()
	_play.grab_focus.call_deferred()

func _layout() -> void:
	if not is_instance_valid(_play): return
	_book.custom_minimum_size.x = size.x * .401
	_settings.custom_minimum_size.x = minf(1050.,size.x-110.)

func _fit() -> void:
	Accessibility.fit_static_text(_book)
	Accessibility.fit_static_text(_settings)
	if is_instance_valid(_active_sheet): Accessibility.fit_static_text(_active_sheet)
	_layout()
	_sync()

func _label(parent: Control, words: String, px: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label

func _space(parent: Control, px: int) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = px
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(space)

func _plate(tone: Color, edge: Color, width: int=2) -> StyleBoxFlat:
	var p := StyleBoxFlat.new()
	p.bg_color = tone
	p.border_color = edge
	p.set_border_width_all(width)
	p.content_margin_left = 22.
	p.content_margin_right = 22.
	p.content_margin_top = 8.
	p.content_margin_bottom = 8.
	return p

func _choice(parent: Control,id: String,words: String,cb: Callable,major := false) -> Button:
	var b := Button.new()
	b.name = id; b.text = words
	b.custom_minimum_size.y = 63 if major else 57
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",30 if major else 26)
	b.add_theme_color_override("font_color", Color("#20171b") if major else IVORY)
	b.add_theme_color_override("font_hover_color", IVORY)
	b.add_theme_color_override("font_focus_color",Color("#20171b") if major else IVORY)
	b.add_theme_color_override("font_pressed_color",IVORY)
	b.add_theme_stylebox_override("normal",_plate(Color("#d8b484") if major else Color("#211b23"), Color("#c59b6b") if major else Color("#685149")))
	b.add_theme_stylebox_override("hover",_plate(Color("#67493e"),BRASS))
	b.add_theme_stylebox_override("pressed",_plate(Color("#4b3031"),BRASS))
	var focus := _plate(Color.TRANSPARENT,Color("#f5d6a0"),3)
	focus.draw_center=false
	focus.expand_margin_left=3;focus.expand_margin_right=3
	focus.expand_margin_top=3;focus.expand_margin_bottom=3
	b.add_theme_stylebox_override("focus",focus)
	parent.add_child(b)
	b.pressed.connect(cb)
	return b

func _build_settings() -> void:
	_center.add_child(_settings)
	_settings.name="Preferences"
	var border:=_plate(Color("#211b23"),Color("#906e53"),2)
	border.content_margin_top=23; border.content_margin_bottom=23
	border.content_margin_left=34; border.content_margin_right=34
	_settings.add_theme_stylebox_override("panel",border)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",9)
	_settings.add_child(stack)
	var label:=_label(stack,"SETTINGS",47,IVORY)
	label.add_theme_font_override("font",_portrait)
	_label(stack,"Interface language",23,BRASS)
	var row:=_row(stack)
	var lang_group:=ButtonGroup.new()
	_english=_choice(row,"English","English",Language.choose.bind("en"))
	_russian=_choice(row,"Russian","Русский",Language.choose.bind("ru"))
	for btn in [_english,_russian]:
		btn.toggle_mode=true;btn.button_group=lang_group;btn.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	var row_a:=_row(stack)
	_sheet_button(row_a,"Audio","Audio")
	_sheet_button(row_a,"Graphics","Graphics")
	_sheet_button(row_a,"Controls","Controls")
	var row_b:=_row(stack)
	_sheet_button(row_b,"Profile","Local profile")
	_sheet_button(row_b,"Credits","Credits")
	_space(stack,3)
	_motion=_toggle(stack,"Motion","Reduce shake and flashes",Accessibility.choose_reduced)
	_large_text=_toggle(stack,"Text","Large text",Accessibility.choose_large_text)
	_cursor=_toggle(stack,"Cursor","Larger, high-contrast cursor",Accessibility.choose_large_cursor)
	_save_note=_label(stack,"Changes apply for this session only.",22,BRASS)
	_choice(stack,"Back","Back to title",_show_home)

func _row(host:Control)->HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	host.add_child(row)
	return row

func _sheet_button(host:Control,id:String,words:String)->void:
	var button:=_choice(host,id,words,_open_sheet.bind(id))
	button.set_meta(&"sheet_id",id)

func _toggle(host:Control,id:String,words:String,cb:Callable)->CheckButton:
	var b:=CheckButton.new()
	b.name=id; b.text=words
	b.add_theme_font_size_override("font_size",26);b.custom_minimum_size.y=48
	b.add_theme_color_override("font_color",IVORY)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	host.add_child(b);b.toggled.connect(cb)
	return b

func _sync() -> void:
	if not is_instance_valid(_english):return
	_english.set_pressed_no_signal(Language.current=="en")
	_russian.set_pressed_no_signal(Language.current=="ru")
	_motion.set_pressed_no_signal(Accessibility.reduced)
	_large_text.set_pressed_no_signal(Accessibility.large_text)
	_cursor.set_pressed_no_signal(Accessibility.large_cursor)
	_save_note.visible=Language.last_save_error!=OK or Accessibility.last_save_error!=OK or Accessibility.text_save_error!=OK or Accessibility.cursor_save_error!=OK

func _show_settings() -> void:
	if _busy:return
	_page="settings";_home.hide();_veil.show();_settings.show();_sync()
	(_russian if Language.current=="ru" else _english).grab_focus()

func _show_home() -> void:
	_page="home";_veil.hide();_settings.hide();_home.show()
	_settings_button.grab_focus()

func _open_sheet(id:String) -> void:
	if _page!="settings" or not SHEETS.has(id):return
	_settings_focus=_settings.find_child(id,true,false) as Button
	_settings.hide()
	_active_sheet=SHEETS[id].new()
	_page=id
	_center.add_child(_active_sheet)
	_active_sheet.connect("closed",_close_sheet)
	Accessibility.fit_static_text(_active_sheet)
	_active_sheet.call("open")

func _close_sheet() -> void:
	if not is_instance_valid(_active_sheet):return
	if _active_sheet.has_method("dismiss"):_active_sheet.call("dismiss")
	_active_sheet.hide()
	_active_sheet.queue_free()
	_active_sheet=null
	_page="settings";_settings.show();_sync()
	if is_instance_valid(_settings_focus):_settings_focus.grab_focus()

func _sheet_back() -> void:
	if _page=="Profile":_active_sheet.call("request_back")
	elif _page=="Controls":_active_sheet.call("pad_back")
	else:_close_sheet()

func _input(e:InputEvent) -> void:
	if _busy or not is_instance_valid(_play):return
	if Pad.is_pad(e):
		if _page=="Profile" and _active_sheet.call("picker_open"):return
		if _page=="home":Pad.route(e,_home,Callable())
		elif _page=="settings":Pad.route(e,_settings,_show_home)
		elif is_instance_valid(_active_sheet):Pad.route(e,_active_sheet,_sheet_back)
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE:
		if _page=="settings":_show_home()
		elif _page=="home" or _page=="Controls" or (_page=="Profile" and _active_sheet.call("picker_open")):return
		else:_sheet_back()
		get_viewport().set_input_as_handled()

func _unhandled_input(e:InputEvent) -> void:
	if not _busy and _page=="Controls" and e.is_action_pressed("ui_cancel") and not e.is_echo():
		_sheet_back();get_viewport().set_input_as_handled()

func _decode_seen(raw:String)->Dictionary:
	var parsed:=SafeFile.decode_json(raw,1)
	if parsed.state==SafeFile.VALID and not parsed.data.get("seen") is bool:return {"state":SafeFile.BLOCKED}
	return parsed

func _seen()->bool:
	if get_tree().has_meta(SEEN_SESSION):return true
	var record:=SafeFile.load_file(SEEN_FILE,4096,_decode_seen,false)
	# Leave a protected future preference untouched. Replay remains available.
	if record.read_only and record.error==ERR_UNAVAILABLE and record.data==null:return true
	return record.data is Dictionary and record.data.get("seen",false)==true

func _remember()->void:
	get_tree().set_meta(SEEN_SESSION,true)
	var loaded:=SafeFile.load_file(SEEN_FILE,4096,_decode_seen)
	if loaded.read_only:return
	var data:Dictionary=loaded.data if loaded.data is Dictionary else {}
	if data.get("seen",false)==true:return
	data["version"]=1;data["seen"]=true
	SafeFile.commit(SEEN_FILE,JSON.stringify(data),4096,_decode_seen,loaded.sha)

func _begin(replay:bool) -> void:
	if _busy:return
	_busy=true
	if not replay and _seen():
		_enter_clearing.call_deferred();return
	var film:PackedScene=load(INTRO) as PackedScene if ResourceLoader.exists(INTRO,"PackedScene") else null
	if film!=null:
		_cinematic=film.instantiate()
	if not is_instance_valid(_cinematic) or not _cinematic.has_method("start") or not _cinematic.has_signal("finished"):
		if is_instance_valid(_cinematic):_cinematic.free();_cinematic=null
		if not replay:_enter_clearing.call_deferred();return
		_busy=false;_alert.text="The prologue could not be opened.";_alert.show();_replay.grab_focus();return
	_home.hide()
	_cinematic.connect("finished",_film_finished.bind(replay),CONNECT_ONE_SHOT)
	add_child(_cinematic)
	_cinematic.call("start", Accessibility.reduced)

func _film_finished(_skipped:bool,replay:bool)->void:
	if is_instance_valid(_cinematic):_cinematic.queue_free();_cinematic=null
	if replay:
		_busy=false;_home.show();_replay.grab_focus()
	else:
		_remember();_enter_clearing.call_deferred()

func _quit_game() -> void:
	if _busy or _page!="home":return
	_busy=true
	get_tree().quit()

func _enter_clearing() -> void:
	var err:=get_tree().change_scene_to_file(CLEARING)
	if err!=OK:
		_busy=false
		if is_instance_valid(_alert):
			_home.show();_alert.text="The clearing could not be opened.";_alert.show();_play.grab_focus()
