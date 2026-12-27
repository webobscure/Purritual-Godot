extends BossModel
## Veiled Oracle, semireal adult Sphynx: lean ribcage, scapular shoulders,
## low tapered abdomen, anatomically jointed paws, hairless skin folds,
## curved pinnae and almond eyes. All original joints, pose curves, paw-tip
## anchor and victory-clearance spheres remain exact. No attack authority.
const FUR_LAYER := 1 << 11
const Anatomy := preload("res://scripts/bosses/feline_surface.gd")
const SKIN := Color("#76656c")
const BACK := Color("#60535e")
const CHEST := Color("#998188")
const FOLD := Color("#5b4955")
const MUZZLE := Color("#a38c86")
const EAR := Color("#9b7379")
const DARK := Color("#322b36")
const NOSE := Color("#55434a")
const IRIS := Color("#bc8b47")
const GOLD := Color("#a07e49")
var _rig: Node3D
var _head: Node3D
var _tail: Node3D
var _legs: Array[Node3D] = []
var _ears: Array[Node3D] = []
var _spheres: Array = []
var _paw: MeshInstance3D
var _skin: StandardMaterial3D
var _shade: StandardMaterial3D
var _gold: StandardMaterial3D
var _eye: StandardMaterial3D
var _dark: StandardMaterial3D
var _aura: OmniLight3D
var _state := STATE_IDLE
var _elapsed := 0.0
var _total := 1.0
var _flash := 0.0
var _annulus := false

func _ready() -> void:
	_skin=_mat(.78)
	_shade=_mat(.84)
	_gold=_mat(.55);_gold.metallic=.24
	_eye=_mat(.34);_eye.emission_enabled=true;_eye.emission=Color(1.0,.72,.22);_eye.emission_energy_multiplier=.72
	_dark=_mat(.65)
	_rig=_pivot(self,"OracleRig",Vector3.ZERO)
	_build_body();_build_head();_build_legs();_build_tail()
	var shadow:=BlobShadow.create(2.6,.68);add_child(shadow);shadow.position=Vector3(0,.08,.15)
	# Same boss-only light layer and exact position/range. Neutral warm/cool
	# skin value and a soft key keep hairless anatomy above the dark field.
	var key:=OmniLight3D.new();key.name="OracleKey";key.position=Vector3(-2.,5.2,-4.1);key.omni_range=11.;key.light_energy=1.9;key.light_color=Color("#e8d8dd");key.light_cull_mask=FUR_LAYER;key.shadow_enabled=false;add_child(key)
	_aura=OmniLight3D.new();_aura.name="SealAura";_aura.position=Vector3(0,1.10,0);_aura.omni_range=7.;_aura.light_energy=1.4;_aura.light_cull_mask=0xFFFFF & ~FUR_LAYER;_aura.shadow_enabled=false;add_child(_aura)
	set_phase_aura(Balance.ORACLE_PHASES[0]["aura"])

static func _mat(roughness:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.roughness=roughness;m.vertex_color_use_as_albedo=true;m.vertex_color_is_srgb=false;return m

static func _pivot(parent:Node3D,label:String,at:Vector3)->Node3D:
	var node:=Node3D.new();node.name=label;node.position=at;parent.add_child(node);return node

func _mesh(parent:Node3D,label:String,art:Anatomy,mat:StandardMaterial3D,at:=Vector3.ZERO)->MeshInstance3D:
	var node:=MeshInstance3D.new();node.name=label;node.mesh=art.mesh();node.material_override=mat;node.position=at;node.layers=FUR_LAYER;parent.add_child(node);return node

## The old model used these precise sphere centres/radii for victory kitten
## exclusion. Keep identical local joint anchors and ordering, independent
## of the new sculpt's tighter surface; they never become collision geometry.
func _anchor(parent:Node3D,label:String,at:Vector3,radius:float)->void:
	_spheres.append([_pivot(parent,label,at),radius])

func _build_body()->void:
	var body:=Anatomy.new()
	# Continuous torso, narrower behind ribcage, clearly separated chest and
	# thigh volumes (not overlapping spheres or a dangling belly globe).
	body.sweep([Vector3(0,1.80,-1.81),Vector3(0,1.80,-1.62),Vector3(0,1.99,-1.32),Vector3(0,2.06,-.88),Vector3(0,2.02,-.48),Vector3(0,1.94,.04),Vector3(0,1.84,.49),Vector3(0,1.73,.86),Vector3(0,1.72,1.19),Vector3(0,1.72,1.58),Vector3(0,1.70,1.91)],
		[.025,.37,.76,1.04,.98,.85,.66,.72,.96,.72,.12],[.045,.43,.68,.77,.73,.60,.49,.48,.67,.55,.12],[CHEST,CHEST,SKIN,SKIN,BACK,SKIN,SKIN,SKIN,BACK,SKIN,CHEST],20)
	# Neck rises forward from the shoulder to the original head pivot. Its
	# tapered form blends into the rib and head, with a real throat/jaw plane.
	body.sweep([Vector3(0,2.06,-.87),Vector3(0,2.23,-.99),Vector3(0,2.48,-1.08),Vector3(0,2.73,-1.10),Vector3(0,2.94,-1.08),Vector3(0,3.04,-1.08)],
		[.68,.64,.53,.45,.43,.38],[.58,.53,.44,.38,.35,.30],[SKIN,SKIN,CHEST,SKIN,SKIN,CHEST],20)
	_mesh(_rig,"ContinuousBareAnatomy",body,_skin)
	_anchor(_rig,"LongRibcage",Vector3(0,1.86,.24),1.25)
	_anchor(_rig,"Shoulders",Vector3(0,2.03,-.70),1.22)
	_anchor(_rig,"Haunch",Vector3(0,1.70,1.13),1.05)
	_anchor(_rig,"BareNeck",(Vector3(0,1.97,-.87)+Vector3(0,2.93,-1.08))*.5,.68)
	# Restrained bronze collar: thin continuous band, not a wide floating
	# gold torus. Two low skin creases and asymmetric shoulder wrinkles.
	var copper:=Anatomy.new();var bands:Array=[]
	for i in 25:
		var a:=TAU*float(i)/24.;bands.append(Vector3(cos(a)*.481,2.63,-1.08+sin(a)*.382))
	copper.sweep(bands,[.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041,.041],[.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064,.064],[GOLD],8,Vector3.UP,.2)
	_mesh(_rig,"ThinBronzeSeal",copper,_gold)
	var folds:=Anatomy.new()
	for side:float in [-1.,1.]:
		for j in 3:
			var y:=2.25+.095*j;var x:=side*(.57-.045*j)
			folds.sweep([Vector3(x,y,-1.08),Vector3(x*.88,y-.02,-1.31),Vector3(x*.63,y-.068,-1.45)],[.018,.027,.009],[.015,.023,.009],[SKIN.lightened(.045),FOLD.lightened(.12),SKIN],7,Vector3.UP,.25)
	_mesh(_rig,"NaturalThroatWrinkles",folds,_shade)

func _build_head()->void:
	_head=_pivot(_rig,"HeadPivot",Vector3(0,3.02,-1.08))
	var skull:=Anatomy.new()
	# Sphynx wedge, forehead slope, pronounced cheekbones and adult tapered
	# muzzle. Both eyes smaller and inset into real sockets, not gold spheres.
	skull.sweep([Vector3(0,.10,.46),Vector3(0,.15,.26),Vector3(0,.13,.02),Vector3(0,.09,-.24),Vector3(0,.02,-.45),Vector3(0,-.10,-.62)],
		[.35,.56,.67,.64,.49,.31],[.34,.49,.57,.53,.39,.25],[BACK,SKIN,SKIN,CHEST,SKIN,MUZZLE],20)
	# Two slight whisker-pad bulges and the tapered lower jaw; integrate with
	# cheek plane rather than dog snout/nose sphere.
	for side:float in [-1.,1.]:
		skull.sweep([Vector3(side*.22,-.11,-.41),Vector3(side*.19,-.20,-.61),Vector3(side*.13,-.20,-.79),Vector3(side*.06,-.21,-.85)],[.20,.22,.15,.065],[.20,.17,.12,.065],[SKIN,MUZZLE,MUZZLE,MUZZLE],14)
	skull.sweep([Vector3(0,-.29,-.40),Vector3(0,-.33,-.60),Vector3(0,-.32,-.78)],[.35,.29,.16],[.14,.12,.07],[SKIN,MUZZLE,CHEST],12)
	_mesh(_head,"AnatomicalWedgeSkull",skull,_skin)
	_anchor(_head,"AngularSkull",Vector3(0,.06,-.08),.80)
	var face:=Anatomy.new();var iris:=Anatomy.new()
	# Nose cartilage, nostrils, small philtrum and lip crease. No protruding
	# cartoon gold fangs or shiny white eyeball.
	face.sweep([Vector3(0,-.10,-.75),Vector3(0,-.13,-.86),Vector3(0,-.225,-.89)],[.125,.135,.065],[.078,.081,.035],[NOSE,NOSE,DARK],12)
	face.sweep([Vector3(0,-.215,-.873),Vector3(0,-.270,-.857),Vector3(0,-.306,-.823)],[.012,.013,.009],[.012,.011,.006],[DARK],7)
	for side:float in [-1.,1.]:
		var nor:=Vector3(.34*side,.04,-1.).normalized()
		var across:=Vector3(1.,.12*side,.34*side).normalized()
		var at:=Vector3(.365*side,.087,-.594)
		face.almond(at-nor*.005,nor,across,.217,.102,FOLD,.030)
		face.almond(at+nor*.026,nor,across,.180,.074,DARK,.021)
		iris.almond(at+nor*.052,nor,across,.124,.062,IRIS,.017)
		face.almond(at+nor*.073,nor,across,.023,.056,DARK,.004,12)
		# Tapered orbital fold and forehead creases integrated in skin colour.
		face.sweep([Vector3(side*.20,.17,-.55),Vector3(side*.35,.22,-.54),Vector3(side*.52,.19,-.43)],[.023,.035,.012],[.014,.021,.01],[FOLD,SKIN,FOLD],8,Vector3.UP,.30)
		for i in 2:
			var x:=side*(.14+.09*i)
			face.sweep([Vector3(x,.26,-.46),Vector3(x*1.35,.36,-.37),Vector3(x*1.75,.39,-.27)],[.011,.020,.008],[.010,.016,.006],[SKIN,FOLD.lightened(.22),SKIN],7,Vector3.RIGHT,.15)
		face.sweep([Vector3(side*.04,-.30,-.85),Vector3(side*.17,-.305,-.81),Vector3(side*.28,-.26,-.71)],[.008,.012,.008],[.006,.010,.006],[DARK],7,Vector3.UP,.0)
		# Three subtle whisker pore dashes along the bare muzzle.
		for j in 3:
			var y:float=-.14-.045*j;var x:float=side*(.23+.025*j)
			face.sweep([Vector3(x,y,-.746),Vector3(x+side*.035,y-.006,-.733)],[.009,.006],[.006,.005],[FOLD],5,Vector3.UP,.0)
		var ear:=_pivot(_head,"HighEar",Vector3(.52*side,.39,.03));_build_ear(ear,side);_ears.append(ear)
	_mesh(_head,"MuzzleLidAndSkinPlanes",face,_shade)
	_mesh(_head,"OracleAlmondIris",iris,_eye)
	# Thin etched vertical seal: restrained ritual identifier, not a big gold
	# button in the forehead. Actual mesh follows the forehead plane.
	var seal:=Anatomy.new()
	seal.sweep([Vector3(0,.20,-.556),Vector3(0,.29,-.506),Vector3(0,.38,-.420)],[.013,.018,.010],[.015,.018,.009],[GOLD],7,Vector3.RIGHT,.0)
	_mesh(_head,"EtchedForeheadSeal",seal,_gold)

func _build_ear(ear:Node3D,side:float)->void:
	# Folded-back rounded pinna rim with a broad base, concha concavity and
	# curved cartilage, retaining the Sphynx's iconic high bare ear height.
	var art:=Anatomy.new();var outline:Array[Vector3]=[]
	for v:Vector3 in [Vector3(-.27,-.07,-.10),Vector3(-.28,.25,-.13),Vector3(-.17,.57,-.085),Vector3(.04,.79,.00),Vector3(.29,.92,.05),Vector3(.40,.82,.08),Vector3(.43,.48,.03),Vector3(.35,.07,-.09),Vector3(.32,-.10,-.10)]:outline.append(Vector3(v.x*side,v.y,v.z))
	var front:=Vector3(.07*side,.26,.055);var back:=Vector3(.09*side,.32,.245);var inside:=(front+back)*.5
	for i in outline.size():
		var a:Vector3=outline[i];var b:Vector3=outline[(i+1)%outline.size()]
		var ia:=a.lerp(front,.20);var ib:=b.lerp(front,.20)
		art.facet(a,b,ib,inside,SKIN.lightened(.04));art.facet(a,ib,ia,inside,SKIN)
		art.facet(ia,ib,front,inside,EAR.darkened(.06 if i in [0,1,7,8] else .0))
		art.facet(a,back,b,inside,BACK.lightened(.045))
	_mesh(ear,"TallBareEarCourt",art,_skin)
	_anchor(ear,"EarClearance",Vector3.ZERO,1.05)

func _build_legs()->void:
	for front in [true,false]:
		for side:float in [-1.,1.]:
			var y:=2.04 if front else 1.70;var z:=-.82 if front else 1.00
			var hip:=_pivot(_rig,"FrontLeg" if front else "HindLeg",Vector3(.88*side,y,z))
			var knee:=Vector3(.30*side,-.98 if front else -.48,-.10 if front else .50)
			var foot:=Vector3(.40*side,-y+.19,-.38 if front else .10)
			var leg:=Anatomy.new()
			var shoulder:=Vector3(-.04*side,-.14,-.07 if front else -.18)
			leg.sweep([Vector3(-.10*side,.16,.03),shoulder,knee*.57,knee,knee.lerp(foot,.38),knee.lerp(foot,.76),foot],
				[.36,.41 if front else .45,.33,.23,.22,.16,.18],[.32,.37,.31,.23,.20,.15,.16],[SKIN,SKIN,BACK,SKIN,CHEST,SKIN,BACK],16)
			_mesh(hip,"AnatomicalTaperedLimb",leg,_skin)
			_anchor(hip,"Upper",knee*.5,.45)
			_anchor(hip,"Lower",(knee+foot)*.5,.34)
			var pad:=Anatomy.new()
			pad.sweep([Vector3(0,0,.32),Vector3(0,0,.15),Vector3(0,0,-.06),Vector3(0,-.018,-.27),Vector3(0,-.035,-.44),Vector3(0,-.032,-.51)],[.14,.24,.31,.29,.17,.025],[.12,.16,.19,.16,.11,.025],[BACK,SKIN,CHEST,SKIN,SKIN,SKIN],16)
			var paw:=_mesh(hip,"Paw",pad,_skin,foot+Vector3(0,0,-.14));_spheres.append([paw,.44])
			if front and side>0.:_paw=paw
			var toes:=Anatomy.new()
			for x:float in [-.10,.10]:
				toes.sweep([Vector3(x,.095,-.26),Vector3(x,.045,-.40)],[.009,.007],[.008,.006],[FOLD],5,Vector3.RIGHT,.0)
			_mesh(paw,"SubtleToeClefts",toes,_shade)
			_legs.append(hip)

func _build_tail()->void:
	_tail=_pivot(_rig,"WhipTail",Vector3(0,1.82,1.57))
	# Same old sweep path and segment anchors, now a single continuous tapered
	# hairless tail surface rather than visible toy cylinder/sphere joints.
	var points:=[Vector3.ZERO,Vector3(.10,-.28,.54),Vector3(.45,-.55,1.),Vector3(.86,-.45,1.19),Vector3(1.06,-.06,1.10),Vector3(.93,.27,.88),Vector3(.65,.43,.78)]
	var widths:Array=[];var depths:Array=[];var curve:Array=[];var pigment:Array=[]
	for i in points.size()-1:
		var p0:Vector3=points[maxi(i-1,0)];var p1:Vector3=points[i];var p2:Vector3=points[i+1];var p3:Vector3=points[mini(i+2,points.size()-1)]
		for k in 4:
			var t:=float(k)/4.;curve.append(p1.cubic_interpolate(p2,p0,p3,t));var age:float=(float(i)+t)/(points.size()-1)
			var radius:=lerpf(.18,.028,age);widths.append(radius);depths.append(radius*.92);pigment.append(SKIN.lerp(BACK,.25+.25*sin(age*PI)))
	curve.append(points[-1]);widths.append(.008);depths.append(.008);pigment.append(CHEST)
	var tail:=Anatomy.new();tail.sweep(curve,widths,depths,pigment,14,Vector3.RIGHT,.65);_mesh(_tail,"ContinuousWhipTail",tail,_skin)
	for i in points.size()-1:
		var radius:=lerpf(.20,.045,float(i)/(points.size()-1));var span:float=points[i].distance_to(points[i+1]);_anchor(_tail,"TailSegment",(points[i]+points[i+1])*.5,radius+.5*span+.05)

func play_state(state: String, duration_ms: float = 0.0) -> void:
	_state = state
	_elapsed = 0.0
	_total = maxf(0.01, duration_ms / 1000.0) if duration_ms > 0.0 else 1.2

func current_state() -> String:
	return _state

func set_pulse_kind(annulus: bool) -> void:
	_annulus = annulus

func set_facing(yaw: float, delta: float) -> void:
	rotation.y = lerp_angle(rotation.y, yaw, clampf(7.0 * delta, 0.0, 1.0))

func set_phase_aura(colour: Color) -> void:
	if _aura != null:
		_aura.light_color = colour
	if _eye != null:
		_eye.emission = Color(1.0, 0.78, 0.28).lerp(colour, 0.30)

func flash_hit() -> void:
	_flash = Balance.BOSS_HIT_REACTION_MS / 1000.0

func paw_tip_position() -> Vector3:
	return _paw.global_position if is_instance_valid(_paw) else global_position

func body_points() -> Array[Vector4]:
	var out: Array[Vector4] = []
	for entry in _spheres:
		if is_instance_valid(entry[0]):
			var at: Vector3 = entry[0].global_position
			out.append(Vector4(at.x, at.y, at.z, float(entry[1])))
	return out

func _process(delta: float) -> void:
	_elapsed += maxf(delta, 0.0)
	var u := clampf(_elapsed / _total, 0.0, 1.0)
	var k := 1.0 - exp(-13.0 * delta)
	var head_pitch := 0.0
	var lift := 0.0
	var body_scale := Vector3.ONE
	var tail_turn := sin(_elapsed * 2.0) * 0.15
	var leg_step := 0.0
	var ears := 0.0
	match _state:
		STATE_IDLE:
			body_scale.y = 1.0 + sin(_elapsed * 2.5) * 0.012
		STATE_CHASE:
			lift = absf(sin(_elapsed * 9.0)) * 0.035
			leg_step = sin(_elapsed * 9.0) * 0.20
			head_pitch = 0.04
		STATE_WINDUP:
			var charge := smoothstep(0.0, 1.0, u)
			head_pitch = (-0.23 if _annulus else 0.24) * charge
			body_scale.y = 1.0 + (0.055 if _annulus else -0.075) * charge
			leg_step = -0.17 * charge if not _annulus else 0.0
			ears = 0.12 * charge
			tail_turn = -0.25 * charge
		STATE_RELEASE:
			var kick := sin(PI * u)
			head_pitch = (0.18 if _annulus else -0.14) * kick
			body_scale.y = 1.0 + (0.045 if _annulus else -0.05) * kick
			leg_step = 0.14 * kick if not _annulus else 0.0
			tail_turn = 0.40 * kick
		STATE_RECOVERY:
			head_pitch = (0.12 if _annulus else -0.12) * (1.0 - u)
			tail_turn = 0.22 * (1.0 - u)
	if _state == STATE_DEFEAT:
		# Finish the fall on the same contact beat as the existing victory sequence.
		# Model-only offset: the inactive collision body never rolls or deals damage.
		var fall := smoothstep(0.0, 1.0, minf(1.0, _elapsed / 0.98))
		_rig.rotation.z = -PI * 0.5 * fall
		_rig.position.y = sin(PI * 0.5 * fall) * 1.62
		_rig.scale = Vector3.ONE
		_head.rotation.x = lerpf(_head.rotation.x, 0.0, k)
		_tail.rotation.y = lerpf(_tail.rotation.y, 0.0, k)
		for leg in _legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, k)
	else:
		_rig.rotation.z = 0.0
		_rig.position.y = lerpf(_rig.position.y, lift, k)
		_rig.scale = _rig.scale.lerp(body_scale, k)
		_head.rotation.x = lerpf(_head.rotation.x, head_pitch, k)
		_tail.rotation.y = lerpf(_tail.rotation.y, tail_turn, k)
		for i in _legs.size():
			var phase := 1.0 if i in [0, 3] else -1.0
			var angle := leg_step * phase if _state == STATE_CHASE else leg_step if i < 2 else 0.0
			_legs[i].rotation.x = lerpf(_legs[i].rotation.x, angle, k)
		for i in _ears.size():
			_ears[i].rotation.z = lerpf(_ears[i].rotation.z, ears * (-1.0 if i == 0 else 1.0), k)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		var intensity := _flash / (Balance.BOSS_HIT_REACTION_MS / 1000.0)
		for mat in [_skin, _shade]:
			mat.emission_enabled = _flash > 0.0
			mat.emission = Color.WHITE
			mat.emission_energy_multiplier = intensity * 0.85 * Accessibility.flash_gain()
