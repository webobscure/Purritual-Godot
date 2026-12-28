extends CanvasLayer
## Optional presentation of an already committed result. All actors inside this
## viewport are view-only. Disposing/skipping the stage can never write a result.
const Cat := preload("res://scripts/presentation/unbinding/ordinary_feline.gd")
const Floor := preload("res://scripts/presentation/unbinding/stage_floor.gdshader")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const Sheet := {
	&"great_one": [Color("#d2b88a"),"A small paw tests the cold stone.",.24],
	&"veiled_oracle": [Color("#b69dbd"),"The oracle listens. The voices have gone.",.32],
	&"briar_regent": [Color("#bbac76"),"The forest king shakes the last thorn loose.",.34],
	&"bengal_huntress": [Color("#cf9c64"),"The huntress follows a speck of dust.",.35],
	&"lunar_guardian": [Color("#9eb9c4"),"Silver fur catches the first light.",.35],
}
const TOTAL := 7.15
const QUIET_TOTAL := 4.35
signal unveiled
signal restored
signal finished
var boss_id: StringName
var age := 0.
var _model_script: Script
var _revealed := false
var _restored := false
var done := false
var reduced := false
var _v: SubViewport
var _texture: TextureRect
var _ui: Control
var _stage: Node3D
var _god: Node3D
var _cat: Node3D
var _cam: Camera3D
var _floor: ShaderMaterial
var _threads: Array[MeshInstance3D] = []
var _accent: Color
var _folio: Label
var _line: Label
var _skip: Button
var _mat: StandardMaterial3D
var _source_viewport: Viewport
var _was_3d_disabled := false

func configure(id: StringName, visual: Script) -> void:
	assert(not is_inside_tree() and Sheet.has(id) and visual!=null)
	boss_id = id; _model_script = visual

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_PAUSABLE
	reduced = Accessibility.reduced
	_accent = Sheet[boss_id][0]
	# The stage is opaque. Avoid drawing the whole clearing behind the stage as
	# well; restore precisely the previous viewport flag (including on R).
	_source_viewport = get_viewport()
	_was_3d_disabled = _source_viewport.disable_3d
	_source_viewport.disable_3d = true
	_v = SubViewport.new(); _v.name="Chamber"; _v.own_world_3d=true; _v.transparent_bg=false
	_v.render_target_update_mode=SubViewport.UPDATE_ALWAYS; add_child(_v)
	_stage = Node3D.new(); _v.add_child(_stage)
	_ui = Control.new(); add_child(_ui); _ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_texture=TextureRect.new(); _texture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_texture.mouse_filter=Control.MOUSE_FILTER_IGNORE; _ui.add_child(_texture)
	_texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _texture.texture=_v.get_texture()
	_ui.resized.connect(_resize)
	var back := WorldEnvironment.new(); var env := Environment.new()
	env.background_mode=Environment.BG_COLOR; env.background_color=Color("#151b23")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color=Color("#c1c5cb"); env.ambient_light_energy=.89
	back.environment=env; _stage.add_child(back)
	var ground:=MeshInstance3D.new(); var slab:=PlaneMesh.new(); slab.size=Vector2(80,80)
	_floor=ShaderMaterial.new(); _floor.shader=Floor; _floor.set_shader_parameter("ink",_accent)
	ground.mesh=slab; ground.material_override=_floor; ground.position.y=-.008; _stage.add_child(ground)
	_cam=Camera3D.new(); _cam.projection=Camera3D.PROJECTION_ORTHOGONAL; _cam.current=true
	_cam.keep_aspect=Camera3D.KEEP_HEIGHT; _stage.add_child(_cam)
	_light(Vector3(-2,3,-4),Color("#f5ede1"),.90)
	_light(Vector3(2.6,2.4,2.),_accent,1.58)
	_light(Vector3(3.2,1,-1.7),Color("#d1e0e5"),.39)
	_god=_model_script.new() as Node3D; _god.name="ReleasedBossPortrait"; _stage.add_child(_god)
	_cat=Cat.new(); _cat.process_priority=-1; _cat.configure(boss_id); _cat.name="RestoredPortrait"; _stage.add_child(_cat)
	# Broken seals remain on the floor, not jewelry on the recovered cat.
	_mat=StandardMaterial3D.new(); _mat.albedo_color=_accent.darkened(.22); _mat.metallic=.55; _mat.roughness=.54
	for i in 12:
		var s:=MeshInstance3D.new(); var shard:=PrismMesh.new()
		shard.size=Vector3(.020+(i%3)*.008,.11+(i%4)*.036,.016); s.mesh=shard
		s.material_override=_mat; s.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _stage.add_child(s)
		_threads.append(s)
	_border(0.,.047,Color("#101419"))
	_border(.934,1.,Color("#101419"))
	_border(.047,.0485,_accent.darkened(.62))
	_border(.9325,.934,_accent.darkened(.62))
	_folio=_label(21,_accent); _line=_label(29,Color("#e2ded1"))
	_skip=Button.new(); _skip.flat=true; _skip.add_theme_font_size_override("font_size",Accessibility.type_px(20))
	_skip.text=tr("Skip scene"); _skip.pressed.connect(skip); _ui.add_child(_skip)
	_skip.focus_mode=Control.FOCUS_ALL; _skip.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	Language.changed.connect(_copy); Accessibility.changed.connect(_quiet)
	_copy(); _resize(); _pose()

func _exit_tree() -> void:
	if is_instance_valid(_source_viewport): _source_viewport.disable_3d = _was_3d_disabled

func _border(top:float,bottom:float,ink:Color)->void:
	var band:=ColorRect.new(); band.color=ink; band.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_ui.add_child(band); band.anchor_right=1.; band.anchor_top=top; band.anchor_bottom=bottom

func _quiet() -> void:
	# Quiet is sampled at entry, and can be enabled in flight without a camera sweep.
	if Accessibility.reduced: reduced = true

func _resize() -> void:
	if not is_instance_valid(_ui):return
	var sz:=_ui.size
	var factor:=minf(1.,minf(1120./maxf(1.,sz.x),720./maxf(1.,sz.y)))
	_v.size=Vector2i(maxi(8,int(sz.x*factor)),maxi(8,int(sz.y*factor)))
	if not is_instance_valid(_folio) or not is_instance_valid(_skip):return
	var pad:=clampf(sz.x*.052,18.,62.)
	_folio.position=Vector2(pad,sz.y*.075); _folio.size=Vector2(sz.x-2.*pad,40)
	_line.position=Vector2(pad,sz.y*.826); _line.size=Vector2(sz.x-2.*pad,sz.y*.14)
	_skip.size=_skip.get_combined_minimum_size()+Vector2(16,6)
	_skip.position=Vector2(sz.x-pad-_skip.size.x,sz.y*.075-5.)

func _label(px:int,color:Color)->Label:
	var l:=Label.new(); l.add_theme_color_override("font_color",color); l.add_theme_font_size_override("font_size",Accessibility.type_px(px))
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.mouse_filter=Control.MOUSE_FILTER_IGNORE; _ui.add_child(l); return l

func _light(at:Vector3,tint:Color,power:float)->void:
	var l:=DirectionalLight3D.new(); l.light_color=tint; l.light_energy=power; l.shadow_enabled=false
	_stage.add_child(l); l.position=at; l.look_at(Vector3(0,.35,0))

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

func _pose()->void:
	var t:=age*(TOTAL/QUIET_TOTAL if reduced else 1.)
	var tear:=smoothstep(1.55,3.54,t)
	var after:=smoothstep(3.30,4.35,t)
	if not _revealed and tear>0.:_reveal()
	if not _restored and t>=3.66:_restore()
	var framing:=smoothstep(1.07,4.85,t) if not reduced else (1. if t>=3.5 else 0.)
	var size:=lerpf(2.80,1.36,framing)
	# Orthographic width is derived from height; portrait-like 4:3 exports still fit.
	var aim:=Vector3(0,lerpf(.72,.35,framing),.015)
	var angle:=(-.82+.13*framing) if not reduced else -.75
	_cam.position=aim+Vector3(sin(angle)*4.4,lerpf(1.3,.80,framing),-cos(angle)*4.4)
	_cam.look_at(aim); _cam.size=size
	_god.visible=t<(3.50 if reduced else 3.52); _cat.visible=t>=(3.50 if reduced else 3.18)
	var collapse:=1.-tear*.86
	if reduced: collapse=1. if t<3.5 else .14
	_god.scale=Vector3.ONE*float(Sheet[boss_id][2])*collapse
	_god.rotation.y=.08
	_cat.scale=Vector3.ONE*(1. if reduced else lerpf(.67,1.,smoothstep(3.18,3.99,t)))
	_cat.rotation.y=lerpf(.08,.02,after)
	if _cat.visible:
		_cat.gesture(t)
		if boss_id==&"bengal_huntress" and not reduced:_cat.position.z=-.09*after
	_floor.set_shader_parameter("intact",1.-tear)
	for i in _threads.size():
		var s:=_threads[i]; var a:=TAU*i/12.+.18
		var r:=lerpf(.56,1.1,tear)
		var sink:=0. if reduced else (sin(PI*tear)*(.22+.10*(i%3)))
		s.position=Vector3(cos(a)*r,lerpf(.13,.006,tear)+sink,sin(a)*r)
		s.rotation=Vector3(lerpf(.14,1.54,tear),-a,0.)
		s.visible=t<4.8 or i%3==0

func _reveal()->void:
	if _revealed:return
	_revealed=true; unveiled.emit()

func _restore()->void:
	if _restored:return
	_restored=true; _copy(); restored.emit()

func skip()->void:
	if done or get_tree().paused:return
	done=true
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
