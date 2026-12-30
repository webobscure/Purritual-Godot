extends Node3D
## A local lock, not an offering: no input action, currency or reward. Both
## roads are two-way; a held cat can always come back via the old ruins bend.
const SEALS := preload("res://scripts/world/pilgrim_seals.gd")
const PLAN := preload("res://scripts/world/ruins_gate_plan.gd")
const HOLD_SECONDS := .8
const PAD_RADIUS := 1.05
const READ_RADIUS := 7.3
var site: Dictionary
var opened := false
var _hold := 0.0
var _hunt := false
var _walker: CharacterBody3D
var _door: StaticBody3D
var _bars: Node3D
var _pad: MeshInstance3D
var _sign: Label3D
var _fork_sign: Label3D
var _outer_sign: Label3D
var _near_arrow: Node3D

func _ready() -> void:
	add_to_group("ruins_return_gate")
	var at: Vector2 = site.at
	var f: Vector2 = site.forward
	var side := f.orthogonal()
	var yaw := atan2(f.x,f.y)
	var frame := Node3D.new()
	add_child(frame)
	frame.position = _xyz(at)
	frame.rotation.y = yaw
	var masonry := _material("3c4656")
	var edge := _material("87919d")
	var brass := _material("c7975b")
	var iron := _material("647589")
	# Low broken wings toward the exterior, tall jambs and a brass keystone
	# framing the only moving section. The gate remains legible from both sides.
	for hand in [-1,1]:
		for i in range(PLAN.DOOR_END+1,PLAN.END+1):
			var h := _wall_height(i)
			var x: float = hand*i*PLAN.STEP
			_mesh(frame,Resources.cylinder(.58,.65,h,8),Vector3(x,h*.5,0),masonry)
			_mesh(frame,Resources.cylinder(.61,.65,.14,8),Vector3(x,h+.04,0),edge)
	_mesh(frame,Resources.box(Vector3(5.35,.32,.78)),Vector3(0,2.52,0),masonry)
	_mesh(frame,Resources.box(Vector3(.45,.45,.82)),Vector3(0,2.53,0),brass)
	_bars = Node3D.new()
	frame.add_child(_bars)
	for i in range(-4,5):
		_mesh(_bars,Resources.box(Vector3(.13,2.38,.14)),Vector3(i*.53,1.22,0),iron)
	for y in [.47,1.72]:
		_mesh(_bars,Resources.box(Vector3(4.76,.14,.19)),Vector3(0,y,0),brass)
	_door = _body("Portcullis",site.moving)
	_body("Buttresses",site.fixed)
	# Same centre and real hold site; the carved metal inset is the switch,
	# not an entire glowing block. Floor mark has no collider or light.
	var wax := _seal_ink(Color("d4b989"))
	var pad_at := _xyz(site.switch_at)
	var bed := _mesh(self,SEALS.pressure(false),pad_at,_seal_stone())
	bed.rotation.y = yaw
	bed.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pad = _mesh(self,SEALS.pressure(true),pad_at,wax)
	_pad.name = "PressureSeal"
	_pad.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pad.rotation.y = yaw
	# Repeat a three-stroke lintel motif at the fork so the way back is marked
	# before the player commits; the permanently open detour needs no unlock.
	var near_fork: Vector2 = site.short[0]
	var mark := _xyz(near_fork + side*1.12)
	_mesh(self,Resources.cylinder(.42,.49,.5,5),mark+Vector3.UP*.26,masonry)
	_near_arrow = _chevron(mark+Vector3.UP*.57,near_fork.direction_to(site.long[1]),brass)
	# On the far fork, a small brass chevron physically points to the pressure
	# seal. You meet it on the ordinary road *before* walking toward the gate.
	var far_fork: Vector2 = site.short[-1]
	var outer_mark := _xyz(far_fork-side*1.15)
	_mesh(self,Resources.cylinder(.43,.50,.36,5),outer_mark+Vector3.UP*.19,masonry)
	_chevron(outer_mark+Vector3.UP*.40,-f,brass)
	_outer_sign = _label(outer_mark+Vector3.UP*1.12)
	_sign = _label(_xyz(at + side*2.7)+Vector3.UP*2.92)
	_fork_sign = _label(mark+Vector3.UP*1.23)
	_refresh()
	Language.changed.connect(_refresh)
	Events.level_state_changed.connect(_phase_changed)
	Events.player_died.connect(_sleep)
	set_physics_process(false)

func _xyz(v: Vector2) -> Vector3: return Vector3(v.x,0,v.y)

func _chevron(at: Vector3, heading: Vector2, brass: Material) -> Node3D:
	var arrow := Node3D.new()
	add_child(arrow)
	arrow.position = at
	arrow.rotation.y = atan2(heading.x,heading.y)
	var tip := Vector3(0,0,.32)
	for hand in [-1,1]:
		var tail := Vector3(float(hand)*.24,0,-.16)
		var d := tip-tail
		var bar := _mesh(arrow,Resources.box(Vector3(.11,.055,d.length())),(tail+tip)*.5,brass)
		bar.rotation.y = atan2(d.x,d.z)
	return arrow

func _wall_height(i: int) -> float:
	return 2.45 if i==3 else (1.38 if i==4 else .95)

func _body(title: String, centres: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for at: Vector2 in centres:
		var cyl := CylinderShape3D.new()
		cyl.radius = PLAN.RADIUS
		cyl.height = 2.4 if title=="Portcullis" else _wall_height(roundi(at.distance_to(site.at)/PLAN.STEP))+.1
		var col := CollisionShape3D.new()
		col.shape = cyl
		body.add_child(col)
		col.position = _xyz(at)+Vector3.UP*cyl.height*.5
		World.add_obstacle(_xyz(at),PLAN.RADIUS)
	return body

func _material(hex: String, lit: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	if lit:
		mat.emission_enabled = true
		mat.emission = Color(hex)
		mat.emission_energy_multiplier = .7
	return mat

func _mesh(parent: Node3D, shape: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = mat
	part.layers = 1<<12
	part.visibility_range_end = 48
	parent.add_child(part)
	part.position = at
	return part

func _label(at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.font = RitualCard.serif()
	label.font_size = 27
	label.pixel_size = .014
	label.outline_size = 7
	label.outline_modulate = Color("252134")
	label.modulate = Color("f6ddab")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
	label.hide()
	return label

func _refresh() -> void:
	if opened:
		_sign.text = tr("POSTERN OPEN · WAY HOME").replace(" · ","\n")
		_fork_sign.text = tr("RUINS POSTERN · OPEN").replace(" · ","\n")
		_outer_sign.text = _sign.text
	else:
		_sign.text = tr("SEALED · STAND STILL ON THE BRASS RUNE").replace(" · ","\n")
		_fork_sign.text = tr("POSTERN SEALED · FOLLOW THE BENT ROAD").replace(" · ","\n")
		_outer_sign.text = tr("SHORT WAY HOME · FOLLOW THE CHEVRON TO THE RUNE").replace(" · ","\n")

func _sleep() -> void:
	_hunt = false
	_hold = 0
	_sign.hide()
	_fork_sign.hide()
	_outer_sign.hide()
	set_physics_process(false)

func _phase_changed(phase: String) -> void:
	if phase != "HUNT":
		_sleep()
	else:
		_hunt = true
		set_physics_process(true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED: _hold = 0.0

func _physics_process(dt: float) -> void:
	if not _hunt: return
	if not is_instance_valid(_walker):
		_walker = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if _walker == null: return
	var here := Vector2(_walker.global_position.x,_walker.global_position.z)
	_sign.visible = here.distance_to(site.at)<=READ_RADIUS
	_fork_sign.visible = here.distance_to(site.short[0])<=READ_RADIUS
	_outer_sign.visible = here.distance_to(site.short[-1])<=READ_RADIUS
	if opened: return
	var movement := Input.get_vector("move_left","move_right","move_up","move_down")
	var still := movement.length_squared()<.0025 and GamepadControls.movement()==Vector2.ZERO \
		and Vector2(_walker.velocity.x,_walker.velocity.z).length_squared()<.01
	if here.distance_to(site.switch_at)>PAD_RADIUS or not still:
		_hold = 0.0
	else:
		_hold += dt
	_pad.scale.x = 1.0+.25*minf(1.0,_hold/HOLD_SECONDS)
	_pad.scale.z = _pad.scale.x
	if _hold >= HOLD_SECONDS:
		opened = true
		_door.collision_layer = 0
		for at: Vector2 in site.moving:
			World.remove_obstacle(_xyz(at),PLAN.RADIUS)
		# Retract into the overhead housing, leaving both jambs standing.
		_bars.scale.y = .14
		_bars.position.y = 2.37
		_pad.material_override = _seal_ink(Color("9bcfc3"))
		var heading: Vector2 = site.forward
		_near_arrow.rotation.y = atan2(heading.x,heading.y)
		_refresh()

func _seal_stone()->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.roughness=.92
	return m

func _seal_ink(ink:Color)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=ink
	m.roughness=.63
	m.metallic=.18
	m.emission_enabled=true
	m.emission=ink
	m.emission_energy_multiplier=.29
	return m
