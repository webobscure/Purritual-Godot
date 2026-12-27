class_name CatRefuge
extends Node3D
## A small, open stone niche beside a seeded forest/swamp road. Plans solely
## against the *already built* world: existing paths, decor circles, corners,
## gate and quiet branch remain untouched. Two ways out, no roof obscuring cats.
## One unmarked ordinary fleeing cat at a time; no spawn, score or RNG authority.
const STONE_R := .56
const WALL_H := 1.08
const CAT_R := .36
const WALK_R := .52
const SPEED := 3.1
const INGRESS_S := 3.2
const REST_S := 2.8
const EXIT_S := 3.0
const STUCK_S := .75
const CLAIM_REACH := 4.1
const ARRIVE := .14
const READ_RADIUS := 7.0

const LOCAL_STONES := [
	Vector2(1.15,0), Vector2(1.15,1.02), Vector2(1.15,2.04),
	Vector2(1.05,2.72), Vector2(0,2.72), Vector2(-1.05,2.72)
]
var site: Dictionary = {}
var _phase := "INTRO"
var _run := -1
var _layout_used: WorldLayout
var _cat: WeakRef
var _used: Dictionary = {}
var stage: StringName = &""
var _left := 0.0
var _stuck := 0.0
var _last_gap := INF
var _target := Vector3.ZERO
var _alternative := false
var entered := 0
var exited := 0
var aborted := 0
var stalls := 0
var last_reason: StringName = &""
var label: Label3D
var solids: StaticBody3D
var _player: Node3D

static func _xyz(v: Vector2) -> Vector3: return Vector3(v.x,0,v.y)
static func _xz(v: Vector3) -> Vector2: return Vector2(v.x,v.z)

static func _point(base: Vector2, forward: Vector2, side: Vector2, offset: Vector2) -> Vector2:
	return base+side*offset.x+forward*offset.y

# Every registered circle and proposed body lane must agree. Distinct local
# RNG orders only the candidates; never consumes decor, spawn or behavior RNG.
static func plan(l: WorldLayout) -> Dictionary:
	if not l.expanded_run: return {}
	var candidates:Array[Dictionary] = []
	for road:Dictionary in l.paths:
		if road.zone not in [WorldLayout.FOREST,WorldLayout.SWAMP]:continue
		var pts:PackedVector2Array=road.points
		# Prefer a side corridor beyond the central hub, not the narrow route
		# between the windfall or through swamp mud. Keep all original roads.
		for i in range(1,pts.size()-1):
			var along:Vector2=(pts[i+1]-pts[i]).normalized()
			if along.length()<.9:continue
			for t in [.23,.39,.55,.71,.86]:
				var road_at:Vector2=pts[i].lerp(pts[i+1],t)
				for s in [-1.0,1.0]:
					var f:Vector2=along.orthogonal()*s
					for d in [5.0,6.0,7.0,8.0]:
						candidates.append({"road":road_at,"f":f,"side":along,"base":road_at+f*d,"zone":road.zone})
	# A seed-local rotation over the deterministic candidate list. Nothing
	# gets allocated/registered unless the full site is proven traversable.
	if candidates.is_empty():return {}
	var rng:=l.rng_for("cat_refuge_site")
	var start:=rng.randi_range(0,candidates.size()-1)
	for i in candidates.size():
		var c:Dictionary=candidates[(i+start)%candidates.size()]
		var found:=_try_site(l,c)
		if not found.is_empty():return found
	return {}

static func _try_site(l: WorldLayout,c:Dictionary) -> Dictionary:
	var base:Vector2=c.base
	var f:Vector2=c.f
	var side:Vector2=c.side
	var zone:StringName=c.zone
	var stones:Array[Vector3]=[]
	for off:Vector2 in LOCAL_STONES:
		var at:=_point(base,f,side,off)
		var pos:=_xyz(at)
		# Keep every physical footprint more than a full player radius clear
		# of every previously reserved walkway, even if it is only a connector.
		if not l.is_inside(pos,STONE_R+2.) or at.length()<l.clearing_radius+4 				or l.zone_at_xz(at)!=zone or l.local_path_distance(at)<l.path_width*.5+STONE_R+.8 				or not World.is_free(pos,STONE_R+.15) or l.is_quiet_branch_at(pos) or l.swamp_speed_factor(pos)<.999:
			return {}
		stones.append(pos)
	var mouth:=_xyz(_point(base,f,side,Vector2(0,-1.12)))
	var hide:=_xyz(_point(base,f,side,Vector2(.06,1.20)))
	var front:=_xyz(_point(base,f,side,Vector2(0,-2.0)))
	var flank:=_xyz(_point(base,f,side,Vector2(-2.2,1.10)))
	var road:=_xyz(c.road)
	# Real through-mouth ingress and both escapes, as well as a genuinely
	# walkable outside approach to the thick wall. This is an L-shaped niche,
	# not a cul-de-sac. Front and side may be used independently.
	var around:PackedVector3Array=PackedVector3Array([front,
		_xyz(_point(base,f,side,Vector2(2.37,-1.65))),
		_xyz(_point(base,f,side,Vector2(2.37,1.20))),
		_xyz(_point(base,f,side,Vector2(2.37,4.0))),
		_xyz(_point(base,f,side,Vector2(-2.2,4.0))),flank])
	for p:Vector3 in [road,front,mouth,hide,flank]:
		if not l.is_inside(p,WALK_R+.6) or l.is_quiet_branch_at(p) or l.swamp_speed_factor(p)<.999:return {}
	for pair in [[road,front],[front,mouth],[mouth,hide],[hide,flank]]:
		if not _lane_clear(pair[0],pair[1],WALK_R,stones):return {}
	for i in around.size()-1:
		if not _lane_clear(around[i],around[i+1],WALK_R,stones):return {}
	return {"zone":zone,"base":_xyz(base),"forward":_xyz(f),"side":_xyz(side),"road":road,
		"mouth":mouth,"hide":hide,"front":front,"flank":flank,"around":around,"stones":stones}

static func _lane_clear(a:Vector3,b:Vector3,r:float,stones:Array[Vector3]) -> bool:
	if not World.is_free(a,r) or not World.is_free(b,r) or not World.segment_clear(a,b,r):return false
	for stone in stones:
		if Geometry2D.get_closest_point_to_segment(_xz(stone),_xz(a),_xz(b)).distance_to(_xz(stone))<STONE_R+r:return false
	return true

func _ready() -> void:
	add_to_group("cat_refuge")
	_run=RunState.run_number
	_layout_used=World.layout
	_build_stones()
	_build_sign()
	Events.level_state_changed.connect(_on_phase)
	Events.player_died.connect(_close)
	RunState.run_started.connect(_close)
	Language.changed.connect(_refresh_sign)
	_refresh_sign()
	# This node exists only after a fully validated site. All real geometry
	# remains physics/World solid outside HUNT; claims and hints do not.
	set_physics_process(true)

func _build_stones() -> void:
	solids=StaticBody3D.new();solids.name="RefugeStones";solids.collision_layer=1;solids.collision_mask=0
	add_child(solids)
	for i in site.stones.size():
		var at:Vector3=site.stones[i]
		var shape:=CollisionShape3D.new()
		var cylinder:=CylinderShape3D.new();cylinder.radius=STONE_R;cylinder.height=WALL_H
		shape.shape=cylinder;solids.add_child(shape);shape.position=at+Vector3.UP*WALL_H*.5
		World.add_obstacle(at,STONE_R)
		# Actual radius/height agree with the collider. Moss caps and grain
		# soften the low stratified stone without pretending to block a lane.
		var rock:=CylinderMesh.new()
		rock.top_radius=STONE_R;rock.bottom_radius=STONE_R;rock.height=WALL_H
		rock.radial_segments=12;rock.rings=1
		var mesh:=MeshInstance3D.new();mesh.mesh=rock;mesh.name="ShelterStone%d"%i
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("4e5350").lerp(Color("757c66"),float(i%3)*.17)
		mat.roughness=1.;mesh.material_override=mat
		add_child(mesh);mesh.position=shape.position
		var moss:=MeshInstance3D.new();var cap:=SphereMesh.new()
		cap.radius=STONE_R*.93;cap.height=.16;cap.radial_segments=10;cap.rings=4
		moss.mesh=cap;moss.position=at+Vector3.UP*(WALL_H+.015)
		var green:=StandardMaterial3D.new();green.albedo_color=Color("6d855d").lerp(Color("8da06a"),float(i%2)*.45)
		green.roughness=1.;moss.material_override=green;add_child(moss)
	# Mossy threshold slate is only a clue, not an imaginary blocking floor.
	var trail:=MeshInstance3D.new();var marker:=CylinderMesh.new()
	marker.top_radius=.52;marker.bottom_radius=.52;marker.height=.03;marker.radial_segments=9
	trail.mesh=marker;trail.position=site.mouth+Vector3.UP*.035
	var ochre:=StandardMaterial3D.new();ochre.albedo_color=Color("a79b68");ochre.roughness=.95
	trail.material_override=ochre;add_child(trail)

func _build_sign() -> void:
	label=Label3D.new();label.name="ShelterSign";label.font=RitualCard.serif()
	label.font_size=28;label.pixel_size=.011;label.outline_size=7
	label.outline_modulate=Color("23232c");label.modulate=Color("e4dbac")
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.no_depth_test=false
	add_child(label);label.position=site.mouth+Vector3.UP*1.25;label.hide()

func _refresh_sign() -> void:
	if not is_instance_valid(label):return
	label.text=tr("CAT REFUGE") if stage==&"" else tr("CAT REFUGE · WAIT OR GO AROUND")

func occupant() -> Node3D:
	return _cat.get_ref() as Node3D if _cat!=null else null

func _on_phase(s:String) -> void:
	_phase=s
	if s!="HUNT":_close()

func _close() -> void:
	_release(&"context",false)
	_phase="INTRO" if _phase=="HUNT" else _phase
	if is_instance_valid(label):label.hide()

func _physics_process(_delta:float) -> void:
	if _run!=RunState.run_number:_close();return
	var c:=occupant()
	if _cat!=null and (not is_instance_valid(c) or c.is_queued_for_deletion() or not _eligible(c)):
		_release(&"ownership",false)
	if not is_instance_valid(_player):_player=get_tree().get_first_node_in_group("player") as Node3D
	label.visible=_phase=="HUNT" and is_instance_valid(_player) and _player.health.is_alive() 		and _player.global_position.distance_to(site.mouth)<=READ_RADIUS

func _release(why:StringName,failed:bool) -> void:
	if _cat==null:return
	var c:=occupant()
	if is_instance_valid(c) and why in [&"front",&"flank",&"blocked"] and _eligible(c):
		# The fixture never carries a hidden cat or changes its worth. Bring
		# back ordinary tiring/catch before release; no warp, stamina gift,
		# immunity or fake ledger event. A blocked lane simply ends refuge AI.
		c.state=c.State.TIRED
		c._tired_ms=maxf(c._tired_ms,850.)
		c.velocity=Vector3.ZERO
	_cat=null;stage=&"";_target=Vector3.ZERO;_left=0.;_last_gap=INF;_stuck=0.
	last_reason=why
	if failed:aborted+=1
	_refresh_sign()

func _eligible(c:Node3D) -> bool:
	if _phase!="HUNT" or _run!=RunState.run_number or not is_instance_valid(c) or c.is_queued_for_deletion() 			or c.definition==null or c.definition.id!=CatRegistry.NORMAL or not c.abilities.is_empty() 			or c.get_meta(&"omen_target",false) or c.has_scored() or not c.is_available() or c.is_rescue_protected() 			or c.state not in [c.State.FLEE,c.State.TIRED]:return false
	if is_instance_valid(_player) and _player.is_grabbing(c):return false
	var threats:=get_tree().get_first_node_in_group("cat_threats")
	if threats!=null and threats.claimant_of(c)!=null:return false
	var leash:=get_tree().get_first_node_in_group("spectral_leash")
	if leash!=null and (leash.selected==c or leash.target==c):return false
	return true

func _clear_lane(a:Vector3,b:Vector3) -> bool:
	return World.is_free(b,CAT_R) and World.segment_clear(a,b,CAT_R)

func _set_target(s:StringName,at:Vector3,seconds:float) -> void:
	stage=s;_target=at;_left=seconds;_stuck=0.;_last_gap=INF
	_refresh_sign()

func _begin(c:Node3D) -> void:
	_cat=weakref(c);_used[c.serial]=true;_alternative=false
	_set_target(&"mouth",site.mouth,INGRESS_S)

func _exit(c:Node3D,prefer_flank:bool=false) -> bool:
	# Two openings: use shorter direct physical route through the front, or
	# escape out the open flank if a real blocker makes front inaccessible.
	if not prefer_flank and _clear_lane(c.global_position,site.mouth) and _clear_lane(site.mouth,site.front):
		_alternative=false;_set_target(&"exit_mouth",site.mouth,EXIT_S);return true
	if _clear_lane(c.global_position,site.flank):
		_alternative=true;_set_target(&"exit_flank",site.flank,EXIT_S);return true
	_release(&"blocked",true);return false

## Called once per ordinary cat physics tick, before its normal state logic.
## True means only velocity/stock state updated: CAT still performs its real
## move_and_slide and view animation. No movement or geometry is authored here.
func advance(c:Node3D,delta:float,dist:float,notice:float) -> bool:
	if _cat!=null and occupant()!=c:return false
	if not _eligible(c):
		if occupant()==c:_release(&"ineligible",false)
		return false
	if _cat==null:
		if _used.has(c.serial) or dist>=notice*1.35 or not is_instance_valid(_player):return false
		var to:Vector3=site.mouth-c.global_position
		var away:Vector3=c.global_position-_player.global_position
		away.y=0.;to.y=0.
		# A refuge is an escape route, not a homing command that sends a cat
		# into a pursuer or across the whole district.
		var reach:=CLAIM_REACH+(.7 if c.personality.seeks_cover else 0.)
		if to.length()>reach or to.dot(away)<-.15 or not _clear_lane(c.global_position,site.mouth):return false
		_begin(c)
	if stage==&"rest":
		c.state=c.State.TIRED;c.velocity=Vector3.ZERO;_left-=delta
		if _left<=0.0:
			if not _exit(c):return false
		else:return true
	var diff:Vector3=_target-c.global_position;diff.y=0.
	var gap:=diff.length()
	if gap<=ARRIVE:
		match stage:
			&"mouth":_set_target(&"hide",site.hide,INGRESS_S)
			&"hide":
				entered+=1;_set_target(&"rest",site.hide,REST_S);c.velocity=Vector3.ZERO;c.state=c.State.TIRED
				return true
			&"exit_mouth":_set_target(&"exit_front",site.front,EXIT_S)
			&"exit_front",&"exit_flank":
				exited+=1;_release(&"flank" if _alternative else &"front",false)
				return false
		diff=_target-c.global_position;diff.y=0.;gap=diff.length()
	_left-=delta
	if _last_gap-gap>.012:_stuck=0.
	else:_stuck+=delta
	_last_gap=gap
	if _left<=0. or _stuck>STUCK_S or not _clear_lane(c.global_position,_target):
		if _stuck>STUCK_S:stalls+=1
		if stage in [&"exit_mouth",&"exit_front"]:
			if not _exit(c,true):return false
		elif stage==&"exit_flank":
			_release(&"blocked",true);return false
		else:
			# Failed ingress is not a permanent invisible reservation. If the
			# body is already in the niche, walk out via a clear opening.
			if not _exit(c):return false
		diff=_target-c.global_position;diff.y=0.;gap=diff.length()
	c.state=c.State.FLEE
	var wish:=diff.normalized()*minf(SPEED,maxf(.16,gap/maxf(delta,.001)))
	c.velocity=c.velocity.move_toward(wish,30.*delta);c.velocity.y=0.
	return true

## Legacy catching remains unchanged outside this particular site. At the
## niche, either actual registered ground circles or real layer-1 physics
## block the selection/resolve ray; the test uses both and live E input.
func catch_clear(a:Vector3,b:Vector3) -> bool:
	var closest:=Geometry2D.get_closest_point_to_segment(_xz(site.base),_xz(a),_xz(b))
	if closest.distance_to(_xz(site.base))>4.5:return true
	if not World.segment_clear(a,b,.05):return false
	var ray:=PhysicsRayQueryParameters3D.create(a+Vector3.UP*.40,b+Vector3.UP*.40,1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _exit_tree() -> void:
	# On a normal scene teardown World.use_layout clears registrations too.
	# Avoid stale circles if the scene-local feature is removed independently.
	if not site.is_empty() and is_instance_valid(World) and World.layout!=null and World.layout==_layout_used and World.layout.cat_refuge==site:
		for at:Vector3 in site.stones:World.remove_obstacle(at,STONE_R)
		World.layout.cat_refuge={}
