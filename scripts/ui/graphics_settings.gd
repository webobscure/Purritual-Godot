extends PanelContainer
## Three independent, immediate presentation preferences. No pause ownership,
## no camera/actor, balance, hit, RNG or simulation changes.
signal closed
const IDS := [&"graphics_background_particles", &"graphics_shadows", &"graphics_dense_decor"]
const TITLES := ["Background particles", "Shadows", "Dense scenery"]
const DETAILS := ["Only drifting mist and ambient motes.", "Keep lighting, omit dynamic shadows.", "Fewer tiny decorative plants and debris."]
var switches: Array[CheckButton] = []
var details: Array[Label] = []
var heading: Label
var note: Label
var back_button: Button
var intro: Label

func _ready()->void:
	name="GraphicsSettings"
	custom_minimum_size.x=700
	add_theme_stylebox_override("panel",HudStyle.Plate.new(Vector4(28,20,28,20),11))
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",10)
	add_child(col)
	heading=Label.new();heading.text="Graphics";heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.label(heading,HudStyle.EMBER,38);col.add_child(heading)
	intro=Label.new();intro.text="Keep cats, routes and attack warnings visible. Changes apply immediately."
	intro.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	HudStyle.label(intro,HudStyle.BONE,22);col.add_child(intro)
	for i in IDS.size():
		var id:StringName=IDS[i]
		var choice:=CheckButton.new();choice.name=String(id);choice.text=TITLES[i]
		choice.add_theme_font_size_override("font_size",28);choice.custom_minimum_size.y=54
		choice.toggled.connect(func(on:bool)->void:Accessibility.choose_graphics(id,on))
		col.add_child(choice);switches.append(choice)
		var detail:=Label.new();detail.text=DETAILS[i];detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		HudStyle.label(detail,HudStyle.BONE,22);col.add_child(detail);details.append(detail)
	note=Label.new();note.text="Graphics changed for this session only."
	note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	HudStyle.label(note,HudStyle.BONE,22);col.add_child(note)
	back_button=Button.new();back_button.name="GraphicsBack";back_button.text="Back to settings"
	back_button.custom_minimum_size.y=56;back_button.add_theme_font_size_override("font_size",26)
	back_button.pressed.connect(func()->void:closed.emit());col.add_child(back_button)
	Accessibility.graphics_changed.connect(_refresh)
	_refresh();hide()

func open()->void:
	show();_refresh();switches[0].grab_focus()

func dismiss()->void:
	if has_meta(&"pad_accept_owner"):remove_meta(&"pad_accept_owner")
	hide()

func _refresh()->void:
	for i in IDS.size():switches[i].set_pressed_no_signal(Accessibility.graphics_enabled(IDS[i]))
	note.visible=Accessibility.graphics_save_error!=OK
