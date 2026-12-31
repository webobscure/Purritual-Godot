extends Node3D
## Ash Road / Offering / Threshold. A hand-authored sequence; all five actor
## types are render-only views from the actual game. There are no encounter or combat nodes.
const Hero := preload("res://scripts/presentation/intro_performer.gd")
const Staff := preload("res://scripts/presentation/ritual_staff_view.gd")
const StoryCat := preload("res://scripts/presentation/cat_presentation.gd")
const Feral := preload("res://assets/models/feral_readability/export/feral_ash.glb")
const GreatOne := preload("res://scripts/great_one/great_one_model.gd")
const Roads := preload("res://scripts/presentation/intro_scenery.gd")
const ALTAR := Vector3(.35, .515, -.32)
const FLOOR := .038
const PICKUP := Vector3(-2.27,.593,-.48)
const LANDING := Vector3(-.25,.515,-.24)
const RAMP_START := Vector3(1.70,FLOOR,-1.72)
const RAMP_END := Vector3(.59,.515,-.60)
var _staff_start := Vector3.ZERO
var _landing_pose := Transform3D.IDENTITY
var _was_carrying := false
var _last_time := -1.0
var hero: Hero
var rig: Skeleton3D
var right_socket: BoneAttachment3D
var left_socket: BoneAttachment3D
var blade: Node3D
var staff: Staff
var camera: Camera3D
var foes: Array[Node3D] = []
var cats: Array[Node3D] = []
var boss: Node3D
var land: Roads
var bolt: MeshInstance3D
var slash: MeshInstance3D
var sigil: MeshInstance3D
var _players: Dictionary = {}
var _raised: OmniLight3D
var _face_key: OmniLight3D


func assemble() -> void:
	_assemble_begin()
	for i in 2:_assemble_pair(i)
	_assemble_boss()
	_assemble_end()

## The title loader yields only between complete native presentation stages.
## No encounter node enters a worker thread; normal direct film tests use assemble().
func assemble_loading(owner:CanvasLayer) -> bool:
	_assemble_begin()
	await get_tree().process_frame
	if owner.cancelled:return false
	for i in 2:
		_assemble_pair(i)
		await get_tree().process_frame
		if owner.cancelled:return false
	_assemble_boss()
	await get_tree().process_frame
	if owner.cancelled:return false
	_assemble_end()
	return true

func _assemble_begin() -> void:
	land = Roads.new()
	add_child(land)
	land.build()
	camera = Camera3D.new()
	camera.name = "FilmCamera"
	add_child(camera)
	camera.current = true
	hero = Hero.new()
	hero.model_path = "res://assets/models/cultist/export/cultist.glb"
	hero.name = "Cultist"
	add_child(hero)
	_register(hero)
	rig = hero.skeleton
	right_socket = hero.dagger_hand.get_parent() as BoneAttachment3D
	left_socket = _socket("StaffSocket","arm_L")
	blade = hero.dagger_hand
	staff = hero.ritual_staff

func _assemble_pair(i:int) -> void:
	var foe := Feral.instantiate() as Node3D
	foe.name = "Feral%d" % (i + 1)
	add_child(foe)
	foe.scale = Vector3.ONE * (.79 if i == 0 else .88)
	for child in foe.find_children("*","MeshInstance3D",true,false):
		var mesh := child as MeshInstance3D
		for s in mesh.mesh.get_surface_count():
			var slot := mesh.mesh.surface_get_material(s).resource_name.trim_prefix("FR_")
			mesh.set_surface_override_material(s, FeralReadabilityView.material_for(slot, "ash"))
	_register(foe)
	foes.append(foe)
	var cat := StoryCat.new()
	cat.name = "PilgrimCat%d" % (i + 1)
	cat.look_id = &"orange_cat" if i == 0 else &"normal_cat"
	cat.look = CatRegistry.get_species(cat.look_id).look
	add_child(cat)
	cat._show(true)
	cats.append(cat)

func _assemble_boss() -> void:
	boss = GreatOne.new()
	boss.name = "TheGreatOne"
	add_child(boss)
	_register(boss)
	# The live Fold look (eyes, lit COLOR_0, whiskers, fur layer and contact
	# shadow), but no combat/controller and no query for a live player.
	var fold := boss as GreatOne
	fold._layer.active = false
	fold.set_process(false)
	# Keep the real first-phase aura on the earth (the game excludes fur
	# from its cull mask). Low, steady amber, not a new halo or a flash.
	for aura in fold._aura_lights: aura.light_energy = .76
	fold.get_node("FurKey").light_energy = 1.65
	boss.scale = Vector3.ONE * 1.02
	# The standing native take has actual sole y≈.006m. The former seated
	# offset buries the new real feet ~7.7cm under this ForestFloor. Only
	# this render-only prologue instance gets the measured support mount;
	# the legacy fallback, camera, scale, story beats and live actor stay.
	var boss_floor_y := FLOOR - .006 * boss.scale.y if fold._using_standing else -.045
	boss.position = Vector3(.6, boss_floor_y, -6.7)

func _assemble_end() -> void:
	_face_key = OmniLight3D.new()
	_face_key.name = "MoonThroughGate"
	_face_key.light_color = Color("c4d2ec")
	_face_key.omni_range = 5.2
	_face_key.position = Vector3(-1.7,4.85,-4.24)
	_face_key.shadow_enabled = true
	add_child(_face_key)
	_raised = OmniLight3D.new()
	_raised.name = "AltarResponse"
	_raised.light_color = Color("ffc083")
	_raised.omni_range = 4.2
	_raised.position = ALTAR + Vector3.UP * .72
	add_child(_raised)
	bolt = land.jewel(self, Vector3.ZERO, .105, Color("9cf9db"))
	slash = land.sweep(self)
	sigil = land.ring(self, ALTAR + Vector3.UP * .02, .75, .018, Color("d79957"), .5)

func _socket(label: String, bone: String) -> BoneAttachment3D:
	var mount := BoneAttachment3D.new()
	mount.name = label
	rig.add_child(mount)
	mount.bone_name = bone
	return mount

func _register(actor: Node3D) -> void:
	var ap: AnimationPlayer = actor.find_children("*","AnimationPlayer",true,false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_players[actor] = ap

func _clip(actor: Node3D, id: StringName, t: float, loop := true) -> void:
	var ap: AnimationPlayer = _players[actor]
	if not ap.has_animation(id): return
	if ap.assigned_animation != id or not ap.is_playing(): ap.play(id,0)
	var length := ap.get_animation(id).length
	var phase := fposmod(maxf(t,0), maxf(length,.001)) if loop else clampf(t,0,maxf(length-.001,0))
	ap.seek(phase,true)

# A continuous distance curve with real planted anticipation, cast and recovery.
# Smooth ramps in speed integrate to half the ramp length; no stop-and-teleport.
func _travel(t: float, a: float, b: float, ramp: float, metres: float) -> float:
	var u := clampf(t-a,0.0,b-a)
	var d := b-a
	if u<ramp: return metres*(u*u/(2.0*ramp))/(d-ramp)
	if u>d-ramp: return metres*(1.0-pow(d-u,2)/(2.0*ramp*(d-ramp)))
	return metres*(u-ramp*.5)/(d-ramp)

func _road(t: float) -> float:
	return _travel(t,-.6,1.78,.38,4.0)+_travel(t,1.83,2.23,.12,.43)+_travel(t,2.27,3.55,.28,2.28)+_travel(t,4.34,5.60,.28,2.30)

func _carry_path(t: float) -> float:
	return _travel(t,6.14,7.88,.32,1.59)

func _spell(t: float, reduced: bool) -> void:
	var gather := smoothstep(3.55,3.94,t)*(1.0-smoothstep(4.01,4.16,t))
	var cast := smoothstep(3.91,4.02,t)*(1.0-smoothstep(4.16,4.39,t))
	hero._sample(&"ritual_gesture/gather",0,gather)
	hero._sample(&"ritual_gesture/open",0,cast)
	staff.aim = Vector3.RIGHT
	staff.phase = Staff.Phase.RELEASED if t>=3.98 and t<4.27 else (Staff.Phase.WINDUP if gather>.01 else Staff.Phase.IDLE)
	staff.charge = maxf(gather,cast)
	staff.set_glow_enabled(not reduced)
	hero._place_staff()

func _cat_on(cat: StoryCat, pos: Vector3, yaw: float, speed: float, idle: String = "alert") -> void:
	cat.position = pos
	cat.rotation = Vector3(0,yaw,0)
	cat.observe_floor_speed(speed)
	cat.set_pose("walk" if speed>.035 else idle,clampf(speed,0,1))

func pose(t: float, reduced: bool) -> void:
	if t < _last_time or t == 0:
		_was_carrying = false
		_landing_pose = Transform3D.IDENTITY
		_staff_start = Vector3.ZERO
	var delta := clampf(t-_last_time,0,.06) if _last_time>=0 else 0.0
	_last_time = t
	var track := t < 5.65
	var offering := t >= 5.65 and t < 10.85
	var reveal := not track and not offering
	var hx := -11.25+_road(t)
	var cradled := offering and t>=5.96 and t<8.06
	hero.hold(cats[0] if cradled else null)
	hero.rotation.y = lerp_angle(-PI*.5,0.0,smoothstep(5.23,5.63,t))
	if offering: hero.rotation.y = lerp_angle(0.,-PI*.5,smoothstep(6.07,6.53,t))
	hero.position = Vector3(hx,FLOOR,-.22)
	var dist := _road(t)
	var speed := (_road(t+.001)-_road(t-.001))*500.0
	if not track:
		dist = _carry_path(t)
		speed = (_carry_path(t+.001)-_carry_path(t-.001))*500.0
		hero.position.x = -2.24+dist
		if reveal:
			hero.position = Vector3(-.85,FLOOR,.10)
			hero.rotation.y = -.18
	hero.base_pose(t,dist,speed,cradled)
	if track:
		# Hold the wind-up on the planted front boot before the short crosscut.
		var a := lerpf(0,.044,smoothstep(1.58,1.81,t))
		a = lerpf(a,.126,smoothstep(1.86,2.06,t))
		a = lerpf(a,.415,smoothstep(2.00,2.34,t))
		if t>=1.58 and t<2.34: hero._sample(&"attack",a,1.0)
		var cutting := smoothstep(1.77,1.88,t)*(1.0-smoothstep(2.07,2.32,t))
		hero.guard(30.0*(1.0-smoothstep(0,.29,t))+36.0*(1.0-cutting)+10.0*smoothstep(1.77,1.86,t)*(1.0-smoothstep(1.90,1.94,t)))
		_spell(t,reduced)
	elif offering:
		# Both hands receive the cat from the low shrine. The playable cradle
		# actually solves the skinned chest and rear flank, not a root offset.
		var lean := smoothstep(7.7,8.07,t)*(1.0-smoothstep(8.15,8.63,t))
		if not cradled: hero._sample(&"carry",t,1.0-smoothstep(8.07,8.65,t))
		hero.lower_spine(lean*15,lean*9)
		hero.sync_staff_context(true,true)
	else:
		hero.guard(30.0)
		hero.lower_spine(-smoothstep(10.85,13,t)*5,-8)
		hero.sync_staff_context(false,true)
		_spell(-1,reduced)
	# Update the real corrected wrist, socket and two-palm IK *before*
	# evaluating the cat release or staff muzzle in this same rendered frame.
	rig.advance(delta)
	if t <= .0001: right_socket.on_skeleton_update()
	hero.pack_weapons(offering)
	# Feral native GLB faces +Z. One lunges *into* the blade, the other
	# approaches on the near diagonal; neither slides along with the cultist.
	for i in 2:
		var hit := 1.95 if i==0 else 4.22
		var point := -6.33 if i==0 else -2.95
		var heading := Vector3(-1,0,.07 if i==0 else .24).normalized()
		var v := 1.12 if i==0 else .94
		var contact := Vector3(point,FLOOR,-.59 if i==0 else .30)
		var d := maxf(hit-t,0)*v
		foes[i].position = contact-heading*d
		foes[i].rotation.y = atan2(heading.x,heading.z)
		foes[i].visible = track and (i==0 or t>2.42)
		if t<hit:
			_clip(foes[i],&"run",t*v/(1.395*foes[i].scale.x))
		else:
			_clip(foes[i],&"death",(t-hit)*1.45,false)
			foes[i].position -= heading*.12*smoothstep(hit,hit+.25,t)
	for cat in cats: cat.visible = t>4.73
	var cat0 := cats[0] as StoryCat
	if cradled:
		cat0.set_pose("carried")
		hero._place_held()
		_landing_pose = cat0.global_transform
	elif t<5.96:
		_cat_on(cat0,PICKUP,-1.10,0.0)
	else:
		# Once the paws touch stone the hero withdraws. The cat turns and
		# crosses the plinth under its own power, never arcs through the air.
		var u := _travel(t,8.20,9.43,.30,1)
		var deriv := (_travel(t+.001,8.20,9.43,.30,1)-_travel(t-.001,8.20,9.43,.30,1))*500.0
		
		var target := ALTAR+Vector3(-.27,0,.17)
		if _was_carrying: _landing_pose = cat0.global_transform
		var start := _landing_pose.origin if _landing_pose.origin.length_squared()>.01 else LANDING
		var settle := smoothstep(8.06,8.28,t)
		var planted := Vector3(start.x,lerpf(start.y,ALTAR.y,settle),start.z)
		var turn := smoothstep(8.06,8.72,t)
		var facing := atan2(planted.x-target.x,planted.z-target.z)
		var yaw := lerp_angle(-2.66,facing,turn)
		_cat_on(cat0,planted.lerp(target,u),yaw,planted.distance_to(target)*deriv,"idle")
	var follower := cats[1] as StoryCat
	var h := _travel(t,6.78,9.62,.45,1.0)
	var h_speed := (_travel(t+.001,6.78,9.62,.45,1)-_travel(t-.001,6.78,9.62,.45,1))*500.0
	var path := RAMP_END-RAMP_START
	_cat_on(follower,RAMP_START.lerp(RAMP_END,h),atan2(-path.x,-path.z),h_speed*path.length())
	_was_carrying = cradled
	var power := smoothstep(8.12,8.85,t)*.52+smoothstep(9.25,10.32,t)*.48
	_raised.light_energy = power*(.36 if reduced else .76)
	sigil.visible = power>.02
	sigil.scale = Vector3.ONE*maxf(.001,power)
	boss.visible = reveal
	_face_key.light_energy = (1.35+.85*smoothstep(11.04,13.50,t)) if reveal else 0.
	if reveal:
		boss.rotation.y = PI-.11
		if t<14.15: _clip(boss,&"idle",t)
		else: _clip(boss,&"paw_swipe_windup",.32*smoothstep(14.15,16.3,t),false)
	# Release point stays in the place it left the crown, not dragged along
	# by the hand during follow-through.
	if t < 3.981: _staff_start = staff.tip_position()
	var u := clampf((t-3.98)/.24,0,1)
	bolt.visible = track and t>=3.98 and t<4.22
	var from := _staff_start if _staff_start.distance_to(staff.tip_position())<.65 else staff.tip_position()
	bolt.position = from.lerp(foes[1].position+Vector3.UP*.50,u)
	bolt.scale = Vector3.ONE*(.60 if reduced else 1.0)
	slash.visible = not reduced and t>=1.91 and t<2.01
	slash.position = hero.position+Vector3(.58,.53,.17)
	slash.rotation = Vector3(-.65,2.58+(t-1.91)*7,-.4)
	land.rim.light_energy = .34 if not reveal else .40
	_frame(t,reduced,hx)

func _frame(t: float, reduced: bool, hx: float) -> void:
	var eye: Vector3
	var look: Vector3
	if t<5.65:
		# Enter from the same three-quarter side and 46° lens as the run.
		# Keep some lead space for the first Feral rather than orbit the hand.
		var open := 1.0 if reduced else 1.0-smoothstep(.35,1.62,t)
		eye = Vector3(hx+.82,3.35+open*1.12,3.43+open*.85)
		look = Vector3(hx+.67,.60,-.18)
		camera.fov = 46.0
		if reduced:
			eye = Vector3(-6.60,6.20,7.40)
			look = Vector3(-6.55,.55,-.16)
			camera.fov = 50.0
	elif t<10.85:
		# Still on the path side; the lower camera lets the two-hand catch
		# read inside an identifiable clearing instead of against a wall.
		var a := .64 if reduced else smoothstep(5.65,8.8,t)
		eye = Vector3(-.84+a*.80,2.27+a*.22,2.64+a*.51)
		look = Vector3(-1.43+a*1.16,.60,-.35)
		camera.fov = 46.0
	else:
		# Looking across the same clearing, start with the run's warm circle
		# in the foreground and make one continuous drift into the reveal.
		var a := .26 if reduced else smoothstep(10.85,16.35,t)
		eye = Vector3(-1.80+a*.68,2.25+a*.34,4.52-a*.71)
		look = Vector3(-.10+a*.50,1.33+a*.89,-4.96)
		camera.fov = 46.0
	camera.position = eye
	camera.look_at(look)
