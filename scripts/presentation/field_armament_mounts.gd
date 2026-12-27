extends Node3D
## Scene-local display of three acquired instruments. Nothing here participates
## in attack selection, damage, clocks, input or RNG. One large secondary prop
## uses the free hand OR a body-fixed mount; the Vow Bell is a belt charm.
const Models := preload("res://scripts/presentation/field_armament_models.gd")
const Grip := preload("res://scripts/presentation/cultist_weapon_grip.gd")
const SICKLE := &"lunar_sickle"
const CENSER := &"pilgrim_censer"
const BELL := &"bell_of_the_vow"
const IDS := [SICKLE,CENSER,BELL]
const NAMES := {SICKLE:"MountedLunarSickle",CENSER:"MountedPilgrimCenser",BELL:"MountedVowBell"}
enum Mode { HIDDEN, HELD, STOWED }
var loadout: Node
var props: Dictionary = {}
var modes: Dictionary = {}
var glove: MeshInstance3D
var strap: MeshInstance3D
var held_id := &""
var mount_anchor := Vector3.INF
var bell_anchor := Vector3.INF

func bind(source: Node) -> void:
	loadout = source

func prop(id: StringName) -> MeshInstance3D:
	return props.get(id)

func mode(id: StringName) -> Mode:
	return modes.get(id,Mode.HIDDEN)

func _owned(id: StringName) -> bool:
	var armament: Node = loadout.weapon(id)
	return is_instance_valid(armament) and not armament.is_queued_for_deletion() and armament.level>0

func _ensure(id: StringName) -> MeshInstance3D:
	if props.has(id): return props[id]
	var n:=MeshInstance3D.new()
	n.name=NAMES[id]
	n.mesh=Models.get_mesh(id)
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level=true
	n.hide()
	add_child(n)
	props[id]=n
	modes[id]=Mode.HIDDEN
	return n

func _ensure_glove() -> void:
	if is_instance_valid(glove): return
	glove=Grip.left()
	glove.name="AuxiliaryLeftHand"
	glove.top_level=true
	glove.hide()
	add_child(glove)

func _ensure_strap() -> void:
	if is_instance_valid(strap):return
	strap=MeshInstance3D.new()
	strap.name="BeltMountStrap"
	var strip:=BoxMesh.new()
	strip.size=Vector3(.048,1.0,.030)
	strip.material=Resources.material(Color("8a694d"),.88)
	strap.mesh=strip
	strap.top_level=true
	strap.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strap.hide()
	add_child(strap)

func _connect_strap(anchor:Vector3,grip:Vector3,front:Vector3) -> void:
	# One retained strap joins the old leather belt to whichever instrument
	# is stowed. This also supports the original staff when an auxiliary is
	# occupying the hand, instead of leaving a long shaft floating off the back.
	var belong:=anchor-grip
	if not anchor.is_finite() or not grip.is_finite() or belong.length_squared()<.0001:
		if is_instance_valid(strap):strap.hide()
		mount_anchor=Vector3.INF
		return
	_ensure_strap()
	var y:=belong.normalized()
	var z:=front.slide(y).normalized()
	if z.length_squared()<.001:z=Vector3.UP.slide(y).normalized()
	strap.global_transform=Transform3D(Basis(y.cross(z).normalized(),y*belong.length(),z),(anchor+grip)*.5)
	strap.show()
	mount_anchor=anchor

func support_staff(sk:Skeleton3D,grip:Vector3,front:Vector3) -> void:
	if held_id==&"" or not is_instance_valid(sk) or not sk.is_inside_tree():return
	var hi:=sk.find_bone("hips")
	if hi<0:return
	var hips:=sk.global_transform*sk.get_bone_global_pose(hi)
	_connect_strap(hips*Vector3(-.154,.145,-.138),grip,front)

func hide_all() -> void:
	held_id=&""
	mount_anchor=Vector3.INF
	bell_anchor=Vector3.INF
	for id in props:
		props[id].hide()
		modes[id]=Mode.HIDDEN
	if is_instance_valid(glove):glove.hide()
	if is_instance_valid(strap):strap.hide()

func clear_run() -> void:
	hide_all()
	for n in props.values():n.queue_free()
	props.clear();modes.clear()
	if is_instance_valid(glove):glove.queue_free()
	if is_instance_valid(strap):strap.queue_free()
	glove=null;strap=null

func _frame(front: Vector3, up: Vector3=Vector3.UP) -> Basis:
	var y:=up.normalized()
	var z:=front.slide(y).normalized()
	return Basis(y.cross(z).normalized(),y,z)

func _safe(n: MeshInstance3D, at: Transform3D, centre: Vector3) -> bool:
	# A conservative bound keeps ornament vertices above the floor and away
	# from registered solid scenery/gates. Hide rather than invent a socket
	# if an arm pose or narrow passage cannot fit that secondary prop.
	if not at.is_finite():return false
	var gap:=0.0
	for corner in 8:
		var point:=at*n.mesh.get_aabb().get_endpoint(corner)
		if point.y<centre.y+.025:return false
		gap=maxf(gap,Vector2(point.x-centre.x,point.z-centre.z).length())
	return World.is_free(centre,gap+.015)

func _put(n:MeshInstance3D,id:StringName,at:Transform3D,state:Mode) -> void:
	n.global_transform=at
	n.show()
	modes[id]=state

## Called from the rig's own final-pose callback, including on actual pickup,
## throw, cast, death and mode transition. Returns whether the left hand is
## genuinely occupied by a secondary model, so the staff can be stowed.
func refresh(sk:Skeleton3D,wrist:Vector3,outward:Vector3,front:Vector3,walking:bool,dashing:bool,casting:bool,blocked:bool) -> bool:
	if blocked or not is_inside_tree() or not is_instance_valid(loadout) \
			or not loadout.new_armaments_armed(true) or not is_instance_valid(sk) or not sk.is_inside_tree() \
			or not wrist.is_finite():
		hide_all()
		return false
	# Refresh the retained transforms without toggling every visible mesh off
	# and on at each animation/physics callback. Retire only unused mounts.
	held_id=&""
	mount_anchor=Vector3.INF;bell_anchor=Vector3.INF
	for id in props:modes[id]=Mode.HIDDEN
	var lunar:Node=loadout.weapon(SICKLE)
	var crescent:bool=_owned(SICKLE) and not bool(lunar.active)
	var incense:=_owned(CENSER)
	var chosen:=&""
	var held:=false
	# The accepted ritual cast always gets its original magic staff. No sickle
	# is drawn on the cultist while the same blade really travels the world.
	if not casting and not dashing:
		if incense and walking:chosen=CENSER;held=true
		elif crescent:chosen=SICKLE;held=true
	if chosen==&"":
		if crescent:chosen=SICKLE
		elif incense:chosen=CENSER
	var player:Node3D=loadout.player
	var centre:=player.global_position
	var hi:=sk.find_bone("hips")
	if hi<0:
		hide_all()
		return false
	var hips:=sk.global_transform*sk.get_bone_global_pose(hi)
	if chosen!=&"":
		var mesh:=_ensure(chosen)
		if held:
			# The same glove's palm holds either matching-diameter handle; the
			# censer cage hangs upright, the crescent leans away from the robe.
			var frame:=_frame(front,Vector3.UP+outward*.32 if chosen==SICKLE else Vector3.UP)
			var at:=Transform3D(frame,wrist-frame*Grip.LEFT_WRIST)
			var side_gap:float=(at.origin-centre).dot(outward)
			if side_gap>(.33 if chosen==SICKLE else .37) and _safe(mesh,at,centre):
				_put(mesh,chosen,at,Mode.HELD)
				_ensure_glove();glove.global_transform=at;glove.show()
				held_id=chosen
			else:held=false
		if not held:
			# Real belt ellipse (x=.214, depth=.195, y=.445 in the GLB) on
			# the rear-left, away from the scarf's right shoulder and lantern.
			var anchor:=hips*Vector3(-.154,.145,-.138)
			var away:Vector3=(outward-front).normalized()
			var grip:=anchor+away*(.10 if chosen==SICKLE else .19)+Vector3.UP*.012
			var frame:=_frame(front,Vector3.UP+outward*.23-front*.15 if chosen==SICKLE else Vector3.UP)
			var at:=Transform3D(frame,grip)
			if _safe(mesh,at,centre):
				_put(mesh,chosen,at,Mode.STOWED)
				_connect_strap(anchor,grip,front)
	if _owned(BELL):
		# A small front-right belt instrument, opposite the original tiny
		# lantern and rear stow slot. Its integrated bronze hook touches belt.
		var bell:=_ensure(BELL)
		var anchor:=hips*Vector3(.154,.145,.138)
		var radial:=(-outward+front).normalized()
		var at:=Transform3D(_frame(radial),anchor)
		if _safe(bell,at,centre):
			_put(bell,BELL,at,Mode.STOWED)
			bell_anchor=anchor
	for id in props:
		if modes[id]==Mode.HIDDEN:props[id].hide()
	if is_instance_valid(glove) and held_id==&"":glove.hide()
	if is_instance_valid(strap) and not mount_anchor.is_finite() and held_id==&"":strap.hide()
	return held_id!=&""
