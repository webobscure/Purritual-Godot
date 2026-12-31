extends CanvasLayer
## Keep native PackedScene preloads in small, deterministic main-thread
## phases. The 4.7.2 script-resource graph is unsafe to compile in a worker:
## cold threaded scene loads hung and leaked RefCounted objects. No workers
## or scene-tree mutations outside the main thread. The loader yields between
## real phases and releases all retained packs when cancelled or committed.
const Folio := preload("res://scripts/ui/field_ui_style.gd")
const PREPARE := [
	"res://scenes/entities/player.tscn",
	"res://scenes/entities/cat.tscn",
	"res://scenes/entities/enemy.tscn",
	"res://scenes/entities/great_one.tscn",
	"res://scenes/world/ritual_clearing.tscn"
]
var cancelled := false
var committing := false
var _loaded := {}
var _stage: Label
var _meter: ProgressBar
var _cancel: Button
var _panel: Control

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	var veil := ColorRect.new()
	_panel = veil
	veil.color = Color("101518")
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 360
	box.add_theme_constant_override("separation",24)
	center.add_child(box)
	var mark := Label.new()
	mark.text = "PURRITUAL"
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_theme_font_size_override("font_size",Accessibility.type_px(42))
	mark.add_theme_color_override("font_color",Folio.BRASS)
	box.add_child(mark)
	_stage = Label.new()
	_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_theme_font_size_override("font_size",Accessibility.type_px(28))
	_stage.add_theme_color_override("font_color",Folio.KEY)
	box.add_child(_stage)
	_meter = ProgressBar.new()
	_meter.custom_minimum_size.y = 14
	_meter.show_percentage = false
	_meter.max_value = 100
	_meter.add_theme_stylebox_override("background",Folio.surface(Folio.WELL,Folio.EDGE,1,Vector4.ZERO))
	_meter.add_theme_stylebox_override("fill",Folio.surface(Folio.BRASS,Folio.BRASS,0,Vector4.ZERO))
	box.add_child(_meter)
	_cancel = Button.new()
	_cancel.text = tr("Cancel")
	_cancel.custom_minimum_size.y = 52
	_cancel.add_theme_font_size_override("font_size",Accessibility.type_px(24))
	Folio.paint(_cancel,Vector4(22,8,22,8))
	_cancel.pressed.connect(_cancel_request)
	box.add_child(_cancel)
	hide()

func open(english:String,russian:String) -> void:
	cancelled = false
	committing = false
	_meter.value = 0
	_cancel.disabled = false
	_cancel.show()
	stage(english,russian,0.0)
	show()
	_cancel.grab_focus()

func stage(english:String,russian:String,percent:float) -> void:
	_stage.text = russian if Language.current=="ru" else english
	_meter.value = clampf(percent,0.,100.)

func release_prepared() -> void:
	_loaded.clear()

func _cancel_request() -> void:
	if not visible or committing:return
	cancelled = true
	release_prepared()
	hide()

func _input(e:InputEvent) -> void:
	if not visible or committing:return
	if (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_ESCAPE) or (e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_B):
		_cancel_request()
		get_viewport().set_input_as_handled()

func load_scene(path:String) -> PackedScene:
	# Two pulses make the real loading view present before the first native
	# resource read. It remains cancellable between complete stages.
	await get_tree().process_frame
	await get_tree().process_frame
	if cancelled:return null
	var paths := PREPARE.duplicate()
	if not paths.has(path):paths.append(path)
	for i in paths.size():
		if cancelled:return null
		var resource_path: String=paths[i]
		if not _loaded.has(resource_path):
			if ResourceLoader.exists(resource_path,"PackedScene"):
				var packed:=ResourceLoader.load(resource_path,"PackedScene") as PackedScene
				if packed!=null:_loaded[resource_path]=packed
		_meter.value=75.0*float(i+1)/paths.size()
		await get_tree().process_frame
	if cancelled:return null
	return _loaded.get(path) as PackedScene

func commit() -> void:
	# Retain the fully-presented loading view across the synchronous main-tree
	# insertion. No translucent spinner or fake progress during that insertion.
	committing=true
	_cancel.disabled=true
	_cancel.hide()
	stage("Entering the clearing…","Вход на поляну…",95.0)

func cleanup_after_scene() -> void:
	# Root-owned only during final commit; no input modal survives scene_changed.
	var tree:=get_tree()
	await tree.scene_changed
	await tree.process_frame
	hide()
	_loaded.clear()
	queue_free()
