extends BossModel
## Original short-coated Bengal sculpture. Metres, facing -Z. Every animated
## joint belongs to this view: no collision/body displacement/attack authority.
## Combat may call the standard windup (brace), release (air stretch), recovery
## (landing) states with its own accepted durations. The model never chooses a hit.
const COAT_TEXTURE := preload("res://assets/models/great_one/bengal/bengal_coat.png")
const FUR_LAYER := 1 << 11
const GOLD := Color("#b38b57")
const HONEY := Color("#a47849")
const RUST := Color("#8c6240")
const OCHRE := Color("#c6ad7e")
const BONE := Color("#d8c4a4")
const DARK := Color("#40332b")
const BLACK := Color("#2d2926")
const EAR := Color("#956f60")
const BRASS := Color("#94734b")
const EYE := Color("#a9bc73")
const HIP_AT := [Vector3(-.57,1.92,-1.02),Vector3(.57,1.92,-1.02),Vector3(-.58,1.82,1.12),Vector3(.58,1.82,1.12)]
const PAW_AT := [Vector3(-.65,.16,-1.43),Vector3(.65,.16,-1.28),Vector3(-.65,.16,1.38),Vector3(.65,.16,1.57)]
const STRIDE_S := .70
const STRIDE_M := 1.55
var _measured_stride := false
const HIT_S := .17

class Sculpt:
	var v:=PackedVector3Array()
	var n:=PackedVector3Array()
	var c:=PackedColorArray()
	var uv:=PackedVector2Array()

	func tri(a:Vector3,b:Vector3,d:Vector3,inside:Vector3,ink:Color,
			ua:=Vector2.ZERO,ub:=Vector2.ZERO,ud:=Vector2.ZERO)->void:
		var normal:Vector3=(b-a).cross(d-a)
		if normal.length_squared()<.00000000001:return
		normal=normal.normalized()
		if normal.dot((a+b+d)/3.-inside)<0.:
			var swap:=b;b=d;d=swap
			var tex:=ub;ub=ud;ud=tex;normal=-normal
		# Clockwise positions with explicitly outward normals.
		v.append(a);v.append(d);v.append(b)
		uv.append(ua);uv.append(ud);uv.append(ub)
		var pig:=ink.srgb_to_linear()
		for ignored in 3:n.append(normal);c.append(pig)

	func quad(a:Vector3,b:Vector3,d:Vector3,e:Vector3,inside:Vector3,ink:Color)->void:
		tri(a,b,d,inside,ink);tri(a,d,e,inside,ink)

	## Closed shaped oval sections, not disconnected spheres or props.
	func sweep(points:Array,widths:Array,depths:Array,inks:Array,segs:=8,side:=Vector3.RIGHT)->void:
		var rings:Array[PackedVector3Array]=[]
		var smooth:Dictionary={};var from_index:=v.size()
		for i in points.size():
			var at:Vector3=points[i]
			var axis:Vector3=(Vector3(points[mini(points.size()-1,i+1)])-Vector3(points[maxi(0,i-1)])).normalized()
			var across:Vector3=(side-axis*axis.dot(side)).normalized()
			if across.length_squared()<.5:across=(Vector3.UP-axis*axis.y).normalized()
			var other:Vector3=axis.cross(across)
			var ring:=PackedVector3Array()
			for j in segs:
				var t:=TAU*float(j)/float(segs)
				var rx:=cos(t);var ry:=sin(t);var width:float=float(widths[i]);var depth:float=float(depths[i])
				var point:=at+across*(rx*width)+other*(ry*depth)
				ring.append(point);smooth[point]=(across*(rx/maxf(.001,width))+other*(ry/maxf(.001,depth))).normalized()
			rings.append(ring)
		for i in points.size()-1:
			var inside:Vector3=(Vector3(points[i])+Vector3(points[i+1]))*.5
			for j in segs:
				var k:=(j+1)%segs
				quad(rings[i][j],rings[i][k],rings[i+1][k],rings[i+1][j],inside,inks[mini(i,inks.size()-1)])
		var last:=points.size()-1
		for j in segs:
			var k:=(j+1)%segs
			tri(points[0],rings[0][j],rings[0][k],points[1],inks[0])
			tri(points[last],rings[last][k],rings[last][j],points[last-1],inks[-1])
		for idx in range(from_index,v.size()):
			if smooth.has(v[idx]):n[idx]=smooth[v[idx]]

	func facet(a:Vector3,b:Vector3,tip:Vector3,ridge:Vector3,ink:Color)->void:
		var back:Vector3=(a+b+tip)/3.-(ridge-(a+b)*.5)*.16
		var inside:Vector3=(a+b+tip+ridge+back)*.2
		tri(a,b,ridge,inside,ink.lightened(.04));tri(a,ridge,tip,inside,ink)
		tri(ridge,b,tip,inside,ink.darkened(.07));tri(b,a,back,inside,ink)
		tri(a,tip,back,inside,ink.darkened(.13));tri(tip,b,back,inside,ink.darkened(.10))

	## Explicit periodic coat UV. V follows true body length; U=0.25 runs
	## across the visible dorsal ridge and 0.75 the underside. No seam smearing.
	func trunk(sections:Array,segs:=24)->void:
		var rings:Array[PackedVector3Array]=[]
		var smooth:Dictionary={};var from_index:=v.size()
		var z0:float=sections[0].x;var span:float=sections[-1].x-z0
		for s:Vector4 in sections:
			var ring:=PackedVector3Array()
			for j in segs+1:
				var a:=TAU*float(j)/float(segs)
				var point:=Vector3(cos(a)*s.z,s.y+sin(a)*s.w,s.x)
				ring.append(point);smooth[point]=Vector3(cos(a)/s.z,sin(a)/s.w,0.).normalized()
			rings.append(ring)
		for i in sections.size()-1:
			var first:Vector4=sections[i];var second:Vector4=sections[i+1]
			var inside:=Vector3(0,(first.y+second.y)*.5,(first.x+second.x)*.5)
			var va:float=(first.x-z0)/span;var vb:float=(second.x-z0)/span
			for j in segs:
				var u0:=float(j)/float(segs);var u1:=float(j+1)/float(segs)
				tri(rings[i][j],rings[i][j+1],rings[i+1][j+1],inside,Color.WHITE,Vector2(u0,va),Vector2(u1,va),Vector2(u1,vb))
				tri(rings[i][j],rings[i+1][j+1],rings[i+1][j],inside,Color.WHITE,Vector2(u0,va),Vector2(u1,vb),Vector2(u0,vb))
		var last:=sections.size()-1
		for j in segs:
			var a:=float(j)/float(segs);var b:=float(j+1)/float(segs)
			tri(Vector3(0,sections[0].y,z0),rings[0][j],rings[0][j+1],Vector3(0,sections[1].y,sections[1].x),Color.WHITE,Vector2((a+b)*.5,0),Vector2(a,0),Vector2(b,0))
			tri(Vector3(0,sections[last].y,sections[last].x),rings[last][j+1],rings[last][j],Vector3(0,sections[last-1].y,sections[last-1].x),Color.WHITE,Vector2((a+b)*.5,1),Vector2(b,1),Vector2(a,1))
		for idx in range(from_index,v.size()):
			if smooth.has(v[idx]):n[idx]=smooth[v[idx]]

	func bake()->ArrayMesh:
		var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=v;arrays[Mesh.ARRAY_NORMAL]=n
		arrays[Mesh.ARRAY_COLOR]=c;arrays[Mesh.ARRAY_TEX_UV]=uv
		var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh

var _rig:Node3D
var _body:Node3D
var _head:Node3D
var _paw:Node3D
var _legs:Array[Dictionary]=[]
var _tail:Array[Node3D]=[]
var _support:Array=[]
var _spheres:Array=[]
var _coat:StandardMaterial3D
var _fur:StandardMaterial3D
var _metal:StandardMaterial3D
var _eyes:StandardMaterial3D
var _state:=STATE_IDLE
var _age:=0.
var _duration:=1.
var _flash:=0.
var _fall_floor:=0.
var _fall_tail_pitch:=0.
var _phase:=Color("#e3b45e")
var _rest_head:=Vector3(0,2.06,-1.40)
var _pose:Dictionary={}
var _from:Dictionary={}
# Model-side support points only. Never feed into flight, collision or attack logic.
var _walk_ready := false
var _walk_xf := Transform3D.IDENTITY
var _walk_phase := 0.
var _walk_weight := 0.
var _walk_turn := 0.
var _walk_anchor:Array[Vector3]=[]
var _walk_world:Array[Vector3]=[]
var _walk_goal:Array[Vector3]=[]
var _walk_local:Array[Vector3]=[]

func _step_ground_walk(delta:float)->void:
	var eligible := _measured_stride and _state in [STATE_IDLE,STATE_CHASE]
	if not eligible:
		_walk_ready=false
		_walk_weight=0.
		_walk_turn=0.
		return
	var xf:=global_transform
	var prev:=_walk_xf
	_walk_xf=xf
	if not _walk_ready or delta<=.00001 or delta>.30 or prev.origin.distance_to(xf.origin)>maxf(.75,12.*delta):
		# New approach, spawn or teleport: no residual trail across the world.
		_walk_ready=true
		_walk_phase=0.
		_walk_weight=0.
		_walk_turn=0.
		_walk_anchor.clear();_walk_world.clear();_walk_goal.clear();_walk_local.clear()
		for i in 4:
			var at:Vector3=PAW_AT[i]
			if not _pose.is_empty():at=_pose.feet[i]
			_walk_world.append(xf*at)
			_walk_goal.append(xf*Vector3(at.x,PAW_AT[i].y,at.z))
			_walk_anchor.append(xf*Vector3(at.x,PAW_AT[i].y,at.z))
			_walk_local.append(at)
		return

	var shift:=xf.origin-prev.origin
	shift.y=0.
	var yaw_step:=angle_difference(prev.basis.get_euler().y,xf.basis.get_euler().y)
	var travel:=0.
	for foot:Vector3 in PAW_AT:
		var step:=xf*foot-prev*foot
		travel=maxf(travel,Vector2(step.x,step.z).length())
	# A stationary turn consumes stride on the outside of the curve, not a clock.
	# Near-zero measured motion lets the raised paw settle without treadmill steps.
	# A blocked physics body may oscillate by fractions of a millimetre
	# while the collision margin is resolved. Never turn that jitter into a swing.
	var moving:=travel>maxf(.00015,.06*delta)
	var gain:=1.-exp(-14.*delta)
	_walk_weight=lerpf(_walk_weight,smoothstep(.04,.90,travel/delta) if moving else 0.,gain)
	_walk_turn=lerpf(_walk_turn,clampf(yaw_step/delta,-2.5,2.5),gain)
	var old:=_walk_phase
	if moving:_walk_phase=fposmod(_walk_phase+minf(.30,travel/STRIDE_M),1.)
	var inv:=xf.affine_inverse()
	for i in 4:
		var phase:=fposmod(_walk_phase+float(ground_stride.OFFSETS[i]),1.)
		var was:=fposmod(old+float(ground_stride.OFFSETS[i]),1.)
		var rest:Vector3=PAW_AT[i]
		var at:=_walk_world[i]
		if moving:
			# Predict the middle of the next support arc, including yaw and
			# lateral steering. A paw already in support remains world-fixed.
			var ahead:float=((maxf(0.,1.-phase) if phase>ground_stride.STANCE else 0.)+ground_stride.STANCE*.5)*STRIDE_M
			var seconds:=minf(.55,ahead/maxf(.25,travel/delta))
			var next_yaw:=clampf(yaw_step/delta*seconds,-.68,.68)
			var destination:=xf.origin+shift*(seconds/delta)+(Basis(Vector3.UP,next_yaw)*xf.basis)*rest
			if phase<=ground_stride.STANCE:
				if was>ground_stride.STANCE:
					_walk_anchor[i]=_walk_goal[i]
				at=_walk_anchor[i]
			else:
				var u:float=(phase-ground_stride.STANCE)/(1.-ground_stride.STANCE)
				# Commit a swing goal; gently adapt it during a turn. In
				# particular the touchdown uses this goal, never a new extrapolation.
				if was<=ground_stride.STANCE:
					_walk_goal[i]=destination
				else:
					_walk_goal[i]=_walk_goal[i].move_toward(destination,delta*2.7)
				at=_walk_anchor[i].lerp(_walk_goal[i],smoothstep(0.,1.,u))
				at.y=xf.origin.y+rest.y+.22*(16.*u*u*(1.-u)*(1.-u))*_walk_weight
		else:
			at.y=move_toward(at.y,xf.origin.y+rest.y,delta*.9)
		var local:=inv*at
		# Keep paw placement inside the actual two-link reach and on its side.
		# These caps only matter after abrupt reversals/blocked steps.
		local.x=clampf(local.x,rest.x-.34,rest.x+.34)
		local.z=clampf(local.z,rest.z-.68,rest.z+.68)
		local.y=clampf(local.y,rest.y,rest.y+.24)
		_walk_world[i]=xf*local
		_walk_local[i]=local
		if phase<=ground_stride.STANCE:_walk_anchor[i]=_walk_world[i]


static func _mat(rough:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.roughness=rough
	m.vertex_color_use_as_albedo=true;m.vertex_color_is_srgb=false
	return m

static func _joint(parent:Node3D,label:String,at:Vector3)->Node3D:
	var n:=Node3D.new();n.name=label;n.position=at;parent.add_child(n);return n

func _ready()->void:
	_coat=_mat(.88);_coat.albedo_texture=COAT_TEXTURE
	_coat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fur=_mat(.85);_metal=_mat(.48);_metal.metallic=.28
	_eyes=_mat(.37);_eyes.emission_enabled=true
	_rig=_joint(self,"BengalRig",Vector3.ZERO)
	_body=_joint(_rig,"AthleticBody",Vector3.ZERO)
	_head=_joint(_body,"LowHead",_rest_head)
	_make_trunk();_make_head();_make_legs();_make_tail()
	var shadow:=BlobShadow.create(2.22,.55)
	add_child(shadow);shadow.position=Vector3(0,.08,.19)
	# Only the model's special render layer sees these warm rim/key lamps;
	# no light on the playfield or a decorative hazard footprint.
	# Counter-light the dark copper coat from both sides of the stance. These
	# close, local keys cannot brighten the floor, player or amber landing mark.
	for spec in [["HuntressWarmKey",Vector3(-2.2,5.1,-3.3),Color("#f9e3ca"),51.1],["HuntressEdge",Vector3(3.1,3.8,1.8),Color("#c6ae9b"),21.7]]:
		var key:=OmniLight3D.new();key.name=spec[0];key.position=spec[1];key.light_color=spec[2];key.light_energy=spec[3]
		key.omni_range=10.;key.light_cull_mask=FUR_LAYER;key.shadow_enabled=false;add_child(key)
	set_phase_aura(_phase)
	_pose=_neutral();_from=_pose.duplicate(true);_apply(_pose)

## Retain actual geometry for conservative victory-clearance spheres. Tail and
## long body segmented by extent so narrow appendages never become one huge ball.
const NaturalBreedSkin = preload("res://scripts/bosses/natural_breed_skin.gd")

func _retain(parent:Node3D,label:String,art:Sculpt,mat:StandardMaterial3D,divisions:=1)->MeshInstance3D:
	var m:=MeshInstance3D.new();m.name=label;m.mesh=art.bake();m.material_override=mat;m.layers=FUR_LAYER;parent.add_child(m)
	var original_box := m.mesh.get_aabb()
	m.mesh = NaturalBreedSkin.mesh_for("bengal", parent.name, label, m.mesh)
	if mat == _fur: NaturalBreedSkin.apply_coat(mat, m.mesh)
	var seen:Dictionary={}
	for p in art.v:seen[p]=true
	var points:=PackedVector3Array(seen.keys())
	# The support plane is presentation only: use the actual published skin.
	var floor_points:Dictionary={}
	for vertex:Vector3 in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:floor_points[vertex]=true
	_support.append([m,PackedVector3Array(floor_points.keys())])
	var box:=original_box;var axis:=box.size.max_axis_index();var buckets:Array[PackedVector3Array]=[]
	for i in divisions:buckets.append(PackedVector3Array())
	for p in points:
		var bucket:=clampi(int((p[axis]-box.position[axis])/maxf(.001,box.size[axis])*divisions),0,divisions-1)
		buckets[bucket].append(p)
	for vs in buckets:
		if vs.is_empty():continue
		var bounds:=AABB(vs[0],Vector3.ZERO)
		for p in vs:bounds=bounds.expand(p)
		var mid:=bounds.get_center();var r:=0.
		for p in vs:r=maxf(r,mid.distance_to(p))
		_spheres.append([m,mid,r+.007])
	return m

func _make_trunk()->void:
	var body:=Sculpt.new()
	# x=z, y=section centre, z=width, w=depth. Shoulder hump, narrow
	# tucked abdomen, broad swept haunch, sparse short hair (no ruff).
	body.trunk([
		Vector4(-1.78,2.04,.26,.25),Vector4(-1.60,2.00,.40,.37),
		Vector4(-1.32,1.99,.60,.52),Vector4(-1.06,1.99,.73,.68),
		Vector4(-.79,1.96,.79,.69),Vector4(-.42,1.92,.74,.62),
		Vector4(-.05,1.86,.64,.52),Vector4(.32,1.84,.53,.45),
		Vector4(.63,1.87,.60,.49),Vector4(.99,1.88,.75,.60),
		Vector4(1.28,1.87,.77,.61),Vector4(1.55,1.83,.59,.48),
		Vector4(1.83,1.82,.24,.25)],26)
	_retain(_body,"RosetteCoat",body,_coat,4)
	var chest:=Sculpt.new()
	# A low pale, angular throat merging into the actual breastbone.
	chest.sweep([Vector3(0,1.94,-1.79),Vector3(0,1.81,-1.70),Vector3(0,1.59,-1.49),Vector3(0,1.43,-1.19)],
		[.26,.42,.49,.32],[.25,.27,.25,.19],[OCHRE,BONE,OCHRE],10)
	_retain(_body,"PaleThroat",chest,_fur,2)
	# A slim oxidized collar with small split crescent. It neither looks like
	# another boss's tall crown nor masks the shoulder coat/physical tell.
	var regalia:=Sculpt.new();var ring:Array=[];var widths:Array=[];var inks:Array=[]
	for j in 17:
		var a:=TAU*float(j)/16.
		ring.append(Vector3(.43*cos(a),2.02+.43*sin(a),-1.54-.055*sin(a)))
		widths.append(.052);inks.append(BRASS if j%3==0 else DARK)
	regalia.sweep(ring,widths,widths,inks,6,Vector3.BACK)
	var centre:=Vector3(0,1.61,-1.88)
	regalia.facet(centre+Vector3(-.18,0,0),centre+Vector3(.18,0,0),centre+Vector3(0,-.22,.015),centre+Vector3(0,-.035,-.055),BRASS)
	regalia.facet(centre+Vector3(-.09,-.02,-.058),centre+Vector3(.09,-.02,-.058),centre+Vector3(0,-.14,-.058),centre+Vector3(0,-.06,-.075),BLACK)
	_retain(_body,"BlackenedHuntCollar",regalia,_metal)

static func _lens(art:Sculpt,at:Vector3,u:Vector3,up:Vector3,front:Vector3,w:float,h:float,ink:Color,depth:=.032)->void:
	var rim:=[at-u*w,at-u*w*.35+up*h,at+u*w*.45+up*h*.78,at+u*w,at+u*w*.32-up*h*.73,at-u*w*.41-up*h*.78]
	for j in rim.size():art.tri(rim[j],rim[(j+1)%rim.size()],at+front*depth,at-front*.02,ink)

func _make_head()->void:
	var skull:=Sculpt.new();var dark:=Sculpt.new();var eyes:=Sculpt.new()
	# Brow widens into feline cheekbones then narrows toward the blunt nose;
	# short rounded ears and horizontal muzzle keep the stalking silhouette.
	skull.sweep([Vector3(0,.03,.35),Vector3(0,.07,.07),Vector3(0,.06,-.26),Vector3(0,.015,-.52),Vector3(0,-.09,-.73)],
		[.33,.53,.59,.47,.29],[.37,.48,.46,.34,.23],[RUST,HONEY,GOLD,HONEY],14)
	skull.sweep([Vector3(0,-.18,-.34),Vector3(0,-.22,-.57),Vector3(0,-.25,-.80)],
		[.40,.38,.27],[.22,.20,.12],[OCHRE,BONE],10)
	for side:float in [-1.,1.]:
		# Ear rim is a six-corner cupped shape, not a Sphynx spear or lynx tuft.
		var ear:=Vector3(side*.40,.37,-.07)
		var rim:=[ear+Vector3(-side*.19,-.055,-.14),ear+Vector3(side*.22,-.045,.02),ear+Vector3(side*.24,.18,.01),ear+Vector3(side*.11,.31,-.015),ear+Vector3(-side*.10,.29,-.10),ear+Vector3(-side*.19,.14,-.19)]
		var cup:=ear+Vector3(side*.05,.115,-.19);var back:=ear+Vector3(side*.055,.105,.15)
		for j in rim.size():
			var a:Vector3=rim[j];var b:Vector3=rim[(j+1)%rim.size()]
			skull.tri(a,b,cup,back,DARK if j in [2,3,4] else HONEY)
			skull.tri(b,a,back,cup,RUST)
			# Smaller warm recessed inner shape; dark rim remains visible.
			var i0:Vector3=cup.lerp(a,.73)+Vector3(0,0,-.009)
			var i1:Vector3=cup.lerp(b,.73)+Vector3(0,0,-.009)
			skull.tri(i0,i1,cup+Vector3(0,0,-.013),back,EAR)
		var eye:=Vector3(side*.34,.13,-.576)
		var axis:=Vector3(side*.91,.15,.37).normalized();var front:=Vector3(side*.45,.09,-.89).normalized();var up:=Vector3.UP
		_lens(dark,eye,axis,up,front,.249,.116,BLACK)
		_lens(eyes,eye+front*.040,axis,up,front,.191,.079,EYE,.042)
		_lens(dark,eye+front*.088,axis,up,front,.026,.067,BLACK,.012)
		_lens(dark,eye+front*.104+axis*.044+up*.026,axis,up,front,.018,.012,BONE,.006)
		# Dark swept cheek slash and short brow stripe, deliberate feline mask.
		var brow:=eye+Vector3(0,.12,.028)
		dark.facet(brow-axis*.16,brow+axis*.14,brow+axis*.35+Vector3(0,.03,.16),brow+front*.058+up*.03,DARK)
		dark.sweep([Vector3(side*.52,-.003,-.37),Vector3(side*.57,-.06,-.21),Vector3(side*.56,-.11,.02)],[.044,.067,.028],[.023,.024,.016],[BLACK,DARK],5,Vector3.UP)
		dark.sweep([Vector3(side*.47,-.15,-.49),Vector3(side*.54,-.22,-.27),Vector3(side*.49,-.23,-.09)],[.032,.050,.020],[.021,.024,.012],[DARK,BLACK],5,Vector3.UP)
		skull.sweep([Vector3(side*.17,-.14,-.56),Vector3(side*.22,-.15,-.74),Vector3(side*.19,-.17,-.91)],
			[.16,.22,.11],[.13,.14,.08],[OCHRE,BONE],9)
		for j in 3:
			var w:=Vector3(side*(.33+.02*j),-.16-.036*j,-.74)
			dark.sweep([w,w+Vector3(side*.19,.012-.024*j,-.035),w+Vector3(side*(.41-.05*j),.045-.043*j,.019+.04*j)],
				[.011,.010,.003],[.010,.007,.003],[DARK,OCHRE],4,Vector3.UP)
	# Distinct dark tabby M across forehead and the real black nose/split mouth.
	for side:float in [-1.,1.]:
		dark.sweep([Vector3(0,.405,-.36),Vector3(side*.11,.431,-.29),Vector3(side*.24,.435,-.13),Vector3(side*.32,.358,-.035)],
			[.028,.051,.041,.018],[.018,.021,.020,.008],[BLACK,DARK,RUST],5)
	dark.facet(Vector3(-.126,-.08,-.929),Vector3(.126,-.08,-.929),Vector3(0,-.19,-.955),Vector3(0,-.053,-.972),BLACK)
	dark.sweep([Vector3(0,-.18,-.953),Vector3(0,-.238,-.91),Vector3(0,-.265,-.865)],[.015,.013,.005],[.016,.009,.005],[DARK,BLACK],5)
	_retain(_head,"ShortFaceRoundedEars",skull,_fur,2)
	_retain(_head,"BlackTabbyMask",dark,_fur,2)
	_retain(_head,"GreenHunterEyes",eyes,_eyes)

func _make_legs()->void:
	for i in 4:
		var front:=i<2
		var l1:=1.03 if front else 1.10;var l2:=.99 if front else 1.03
		var upper:=Sculpt.new();var lower:=Sculpt.new();var foot:=Sculpt.new()
		# Long tapered upper/lower limbs, muscular hip for the back pair. The
		# contours bridge real moving joints; near-black stripes narrow the calf.
		upper.sweep([Vector3(0,-.13,0),Vector3(0,.06,0),Vector3(0,l1*.32,0),Vector3(0,l1*.65,0),Vector3(0,l1,0),Vector3(0,l1+.10,0)],
			[.28 if front else .32,.36 if front else .43,.32 if front else .37,.25,.18,.15],
			[.30 if front else .40,.39 if front else .45,.32 if front else .38,.26,.19,.16],[HONEY,GOLD,HONEY,RUST,HONEY],10)
		# Leg pigment bridges the design into the rosette trunk. The finer
		# charcoal bands remain materially on the leg through every pose.
		lower.sweep([Vector3(0,-.11,0),Vector3(0,.04,0),Vector3(0,l2*.28,0),Vector3(0,l2*.40,0),Vector3(0,l2*.58,0),Vector3(0,l2*.71,0),Vector3(0,l2,0),Vector3(0,l2+.06,0)],
			[.17,.23,.19,.17,.155,.145,.12,.105],[.18,.25,.19,.17,.16,.15,.14,.12],[HONEY,GOLD,DARK,HONEY,DARK,OCHRE,DARK],10)
		var name_v: String=["ForeLeft","ForeRight","HindLeft","HindRight"][i]
		var pivot:=_joint(_rig,name_v,Vector3.ZERO)
		var a:=_retain(pivot,"UpperMuscle",upper,_fur,2)
		var b:=_retain(pivot,"LongCalf",lower,_fur,2)
		var pad:=_joint(pivot,"PawJoint",Vector3.ZERO)
		foot.sweep([Vector3(0,0,.13),Vector3(0,.005,-.05),Vector3(0,0,-.26),Vector3(0,-.005,-.43)],
			[.13,.24,.27,.16],[.11,.16,.155,.09],[DARK,RUST,OCHRE],11)
		for j in 3:
			var toe:=Vector3((j-1)*.14,-.005,-.34-absf(j-1)*-.02)
			foot.sweep([toe+Vector3(0,0,.07),toe,toe+Vector3(0,-.015,-.12)],[.088,.095,.065],[.085,.095,.055],[OCHRE,BONE],6)
			var at:=toe+Vector3(0,-.008,-.11)
			foot.facet(at+Vector3(-.025,.024,0),at+Vector3(.025,.024,0),at+Vector3(0,-.062,-.073),at+Vector3(0,.024,-.042),BLACK)
		_retain(pad,"NarrowSplitPaw",foot,_fur)
		if i==1:_paw=_joint(pad,"PawTip",Vector3(0,-.045,-.47))
		_legs.append({"upper":a,"lower":b,"pad":pad,"l1":l1,"l2":l2,"hip":HIP_AT[i],"front":front})

func _make_tail()->void:
	# Long narrow low tail, ringed with in-pigment charcoal bands. Nested
	# segments share their exact endpoint including in extended leap poses.
	var points:=[Vector3(0,1.83,1.54),Vector3(.07,1.85,2.07),Vector3(.16,1.78,2.64),Vector3(.33,1.65,3.19),Vector3(.65,1.56,3.70),Vector3(.94,1.74,4.15),Vector3(.99,2.02,4.44)]
	var radius:=[.19,.175,.157,.141,.122,.102,.056]
	var parent:=_body
	for i in points.size()-1:
		var start:Vector3=points[i];var end:Vector3=points[i+1]
		var base:Vector3=start if i==0 else start-Vector3(points[i-1])
		var pivot:=_joint(parent,"RingTail%d"%i,base);_tail.append(pivot);parent=pivot
		var art:=Sculpt.new();var vec:=end-start;var r0:float=radius[i];var r1:float=radius[i+1]
		art.sweep([Vector3.ZERO,vec*.23,vec*.47,vec*.73,vec],
			[r0,lerpf(r0,r1,.23),lerpf(r0,r1,.47),lerpf(r0,r1,.73),r1],
			[r0,lerpf(r0,r1,.23),lerpf(r0,r1,.47),lerpf(r0,r1,.73),r1],
			[BLACK,HONEY,GOLD,BLACK if i<5 else DARK],10)
		_retain(pivot,"RingedWhip",art,_fur)

func _neutral()->Dictionary:
	return {"lower":0.,"pitch":0.,"roll":0.,"head":0.,"head_y":0.,"neck_z":0.,"tail_yaw":0.,"tail_pitch":0.,"feet":PAW_AT.duplicate()}

func _pose_for(state:String,u:float)->Dictionary:
	var p:=_neutral();var feet:Array=p.feet
	match state:
		STATE_IDLE:
			p.lower=.018*sin(_age*2.35);p.head=.022*sin(_age*2.1);p.tail_yaw=.055*sin(_age*1.9)
		STATE_CHASE:
			p.lower=.035*absf(sin(_age*TAU/STRIDE_S));p.head=-.055;p.neck_z=-.05;p.tail_yaw=.13*sin(_age*TAU/STRIDE_S)
			for i in 4:
				var phase:=_age*TAU/STRIDE_S+(0. if i in [0,3] else PI)
				feet[i]+=Vector3(0,.20*maxf(0.,sin(phase)),.28*cos(phase))
			if _measured_stride:
				var settle := ground_stride.weight
				p.lower = -.04 * settle
				p.pitch = -.018 * settle
				p.tail_yaw = .10 * sin(ground_stride.phase * TAU) * settle
				for i in 4:
					var contact := ground_stride.paw(i, STRIDE_M, .23)
					feet[i] = PAW_AT[i] + Vector3(0,contact.y,contact.x)
		STATE_WINDUP:
			var q:=smoothstep(0.,1.,u)
			p.lower=-.37*q;p.pitch=-.10*q;p.head=-.16*q;p.neck_z=-.12*q;p.tail_pitch=.20*q;p.tail_yaw=-.08*q
			for i in 4:feet[i]+=Vector3(0,0,(.21 if i<2 else -.19)*q)
		STATE_RELEASE:
			# Stretch reaches its largest, clear separate silhouette mid-flight.
			# Any real air height/forward travel belongs only to the caller.
			var reach:=smoothstep(0.,.39,u)*(1.-.44*smoothstep(.72,1.,u))
			p.lower=.08*reach-.17*smoothstep(.78,1.,u);p.pitch=.12*reach;p.head=-.11*reach;p.neck_z=-.22*reach;p.tail_pitch=-.15*reach;p.tail_yaw=.025
			for i in 4:
				var fore:=i<2
				feet[i]+=Vector3((-.075 if i%2==0 else .075)*reach,(.50 if fore else .35)*reach,(-.88 if fore else .92)*reach)
		STATE_RECOVERY:
			# Readable asymmetric landed crouch: leading right paw and lowered
			# front shoulder settle, then release back to a normal stance.
			var q:=1.-smoothstep(0.,1.,u)
			p.lower=-.27*q;p.pitch=-.095*q;p.head=-.14*q;p.neck_z=-.11*q;p.tail_pitch=.10*q;p.tail_yaw=.15*q
			feet[0]+=Vector3(-.09,0,-.12)*q;feet[1]+=Vector3(.08,0,-.44)*q
			feet[2]+=Vector3(-.04,0,.20)*q;feet[3]+=Vector3(.04,0,.07)*q
		STATE_HIT:
			var q:=1.-smoothstep(0.,1.,u);p.lower=-.08*q;p.head=.10*q;p.tail_yaw=.09*q
		STATE_DEFEAT:
			# Actual relaxed feline sternal rest: rear haunches sit first,
			# the elbows accept load, then the breastbone and chin settle.
			# Match resting cat anatomy, not a simultaneous four-leg squat.
			var pelvis := smootherstep01((u - .065) / .60)
			var chest := smootherstep01((u - .22) / .63)
			var settle := smootherstep01((u - .43) / .55)
			p.lower = -.63 * pelvis - .55 * chest
			p.pitch = .25 * (pelvis - chest) - .018 * settle
			p.head = -.15 * chest - .14 * settle
			p.head_y = -.34 * settle
			p.neck_z = -.08 * chest - .055 * settle
			p.tail_yaw = -.33 * smootherstep01((u-.15)/.82)
			p.tail_pitch = .10 * smootherstep01((u-.19)/.78)
			# Hind paws take two small soft placements under the haunches.
			# Fore limbs are folded towards the sternum; asymmetric fore
			# pads (one slightly further forward) prevent a robotic crouch.
			for i in 4:
				var entry:Vector3 = _from.feet[i]
				var start:float = [.15,.23,.015,.07][i]
				var place:=smootherstep01((u-start)/(.41 if i<2 else .32))
				var target:Vector3 = [Vector3(-.44,.156,-1.03),Vector3(.44,.156,-1.19),Vector3(-.51,.156,1.10),Vector3(.51,.156,1.15)][i]
				feet[i]=entry.lerp(target,place)
				feet[i].y+=(.11 if i<2 else .082)*sin(PI*place)
	if _walk_ready:
		var wave:=_walk_phase*TAU
		# Low, weighted shoulders and counterbalancing head/tail, not a vertical bounce.
		p.lower = lerpf(float(p.lower),(-.08+.025*cos(2.*wave)),_walk_weight)
		p.pitch = lerpf(float(p.pitch),-.025+.025*sin(2.*wave),_walk_weight)
		p.roll = .028*sin(wave)*_walk_weight
		p.head_y = -.04*_walk_weight
		p.head = lerpf(float(p.head),-.045-.018*sin(2.*wave),_walk_weight)
		p.tail_yaw = lerpf(float(p.tail_yaw),.10*sin(wave-.75)-.065*_walk_turn,_walk_weight)
		feet = _walk_local.duplicate()
	p.feet=feet;return p

static func smootherstep01(value:float)->float:
	var a:=clampf(value,0.,1.)
	return a*a*a*(a*(a*6.-15.)+10.)

func _blend_pose(a:Dictionary,b:Dictionary,k:float)->Dictionary:
	var p:=_neutral()
	for key in ["lower","pitch","roll","head","head_y","neck_z","tail_yaw","tail_pitch"]:p[key]=lerpf(float(a[key]),float(b[key]),k)
	for i in 4:p.feet[i]=(a.feet[i] as Vector3).lerp(b.feet[i],k)
	return p

func _segment(m:Node3D,a:Vector3,b:Vector3,length:float)->void:
	var axis:=b-a;m.position=a
	m.quaternion=Quaternion(Vector3.UP,axis.normalized())
	m.scale=Vector3(1.,axis.length()/length,1.)

func _solve_leg(entry:Dictionary,wanted:Vector3)->void:
	var hip:Vector3=_body.transform*Vector3(entry.hip)
	var along:=wanted-hip;var dir:=along.normalized();var l1:float=entry.l1;var l2:float=entry.l2
	var d:=clampf(along.length(),absf(l1-l2)+.008,l1+l2-.008)
	var ankle:=hip+dir*d
	var bend:=Vector3(0,0,1. if entry.front else -1.).slide(dir).normalized()
	if bend.length_squared()<.5:bend=Vector3.RIGHT.slide(dir).normalized()
	var q:float=(l1*l1-l2*l2+d*d)/(2.*d)
	var radius := sqrt(maxf(0.,l1*l1-q*q))
	var centre := hip + q * dir
	if _state == STATE_DEFEAT and radius > .001 and centre.y + bend.y * radius < .29:
		var up := Vector3.UP.slide(dir)
		var umag := up.length()
		if umag > .001:
			up /= umag
			var across := dir.cross(up)
			if across.x * hip.x < 0.: across = -across
			var k := clampf((.29-centre.y)/(radius*umag),-1.,1.)
			bend = k * up + sqrt(maxf(0.,1.-k*k)) * across
	var knee:=centre+bend*radius
	_segment(entry.upper,hip,knee,l1);_segment(entry.lower,knee,ankle,l2)
	(entry.pad as Node3D).position=ankle

func _apply(p:Dictionary)->void:
	_body.position.y=float(p.lower);_body.rotation.x=float(p.pitch);_body.rotation.z=float(p.roll)
	_head.position=_rest_head+Vector3(0,float(p.head_y),float(p.neck_z));_head.rotation.x=float(p.head)
	for i in 4:
		_solve_leg(_legs[i],p.feet[i])
		if _state==STATE_DEFEAT:
			var a:=smootherstep01((_age/_duration-.20)/.60)
			(_legs[i].pad as Node3D).rotation.y=(.12 if i%2 else -.12)*a
	for i in _tail.size():
		_tail[i].rotation.y=float(p.tail_yaw)*(1.-.105*i)
		_tail[i].rotation.x=float(p.tail_pitch)*(1.-.13*i)

func play_state(state:String,duration_ms:float=0.)->void:
	if _state==STATE_DEFEAT:return
	if state not in [STATE_IDLE,STATE_CHASE,STATE_WINDUP,STATE_RELEASE,STATE_RECOVERY,STATE_HIT,STATE_DEFEAT]:return
	if state==_state:return # repeated frame notices cannot reset a committed pose
	_from=_pose.duplicate(true);_state=state;_age=0.
	_duration=maxf(.025,duration_ms*.001) if duration_ms>0. else (1.0 if state==STATE_DEFEAT else .75)
	if state==STATE_HIT:flash_hit()

## Only the director's friendly presentation wrapper may thaw the same
## defeated instance. The combat-facing play_state guard remains terminal.
func begin_freed_visual()->void:
	if _state!=STATE_DEFEAT or get_parent()==null or not get_parent().has_meta("freed_guardian"):return
	_state=STATE_IDLE;_age=0.;_duration=.75;_flash=0.;_fall_floor=0.
	_rig.transform=Transform3D.IDENTITY
	_checked_walking_body=false;_walking_body=null
	_measured_stride=false;_walk_ready=false;_walk_weight=0.;_walk_phase=0.;_walk_turn=0.
	_walk_anchor.clear();_walk_world.clear();_walk_goal.clear();_walk_local.clear()
	for leg:Dictionary in _legs:(leg.pad as Node3D).rotation=Vector3.ZERO
	_pose=_neutral();_from=_pose.duplicate(true);_apply(_pose)
	for mat in [_coat,_fur]:
		mat.emission_enabled=false
		mat.emission_energy_multiplier=0.

func current_state()->String:return _state
func set_facing(yaw:float,delta:float)->void:
	if _state!=STATE_DEFEAT:rotation.y=lerp_angle(rotation.y,yaw,1.-exp(-10.*maxf(0.,delta)))
func set_phase_aura(colour:Color)->void:
	_phase=colour
	if _eyes!=null:
		_eyes.emission=EYE.lerp(colour,.20);_eyes.emission_energy_multiplier=.085
func flash_hit()->void:
	if _state!=STATE_DEFEAT:_flash=maxf(.04,Balance.BOSS_HIT_REACTION_MS*.001)
func paw_tip_position()->Vector3:return _paw.global_position if is_instance_valid(_paw) else global_position

func body_points()->Array[Vector4]:
	var out:Array[Vector4]=[]
	for part in _spheres:
		var skin:Node3D=part[0];var centre:Vector3=skin.to_global(part[1]);var s:Vector3=skin.global_transform.basis.get_scale().abs()
		out.append(Vector4(centre.x,centre.y,centre.z,float(part[2])*maxf(s.x,maxf(s.y,s.z))))
	return out

func _actual_contact(part:int=0)->float:
	var low:=INF;var inv:=global_transform.affine_inverse()
	for item in _support:
		var mesh:Node3D=item[0]
		var is_tail:=_tail[0].is_ancestor_of(mesh)
		if (part==1 and is_tail) or (part==2 and not is_tail):continue
		var tr:Transform3D=inv*mesh.global_transform
		var row:=Vector3(tr.basis.x.y,tr.basis.y.y,tr.basis.z.y)
		for p:Vector3 in item[1]:low=minf(low,row.dot(p)+tr.origin.y)
	return low

func _ground_fall()->void:
	# A relaxed tail following the hip must not lever the cat off its paws.
	# Clamp only the brush joint to the actual body contact plane.
	_rig.position.y=0.
	var contact:=_actual_contact(1);var tail_floor:=_actual_contact(2)
	if tail_floor<contact+.006:
		var begin:=_tail[0].rotation.x
		var lo:=begin-.48;var hi:=begin
		_tail[0].rotation.x=lo
		if _actual_contact(2)>=contact+.006:
			for k in 10:
				var mid:=.5*(lo+hi);_tail[0].rotation.x=mid
				if _actual_contact(2)>=contact+.006:lo=mid
				else:hi=mid
		_tail[0].rotation.x=lo
	_fall_floor=-minf(contact,_actual_contact(2))*smootherstep01(_age/.16)
	_fall_tail_pitch=_tail[0].rotation.x
	_rig.position.y=_fall_floor

func _process(delta:float)->void:
	delta=maxf(0.,delta);_age+=delta
	_measured_stride = sample_ground_stride(_state == STATE_CHASE, delta, STRIDE_M)
	_step_ground_walk(delta)
	var u:=clampf(_age/_duration,0.,1.)
	var wanted:=_pose_for(_state,u)
	var blend:=smoothstep(0.,.21,u) if _state not in [STATE_CHASE,STATE_IDLE] else clampf(_age/.16,0.,1.)
	_pose=_blend_pose(_from,wanted,blend);_apply(_pose)
	if _state==STATE_DEFEAT:
		_rig.rotation.z=0.
		if _age-delta<_duration:_ground_fall()
		else:
			_rig.position.y=_fall_floor
			_tail[0].rotation.x=_fall_tail_pitch
	if _flash>0.:
		_flash=maxf(0.,_flash-delta)
		for mat in [_coat,_fur]:
			mat.emission_enabled=_flash>0.;mat.emission=Color("#d8c4a4")
			mat.emission_energy_multiplier=.42*_flash/maxf(.04,Balance.BOSS_HIT_REACTION_MS*.001)*Accessibility.flash_gain()
