extends BossModel
## 065 -- original Russian Blue, the Lunar Guardian. A long tapered body,
## fine short silvery coat, wedge head, upright ears and quiet jade eyes.
## Every metre below is authored geometry. -Z is forward. Skin is baked by
## moving joint rather than a pile of primitives; this node owns no physics,
## body displacement, attack shape, hit timing, roster or scoring.
const FUR_LAYER := 1 << 11
const SHADOW := preload("res://scripts/presentation/blob_shadow.gd")
const DEEP := Color("#404b5b")
const BLUE := Color("#5f6e81")
const STEEL := Color("#818e9e")
const SILVER := Color("#b3c2cd")
const CHIN := Color("#96a5b4")
const EAR_INNER := Color("#808994")
const DARK := Color("#1c2938")
const EYE_EDGE := Color("#345f56")
const JADE := Color("#74b494")
const MINT := Color("#c4ddcb")
const MOON := Color("#cddbe7")
const INKS := [DEEP,BLUE,STEEL,SILVER]
const FALL_S := .98
const ContinuousSkin = preload("res://scripts/bosses/lunar_guardian_skin.gd")
var _continuous:RefCounted
var _using_continuous:=false
# Explicit diagnostic fallback keeps the old procedural/rig contract
# directly verifiable. Ordinary spawned actors always default to true.
var _enable_continuous_skin:=true

## Closed rings with explicit smooth surface normals for the fine coat.
## Face, nose and ear planes use flatter outward facets. Vertex pigment is
## authored in local anatomy, independent of phase/light/hit state.
class Loom:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var pigments := PackedColorArray()

	func _tri(a:Vector3,b:Vector3,c:Vector3,na:Vector3,nb:Vector3,nc:Vector3,
			ca:Color,cb:Color,cc:Color,inside:Vector3) -> void:
		var normal := (b-a).cross(c-a)
		if normal.length_squared()<1e-10:return
		if normal.dot((a+b+c)/3.-inside)<0.:
			var s:=b;b=c;c=s
			var ns:=nb;nb=nc;nc=ns
			var cs:=cb;cb=cc;cc=cs
		# Godot's outward front-face index order is clockwise.
		points.append(a);points.append(c);points.append(b)
		normals.append(na.normalized());normals.append(nc.normalized());normals.append(nb.normalized())
		pigments.append(ca.srgb_to_linear());pigments.append(cc.srgb_to_linear());pigments.append(cb.srgb_to_linear())

	func facet(a:Vector3,b:Vector3,c:Vector3,inside:Vector3,ink:Color) -> void:
		var n:Vector3=(b-a).cross(c-a).normalized()
		if n.length_squared()<.5:return
		if n.dot((a+b+c)/3.-inside)<0.:n=-n
		_tri(a,b,c,n,n,n,ink,ink,ink,inside)

	func _tone(base:Color,n:Vector3,sheen:float,at:Vector3) -> Color:
		# Silver-tipped dorsal lamina, subtly varying through a short blue
		# coat. Dark lower planes preserve four readable grounded legs.
		var grain:=.025*sin(at.x*14.+at.y*8.)*sin(at.z*19.-at.y*3.)
		return base.lerp(SILVER,maxf(0.,n.y)*sheen).lightened(maxf(0.,grain)).darkened(maxf(0.,-n.y)*.105+maxf(0.,-grain))

	func sweep(centres:Array,widths:Array,depths:Array,inks:Array,segs:int=12,side:Vector3=Vector3.RIGHT,sheen:float=.14) -> void:
		var grid:Array=[];var norm_grid:Array=[];var colors:Array=[]
		for i in centres.size():
			var centre:Vector3=centres[i]
			var axis:Vector3=(Vector3(centres[mini(i+1,centres.size()-1)])-Vector3(centres[maxi(i-1,0)])).normalized()
			var across:Vector3=(side-axis*side.dot(axis)).normalized()
			if across.length_squared()<.5:across=(Vector3.UP-axis*axis.y).normalized()
			if across.length_squared()<.5:across=Vector3.FORWARD
			var rise:Vector3=axis.cross(across).normalized()
			var ring:=PackedVector3Array();var nr:=PackedVector3Array();var cr:=PackedColorArray()
			for j in segs:
				var ang:=TAU*float(j)/float(segs)
				var rx:=cos(ang);var ry:=sin(ang)
				var width:float=float(widths[i]);var depth:float=float(depths[i])
				var n:Vector3=(rx/maxf(.001,width)*across+ry/maxf(.001,depth)*rise).normalized()
				ring.append(centre+across*(rx*width)+rise*(ry*depth));nr.append(n)
				cr.append(_tone(inks[mini(i,inks.size()-1)],n,sheen,ring[-1]))
			grid.append(ring);norm_grid.append(nr);colors.append(cr)
		for i in centres.size()-1:
			var inside:Vector3=(Vector3(centres[i])+Vector3(centres[i+1]))*.5
			for j in segs:
				var k: int=(j+1)%segs
				_tri(grid[i][j],grid[i][k],grid[i+1][k],norm_grid[i][j],norm_grid[i][k],norm_grid[i+1][k],colors[i][j],colors[i][k],colors[i+1][k],inside)
				_tri(grid[i][j],grid[i+1][k],grid[i+1][j],norm_grid[i][j],norm_grid[i+1][k],norm_grid[i+1][j],colors[i][j],colors[i+1][k],colors[i+1][j],inside)
		var last:int=centres.size()-1
		for j in segs:
			var k: int=(j+1)%segs
			facet(centres[0],grid[0][j],grid[0][k],centres[1],inks[0])
			facet(centres[last],grid[last][k],grid[last][j],centres[last-1],inks[-1])

	## A little convex angular wedge with a front ridge and closed rear.
	func wedge(a:Vector3,b:Vector3,c:Vector3,tip:Vector3,ink:Color) -> void:
		var inside:Vector3=(a+b+c+tip)*.25
		facet(a,b,c,inside,ink.darkened(.13))
		facet(a,c,tip,inside,ink)
		facet(c,b,tip,inside,ink.lightened(.025))
		facet(b,a,tip,inside,ink.darkened(.07))

	## Almond lenses and crescent geometry in a plane with a visible bulge.
	func almond(centre:Vector3,normal:Vector3,horizontal:Vector3,wide:float,tall:float,ink:Color,bulge:float,segments:int=12) -> void:
		var x:Vector3=horizontal.normalized()
		var y:Vector3=normal.cross(x).normalized()
		var ring:=PackedVector3Array()
		for j in segments:
			var a:=TAU*float(j)/segments
			ring.append(centre+x*(cos(a)*wide)+y*(sin(a)*tall*(.75+.25*absf(sin(a)))))
		for j in segments:
			var k:int=(j+1)%segments
			facet(centre+normal*bulge,ring[j],ring[k],centre-normal*.02,ink)
			facet(centre-normal*.012,ring[k],ring[j],centre+normal*bulge,ink.darkened(.12))

	func bake() -> ArrayMesh:
		var a:Array=[];a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=points;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_COLOR]=pigments
		var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		return m

var _rig:Node3D
var _head:Node3D
var _upper:Array[Node3D]=[]
var _lower:Array[Node3D]=[]
var _tail:Array[Node3D]=[]
var _paw:Node3D
var _fur:StandardMaterial3D
var _mask:StandardMaterial3D
var _eyes:StandardMaterial3D
var _sigil:StandardMaterial3D
var _supports:Array=[]
var _foot_supports:Array=[]
var _spheres:Array=[]
const STRIDE_M := 1.47
var _measured_stride := false
var _state:=STATE_IDLE
var _age:=0.
var _duration:=.75
var _flash:=0.
var _fall_done:=false
# Optional appearance-only hook for 066/067. Latched at the warning. No
# attack/tell geometry is generated here, and changing next profile during
# an active wave cannot change the active model's gesture.
var _next_variant:=&"narrow"
var _variant:=&"narrow"
var _phase:=Color("#7acabc")

func _ready() -> void:
	_fur=_material("GuardianSilverBlue",.76)
	_mask=_material("GuardianFacePlanes",.82)
	_eyes=_material("GuardianJadeIris",.36)
	_sigil=_material("GuardianSilverCrescent",.50)
	_eyes.emission_enabled=true;_sigil.emission_enabled=true
	_rig=_joint(self,"GuardianRig",Vector3.ZERO)
	_head=_joint(_rig,"WedgeHeadJoint",Vector3(0,2.50,-1.23))
	_build_coat()
	_build_face()
	_build_legs()
	_build_tail()
	_paw=_joint(_lower[1],"PawTip",Vector3(0,-1.015,-.255))
	var shadow:=SHADOW.create(2.15,.52)
	add_child(shadow);shadow.position=Vector3(0,.07,.10)
	var key:=OmniLight3D.new();key.name="SilverCoatKey"
	key.position=Vector3(-1.7,4.9,-3.0);key.omni_range=9.
	key.light_color=Color("#dcecf6");key.light_energy=3.78;key.light_cull_mask=FUR_LAYER
	key.shadow_enabled=false;add_child(key)
	set_phase_aura(_phase)
	_set_pose(0.)
	if not _enable_continuous_skin:return
	_continuous=ContinuousSkin.new()
	_using_continuous=_continuous.initialize(self)
	if _using_continuous:_continuous.set_phase(_phase)

static func _joint(parent:Node3D,label:String,at:Vector3)->Node3D:
	var j:=Node3D.new();j.name=label;j.position=at;parent.add_child(j);return j

static func _material(label:String,roughness:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.resource_name=label
	m.roughness=roughness;m.vertex_color_use_as_albedo=true;m.vertex_color_is_srgb=false
	return m

const NaturalBreedSkin = preload("res://scripts/bosses/natural_breed_skin.gd")

func _retain(parent:Node3D,label:String,art:Loom,mat:StandardMaterial3D,divisions:int=1,foot:bool=false)->MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.name=label;m.mesh=art.bake();m.layers=FUR_LAYER;m.material_override=mat
	parent.add_child(m)
	var original_bounds := m.mesh.get_aabb()
	m.mesh = NaturalBreedSkin.mesh_for("lunar", parent.name, label, m.mesh)
	if mat == _fur or mat == _mask: NaturalBreedSkin.apply_coat(mat, m.mesh)
	var seen:Dictionary={}
	for p in art.points:seen[p]=true
	var unique:=PackedVector3Array(seen.keys())
	var entry:Array=[m,unique]
	_supports.append(entry)
	if foot:_foot_supports.append(entry)
	var bounds:=original_bounds
	var axis:int=bounds.size.max_axis_index()
	var buckets:Array=[]
	for i in divisions:buckets.append(PackedVector3Array())
	for p in unique:
		var bucket:int=clampi(int((p[axis]-bounds.position[axis])/maxf(.001,bounds.size[axis])*divisions),0,divisions-1)
		buckets[bucket].append(p)
	for vs:PackedVector3Array in buckets:
		if vs.is_empty():continue
		var box:=AABB(vs[0],Vector3.ZERO)
		for p in vs:box=box.expand(p)
		var centre:=box.get_center();var radius:=0.
		for p in vs:radius=maxf(radius,centre.distance_to(p))
		_spheres.append([m,centre,radius+.008])
	return m

func _build_coat()->void:
	var coat:=Loom.new()
	# Long ribcage, visible tuck and strong but narrow hip: no mane or
	# belly sphere. The back is level and the shoulder blends into neck.
	coat.sweep([Vector3(0,1.87,-1.36),Vector3(0,1.92,-1.04),Vector3(0,1.90,-.54),
		Vector3(0,1.83,-.06),Vector3(0,1.79,.52),Vector3(0,1.86,1.03),
		Vector3(0,1.84,1.47),Vector3(0,1.76,1.76)],
		[.20,.64,.76,.69,.47,.63,.61,.20],[.29,.70,.75,.66,.49,.59,.52,.22],
		[DEEP,STEEL,BLUE,BLUE,BLUE,STEEL,BLUE,DEEP],14,Vector3.RIGHT,.28)
	coat.sweep([Vector3(0,1.91,-.97),Vector3(0,2.14,-1.13),Vector3(0,2.40,-1.26),Vector3(0,2.58,-1.26)],
		[.47,.42,.34,.30],[.46,.38,.30,.27],[BLUE,STEEL,BLUE,STEEL],12,Vector3.RIGHT,.24)
	_retain(_rig,"SilverTippedLeanCoat",coat,_fur,4)

func _build_face()->void:
	var skull:=Loom.new()
	# Wedge-shaped face: broad flat forehead above straight taper to nose,
	# not round plush cheeks or bare Sphynx folds.
	skull.sweep([Vector3(0,.05,.43),Vector3(0,.10,.14),Vector3(0,.07,-.13),
		Vector3(0,-.015,-.39),Vector3(0,-.14,-.66),Vector3(0,-.15,-.86)],
		[.34,.50,.52,.41,.25,.10],[.36,.47,.43,.33,.205,.115],
		[DEEP,STEEL,STEEL,BLUE,CHIN,BLUE],14,Vector3.RIGHT,.16)
	var mask:=Loom.new()
	var eyes:=Loom.new()
	var moon:=Loom.new()
	for side in [-1.,1.]:
		# Pointed upright ears: broad base, tapered moderate height, satin
		# blue outside, dusky grey inside; no huge bare ears or ear tufts.
		var a:=Vector3(side*.17,.39,-.07)
		var b:=Vector3(side*.59,.37,-.06)
		var c:=Vector3(side*.40,.40,.32)
		var tip:=Vector3(side*.57,1.025,.055)
		skull.wedge(a,b,c,tip,STEEL)
		var ia:=a.lerp(tip,.14).lerp(b,.10)+Vector3.FORWARD*.024
		var ib:=b.lerp(tip,.14).lerp(a,.10)+Vector3.FORWARD*.024
		var it:=tip.lerp((a+b)*.5,.20)+Vector3.FORWARD*.023
		mask.facet(ia,ib,it,c,EAR_INNER)
		# Almonds look front/outward. A dark liner contours the cool blue
		# wedge and makes the restrained green iris visible at game scale.
		var normal:=Vector3(side*.37,.12,-.92).normalized()
		var across:Vector3=(Vector3.RIGHT-normal*normal.x).normalized().rotated(normal,side*.13)
		var centre:=Vector3(side*.31,.176,-.470)
		mask.almond(centre,normal,across,.205,.091,EYE_EDGE,.022)
		eyes.almond(centre+normal*.026,normal,across,.174,.071,JADE,.027)
		mask.almond(centre+normal*.060,normal,across,.028,.064,DARK,.007,10)
		var eye_up:=across.cross(normal).normalized()
		eyes.almond(centre+normal*.060-across*.049+eye_up*.022,normal,across,.021,.017,MINT,.006,8)
		# Short tapered whisker hints rather than a large mustache.
		for j in 2:
			var start:=Vector3(side*.20,-.175-float(j)*.048,-.715)
			mask.sweep([start,Vector3(side*.36,-.17-float(j)*.055,-.73),
				Vector3(side*.54,-.205-float(j)*.067,-.71)],[.018,.012,.002],[.018,.012,.002],
				[STEEL,SILVER,SILVER],5,Vector3.UP,.0)
	# Small dark triangular nose and clean line in the light muzzle.
	mask.wedge(Vector3(-.092,-.088,-.862),Vector3(.092,-.088,-.862),
		Vector3(0,-.194,-.873),Vector3(0,-.121,-.906),DARK)
	mask.sweep([Vector3(0,-.21,-.870),Vector3(0,-.27,-.824),Vector3(0,-.285,-.762)],
		[.014,.011,.003],[.014,.011,.003],[DARK,DEEP],5)
	# The Guardian's small silver lunar crescent, fitted directly onto the
	# actual wedge forehead triangles. It is not a floating tiara or an
	# attacking tell; ray fits keep the little inlay close to the coat.
	var curve:Array=[]
	var width:Array=[]
	for i in range(13):
		var t:=float(i)/12.
		var a:=lerpf(-1.48,1.48,t)
		var x:=.113*cos(a)
		var y:=.34+.099*sin(a)
		var from:=Vector3(x,y,-1.50)
		var to:=Vector3(x,y,.80)
		var at:=Vector3(x,y,-.35)
		var nearest:=INF
		for j in range(0,skull.points.size(),3):
			var hit=Geometry3D.segment_intersects_triangle(from,to,skull.points[j],skull.points[j+1],skull.points[j+2])
			if hit is Vector3 and from.distance_squared_to(hit)<nearest:
				at=hit;nearest=from.distance_squared_to(hit)
		curve.append(at+Vector3.FORWARD*.018)
		width.append(.006+.019*sin(PI*t))
	moon.sweep(curve,width,width,[MOON,SILVER,MOON],6,Vector3.FORWARD,.0)
	_retain(_head,"WedgeSkullAndUprightEars",skull,_fur,2)
	_retain(_head,"FaceLinerNoseAndPupils",mask,_mask,2)
	_retain(_head,"JadeAlmondEyes",eyes,_eyes)
	_retain(_head,"LunarBrowCrescent",moon,_sigil)

func _build_legs()->void:
	for i in 4:
		var side:=1. if i%2 else -1.
		var front:=i<2
		var base:=Vector3(side*(.49 if front else .47),1.79,(-.83 if front else 1.10))
		var thigh:=_joint(_rig,"Foreleg%d"%i if front else "Hindleg%d"%i,base)
		_upper.append(thigh)
		var knee:=Vector3(0,-.64,(.02 if front else -.25))
		var upper_art:=Loom.new()
		upper_art.sweep([Vector3(0,.30,0),Vector3(0,.055,0),Vector3(0,-.23,knee.z*.26),Vector3(0,-.43,knee.z*.62),knee],
			[.095,.218,.204,.167,.139] if front else [.095,.260,.225,.183,.140],
			[.11,.224,.19,.16,.143] if front else [.11,.268,.218,.17,.144],
			[BLUE,BLUE,STEEL,BLUE,BLUE],10,Vector3.RIGHT,.14)
		_retain(thigh,"UpperBlueLimb%d"%i,upper_art,_fur,2)
		var shin:=_joint(thigh,"Knee%d"%i,knee)
		_lower.append(shin)
		var lower_art:=Loom.new()
		if front:
			lower_art.sweep([Vector3(0,.145,0),Vector3(0,-.07,0),Vector3(0,-.39,-.04),Vector3(0,-.75,-.10),Vector3(0,-1.015,-.13)],
				[.108,.129,.105,.098,.118],[.11,.128,.10,.103,.136],
				[BLUE,BLUE,STEEL,BLUE,BLUE],10,Vector3.RIGHT,.13)
		else:
			# Rear angular hock, narrower lower segment and connected paw.
			lower_art.sweep([Vector3(0,.14,0),Vector3(0,-.08,.035),Vector3(0,-.37,.22),Vector3(0,-.65,.27),Vector3(0,-1.015,.12)],
				[.109,.129,.109,.096,.118],[.11,.135,.11,.103,.135],
				[BLUE,BLUE,STEEL,BLUE,BLUE],10,Vector3.RIGHT,.13)
		var paw_z:float=-.13 if front else .12
		lower_art.sweep([Vector3(0,-1.025,paw_z+.13),Vector3(0,-1.025,paw_z-.01),
			Vector3(0,-1.025,paw_z-.25),Vector3(0,-1.025,paw_z-.32)],
			[.10,.158,.165,.066],[.106,.108,.10,.053],
			[DEEP,BLUE,STEEL,BLUE],10,Vector3.RIGHT,.14)
		_retain(shin,"LowerLimbWithPaw%d"%i,lower_art,_fur,3,true)

func _build_tail()->void:
	var base:=_joint(_rig,"TailBase",Vector3(0,1.83,1.48))
	_tail.append(base)
	var a:=Loom.new()
	a.sweep([Vector3.ZERO,Vector3(.015,.02,.30),Vector3(.045,.07,.63),Vector3(.095,.18,.98)],
		[.25,.214,.185,.146],[.24,.205,.17,.136],
		[BLUE,STEEL,BLUE,STEEL],10,Vector3.RIGHT,.18)
	_retain(base,"SilverTailRoot",a,_fur,2)
	var tip:=_joint(base,"TailTipJoint",Vector3(.095,.18,.98))
	_tail.append(tip)
	var b:=Loom.new()
	b.sweep([Vector3.ZERO,Vector3(.10,.14,.34),Vector3(.19,.28,.66),Vector3(.12,.38,.94),Vector3(-.08,.46,1.10)],
		[.146,.121,.092,.064,.017],[.136,.116,.085,.060,.015],
		[STEEL,BLUE,STEEL,SILVER,SILVER],10,Vector3.RIGHT,.21)
	_retain(tip,"LongTaperedTail",b,_fur,3)

var _freed_visual := false

func play_state(state:String,duration_ms:float=0.) -> void:
	if _state==STATE_DEFEAT:return
	if state not in [STATE_IDLE,STATE_CHASE,STATE_WINDUP,STATE_RELEASE,STATE_RECOVERY,STATE_HIT,STATE_DEFEAT]:return
	if state==_state and state in [STATE_IDLE,STATE_CHASE]:return
	_state=state;_age=0.;_duration=maxf(.001,duration_ms*.001) if duration_ms>0. else .75
	if state==STATE_WINDUP:_variant=_next_variant
	if state==STATE_HIT:flash_hit()
	if state==STATE_DEFEAT:_flash=0.;_fall_done=false

## A visual-only handoff, permitted only on the same defeated model
## reparented by the director under its freed-guardian adapter.
func begin_freed_visual() -> void:
	if _state!=STATE_DEFEAT or not is_instance_valid(get_parent()) or not get_parent().has_meta("freed_guardian"):return
	_freed_visual=true
	_checked_walking_body=false;_walking_body=null;ground_stride=GroundStride.new()
	_state=STATE_IDLE;_age=0.;_fall_done=false;_flash=0.;_measured_stride=false
	if _using_continuous:
		_continuous.settled=false
		_continuous.motion.release_from.clear()
		_continuous.motion.active=false;_continuous.motion.tracked=false;_continuous.motion.transition_remaining=0.
	set_process(true)

func current_state()->String:return _state

func set_wave_variant(kind:StringName)->void:
	if kind in [&"wide",&"narrow"]:_next_variant=kind

func wave_variant()->StringName:return _variant

func set_facing(yaw:float,delta:float)->void:
	if _state!=STATE_DEFEAT and is_finite(yaw):
		rotation.y=lerp_angle(rotation.y,yaw,1.-exp(-9.*maxf(0.,delta)))

func set_phase_aura(colour:Color)->void:
	_phase=colour
	if is_instance_valid(_eyes):
		_eyes.emission=JADE.lerp(colour,.12);_eyes.emission_energy_multiplier=.065
	if is_instance_valid(_sigil):
		_sigil.emission=MOON.lerp(colour,.22);_sigil.emission_energy_multiplier=.16
	if _using_continuous:_continuous.set_phase(colour)

func flash_hit()->void:
	if _state!=STATE_DEFEAT:_flash=maxf(.04,Balance.BOSS_HIT_REACTION_MS*.001)

func paw_tip_position()->Vector3:
	return _paw.global_position if is_instance_valid(_paw) else global_position

func body_points()->Array[Vector4]:
	var results:Array[Vector4]=[]
	for e in _spheres:
		var node:Node3D=e[0]
		var at:Vector3=node.to_global(e[1])
		var scale_v:Vector3=node.global_transform.basis.get_scale().abs()
		results.append(Vector4(at.x,at.y,at.z,float(e[2])*maxf(scale_v.x,maxf(scale_v.y,scale_v.z))))
	return results

func _ground(entries:Array)->float:
	# Presentation-only sole/minimum of actual support vertices. The
	# falling cat is grounded at every roll angle without a body warp.
	var inv:=global_transform.affine_inverse()
	var floor_y:=INF
	for e in entries:
		var part:MeshInstance3D=e[0]
		var xf:Transform3D=inv*part.global_transform
		for v:Vector3 in e[1]:
			floor_y=minf(floor_y,(xf*v).y)
	return -floor_y if is_finite(floor_y) else 0.

func _set_pose(delta:float)->void:
	var u:=clampf(_age/maxf(.001,_duration),0.,1.)
	var k:=1.-exp(-12.*maxf(0.,delta))
	if delta<=0.:k=1.
	var lean:=0.;var pitch:=0.;var stretch:=1.;var lift:=0.
	var step:=0.;var sweep:=0.;var fold:=0.;var spread:=0.
	var tail_turn:=sin(_age*1.72)*.11;var tail_pitch:=0.
	var wide:bool=_variant==&"wide"
	match _state:
		STATE_IDLE:
			stretch=1.+sin(_age*2.35)*.009;pitch=sin(_age*1.87)*.018
		STATE_CHASE:
			step=sin(_age*8.9)*.26;lift=absf(sin(_age*8.9))*.018
			pitch=-.032;tail_turn*=1.8
			if _measured_stride:
				lift = 0.
				tail_turn = sin(ground_stride.phase*TAU)*.15*ground_stride.weight
		STATE_WINDUP:
			var brace:=smoothstep(0.,.90,u)
			stretch=1.-(.105 if wide else .075)*brace
			pitch=-.21*brace;lean=.024*brace
			sweep=-.24*brace;fold=.45*brace;spread=(.16 if wide else .055)*brace
			tail_turn=-.31*brace;tail_pitch=.12*brace
		STATE_RELEASE:
			var fan:=sin(PI*u)
			stretch=1.-(.055 if wide else .035)*fan
			pitch=.16*fan;lean=-.045*fan;sweep=.61*fan
			fold=-.20*fan;spread=(.19 if wide else .06)*fan
			tail_turn=.38*fan;tail_pitch=-.12*fan
		STATE_RECOVERY:
			var remain:=1.-smoothstep(0.,1.,u)
			stretch=1.-.025*remain;pitch=.07*remain
			sweep=.17*remain;fold=.11*remain;spread=.045*remain
			tail_turn=.16*remain
		STATE_HIT:
			var recoil:=sin(PI*u)
			lean=.055*recoil;pitch=-.19*recoil
			stretch=1.-.035*recoil;tail_turn=-.16*recoil
	_rig.position=Vector3.ZERO
	_rig.rotation=Vector3(lean,0,0)
	_rig.scale=_rig.scale.lerp(Vector3(1.,stretch,1.),k)
	_head.rotation.x=lerpf(_head.rotation.x,pitch,k)
	for i in 4:
		var paired:=1. if i in [0,3] else -1.
		var fore:=i<2
		var active:=fore and (wide or i==1)
		var a:=step*paired-(sweep if active else 0.)
		var b:float=-maxf(0.,step*paired)*.55+(fold if active else 0.)
		if _measured_stride and _state == STATE_CHASE:
			var foot := ground_stride.paw(i, STRIDE_M, .17)
			# Solve a two-link sagittal chain. The hind legs flex opposite
			# the forelegs, rather than all four knees cycling together.
			var knee := _lower[i].position
			var ankle := Vector3(0.,-1.025,-.13 if fore else .12)
			var rest := knee + ankle
			var target := Vector2(rest.z + foot.x, -rest.y-foot.y)
			var l1 := Vector2(knee.z,knee.y).length()
			var l2 := Vector2(ankle.z,ankle.y).length()
			var d := clampf(target.length(), absf(l1-l2)+.001, l1+l2-.001)
			var along := (l1*l1-l2*l2+d*d)/(2.*d)
			var bend := sqrt(maxf(0.,l1*l1-along*along))*(-1. if fore else 1.)
			var dir := target.normalized()
			var pivot := dir*along + Vector2(-dir.y,dir.x)*bend
			var shin := dir*d-pivot
			a = atan2(knee.z,-knee.y)-atan2(pivot.x,pivot.y)
			b = atan2(ankle.z,-ankle.y)-atan2(shin.x,shin.y)-a
			_upper[i].rotation.x=a
			_lower[i].rotation.x=b
		else:
			_upper[i].rotation.x=lerpf(_upper[i].rotation.x,a,k)
			_lower[i].rotation.x=lerpf(_lower[i].rotation.x,b,k)
		_upper[i].rotation.z=lerpf(_upper[i].rotation.z,(-1. if i%2 else 1.)*spread if active else 0.,k)
	_tail[0].rotation.y=lerpf(_tail[0].rotation.y,tail_turn,k)
	_tail[0].rotation.x=lerpf(_tail[0].rotation.x,tail_pitch,k)
	_tail[1].rotation.y=lerpf(_tail[1].rotation.y,-tail_turn*.58,k)
	_rig.position.y=_ground(_foot_supports)+lift

func _fall(delta:float)->void:
	if _fall_done:return
	var fall:=smoothstep(0.,1.,clampf(_age/FALL_S,0.,1.))
	var k:=1.-exp(-11.*maxf(0.,delta))
	if _age>=FALL_S:k=1.
	_rig.position=Vector3.ZERO
	_rig.rotation=Vector3(0.,0.,-PI*.5*fall)
	_rig.scale=Vector3.ONE
	_head.rotation=Vector3(lerpf(_head.rotation.x,.15,k),0.,0.)
	for i in 4:
		_upper[i].rotation=Vector3(lerpf(_upper[i].rotation.x,(-.30 if i<2 else .25),k),0.,0.)
		_lower[i].rotation=Vector3(lerpf(_lower[i].rotation.x,(.38 if i<2 else -.27),k),0.,0.)
	_tail[0].rotation=Vector3(0.,lerpf(_tail[0].rotation.y,.33,k),0.)
	_tail[1].rotation=Vector3(0.,lerpf(_tail[1].rotation.y,-.24,k),0.)
	_rig.position.y=_ground(_supports)
	if _age>=FALL_S:_fall_done=true

func _process(delta:float)->void:
	delta=maxf(0.,delta);_age+=delta
	var stride_m:=STRIDE_M*maxf(.01,global_basis.get_scale().abs().z) if _freed_visual else STRIDE_M
	_measured_stride = sample_ground_stride(_state == STATE_CHASE, delta, stride_m)
	if _state==STATE_DEFEAT:
		_fall(delta)
	else:_set_pose(delta)
	if is_instance_valid(_fur):
		_flash=maxf(0.,_flash-delta)
		_fur.emission_enabled=_flash>0.
		if _flash>0.:
			_fur.emission=Color("#c0d8e6");_fur.emission_energy_multiplier=minf(.25,_flash*1.2)
	if _using_continuous:
		_continuous.update(delta)
		_continuous.set_flash(_flash)
