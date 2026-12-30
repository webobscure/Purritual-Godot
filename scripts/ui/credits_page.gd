extends PanelContainer
## Accessible offline attribution. One existing player-pause reason belongs
## to PauseMenu. Reading creates no profile, user-data report, link launch,
## background request or clipboard write. Copy is an explicit action only.
signal closed
var game_button: Button
var engine_button: Button
var title: Label
var intro: Label
var body: TextEdit
var page_up: Button
var page_down: Button
var copy_button: Button
var back_button: Button
var _engine_text := ""
var _show_engine := false
var _copied := false
const CAT_AUTHOR := "Jonas Dichelle (JonasDichelle)"
const CAT_TITLE := "Rigged and animated Cat"
const CAT_OLD_SOURCE := "http://www.blendswap.com/blends/view/86110"
const CAT_CURRENT_SOURCE := "https://blendswap.com/blend/18519"
const CAT_LICENSE := "CC BY 3.0"
const CAT_DEED := "https://creativecommons.org/licenses/by/3.0/"
const FOLD_AUTHOR := "Lova Dahn (lovadahn)"
const FOLD_TITLE := "Cat Model"
const FOLD_SOURCE := "https://sketchfab.com/3d-models/cat-model-f79fccece2d2403586ac7407c4fe582b"
const FOLD_LICENSE := "CC BY 4.0"
const FOLD_DEED := "https://creativecommons.org/licenses/by/4.0/"

func _ready() -> void:
	name = "CreditsPage"
	custom_minimum_size.x = 1240
	add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(28,20,28,20),12))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	title = Label.new()
	title.text = "Credits and licenses"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(title, HudStyle.EMBER, 38)
	col.add_child(title)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	col.add_child(tabs)
	var group := ButtonGroup.new()
	game_button = _control("Game assets", "GameCredits", tabs)
	engine_button = _control("Godot and libraries", "EngineCredits", tabs)
	for tab in [game_button, engine_button]:
		tab.toggle_mode = true
		tab.button_group = group
	game_button.pressed.connect(func() -> void: _select(false))
	engine_button.pressed.connect(func() -> void: _select(true))
	intro = Label.new()
	intro.text = "Offline notices. Select text or copy the current section. Nothing is sent."
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyle.label(intro, HudStyle.BONE, 23)
	col.add_child(intro)
	body = TextEdit.new()
	body.name = "CreditsText"
	body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.editable = false
	body.selecting_enabled = true
	body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(0, 480)
	body.add_theme_color_override("font_color", HudStyle.BONE)
	body.add_theme_color_override("font_readonly_color", HudStyle.BONE)
	body.add_theme_font_size_override("font_size", 26)
	col.add_child(body)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	col.add_child(foot)
	page_up = _control("Page up", "CreditsPageUp", foot)
	page_up.pressed.connect(func() -> void: _scroll(-1))
	page_down = _control("Page down", "CreditsPageDown", foot)
	page_down.pressed.connect(func() -> void: _scroll(1))
	copy_button = _control("Copy credits", "CopyCredits", foot)
	copy_button.pressed.connect(_copy)
	back_button = _control("Back to settings", "CreditsBack", foot)
	back_button.pressed.connect(func() -> void: closed.emit())
	Accessibility.text_size_changed.connect(_fit_text)
	Language.changed.connect(_language_changed)
	_fit_text()
	_select(false)
	hide()

func _control(text: String, id: String, parent: Control) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 56
	b.add_theme_font_size_override("font_size", 24)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(b)
	return b

func _fit_text() -> void:
	Accessibility.fit_static_text(self)
	body.add_theme_font_size_override("font_size", Accessibility.type_px(26))

func open() -> void:
	show()
	_fit_text()
	_select(false)
	game_button.grab_focus()

func dismiss() -> void:
	if has_meta(&"pad_accept_owner"): remove_meta(&"pad_accept_owner")
	body.deselect()
	hide()

func _select(engine: bool) -> void:
	_show_engine = engine
	_copied = false
	game_button.set_pressed_no_signal(not engine)
	engine_button.set_pressed_no_signal(engine)
	if engine and _engine_text.is_empty(): _engine_text = _build_engine_text()
	_refresh_text()

func _language_changed() -> void:
	if not is_visible_in_tree(): return
	_copied = false
	_refresh_text()

func _refresh_text() -> void:
	# License and copyright text is verbatim, not auto-translated. Only the
	# UI labels, project credits narrative and explanatory headings localize.
	body.text = tr("Godot Engine and bundled third-party notices") + "\n\n" + _engine_text if _show_engine else _game_text()
	body.set_caret_line(0)
	body.set_caret_column(0)
	body.scroll_vertical = 0
	body.scroll_horizontal = 0
	body.deselect()
	copy_button.text = tr("Copy credits")

func _game_text() -> String:
	var lines: PackedStringArray = ["PURRITUAL", tr("Game development and original project art: PURRITUAL team."), "",
		tr("Ordinary cat model — source and modification"), "%s — %s" % [CAT_TITLE, CAT_AUTHOR],
		CAT_LICENSE + " · " + CAT_DEED, tr("Original/source listing:") + " " + CAT_OLD_SOURCE,
		tr("Current corroborating listing:") + " " + CAT_CURRENT_SOURCE,
		tr("Adapted for PURRITUAL: model geometry and proportions, re-rigging and baked or newly authored animation clips, UV coat mask and materials, species variants, Fat and anatomy morphs, texture and eyes."),
		tr("The asset is modified; no endorsement by the original author is implied."), "",
		tr("Great One model — source and modification"), "%s — %s" % [FOLD_TITLE, FOLD_AUTHOR],
		FOLD_LICENSE + " · " + FOLD_DEED, tr("Original/source listing:") + " " + FOLD_SOURCE,
		tr("Adapted for PURRITUAL: breed proportions, mesh retopology, newly authored rig and animation, long fur geometry and original materials."),
		tr("Original source textures and materials were removed."),
		tr("The asset is modified; no endorsement by the original author is implied."), "",
		tr("Lunar Guardian model — source and modification"), "%s — %s" % [FOLD_TITLE, FOLD_AUTHOR],
		FOLD_LICENSE + " · " + FOLD_DEED, tr("Original/source listing:") + " " + FOLD_SOURCE,
		tr("Adapted for PURRITUAL: reduced geometry reshaped into an adult Russian Blue, re-skinned to the 12 visual drives, original short blue coat, jade eyes, whiskers and a silver crescent fur marking."),
		tr("Original source textures and materials were not used."),
		tr("The asset is modified; no endorsement by the original author is implied."), "",
		tr("Veiled Oracle model — source and modification"), "%s — %s" % [FOLD_TITLE, FOLD_AUTHOR],
		FOLD_LICENSE + " · " + FOLD_DEED, tr("Original/source listing:") + " " + FOLD_SOURCE,
		tr("Adapted for PURRITUAL: approved derived geometry reshaped into an adult Sphynx, upright ears and bare tail, geometric skin folds, original charcoal-slate skin and pore maps, dark olive irises with slit pupils, and a 35-bone rig preserving nine legacy visual drives."),
		tr("Original source textures and materials were not used."),
		tr("The asset is modified; no endorsement by the original author is implied."), "",
		tr("Bengal Huntress model — source and modification"), "%s — %s" % [FOLD_TITLE, FOLD_AUTHOR],
		FOLD_LICENSE + " · " + FOLD_DEED, tr("Original/source listing:") + " " + FOLD_SOURCE,
		tr("Adapted for PURRITUAL: authorized derivative geometry reshaped into an adult Bengal, original smoke rosette coat, amber eyes and whiskers, 35-bone articulated rig and newly authored visual motion."),
		tr("Original source textures and materials were not used."),
		tr("The asset is modified; no endorsement by the original author is implied."), "",
		tr("Other project-created assets: environments, procedural effects, cultist, enemy and remaining original boss art, UI and original synthesized sounds."),
		tr("Godot Engine and bundled libraries: see the separate notices tab. System fonts are selected by platform; no extra font files are bundled.")]
	return "\n".join(lines)

func _build_engine_text() -> String:
	# Engine API exposes the actual running Godot build's compiled notices.
	# Keep all copyrights, file patterns and referenced license texts intact.
	var out := PackedStringArray(["Godot Engine", Engine.get_license_text(), "", "Copyright notices"])
	for item in Engine.get_copyright_info():
		out.append(String(item.name))
		for part in item.parts:
			out.append("  Copyright: " + "\n  ".join(PackedStringArray(part.copyright)))
			out.append("  Files: " + ", ".join(PackedStringArray(part.files)))
			out.append("  License: " + String(part.license))
		out.append("")
	var licenses := Engine.get_license_info()
	var ids:Array = licenses.keys()
	ids.sort()
	for id in ids:
		out.append(String(id))
		out.append(String(licenses[id]))
		out.append("")
	return "\n".join(out)

func _scroll(direction: int) -> void:
	body.scroll_vertical += float(direction * maxi(1, body.get_visible_line_count() - 2))

func _copy() -> void:
	_copied = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if _copied:
		DisplayServer.clipboard_set(body.text)
		copy_button.text = tr("Credits copied")
	else:
		# Headless and system backends without a clipboard remain usable:
		# offer native selection, not a false confirmation of copying.
		body.grab_focus()
		body.select_all()
		copy_button.text = tr("Text selected")
