extends CanvasLayer
## Directs the existing clearing after its result is committed. This node owns
## captions and local presentation only: no new viewport, actor, world or
## gameplay state. The shell opens around the same living cat rig.
const MonsterShell := preload("res://scripts/presentation/monsters/monster_shell.gd")
const Seal := preload("res://scripts/presentation/unbinding/broken_seal.gd")
const Geometry := preload("res://scripts/presentation/unbinding/visible_geometry.gd")
const RenderedFloor := preload("res://scripts/presentation/unbinding/rendered_floor.gd")
const Drift := preload("res://scripts/presentation/unbinding/curse_drift.gd")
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
var _fractured := false
var _called := false
var _revealed := false
var _restored := false
var done := false
var reduced := false
var _game: Node3D
var _god: Node3D
var _shell: MonsterShell
var _kitten_key: OmniLight3D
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
var _shard_insert := false # No scene insert hides both animals.
var _ghost: Drift
var _god_alpha := 1. # The actual body is never faded.
var _cat_alpha := 0. # No second animal is rendered.
var _adopted:=false
var _settled := false
var _terminal_transform: Transform3D
var _terminal_bounds: AABB
var _floor_anchor: Vector3
var _land_shift := Vector3.ZERO
var _terrain:=RenderedFloor.new()
var _terminal_low:Dictionary={}
var _prelift_base_y:=0.
var _prelift_height:=0.
var _floor_delta:=0.
var _settle_entry_delta:=0.
var _measured_body_length:=0.
var _small_body_length:=0.
var _target_scale := .12
var _visual_scale := 1.
var _boss_lights: Array[Dictionary] = []
var _curse_materials:Array[Dictionary]=[]
var _quiet_modifiers:Array[Dictionary]=[]
# Near shots need finer shadow maps than the clearing's normal 60 m view.
# Save, change, and restore only existing renderer settings; never lights,
# shadow enablement, intensity, or the user's graphics preference.
var _near_shadow_active := false
var _moon: DirectionalLight3D
var _shadow_viewport: Viewport
var _saved_moon_distance := 0.
var _saved_quad0 := 0

const SHRINK_BEGIN := MonsterShell.BREAK_AT
const MORPH_END := 4.05
const FADE_END := 4.55 # Curse glow ends, NOT an animal fade.
const CAT_AT_TIME := FADE_END
const ADULT_BODY := {&"great_one":.52,&"veiled_oracle":.48,&"briar_regent":.64,&"bengal_huntress":.55,&"lunar_guardian":.49}
const SHELL_BOOM := 12.4
const KITTY_BOOM := 1.79
const EMERGE := SHRINK_BEGIN + MonsterShell.BREAK_SECONDS*MonsterShell.SHOW_CAT
# First glimpse between the plates, then a short push off the stones.
const TAKEOFF := EMERGE + .29
const HOP_HEIGHT := {Roster.GREAT_ONE:.42, Roster.ORACLE:.49, Roster.REGENT:.52,
	Roster.BENGAL:.60, Roster.LUNAR:.55}

func configure(id: StringName, clearing: Node3D, model: Node3D, kitten: Node3D) -> void:
	assert(not is_inside_tree() and Sheet.has(id))
	boss_id = id
	_game = clearing
	_god = model
	_shell = model.get_node_or_null("../MonsterShell")
	if _shell: _shell.direct_release()
	_kitten = kitten
	_cat = kitten.get_node("ModelRoot/FreedGuardian")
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
	_seal.configure(_god.global_position, Sheet[boss_id][0])
	_ghost = Drift.new()
	_ghost.name = "DispersingCurse"
	_game.add_child(_ghost)
	if _shell:
		_kitten_key = OmniLight3D.new()
		_kitten_key.name = "ReleasedCatKey"
		_kitten_key.light_cull_mask = GreatOneModel.FUR_LAYER
		_kitten_key.light_color = Color("#ffebd4")
		_kitten_key.omni_range = 2.
		_kitten_key.light_energy = 0.
		_game.add_child(_kitten_key)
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
	_terrain.read(_game)
	_prelift_base_y=_god.global_position.y
	# The closed ritual pit cap is often about 7cm above game physics.
	# Blend the giant's visual support during its natural descent so the
	# subsequent floor anchor never jumps as the scale becomes small.
	_prelift_height=_terrain.height_at(Vector2(_god.global_position.x,_god.global_position.z))
	if reduced: _quiet_fall()
	_pose()

func _exit_tree() -> void:
	if not done: AudioManager.stop_unbinding()
	_restore_shadows()
	for item in _hud_visibility:
		if is_instance_valid(item): item.visible = _hud_visibility[item]
	if is_instance_valid(_seal): _seal.queue_free()
	if is_instance_valid(_ghost): _ghost.queue_free()
	if is_instance_valid(_kitten_key): _kitten_key.queue_free()
	# A successful adoption must NOT restore the giant or its curse.
	if not _adopted:
		_restore_boss_visual()
		if is_instance_valid(_kitten):_kitten.queue_free()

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
		if not _settled: _quiet_fall()
		_pose()

func _quiet_fall()->void:
	# Quiet/skip shows the exact same native final still immediately.
	# A standing gait SkeletonModifier otherwise continues its old 0.12 s
	# blend AFTER an AnimationPlayer fast-forward and can pull planted paws
	# through the floor. Remove only that transient GreatOne pose layer
	# until the same model resumes its normal friendly visual controller.
	if not is_instance_valid(_god) or not _god.visible:return
	for n in _god.find_children("*","SkeletonModifier3D",true,false):
		var modifier:=n as SkeletonModifier3D
		var script:Script=modifier.get_script()
		if script==null or not script.resource_path.ends_with("/great_one_pose_layer.gd"):continue
		var known:=false
		for row in _quiet_modifiers:
			if row.modifier==modifier:known=true;break
		if not known:_quiet_modifiers.append({"modifier":modifier,"active":modifier.active})
		modifier.active=false
	_god.play_state("defeat", Balance.BOSS_DEFEAT_COLLAPSE_MS)
	for _step in 72:_god._process(1./30.)
	for node in _god.find_children("*","AnimationPlayer",true,false):
		var player:=node as AnimationPlayer
		if player.current_animation=="defeat" and player.has_animation("defeat"):
			var clip:=player.get_animation("defeat")
			player.play("defeat",0.,1.) # no blend from prelethal chase
			player.advance(0.)
			player.seek(clip.length,true,true)
			player.pause()
	for node in _god.find_children("*","Skeleton3D",true,false):
		(node as Skeleton3D).force_update_all_bone_transforms()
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

## Sample the real finished pose once. After this the uniform scale is
## around the measured lowest visible vertex, not the actor/body origin.
## Owned skeletal node transforms remain frozen and inherit this root;
## actual combat body, collision, waves and outcome stay untouched.
func _settle() -> void:
	if _settled:return
	_settled=true
	_god.set_process(false)
	for node in _god.find_children("*","AnimationPlayer",true,false):
		var p:=node as AnimationPlayer
		if p.current_animation=="defeat": p.pause()
	# Freeze the monster first. While the native animal is still concealed,
	# orient it towards the near side of the clearing for its short exit.
	if _shell:
		_shell.separate(0., reduced)
		_god.global_rotation.y = PI-.63
		_kitten.model_root.rotation.y = _god.global_rotation.y
	_terminal_transform=_god.global_transform
	var anchors:=Geometry.head_and_rump(_god)
	var direction:=Vector3.ZERO
	if anchors.size()==2:
		direction=anchors[0]-anchors[1];direction.y=0.;direction=direction.normalized()
	var projected:Array[float]=[INF,-INF]
	var support:Array[Vector3]=[Vector3.INF] # sentinel opts into the one-shot real vertices
	_terminal_bounds=Geometry.bounds(_god,[],false,direction,projected,support)
	_floor_anchor=_terminal_bounds.get_center()
	_floor_anchor.y=_terminal_bounds.position.y
	if _shell:
		# A long tail can move the bounds centre well outside the chest.
		_floor_anchor.x = _terminal_transform.origin.x
		_floor_anchor.z = _terminal_transform.origin.z
	# Adult body length excludes the tail and follows this actual posed
	# model. Real head-to-tail-base axis plus the visible nose projection.
	var fallback:=.68*maxf(_terminal_bounds.size.x,_terminal_bounds.size.z)
	_measured_body_length=projected[1]-anchors[1].dot(direction) if anchors.size()==2 and direction.length_squared()>.5 and is_finite(projected[1]) else fallback
	if _measured_body_length<.50:_measured_body_length=fallback
	_target_scale=clampf(float(ADULT_BODY[boss_id])/maxf(.001,_measured_body_length),.025,.35)
	_small_body_length=_measured_body_length*_target_scale
	var landing := _floor_anchor
	if _shell:
		landing = _terminal_transform.origin - _terminal_transform.basis.z.normalized()*.82
	_kitten.global_position=_game.unbinding_land(landing)
	_land_shift=_kitten.global_position-_floor_anchor
	_land_shift.y=0.
	# Only actual low posed vertices could hit the raised top, even at
	# the smallest scale. Cache a conservative lower envelope once.
	var cutoff:=_floor_anchor.y+(_terrain.max_height+.02)/maxf(.025,_target_scale)
	var contact_radius:=0.
	for i in range(1,support.size()):
		var q:=support[i]
		contact_radius=maxf(contact_radius,Vector2(q.x-_terminal_transform.origin.x,q.z-_terminal_transform.origin.z).length()*_target_scale)
		if q.y<=cutoff:RenderedFloor.remember_low(_terminal_low,q,RenderedFloor.SHRINK_GRID)
	_settle_entry_delta=_rest_floor_delta(1.,0.)
	_cat.prepare_terminal(_god,_target_scale,_floor_anchor.y,_terrain,maxf(.65,contact_radius+.22))
	for n in _god.find_children("*","Light3D",true,false):
		_boss_lights.append({"light":n,"transform":n.global_transform,"energy":n.light_energy,"visible":n.visible})
	var unique:Dictionary={}
	for m in Geometry.visible_meshes(_god):
		for k in m.mesh.get_surface_count():
			var mat:=m.get_active_material(k) as StandardMaterial3D
			if mat==null or not mat.emission_enabled or unique.has(mat):continue
			unique[mat]=true
			# Modify only curse/eye light energy, never geometry, alpha,
			# albedo, coat, textures or the actual Mesh/Skin resource.
			_curse_materials.append({"material":mat,"energy":mat.emission_energy_multiplier})

func _rest_floor_delta(scale_now:float,u:float)->float:
	var delta:=RenderedFloor.CLEARANCE-_floor_anchor.y
	var centre:=_floor_anchor+_land_shift*u
	var radius:=Vector2(_terminal_bounds.size.x,_terminal_bounds.size.z).length()*.5*scale_now+.02
	radius += Vector2(_floor_anchor.x-_terminal_bounds.get_center().x,_floor_anchor.z-_terminal_bounds.get_center().z).length()*scale_now
	var flat:=_terrain.uniform_at(Vector2(centre.x,centre.z),radius)
	if is_finite(flat):return flat+delta
	var margin:=RenderedFloor.SHRINK_GRID*sqrt(2.)*scale_now+.012
	for q:Vector3 in _terminal_low.values():
		var v:=_floor_anchor+(q-_floor_anchor)*scale_now+_land_shift*u
		delta=maxf(delta,_terrain.height_at(Vector2(v.x,v.z),margin,RenderedFloor.FEATHER)+RenderedFloor.CLEARANCE-v.y)
	return delta

func _prelift(t:float)->void:
	var p:=_god.global_position
	p.y=_prelift_base_y+_prelift_height*(1. if reduced else smoothstep(0.,.70,t))
	_god.global_position=p

func _shrink(t: float,quiet:=false) -> void:
	var u:=smoothstep(SHRINK_BEGIN,MORPH_END,t)
	var size_progress := u
	if _shell:
		_shell.separate((t-SHRINK_BEGIN)/MonsterShell.BREAK_SECONDS, quiet)
		# The full-sized biped opens around an already small cat.
		size_progress = smoothstep(SHRINK_BEGIN,EMERGE,t)
		u = smoothstep(TAKEOFF,MORPH_END,t)
	_visual_scale=exp(lerpf(0.,log(_target_scale),size_progress))
	var xf:=_terminal_transform
	xf.basis*= _visual_scale
	xf.origin=_floor_anchor+(_terminal_transform.origin-_floor_anchor)*_visual_scale+_land_shift*u
	_floor_delta=_rest_floor_delta(_visual_scale,u)
	# At the giant hold the prelift is already nearly exact. If the
	# giant had slightly conservative support, ease DOWN off it; any
	# required positive clearance applies immediately to avoid clipping.
	if not quiet:
		_floor_delta=maxf(_floor_delta,lerpf(maxf(0.,_settle_entry_delta),_floor_delta,smoothstep(SHRINK_BEGIN,SHRINK_BEGIN+.24,t)))
	if _shell:
		if not quiet:
			xf.origin.y += float(HOP_HEIGHT[boss_id]) * 4. * u * (1.-u)
			# Nose up on takeoff, tuck on descent, level at both contacts.
			xf = xf.rotated_local(Vector3.RIGHT,.23*sin(TAU*u))
		_kitten_key.global_position = _floor_anchor+_land_shift*u+Vector3(-.38,.73,.60)
		_kitten_key.light_energy = (2.1 if boss_id==Roster.BENGAL else 3.8)*size_progress
	xf.origin.y+=_floor_delta
	_god.global_transform=xf
	# The shell restores the native render layers only at cat size.
	_god.visible=true;_kitten.visible=false
	_god_alpha=1.;_cat_alpha=0.
	var curse:=1.-smoothstep(SHRINK_BEGIN,FADE_END,t)
	for row in _boss_lights:
		var light:Light3D=row.light
		if is_instance_valid(light):
			light.global_transform=row.transform
			light.light_energy=row.energy*curse
	for row in _curse_materials:
		if is_instance_valid(row.material):row.material.emission_energy_multiplier=row.energy*curse
	if quiet:_ghost.hide()
	else:
		_ghost.disperse(_floor_anchor+_land_shift*u+Vector3.UP*(_floor_delta+_terminal_bounds.size.y*.32*_visual_scale),
			maxf(_terminal_bounds.size.x,_terminal_bounds.size.z)*_visual_scale,
			clampf((t-SHRINK_BEGIN)/(FADE_END-SHRINK_BEGIN),0.,1.))

func _restore_boss_visual() -> void:
	if not _settled or not is_instance_valid(_god) or _adopted:return
	_god.global_transform=_terminal_transform
	_visual_scale=1.
	for row in _boss_lights:
		if is_instance_valid(row.light):
			row.light.global_transform=row.transform
			row.light.light_energy=row.energy;row.light.visible=row.visible
	for row in _curse_materials:
		if is_instance_valid(row.material):row.material.emission_energy_multiplier=row.energy
	for row in _quiet_modifiers:
		if is_instance_valid(row.modifier):row.modifier.active=row.active

# Sample the same clock as the armour and the hop. In reduced motion the
# kitten appears on the second still. Never catch up a missed crash over it.
func _sound_at(t: float) -> void:
	var call_at := CAT_AT_TIME if reduced else TAKEOFF
	if not _fractured and t >= SHRINK_BEGIN:
		_fractured = true
		if t < call_at: AudioManager.play_armor_break(boss_id)
	if not _called and t >= call_at:
		_called = true
		if t < call_at+.65: AudioManager.play_kitten(boss_id)

func _pose() -> void:
	var t := age * (TOTAL / QUIET_TOTAL if reduced else 1.)
	if _shell: _sound_at(t)
	if not _revealed and t >= 1.55: _reveal()
	if not _settled:
		_prelift(t)
		if t>=SHRINK_BEGIN or reduced:_settle()
	if _settled:_cat.prepare_floor_tick()
	if not _restored and t >= CAT_AT_TIME: _restore()
	_seal.sample_at(t, FADE_END, reduced)
	var at:=_god.global_position if not _settled else _floor_anchor
	var witness: Vector3 = _game.player.global_position-at
	witness.y=0.
	if reduced:
		# Two stills show the kneeling monster and the released cat.
		var shot := 2 if t>=CAT_AT_TIME or _visual_scale<.999 else 0
		if shot!=_shot:
			_shot=shot;_ghost.hide();_god.visible=true;_kitten.visible=false
			if shot==0:
				_shrink(SHRINK_BEGIN,true)
				_game.camera_rig.showcase(at+witness.limit_length(7.5)*.24+Vector3.UP*maxf(.7,_terminal_bounds.size.y*.48),15.8,true)
			else:
				_shrink(FADE_END,true)
				_game.camera_rig.showcase(_floor_anchor+_land_shift+Vector3.UP*(_floor_delta+maxf(.12,_terminal_bounds.size.y*_target_scale*.48)),KITTY_BOOM,true)
	else:
		if t<SHRINK_BEGIN:
			_shot=0
			_god.visible=true;_kitten.visible=false
			var kneel := smoothstep(.1,SHRINK_BEGIN,t)
			var target := at+witness.limit_length(7.5)*lerpf(.29,.19,kneel)+Vector3.UP*1.15
			_game.camera_rig.showcase(target,lerpf(15.8,SHELL_BOOM,kneel))
		else:
			_shrink(t)
			_shot=2 if t>=MORPH_END else 0
			var u:=smoothstep(SHRINK_BEGIN,MORPH_END,t)
			var travel := smoothstep(TAKEOFF,MORPH_END,t) if _shell else u
			var centre:=_floor_anchor+_land_shift*travel
			centre.y+=_floor_delta+_terminal_bounds.size.y*_visual_scale*.48
			if _shell: centre.y += float(HOP_HEIGHT[boss_id])*4.*travel*(1.-travel) + .75*(1.-u)
			var focus:=centre+witness.limit_length(7.5)*.19*(1.-u)
			var boom:=exp(lerpf(log(SHELL_BOOM),log(KITTY_BOOM),u))
			var progress:=clampf((t-SHRINK_BEGIN)/(MORPH_END-SHRINK_BEGIN),0.,1.)
			var derivative:=6.*progress*(1.-progress)/(MORPH_END-SHRINK_BEGIN)
			var velocity:=boom*log(KITTY_BOOM/SHELL_BOOM)*derivative
			boom=clampf(boom+velocity/maxf(.1,_game.camera_rig.showcase_smoothing),KITTY_BOOM,SHELL_BOOM)
			_game.camera_rig.showcase(focus,boom)
			if t>=MORPH_END:_cat.gesture(t-MORPH_END)
	var polish_near:bool=not reduced and _settled and _game.camera_rig.current_boom()<=7.0 and Accessibility.graphics_enabled(&"graphics_shadows")
	if polish_near:_fit_near_shadows()
	else:_restore_shadows()

func _reveal()->void:
	if _revealed:return
	_revealed=true; unveiled.emit()

func _restore()->void:
	if _restored:return
	_restored=true; _copy(); restored.emit()

func skip()->void:
	if done or get_tree().paused:return
	done=true
	AudioManager.stop_unbinding()
	_restore_shadows()
	if not _settled:
		_quiet_fall()
		_prelift(SHRINK_BEGIN)
		_settle()
	_reveal();_restore()
	_shrink(FADE_END,true)
	_ghost.hide()
	# No swap or duplicate: reparent the original visible BossModel and
	# show the normal proxy in the same synchronous call. The actual model
	# remains the same instance and the same mesh/skin through its lifespan.
	_cat.adopt(_god,_target_scale,_curse_materials,_quiet_modifiers,_floor_anchor.y+_floor_delta-_kitten.global_position.y-RenderedFloor.CLEARANCE)
	_adopted=true
	_kitten.show()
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
