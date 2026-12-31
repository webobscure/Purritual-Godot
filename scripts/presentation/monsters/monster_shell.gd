extends Node3D
## Disposable biped over the encounter's original cat. All coordinates
## are local to ModelRoot. Combat never reads this pose or its clock.
const ArmorBreak := preload("armor_break.gd")
const RelicEffects := preload("relic_effects.gd")
const Relic := preload("relic.gd")
const Carving := preload("carving.gd")
const OBSIDIAN := preload("obsidian.gdshader")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const INLAYS := {
	Roster.GREAT_ONE: preload("res://assets/models/great_one/inlays/great_one.png"),
	Roster.ORACLE: preload("res://assets/models/great_one/inlays/veiled_oracle.png"),
	Roster.REGENT: preload("res://assets/models/great_one/inlays/briar_regent.png"),
	Roster.BENGAL: preload("res://assets/models/great_one/inlays/bengal_huntress.png"),
	Roster.LUNAR: preload("res://assets/models/great_one/inlays/lunar_guardian.png"),
}
const FIT := {
	Roster.GREAT_ONE: {stature=1.04, width=1.19, lean=.12, ember=Color("#ff5535"), spring=8.,
		enamel=Color("#47202a"), trim=Color("#9a6549")},
	Roster.ORACLE: {stature=.83, width=.77, lean=.02, ember=Relic.STAFF_RUNE, spring=10.,
		enamel=Color("#382442"), trim=Color("#8d7673")},
	Roster.REGENT: {stature=.91, width=1.04, lean=.21, ember=Color("#b2ed47"), spring=9.,
		enamel=Color("#1d3932"), trim=Color("#82724a")},
	Roster.BENGAL: {stature=.76, width=.86, lean=.46, ember=Color("#ff861e"), spring=15.,
		enamel=Color("#512e22"), trim=Color("#a25b36")},
	Roster.LUNAR: {stature=.79, width=.92, lean=.09, ember=Relic.BOW_RUNE, spring=11.,
		enamel=Color("#203147"), trim=Color("#687988")},
}
const BREAK_AT := 2.05
const BREAK_SECONDS := 1.65
const SHOW_CAT := .38

class LimbSet:
	var horn: MeshInstance3D
	var pauldron: MeshInstance3D
	var arm: MeshInstance3D
	var forearm: MeshInstance3D
	var hand: MeshInstance3D
	var thigh: MeshInstance3D
	var shin: MeshInstance3D
	var foot: MeshInstance3D

var _id: StringName
var _fit: Dictionary
var _model: BossModel
var _cat_layers: Dictionary = {}
var _material := ShaderMaterial.new()
var _skull: MeshInstance3D
var _jaw: MeshInstance3D
var _torso: MeshInstance3D
var _sides: Array[LimbSet] = []
var _weapons: Array[MeshInstance3D] = []
var _strings: Array[MeshInstance3D] = []
var _arrow: MeshInstance3D
var _fx: RelicEffects
var _breakup: ArmorBreak
var _kneeling := false
var _stride := BossModel.GroundStride.new()
var _last_yaw := 0.
var _last_height := 0.
var _swing := Vector2.ZERO
var _speed := Vector2.ZERO
var _motion := preload("attack_motion.gd").new()
var _preview_state := ""
var _preview_age := 0.
var _brace := 0.
var _strike := 0.
var _clock := 0.
var _defeat_age := 0.
var _hold := 1.
var _directed := false
var _hit := 0.

func _ready() -> void:
	var boss := get_parent().get_parent()
	_id = boss.boss_id()
	for child in get_parent().get_children():
		if child is BossModel:
			_model = child
			break
	if not _model or not FIT.has(_id):
		hide()
		set_process(false)
		return
	_fit = FIT[_id]
	_material.shader = OBSIDIAN
	_material.set_shader_parameter("ember", _fit.ember)
	_material.set_shader_parameter("enamel", _fit.enamel)
	_material.set_shader_parameter("trim", _fit.trim)
	_material.set_shader_parameter("ornament", INLAYS[_id])
	_material.set_shader_parameter("wear", preload("res://assets/models/great_one/inlays/wear.png"))
	_skull = _mount("Skull", Carving.new().skull(_id))
	_jaw = _mount("Jaw", Carving.new().mandible())
	_torso = _mount("Torso", Carving.new().torso(_id))
	var horn := Carving.new().crown(_id)
	var shoulder := Carving.new().pauldron(_id)
	var arm := Carving.new().limb(.34,false)
	var forearm := Carving.new().limb(.35,true)
	var thigh := Carving.new().limb(.41,false)
	var shin := Carving.new().limb(.32,true)
	var hand := Carving.new().talons(false)
	var foot := Carving.new().talons(true)
	for label in ["Left","Right"]:
		var side := LimbSet.new()
		side.horn = _mount(label+"Horn",horn)
		side.pauldron = _mount(label+"Pauldron",shoulder)
		side.arm = _mount(label+"Arm",arm)
		side.forearm = _mount(label+"Forearm",forearm)
		side.thigh = _mount(label+"Thigh",thigh)
		side.shin = _mount(label+"Shin",shin)
		side.hand = _mount(label+"Hand",hand)
		side.foot = _mount(label+"Foot",foot)
		_sides.append(side)
	_equip()
	# Keep the native rig processing its real state and floor contacts.
	# Suppress only its coat, retaining the ground shadow and phase lights.
	for m: MeshInstance3D in _model.find_children("*","MeshInstance3D",true,false):
		if m.layers == GreatOneModel.FUR_LAYER:
			_cat_layers[m] = m.layers
			m.layers = 0
	boss.get_node("Health").damaged.connect(_impact)
	_last_yaw = _model.rotation.y
	_last_height = _model.global_position.y
	process_priority = 1
	_pose(0.)

func _mount(label: String, mesh: ArrayMesh, host: Node3D = self) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.layers = GreatOneModel.FUR_LAYER
	part.mesh = mesh
	part.material_override = _material
	host.add_child(part)
	return part

func _impact(_amount: int, remaining: int, _source: Node) -> void:
	if remaining <= 0: return
	_hit = 1.
	if not Accessibility.reduced:
		_speed.y = minf(4., _speed.y+2.9)

func _process(delta: float) -> void:
	if not is_instance_valid(_model): return
	if _kneeling:
		if not _directed:
			_defeat_age += delta
			separate((_defeat_age-BREAK_AT)/BREAK_SECONDS, Accessibility.reduced)
		return
	visible = _model.visible
	var state: String = _model.current_state()
	_clock += delta
	_hit = move_toward(_hit,0.,delta*6.)
	var boss := get_parent().get_parent()
	var committed: float = boss.attack_progress()
	if state == BossModel.STATE_DEFEAT:
		# Release the last real grip progressively, even on a mid-swing kill.
		_defeat_age += delta
		_hold = 1.-smoothstep(.0,.44,_defeat_age)
	else:
		var t := committed if committed>=0. else _preview_clock(state,delta)
		_motion.sample(_id,boss,t,Accessibility.reduced)
	_brace = _motion.stance*_hold
	_strike = _motion.strike*_hold
	_material.set_shader_parameter("hit", _hit*Accessibility.flash_gain())
	var running := state == BossModel.STATE_CHASE or (_id == Roster.REGENT and state == BossModel.STATE_RELEASE)
	_stride.update(_model.global_position, running, delta, 2.1*_fit.stature)
	_spring(delta)
	var fall := clampf(_defeat_age/(Balance.BOSS_DEFEAT_COLLAPSE_MS*.001),0.,1.)
	var charge := _motion.charge*_hold+.52*smoothstep(.55,1.,fall)
	_material.set_shader_parameter("charge",charge*Accessibility.flash_gain())
	_pose(_descent(fall))
	# Only real releases can leave traces. Never draw the standalone
	# preview clock on the floor or let a cancelled move persist.
	if committed >= 1. and state in [BossModel.STATE_RELEASE,BossModel.STATE_RECOVERY]:
		if not _fx:
			_fx = RelicEffects.new()
			_weapons[0].add_child(_fx)
			_fx.setup(_fit.ember)
		_fx.update_pose(boss,_weapons,-global_basis.z.normalized(),committed,delta)
	elif _fx:
		_fx.clear()
	# Trial and practice victories have no normal epilogue director.
	if not _directed and _defeat_age >= BREAK_AT:
		AudioManager.play_armor_break(_id)
		separate((_defeat_age-BREAK_AT)/BREAK_SECONDS, Accessibility.reduced)

# Standalone turntables can play model clips without a running encounter.
func _preview_clock(state: String, delta: float) -> float:
	if _preview_state != state:
		_preview_state = state
		_preview_age = 0.
	_preview_age += delta
	match state:
		BossModel.STATE_WINDUP: return minf(1.,_preview_age/.8)
		BossModel.STATE_RELEASE: return 1.+minf(1.,_preview_age/.5)
		BossModel.STATE_RECOVERY: return 2.+minf(1.,_preview_age/.8)
	return 0.

func _spring(delta: float) -> void:
	# Turn and lift displace the heavy plates. Hits impart an impulse.
	# Small semi-implicit steps keep the angular springs stable on hitches.
	var yaw := _model.rotation.y
	var height := _model.global_position.y
	_swing += Vector2(angle_difference(_last_yaw,yaw)*.47, (_last_height-height)*.14)
	_last_yaw = yaw
	_last_height = height
	var omega: float = _fit.spring
	var left := minf(delta,.12)
	while left > 0.:
		var dt := minf(left,1./120.)
		_speed -= (_swing*omega*omega + _speed*1.14*omega)*dt
		_swing = (_swing+_speed*dt).limit_length(.29)
		left -= dt
	if Accessibility.reduced:
		_swing = Vector2.ZERO
		_speed = Vector2.ZERO

func _descent(t: float) -> float:
	if Accessibility.reduced: return smoothstep(0.,1.,t)
	match _id:
		Roster.GREAT_ONE: return smoothstep(.13,.74,t)-.074*sin(PI*clampf((t-.74)/.23,0.,1.))
		Roster.ORACLE: return smoothstep(.29,1.,t)
		Roster.REGENT: return .43*smoothstep(0.,.44,t)+.57*smoothstep(.49,1.,t)
		Roster.BENGAL: return .74*smoothstep(.0,.4,t)+.26*smoothstep(.4,.96,t)
	return smoothstep(0.,1.,t)

func _pose(fall: float) -> void:
	transform = _model.transform.scaled_local(Vector3.ONE*_fit.stature)
	var width: float = _fit.width
	var breath := 0. if Accessibility.reduced else sin(_clock*2.35)*.045
	if _id == Roster.GREAT_ONE and _brace > 0.:
		rotation.y = lerp_angle(rotation.y,get_parent().get_parent().attack_yaw,_brace)
	elif _id == Roster.LUNAR:
		rotation.y += _motion.pivot*_hold
	var recoil := 0. if Accessibility.reduced else _hit*.16
	var hips := Vector3(0,1.98-1.30*fall,.15+.28*fall) + _motion.shift*_hold*(1.-fall)
	_material.set_shader_parameter("sight",1.-smoothstep(.06,.68,fall))
	if not Accessibility.reduced:
		var cycle := TAU*(_stride.phase+.8)
		hips += Vector3(-.09*sin(cycle),-.067*cos(2.*cycle),0)*_stride.weight
	var pitch := lerpf(float(_fit.lean)+_motion.pitch*_hold-recoil,.85,fall)
	var twist := _motion.twist*_hold*(1.-fall)
	var lean := 0.
	if fall > 0. and not Accessibility.reduced:
		var yield_amount := sin(PI*fall)
		match _id:
			Roster.GREAT_ONE: pitch += .29*yield_amount
			Roster.ORACLE: pitch -= .48*yield_amount
			Roster.REGENT: lean = .34*yield_amount
			Roster.BENGAL: twist += .87*yield_amount
			Roster.LUNAR: lean = -.25*yield_amount
	var chest := Transform3D(Basis(Vector3.UP,twist)*Basis(Vector3.BACK,lean)*Basis(Vector3.RIGHT,-pitch),hips)
	_torso.transform = chest.scaled_local(Vector3(width,1.+breath*.38,1.))
	var head := Transform3D(Basis(Vector3.UP,_motion.gaze*_hold)*Basis(Vector3.RIGHT,.095-.65*fall+recoil-.18*_brace),
		chest*Vector3(0,2.1+breath,-.4)).scaled_local(Vector3.ONE*.74)
	_skull.transform = head
	_jaw.transform = head.rotated_local(Vector3.RIGHT,-.08-.18*_brace-.42*_strike)
	for i in 2:
		var s := -1. if i == 0 else 1.
		var side := _sides[i]
		var mirror := Vector3(s,1,1)
		side.horn.transform = head.rotated_local(Vector3.FORWARD,_swing.x*.47).rotated_local(Vector3.RIGHT,_swing.y*.4).scaled_local(mirror)
		var shoulder := chest*Vector3(s*width,1.45+breath,0)
		var armor := chest.rotated_local(Vector3.FORWARD,_swing.x).rotated_local(Vector3.RIGHT,_swing.y)
		armor.origin = shoulder
		side.pauldron.transform = armor.scaled_local(mirror*clampf(width,.8,1.12))
		# The two forepaw offsets in GroundStride are half a cycle apart.
		var step := _stride.paw(i,2.1,.29)
		var hip := hips+Vector3(.4*s,0,0)
		# Move the supporting feet in sequence. Never lift both for
		# a planted attack, and yield to the running stride in a rush.
		var plant := smoothstep(0.,.5,_brace) if i == 0 else smoothstep(.5,1.,_brace)
		var lift := .16*sin(PI*plant) if _stride.weight < .01 else 0.
		var ankle := Vector3(s*(.68+.21*plant),.30+step.y+lift,step.x+(.17+.37*plant)*s)
		ankle += Vector3(0,.61,.82-.38*s)*_motion.tuck*_hold
		ankle = ankle.lerp(Vector3(.57*s,.3,1.18),fall)
		var knee := _joint(hip,ankle,Vector3(.3*s,0,-1),.98)
		knee = knee.lerp(Vector3(.61*s,.37,-.31),fall)
		_segment(side.thigh,hip,knee,s)
		_segment(side.shin,knee,ankle,s)
		side.foot.transform = Transform3D(Basis(Vector3.UP,-s*.2),ankle)
		var wrist := _wrist(i,s,step.x)
		if i < _weapons.size():
			# Solve the wrist from the grip, so rolling a weapon cannot
			# move its point off the committed path.
			var basis := _weapon_basis(i,s,fall)
			var palm := (basis * Basis(Vector3.RIGHT,-PI*.5)).scaled_local(mirror)
			var mount := Vector3(-.07,-.32,-.13)
			wrist -= palm*mount
			side.hand.basis = palm
			_weapons[i].transform = Transform3D(palm.inverse()*basis,mount)
		else:
			side.hand.basis = Basis(Vector3.RIGHT,.23+.68*_strike).scaled_local(mirror)
			if _id == Roster.REGENT or _id == Roster.LUNAR:
				wrist -= side.hand.basis*Vector3(0,-.25,-.13)*_brace
		wrist = wrist.lerp(Vector3(s*1.28,.88,-1.62),fall)
		var elbow := _joint(shoulder,wrist,Vector3(.6*s,-.24,1),1.27)
		_segment(side.arm,shoulder,elbow,s)
		_segment(side.forearm,elbow,wrist,s)
		side.hand.position = wrist

	if _id == Roster.LUNAR: _pose_bow(fall)

# The weapons travel with the hands, including during shell separation.
func _equip() -> void:
	var mesh := Relic.new().forge(_id)
	var count := 2 if _id == Roster.BENGAL else 1
	for i in count:
		var hand := _sides[i].hand
		var weapon := _mount("Relic", mesh, hand)
		_weapons.append(weapon)
	if _id == Roster.LUNAR:
		var cord := Relic.new().string_mesh()
		for i in 2:
			_strings.append(_mount("String%d" % i, cord, _weapons[0]))
		_arrow = _mount("Arrow", Relic.new().arrow_mesh(), _weapons[0])

func _weapon_basis(i: int, s: float, fall: float) -> Basis:
	var rest := Vector3(-.66,.75,-.27)
	match _id:
		Roster.ORACLE: rest = Vector3(-.34,1.,-.16)
		Roster.REGENT: rest = Vector3(-.51,.92,-.14)
		Roster.BENGAL: rest = Vector3(.89*s,.70,-.34)
		Roster.LUNAR: rest = Vector3(-.25,.97,.04)
	var axis := rest.lerp(_motion.axes[i],_brace).lerp(Vector3(s,.08,-.32),fall).normalized()
	var right := Vector3.RIGHT.slide(axis).normalized()
	var basis := Basis(right,axis,right.cross(axis))
	var roll := _motion.roll*_hold
	if _id == Roster.LUNAR: roll = lerpf(1.34,_motion.gaze*_hold,_brace)
	return basis.rotated(axis,roll)

func _pose_bow(fall: float) -> void:
	var bow := _weapons[0]
	var grip := _sides[0].hand.transform * bow.transform
	var nock := Vector3.BACK * Relic.BOW_TIP.z
	nock.z += _motion.vibration*_hold
	var draw := _motion.draw*_hold * (1.-fall)
	nock = nock.lerp(grip.affine_inverse() * (_sides[1].hand.transform * Vector3(0,-.25,-.13)),draw)
	for i in 2:
		var end := Relic.BOW_TIP * Vector3(1,1 if i==0 else -1,1)
		var line := end-nock
		var turn := Basis(Quaternion(Vector3.UP,line.normalized()))
		_strings[i].transform = Transform3D(turn.scaled_local(Vector3(1,line.length(),1)),nock)
	_arrow.position = nock
	_arrow.visible = draw > .85
	_arrow.look_at(to_global(grip.origin), Vector3.UP)

func _wrist(i: int, s: float, swing: float) -> Vector3:
	var p := Vector3(s*(float(_fit.width)+.44),1.42,-.57-swing)
	match _id:
		Roster.ORACLE: p.y += .57
		Roster.BENGAL: p += Vector3(.17*s,-.08,-.41)
		Roster.LUNAR: p += Vector3(.75*s,1.03,-.74)
	return p.lerp(_motion.hands[i],_brace)

## Two-link solve keeps claws planted independently of breathing and lean.
static func _joint(a: Vector3, b: Vector3, pole: Vector3, length: float) -> Vector3:
	var axis := b-a
	var reach := sqrt(maxf(0.,length*length-axis.length_squared()*.25))
	return (a+b)*.5 + pole.slide(axis.normalized()).normalized()*reach

static func _segment(part: MeshInstance3D, a: Vector3, b: Vector3, s: float) -> void:
	var up := (a-b).normalized()
	var forward := Vector3.FORWARD if absf(up.z)<.96 else Vector3.UP
	var x := forward.cross(up).normalized()
	part.transform = Transform3D(Basis(x*s,a-b,x.cross(up)),a)

func direct_release() -> void:
	_directed = true

## Freeze before the director turns and shrinks the hidden cat.
func separate(progress: float, quiet: bool) -> void:
	if not _torso: return
	var u := clampf(progress,0.,1.)
	if not _kneeling:
		_kneeling = true
		if _fx: _fx.clear()
		_hold = 0.
		_brace = 0.
		_strike = 0.
		_pose(1.)
		if _directed: set_process(false)
	if _directed and u >= SHOW_CAT:
		for m in _cat_layers:
			m.layers = _cat_layers[m]
		_cat_layers.clear()
	if u >= 1. or (quiet and u > 0.):
		hide()
		set_process(false)
		return
	if quiet: return
	if not _breakup:
		_breakup = ArmorBreak.new()
		_breakup.build(self,_id,_sides,_weapons,_fit.ember)
	_breakup.sample(u)
