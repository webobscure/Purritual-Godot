extends Node3D
## One Rootsnarer's wind-up and one precisely bounded eruption. The actor owns
## the ordinary wind-up, release, recovery and cooldown; this component owns
## only its immutable target snapshot, readable artwork, and single hit check.
## No persistent damage volume, snare stat modifier, summoned body or timer
## that could survive its owner. Warning uses actual target-centre extent.
const RADIUS := 1.55
const IMPACT_S := .26
const WARNING_LIFT := .13
const STEPS := 8
const RIM := Color("f6aa75")
const ROOT := Color("f3ddb0")
const DARK := Color("4d2826")
const UNCHARGED := Color("80604a")
static var _warning_meshes: Dictionary = {}
static var _eruption_mesh: ArrayMesh
static var _ink: StandardMaterial3D
static var _quiet_ink: StandardMaterial3D
static var _warning_ink: StandardMaterial3D

var armed := false
var center := Vector3.ZERO
var charge := 0.0
var mark_count := 0
var release_count := 0
var warning: MeshInstance3D
var impact: MeshInstance3D
var _impact_left := 0.0
var _run := -1
var _caster: CharacterBody3D

func _ready() -> void:
	warning=_piece("RootWarning")
	warning.mesh=_warning_mesh(0)
	impact=_piece("RootEruption")
	if _eruption_mesh==null:_eruption_mesh=_make_eruption()
	impact.mesh=_eruption_mesh
	set_physics_process(false)

func _piece(node_name: String) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.name=node_name
	n.top_level=true
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.material_override=_material(false)
	n.hide()
	add_child(n)
	return n

## WorldBuilder's real registered footprints AND the actual solid physics
## layer. The latter also handles authored doors/barriers/fixture walls that
## are not circles. Never raycast a player, cat or enemy as a wall (layer 1).
func line_clear(a:Vector3,b:Vector3) -> bool:
	if not a.is_finite() or not b.is_finite() or not is_inside_tree():return false
	var from:=Vector3(a.x,0,a.z)
	var to:=Vector3(b.x,0,b.z)
	if not World.segment_clear(from,to,.10):return false
	if from.distance_squared_to(to)<.00001:return true
	var space:=get_world_3d().direct_space_state
	# Low horizontal ray catches the same world layer the walking bodies
	# meet, above the floor but below the top of a low solid barrier.
	var ray:=PhysicsRayQueryParameters3D.create(from+Vector3.UP*.38,to+Vector3.UP*.38,1)
	ray.collide_with_areas=false
	ray.hit_from_inside=true
	return space.intersect_ray(ray).is_empty()

func try_mark(actor:CharacterBody3D,target:Node3D,cast_range:float,attack_run:int) -> bool:
	if armed or not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() \
			or not is_instance_valid(actor) or not actor.is_inside_tree() or attack_run!=RunState.run_number:return false
	var at:=Vector3(target.global_position.x,0,target.global_position.z)
	var origin:=actor.global_position
	if not at.is_finite() or Vector2(at.x-origin.x,at.z-origin.z).length()>cast_range+.001 or not World.is_free(at,.07) \
			or not line_clear(origin,at) or not _readable(actor,at):return false
	if not actor.pressure_allows(&"root_snare",at):return false
	_caster=actor
	_run=attack_run
	center=at
	armed=true
	mark_count+=1
	charge=0.0
	impact.hide()
	_impact_left=0.0
	warning.mesh=_warning_mesh(0)
	warning.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3(RADIUS,1,RADIUS)),center+Vector3.UP*WARNING_LIFT)
	warning.material_override=_warning_material()
	warning.show()
	set_physics_process(true)
	return true

## At release a real, visible fixed marking is mandatory. Consume that
## commitment BEFORE calling Health (lethal callbacks may freeze the run).
## The warning boundary is the actual player-centre hit radius, not an
## inflated unseen reach. A wall from caster→mark, caster→target or
## mark→target always protects, even if somebody moved during the wind-up.
## In the configured F5 camera the full marked circle (not merely the
## enemy's model) must fit. A warning clipped/offscreen or hidden cannot
## deal an unseen hit. Marks are drawn above optional foliage, while actual
## horizontal LOS below still gives every real world obstruction protection.
func _readable(actor:CharacterBody3D,at:Vector3) -> bool:
	if not actor.is_visible_in_tree():return false
	var viewport:=get_viewport()
	var camera:=viewport.get_camera_3d() if viewport!=null else null
	if camera==null:return false
	var rect:=viewport.get_visible_rect()
	var eye:=actor.global_position+Vector3.UP*.9
	if camera.is_position_behind(eye) or not rect.has_point(camera.unproject_position(eye)):return false
	# Check every actual outer-ring vertex, including perspective extrema
	# between cardinal directions. A two-pixel buffer avoids edge clipping.
	var visible_rect:=rect.grow(-2.0)
	for i in 64:
		var dir:=Vector2.from_angle(i*TAU/64.0)*RADIUS
		var p:=at+Vector3(dir.x,WARNING_LIFT,dir.y)
		if camera.is_position_behind(p) or not visible_rect.has_point(camera.unproject_position(p)):return false
	return true

func release(actor:CharacterBody3D,target:Node3D,target_health:Health,damage:int,attacker_id:StringName,attack_run:int) -> String:
	if not armed or not is_instance_valid(warning) or not warning.is_visible_in_tree() or _caster!=actor \
			or _run!=attack_run or attack_run!=RunState.run_number or not actor.active:
		cancel()
		return "no_mark"
	armed=false
	warning.hide()
	release_count+=1
	if not is_instance_valid(target) or not target.is_inside_tree() or not is_instance_valid(target_health) or not target_health.is_alive():
		cancel()
		return "no_target"
	if not line_clear(actor.global_position,center):
		cancel()
		return "blocked_wall"
	# Visible roots rise only at the committed patch. No new damage tick.
	var to:=target.global_position
	if Vector2(to.x-center.x,to.z-center.z).length()>RADIUS:
		if _readable(actor,center):_show_impact()
		else:cancel()
		return "out_of_reach"
	if not _readable(actor,center):
		cancel()
		return "no_mark"
	_show_impact()
	if not line_clear(center,to) or not line_clear(actor.global_position,to):return "blocked_wall"
	var accepted:=target_health.apply_described_damage(damage,actor,attacker_id,&"root_snare",attack_run)
	# Health can synchronously transition to DEFEAT and disable the actor.
	# Do not leave a burst visible after that terminal callback.
	if not is_instance_valid(actor) or not actor.active:cancel()
	return "hit" if accepted else "blocked"

func _show_impact() -> void:
	_impact_left=IMPACT_S
	impact.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3(RADIUS,1,RADIUS)),center+Vector3.UP*.04)
	impact.material_override=_material(Accessibility.reduced)
	impact.show()
	set_physics_process(true)

func cancel() -> void:
	armed=false
	charge=0.0
	_impact_left=0.0
	if is_instance_valid(warning):warning.hide()
	if is_instance_valid(impact):impact.hide()
	set_physics_process(false)

func _physics_process(delta:float) -> void:
	# Also retires an already-released burst if a direct debug disable,
	# teleport/run change or terminal transition missed an attack callback.
	if not is_instance_valid(_caster) or not _caster.is_inside_tree() or _caster.is_queued_for_deletion() \
			or _run!=RunState.run_number or not _caster.active or _caster.is_dead() or _caster.is_leaving() or _caster.is_stunned():
		cancel()
		return
	if armed:
		if _caster.windup_kind()!=&"root_snare":
			cancel()
			return
		# Charge is read from existing actor physics time; it changes only
		# the inner marks. The full outer border never grows or tracks.
		charge=_caster.windup_progress()
		var step:=clampi(floori(charge*STEPS),0,STEPS)
		var m:=_warning_mesh(step)
		if warning.mesh!=m:warning.mesh=m
	elif _impact_left>0:
		_impact_left=maxf(0.0,_impact_left-delta)
		if _impact_left<=0.0:
			impact.hide()
			set_physics_process(false)

static func _material(reduced:bool) -> StandardMaterial3D:
	if _ink==null:
		_ink=StandardMaterial3D.new()
		_ink.vertex_color_use_as_albedo=true
		_ink.vertex_color_is_srgb=true
		_ink.cull_mode=BaseMaterial3D.CULL_DISABLED
		_ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_quiet_ink=_ink.duplicate() as StandardMaterial3D
		_quiet_ink.albedo_color=Color("b4ad9e")
	return _quiet_ink if reduced else _ink

static func _warning_material() -> StandardMaterial3D:
	if _warning_ink==null:
		# The visible fixed warning precedes damage even beneath dark foliage
		# and on raised ground patches. Only the warning is depth-independent;
		# actual root eruption and every LOS/damage check respect the world.
		_warning_ink=_material(false).duplicate() as StandardMaterial3D
		_warning_ink.no_depth_test=true
		_warning_ink.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
		_warning_ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	return _warning_ink

static func _v(st:SurfaceTool,p:Vector3,c:Color) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(c)
	st.add_vertex(p)

static func _flat(p:Vector2,h:=0.0) -> Vector3:return Vector3(p.x,h,p.y)

static func _ring(st:SurfaceTool,inner:float,outer:float,c:Color,h:=0.0) -> void:
	for i in 64:
		var a:=Vector2.from_angle(i*TAU/64.0)
		var b:=Vector2.from_angle((i+1)*TAU/64.0)
		for p:Vector2 in [a*inner,b*outer,a*outer,a*inner,b*inner,b*outer]:_v(st,_flat(p,h),c)

static func _line(st:SurfaceTool,a:Vector2,b:Vector2,w:float,c:Color,h:=.004) -> void:
	var side:=a.direction_to(b).orthogonal()*w*.5
	for p:Vector2 in [a-side,b+side,a+side,a-side,b-side,b+side]:_v(st,_flat(p,h),c)

static func _warning_mesh(step:int) -> ArrayMesh:
	if _warning_meshes.has(step):return _warning_meshes[step]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(st,.83,1.0,DARK)
	_ring(st,.925,1.0,RIM,.002)
	# Four inward forked roots distinguish this fixed target trap from the
	# old melee sector, cat snatch teeth and directional lunge. Inner ticks
	# fill in discrete steps; outer radius is visible even at step zero.
	for i in 4:
		var dir:=Vector2.from_angle((i+.5)*TAU/4)
		var side:=dir.orthogonal()
		_line(st,dir*.80,dir*.42,.072,ROOT)
		_line(st,dir*.42,dir*.19+side*.17,.07,ROOT)
		_line(st,dir*.42,dir*.19-side*.17,.07,ROOT)
	for i in STEPS:
		var a:=Vector2.from_angle((i+.5)*TAU/STEPS)
		_line(st,a*.67,a*.55,.08,RIM if i<step else UNCHARGED,.008)
	var mesh:=st.commit()
	_warning_meshes[step]=mesh
	return mesh

## Six original tapered, leaning root spikes. Their base and tip stay inside
## the same unit circle. Brief static impact read, no flash/tween or collider.
static func _make_eruption() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var dir:=Vector2.from_angle((i+.35)*TAU/6)
		var side:=dir.orthogonal()
		var p:=dir*.71
		var a:=_flat(p+side*.12)
		var b:=_flat(p-side*.12)
		var c:=_flat(p-dir*.24+side*.055)
		var d:=_flat(p-dir*.24-side*.055)
		var tip:=_flat(dir*.29,.49+.08*float(i%2))
		for v:Vector3 in [a,b,tip,a,tip,c,b,d,tip,c,tip,d]:_v(st,v,ROOT if i%2==0 else RIM)
	_ring(st,.88,1.0,DARK)
	return st.commit()
