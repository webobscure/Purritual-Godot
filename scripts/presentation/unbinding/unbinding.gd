extends CanvasLayer
## Optional presentation of an already committed result. All actors inside this
## viewport are view-only. Disposing/skipping the stage can never write a result.
const Cat := preload("res://scripts/presentation/unbinding/ordinary_feline.gd")
const Seal := preload("res://scripts/presentation/unbinding/broken_seal.gd")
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
var _seal: Node3D
var _feet:=PackedInt32Array()
var _shard_insert := false
const SEAL_AT := Vector3(-.63, .0, -.30)
const CAT_AT := Vector3(.075, .0, -.012)
const INSERT_AT := 2.12
const CAT_AT_TIME := 3.40
var _accent: Color
var _folio: Label
var _line: Label
var _skip: Button
var _fall_started := false
var _lamps:Array[DirectionalLight3D]=[]
var _night:Environment
var _dusk:=false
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
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color=Color("#c1c5cb"); env.ambient_light_energy=.63
	_night=env;back.environment=env; _stage.add_child(back)
	var ground:=MeshInstance3D.new(); var slab:=PlaneMesh.new(); slab.size=Vector2(80,80)
	_floor=ShaderMaterial.new(); _floor.shader=Floor; _floor.set_shader_parameter("ink",_accent)
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.mesh=slab; ground.material_override=_floor; ground.position.y=-.001; _stage.add_child(ground)
	_cam=Camera3D.new(); _cam.projection=Camera3D.PROJECTION_ORTHOGONAL; _cam.current=true
	_cam.keep_aspect=Camera3D.KEEP_HEIGHT; _stage.add_child(_cam)
	_light(Vector3(-2.2,3.4,-3.0),Color("#f5e1c4"),1.08,true)
	_light(Vector3(2.6,2.4,2.),_accent,1.06)
	_light(Vector3(3.2,1,-1.7),Color("#b0c7d7"),.31)
	_god=_model_script.new() as Node3D; _god.name="ReleasedBossPortrait"; _stage.add_child(_god)
	_cat=Cat.new(); _cat.cinematic=true; _cat.process_priority=-1; _cat.configure(boss_id); _cat.name="RestoredPortrait"; _stage.add_child(_cat)
	# Keep the actor's geometry, material, and authored death motion; moderate
	# its arena-sized private lamps in this much smaller lighting setup.
	for node in _god.find_children("*","Light3D",true,false):
		var lamp:=node as Light3D
		# The arena Bengal's point key is 51.1 at full-size distance.
		# Its metre distances shrink in a portrait; copying that intensity
		# clips the copper coat to peach. Only change the stage instance.
		if lamp.light_energy>10.:lamp.light_color=lamp.light_color.lerp(Color("#c5d3d5"),.61)
		lamp.light_energy=minf(lamp.light_energy*.39, 2.40)
	_god.scale=Vector3.ONE*float(Sheet[boss_id][2]); _god.rotation.y=.08
	_cat.position=CAT_AT; _cat.rotation.y=.24
	for n in ["Foot_front_L","Foot_front_R","Toe_back_L_Pointer","Toe_back_L_Pointer.002"]:
		_feet.append(_cat.skeleton.find_bone(n))
	# Read post-modifier output when the imported skin has its actual pose.
	_cat.skeleton.skeleton_updated.connect(_paw_contacts)
	if reduced:_quiet_fall()
	_seal=Seal.new();_seal.name="BrokenWitnessSeal";_stage.add_child(_seal);_seal.position=SEAL_AT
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
	if Accessibility.reduced and not reduced:
		reduced=true
		_quiet_fall()

func _quiet_fall()->void:
	# Quiet mode opens on a grounded still, without a visible fall or a
	# moving camera. Sample that same view-only authored state before draw.
	if not is_instance_valid(_god):return
	_fall_started=true
	_god.play_state("defeat",1230.)
	for _step in 48:_god._process(1./30.)
	for node in _god.find_children("*","AnimationPlayer",true,false):
		var player:=node as AnimationPlayer
		if player.current_animation=="defeat":
			player.advance(1.6);player.pause()
	_god.set_process(false)

func _paw_contacts()->void:
	if not is_instance_valid(_floor) or not _cat.visible:return
	var sk:Skeleton3D=_cat.skeleton
	for i in _feet.size():
		if _feet[i]<0:continue
		var point:=sk.to_global(sk.get_bone_global_pose(_feet[i]).origin)
		var gain:=1.-smoothstep(.030,.099,point.y)
		_floor.set_shader_parameter("pad%d"%i,Vector3(point.x,point.z,gain))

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

func _light(at:Vector3,tint:Color,power:float,casts:=false)->void:
	var l:=DirectionalLight3D.new(); l.light_color=tint; l.light_energy=power; l.shadow_enabled=casts
	if casts:
		l.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
		l.directional_shadow_max_distance=7.0; l.shadow_bias=.065;l.shadow_normal_bias=.9
		l.light_angular_distance=0.
	_stage.add_child(l); l.position=at; l.look_at(Vector3(0,.35,0)); _lamps.append(l)

func _lighting(cursed:bool)->void:
	if cursed==_dusk:return
	_dusk=cursed
	_night.ambient_light_color=Color("#92a3aa") if cursed else Color("#c1c5cb")
	_night.ambient_light_energy=.46 if cursed else .63
	_lamps[0].light_color=Color("#cecac1") if cursed else Color("#f5e1c4")
	_lamps[0].light_energy=.73 if cursed else 1.08
	_lamps[1].light_color=Color("#8eaaa9") if cursed else _accent
	_lamps[1].light_energy=.92 if cursed else 1.06
	_lamps[2].light_energy=.20 if cursed else .31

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

# Contact sampled from the actual deformed OracleSkin (not its arena
# hit spheres). The imported hairless skin rests 3.25 cm above its old
# proxy in the held side pose. Corrections are on the epilogue copy only.
const ORACLE_CONTACT := [Vector2(.127,0.),Vector2(.261,.00547),Vector2(.394,.01880),
	Vector2(.527,.02976),Vector2(.661,.03906),Vector2(.794,.04109),
	Vector2(.927,.03850),Vector2(1.061,.03330),Vector2(1.194,.03252)]
func _contact_height(t:float)->float:
	if boss_id!=&"veiled_oracle":return 0.
	for i in range(1,ORACLE_CONTACT.size()):
		var a:Vector2=ORACLE_CONTACT[i-1];var b:Vector2=ORACLE_CONTACT[i]
		if t<=b.x:return -lerpf(a.y,b.y,clampf((t-a.x)/(b.x-a.x),0.,1.))
	return -float(ORACLE_CONTACT[-1].y)

func _pose()->void:
	var t:=age*(TOTAL/QUIET_TOTAL if reduced else 1.)
	# Three live, matched cuts. Both bodies keep full scale. The physically
	# shared seal carries the cut: it is below the god, then beside the cat.
	# In quiet mode there are two locked-off views, without the macro/track.
	if not _fall_started and t>=.16:
		_fall_started=true
		_god.play_state("defeat",1230.)
	if not _revealed and t>=1.55:_reveal()
	if not _restored and t>=CAT_AT_TIME:_restore()
	var insert:=not reduced and t>=INSERT_AT and t<CAT_AT_TIME
	_shard_insert=insert
	_god.visible=t<(CAT_AT_TIME if reduced else INSERT_AT)
	_god.position.y=_contact_height(TOTAL if reduced else t)
	_cat.visible=t>=CAT_AT_TIME
	_lighting(_god.visible)
	_seal.settle(3.35 if reduced else t)
	var aim:Vector3
	var off:Vector3
	var size:float
	if _cat.visible:
		# No orbit and no walking in place: the cat has just come to and
		# notices the inert seal. Her feet carry her weight throughout.
		var settle:=0. if reduced else smoothstep(3.45,6.70,t)
		aim=CAT_AT+Vector3(-.015,.335,-.055)
		off=Vector3(2.45,1.17,-3.3)
		size=lerpf(1.40,1.28,settle)
		_cat.gesture(t);_paw_contacts()
	elif insert:
		var drift:=smoothstep(INSERT_AT,3.30,t)
		aim=SEAL_AT+Vector3(-.003, .005, .006)
		off=Vector3(.34,.80,-.48)
		size=lerpf(.47,.44,drift)
	else:
		var fall:=0. if reduced else smoothstep(.34,1.78,t)
		aim=Vector3(lerpf(0.,.062,fall),lerpf(.63,.47,fall),-.025)
		off=Vector3(2.89,1.76,-3.42)
		size=lerpf(2.78,2.60,fall)
	_cam.position=aim+off;_cam.look_at(aim);_cam.size=size
	_floor.set_shader_parameter("intact",1.-smoothstep(1.56,3.28,t))
	_floor.set_shader_parameter("cat_present",1. if _cat.visible else 0.)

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
