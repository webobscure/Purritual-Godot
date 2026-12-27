extends Node3D
## Scene-local, world-fixed footprints left by a Marsh Lantern. A cast reserves
## one fully visible circle before Enemy starts its standard wind-up. Nothing
## hurts during that warning or after the crossed hatching disappears.
const Layers := preload("res://scripts/presentation/threat_layers.gd")
const RADIUS := 1.10
const ESCAPE_RADIUS := 2.65
const MIN_SPACING := 4.9
const GLOBAL_CAP := 6
const OWNER_CAP := 2
const WARNING_S := 1.35
const ACTIVE_S := 4.2
const FADE_S := .85
const HIT_S := 1.15
const ATTACK := &"marsh_island"
const OWNER_KIND := &"marsh_lantern"
const TEETH := 12
const HEIGHT := .14 # above Arena's flat raised patches (.045m), not at head height

var _sites: Array[Dictionary] = []
var _run := -1
var _hunt := false
var hits := 0
var released := 0

func _ready() -> void:
	add_to_group("marsh_islands")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_run = RunState.run_number
	var flow := get_parent().get_node_or_null("LevelFlow")
	_hunt = is_instance_valid(flow) and flow.state_name()=="HUNT"
	Events.level_state_changed.connect(_phase_changed)
	Events.player_died.connect(_close)
	RunState.run_started.connect(_close)

func _phase_changed(state: String) -> void:
	_hunt = state=="HUNT" and RunState.run_number==_run
	if not _hunt: clear()

func _close() -> void:
	_hunt=false
	clear()

func count() -> int: return _sites.size()

## Read-only diagnostics; not a second gameplay simulation.
func snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in _sites:
		out.append({"at":s.at,"radius":RADIUS,"phase":s.phase,"age":s.age,"remaining":s.remaining,
			"owner_serial":s.serial,"view":s.view})
	return out

func _owner_alive(owner: Node3D) -> bool:
	return is_instance_valid(owner) and owner.is_inside_tree() and not owner.is_queued_for_deletion() \
		and owner.is_in_group("enemies") and owner.active and not owner.is_dead() and not owner.is_leaving() \
		and owner.definition.id==OWNER_KIND

func _usable(at: Vector3) -> bool:
	# Leave a complete player-width annulus round each island. Even a narrow
	# corridor, close crypt, closed gate or world boundary rejects a cast.
	return at.is_finite() and Vector2(at.x,at.z).length() >= Balance.pit_radius()+ESCAPE_RADIUS+1.5 \
		and World.is_inside(at,ESCAPE_RADIUS) and World.is_free(at,ESCAPE_RADIUS)

func can_reserve(owner: Node3D, at: Vector3) -> bool:
	if not _hunt or _run!=RunState.run_number or RunState.mode_name()!="RUN" or get_tree().paused \
		or not _owner_alive(owner) or _sites.size()>=GLOBAL_CAP or not _usable(at): return false
	var own := 0
	var p := Vector2(at.x,at.z)
	for s in _sites:
		if Vector2(s.at.x,s.at.z).distance_squared_to(p)<MIN_SPACING*MIN_SPACING: return false
		if s.owner.get_ref()==owner:
			own+=1
			if s.phase==&"warning": return false
	return own<OWNER_CAP

func reserve(owner: Node3D) -> bool:
	var at := Vector3(owner.global_position.x,0,owner.global_position.z)
	if not can_reserve(owner,at) or not owner.pressure_allows(&"marsh_lantern",at): return false
	var view := _build_view(at)
	var s := {"owner":weakref(owner),"serial":owner.serial,"at":at,"phase":&"warning",
		"age":0.0,"remaining":WARNING_S,"hit_left":0.0,"view":view}
	_sites.append(s)
	var departing := clear_owner.bind(owner)
	if not owner.tree_exiting.is_connected(departing):
		owner.tree_exiting.connect(departing,CONNECT_ONE_SHOT)
	_render(s)
	return true

## Presentation-only check: has the already reserved owner's real warning
## view survived this tick? No reserve/revalidation/damage happens here.
func warning_visible(owner: Node3D) -> bool:
	for s in _sites:
		if s.owner.get_ref()==owner and s.phase==&"warning" and is_instance_valid(s.view):
			var mark: Node3D = s.view.get_node_or_null("Warning")
			if is_instance_valid(mark) and mark.is_visible_in_tree():return true
	return false

## Called only by the end of the genuine committed wind-up. Do not silently
## relocate the island after a hit, dodge or knockback; its announced position
## is locked at the start. Revalidate physical clearance at release.
func activate(owner: Node3D) -> bool:
	for s in _sites.duplicate():
		if s.owner.get_ref()!=owner or s.phase!=&"warning": continue
		if not _hunt or not _owner_alive(owner) or owner.is_stunned() or _run!=RunState.run_number or not _usable(s.at):
			_remove(s)
			return false
		s.phase=&"active"
		s.age=0.0
		s.remaining=ACTIVE_S
		released+=1
		_render(s)
		return true
	return false

func cancel_warning(owner: Node3D) -> void:
	for s in _sites.duplicate():
		if s.owner.get_ref()==owner and s.phase==&"warning": _remove(s)

func clear_owner(owner: Node3D) -> void:
	for s in _sites.duplicate():
		if s.owner.get_ref()==owner: _remove(s)

func clear() -> void:
	for s in _sites.duplicate(): _remove(s)

func _remove(s: Dictionary) -> void:
	_sites.erase(s)
	if is_instance_valid(s.view):
		s.view.hide()
		s.view.remove_from_group("marsh_island")
		s.view.queue_free()

func _physics_process(delta: float) -> void:
	if not _hunt or _run!=RunState.run_number:
		clear()
		return
	if get_tree().paused: return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var ph: Health = player.get_node_or_null("Health") if is_instance_valid(player) else null
	# A lethal hit can synchronously close the hunt and clear this array.
	for s in _sites.duplicate():
		if not _hunt: break
		var owner: Node3D = s.owner.get_ref()
		if not _owner_alive(owner) or not _usable(s.at):
			_remove(s)
			continue
		if s.phase==&"warning":
			if owner.windup_kind()!=OWNER_KIND or owner.is_stunned():
				_remove(s)
				continue
			s.age=owner.windup_progress()*WARNING_S
			s.remaining=maxf(0.0,WARNING_S-s.age)
		elif s.phase==&"active":
			s.age+=delta
			s.remaining=maxf(0.0,ACTIVE_S-s.age)
			s.hit_left=maxf(0.0,s.hit_left-delta)
			if s.remaining<=0.0:
				s.phase=&"fade"
				s.age=0.0
				s.remaining=FADE_S
			elif is_instance_valid(ph) and ph.is_alive() and s.hit_left<=0.0:
				# The boundary shows where the player's centre must step: no
				# invisible extension outside the drawn outer edge.
				var flat := Vector2(player.global_position.x-s.at.x,player.global_position.z-s.at.z)
				if flat.length_squared()<=RADIUS*RADIUS and World.segment_clear(s.at,player.global_position,.05):
					s.hit_left=HIT_S
					if ph.apply_described_damage(owner.definition.damage,owner,OWNER_KIND,ATTACK,_run):
						hits+=1
		else:
			s.age+=delta
			s.remaining=maxf(0.0,FADE_S-s.age)
			if s.remaining<=0.0:
				_remove(s)
				continue
		if _hunt and is_instance_valid(s.view) and not s.view.is_queued_for_deletion():
			_render(s)

# --- world-fixed shapes, all local to one small ground-plane mesh set ---
## Hollow interrupted ring + filling inward ticks = warning. Solid rim with
## diagonal bars + draining ticks = damage. Broken dark remnant without bars
## or timer = harmless fade. Colour is supplementary, never the only signal.
## No flashes, particles, flickering material or per-source light.
static var _dashed: ArrayMesh
static var _solid: ArrayMesh
static var _dashed_back: ArrayMesh
static var _solid_back: ArrayMesh

static func _ring(duty: float, thickness := .105) -> ArrayMesh:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in 48:
		var a := TAU*float(i)/48
		var b := TAU*(float(i)+duty)/48
		var j := verts.size()
		for q in [Vector2.from_angle(a)*RADIUS,Vector2.from_angle(a)*(RADIUS-thickness),
			Vector2.from_angle(b)*RADIUS,Vector2.from_angle(b)*(RADIUS-thickness)]:
			verts.append(Vector3(q.x,0,q.y))
		idx.append_array(PackedInt32Array([j,j+1,j+2,j+2,j+1,j+3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_INDEX]=idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return m

static func _ink(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.albedo_color=c
	return m

func _part(parent: Node3D, part_name: String, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name=part_name
	mi.mesh=mesh
	mi.material_override=mat
	mi.position=at
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _build_view(at: Vector3) -> Node3D:
	if _dashed==null:
		_dashed=_ring(.52)
		_solid=_ring(1.0)
		_dashed_back=_ring(.52,.245)
		_solid_back=_ring(1.0,.245)
	var view := Node3D.new()
	view.name="MarshIsland"
	add_child(view)
	view.global_position=at+Vector3.UP*HEIGHT
	view.add_to_group("marsh_island")
	# The dark insets lie inside the exact original outer radius and share
	# the dashed warning / continuous live topology. Depth is still tested.
	_part(view,"WarningBacking",_dashed_back,_ink(Layers.MARSH_INSET),Vector3.DOWN*.006)
	_part(view,"LiveBacking",_solid_back,_ink(Layers.MARSH_INSET),Vector3.DOWN*.006)
	_part(view,"Warning",_dashed,_ink(Layers.MARSH_WARNING),Vector3.ZERO)
	_part(view,"LiveBoundary",_solid,_ink(Layers.MARSH_LIVE),Vector3.ZERO)
	_part(view,"Remnant",_dashed,_ink(Layers.MARSH_REMNANT),Vector3.ZERO)
	var centre := _part(view,"CinderBed",Resources.cylinder(RADIUS-.08,RADIUS-.08,.018,32),_ink(Layers.MARSH_BED),Vector3.DOWN*.020)
	var bars := Node3D.new()
	bars.name="LiveHatching"
	view.add_child(bars)
	for i in [-1,0,1]:
		var bar := _part(bars,"Slash%d" % (i+1),Resources.box(Vector3(.10,.016,1.15 if i==0 else .78)),_ink(Layers.MARSH_HATCH),Vector3(i*.36,.015,0))
		bar.rotation.y=.55
	var ticks := MultiMesh.new()
	ticks.transform_format=MultiMesh.TRANSFORM_3D
	ticks.mesh=Resources.box(Vector3(.08,.018,.16))
	ticks.instance_count=TEETH
	for i in TEETH:
		var a := TAU*float(i)/TEETH
		ticks.set_instance_transform(i,Transform3D(Basis(Vector3.UP,-a+PI*.5),Vector3(cos(a)*.80,.018,sin(a)*.80)))
	var gauge := MultiMeshInstance3D.new()
	gauge.name="ClockTeeth"
	gauge.multimesh=ticks
	gauge.material_override=_ink(Layers.MARSH_HATCH)
	gauge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(gauge)
	centre.hide()
	return view

func _render(s: Dictionary) -> void:
	var view: Node3D=s.view
	var warning: bool=s.phase==&"warning"
	var live: bool=s.phase==&"active"
	view.get_node("Warning").visible=warning
	view.get_node("WarningBacking").visible=warning
	view.get_node("LiveBoundary").visible=live
	view.get_node("LiveBacking").visible=live
	view.get_node("CinderBed").visible=live
	view.get_node("LiveHatching").visible=live
	var remnant: MeshInstance3D=view.get_node("Remnant")
	remnant.visible=not warning and not live
	remnant.material_override.albedo_color=Layers.MARSH_REMNANT.lerp(Color("2c2028"),clampf(s.age/FADE_S,0,1)) if remnant.visible else Layers.MARSH_REMNANT
	var gauge: MultiMeshInstance3D=view.get_node("ClockTeeth")
	gauge.visible=warning or live
	gauge.multimesh.visible_instance_count=clampi(ceili(float(TEETH)*(s.age/WARNING_S if warning else s.remaining/ACTIVE_S)) if gauge.visible else 0,0,TEETH)
