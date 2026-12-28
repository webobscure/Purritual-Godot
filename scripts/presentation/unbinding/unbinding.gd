extends CanvasLayer
## Directs the existing clearing after its result is committed. This node owns
## captions and a small broken seal only: no viewport, world, actor or light.
const Seal := preload("res://scripts/presentation/unbinding/broken_seal.gd")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const Sheet := {
	&"great_one": [Color("#d2b88a"),"A small paw tests the cold stone."],
	&"veiled_oracle": [Color("#b69dbd"),"The oracle listens. The voices have gone."],
	&"briar_regent": [Color("#bbac76"),"The forest king shakes the last thorn loose."],
	&"bengal_huntress": [Color("#cf9c64"),"The huntress follows a speck of dust."],
	&"lunar_guardian": [Color("#9eb9c4"),"Silver fur catches the first light."],
}
const TOTAL := 7.15
const QUIET_TOTAL := 4.35
signal unveiled
signal restored
signal finished
var boss_id: StringName
var age := 0.
var _revealed := false
var _restored := false
var done := false
var reduced := false
var _game: Node3D
var _god: Node3D
var _cat: Node3D
var _kitten: Node3D
var _cam: Camera3D
var _seal: Node3D
var _ui: Control
var _folio: Label
var _line: Label
var _skip: Button
var _hud_visibility: Dictionary = {}
var _shot := -1
var _shard_insert := false
# Near shots need finer shadow maps than the clearing's normal 60 m view.
# Save, change, and restore only existing renderer settings; never lights,
# shadow enablement, intensity, or the user's graphics preference.
var _near_shadow_active := false
var _moon: DirectionalLight3D
var _shadow_viewport: Viewport
var _saved_moon_distance := 0.
var _saved_quad0 := 0

const INSERT_AT := 2.12
const CAT_AT_TIME := 3.40

func configure(id: StringName, clearing: Node3D, model: Node3D, kitten: Node3D) -> void:
	assert(not is_inside_tree() and Sheet.has(id))
	boss_id = id
	_game = clearing
	_god = model
	_kitten = kitten
	_cat = kitten.get_node("ModelRoot/RestoredBreed")
	_cam = clearing.camera_rig.camera

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_PAUSABLE
	reduced = Accessibility.reduced
	for key in ["HUD", "DebugOverlay", "DamageNumbers"]:
		var item := _game.get_node(key)
		_hud_visibility[item] = item.visible
		item.hide()
	_seal = Seal.new()
	_seal.name = "BrokenWitnessSeal"
	# A cosmetic sibling in the same World3D; never reparent or move a real
	# actor into a cinematic stage. Clean it up even on a mid-scene restart.
	_game.add_child(_seal)
	var at := _kitten.global_position
	_seal.global_position = at + Vector3(-.33, .040, .09)
	_seal.scale = Vector3.ONE * .83
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Overlay the live view; no opaque letterbox or central title card.
	_folio = _label(18, Sheet[boss_id][0])
	_line = _label(24, Color("#f1e8d8"))
	_skip = Button.new()
	_skip.flat = true
	_skip.add_theme_font_size_override("font_size", Accessibility.type_px(18))
	_skip.add_theme_constant_override("outline_size", 4)
	_skip.add_theme_color_override("font_outline_color", Color("#16141c"))
	_skip.pressed.connect(skip)
	_ui.add_child(_skip)
	_skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ui.resized.connect(_resize)
	Language.changed.connect(_copy)
	Accessibility.changed.connect(_quiet)
	_copy()
	if reduced: _quiet_fall()
	_pose()

func _exit_tree() -> void:
	_restore_shadows()
	for item in _hud_visibility:
		if is_instance_valid(item): item.visible = _hud_visibility[item]
	if is_instance_valid(_seal): _seal.queue_free()

func _fit_near_shadows() -> void:
	if _near_shadow_active: return
	_moon = _game.get_node_or_null("Lighting/Moonlight")
	_shadow_viewport = get_viewport()
	if not is_instance_valid(_moon) or not is_instance_valid(_shadow_viewport): return
	_saved_moon_distance = _moon.directional_shadow_max_distance
	_saved_quad0 = _shadow_viewport.positional_shadow_atlas_quad_0
	_near_shadow_active = true
	_moon.directional_shadow_max_distance = minf(_saved_moon_distance, 12.)
	# The existing pit becomes screen-filling. Give a larger tile within
	# the same atlas; never resize that texture or touch the other quadrants.
	# Leave deliberately disabled (or already single-tile) quadrants alone.
	if _shadow_viewport.positional_shadow_atlas_size > 0 and _saved_quad0 > Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1:
		_shadow_viewport.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1

func _restore_shadows() -> void:
	if not _near_shadow_active: return
	_near_shadow_active = false
	if is_instance_valid(_moon): _moon.directional_shadow_max_distance = _saved_moon_distance
	if is_instance_valid(_shadow_viewport):
		_shadow_viewport.positional_shadow_atlas_quad_0 = _saved_quad0

func _quiet() -> void:
	# Quiet is sampled at entry, and can be enabled in flight without a camera sweep.
	if Accessibility.reduced and not reduced:
		reduced=true
		_shot=-1
		_quiet_fall()

func _quiet_fall()->void:
	# Quiet mode opens on a grounded still, without a visible fall or a
	# moving camera. The actor is already terminal; only sample its view.
	if not is_instance_valid(_god):return
	if not _god.visible: return
	_god.play_state("defeat", Balance.BOSS_DEFEAT_COLLAPSE_MS)
	for _step in 72:_god._process(1./30.)
	for node in _god.find_children("*","AnimationPlayer",true,false):
		var player:=node as AnimationPlayer
		if player.current_animation=="defeat":
			player.advance(2.4);player.pause()
	_god.set_process(false)

func _resize() -> void:
	if not is_instance_valid(_folio) or not is_instance_valid(_skip): return
	var sz := _ui.size
	var pad := clampf(sz.x * .045, 16., 54.)
	var ins := Vector2(pad, clampf(sz.y * .04, 12., 32.))
	_folio.position = ins
	_folio.size = Vector2(maxf(80., sz.x - 2. * pad - _skip.get_combined_minimum_size().x - 20.), 72.)
	_skip.size = _skip.get_combined_minimum_size() + Vector2(12., 4.)
	_skip.position = Vector2(sz.x - pad - _skip.size.x, ins.y - 5.)
	# Bottom-anchor the text box independently of its first unwrapped
	# minimum height. A long RU caption can wrap upward at either UI size.
	_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_line.offset_left = pad
	_line.offset_right = -pad
	_line.offset_top = -maxf(86., sz.y * .24)
	_line.offset_bottom = -ins.y
	_line.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

func _label(px: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", Accessibility.type_px(px))
	label.add_theme_color_override("font_shadow_color", Color("#13121a"))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color("#191720"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(label)
	return label

func _copy()->void:
	var entry:=Roster.definition(boss_id)
	_folio.text="%s   /   %s"%[tr("EPILOGUE"),tr(entry.breed if _restored else entry.name)]
	_line.text=tr(Sheet[boss_id][1]) if _restored else tr("The seal breaks.")
	_skip.text=tr("Continue") if _restored else tr("Skip scene")
	_resize()

func _process(dt:float)->void:
	if done:return
	age+=dt; _pose()
	if age>=(QUIET_TOTAL if reduced else TOTAL):skip()

func _pose() -> void:
	var t := age * (TOTAL / QUIET_TOTAL if reduced else 1.)
	if not _revealed and t >= 1.55: _reveal()
	if not _restored and t >= CAT_AT_TIME: _restore()
	var shot := 2 if t >= CAT_AT_TIME else (1 if t >= INSERT_AT and not reduced else 0)
	_shard_insert = shot == 1
	_seal.settle(3.35 if reduced else t)
	if shot != _shot:
		_shot = shot
		_god.visible = shot == 0
		_cat.visible = shot == 2
		_kitten.visible = shot == 2
		match shot:
			0:
				# Keep the axis and perspective of the last hit. Include the
				# hero and the pit when they are close enough for a two-shot.
				var at := _god.global_position
				var witness: Vector3 = _game.player.global_position - at
				witness.y = 0.
				var focus := at + witness.limit_length(7.5) * .38 + Vector3.UP * 1.35
				_game.camera_rig.showcase(focus, 15.8, reduced)
			1:
				# Stay on the same side of the pit and keep its stones in
				# view as the seal separates; no macro cut to another room.
				_game.camera_rig.showcase(_seal.global_position + Vector3.UP * .09, 3.15)
			2:
				var at := _kitten.global_position
				_game.camera_rig.showcase(at + Vector3(-.08, .20, -.10), 1.95, reduced)
	# Leave reduced-motion stills and the shadows-off preset exactly as
	# they were. A preference changed mid-film also releases the override.
	var polish_near: bool = not reduced and shot > 0 and _game.camera_rig.current_boom() <= 7.0 and Accessibility.graphics_enabled(&"graphics_shadows")
	if polish_near: _fit_near_shadows()
	else: _restore_shadows()
	if shot == 2: _cat.gesture(t)

func _reveal()->void:
	if _revealed:return
	_revealed=true; unveiled.emit()

func _restore()->void:
	if _restored:return
	_restored=true; _copy(); restored.emit()

func skip()->void:
	if done or get_tree().paused:return
	done=true
	_restore_shadows()
	_reveal();_restore()
	hide();set_process(false);set_process_input(false)
	finished.emit()
	queue_free()

func _input(e:InputEvent)->void:
	if done or get_tree().paused:return
	var pressed:=false
	if e is InputEventKey and e.pressed and not e.echo:
		pressed=e.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER] or e.physical_keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]
	elif e is InputEventJoypadButton and e.pressed:pressed=e.button_index in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_START]
	if pressed:
		get_viewport().set_input_as_handled();skip()
