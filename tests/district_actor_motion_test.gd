extends Node3D
## Grounded actors have level support; deliberately floating/robed actors
## instead carry a load that lags shifts of their hand/heading.
const ENEMY:=preload("res://scenes/entities/enemy.tscn")
var checks:=0
var failures:=0
func check(label:String,ok:bool,values:Variant="")->void:
	checks+=1
	if not ok:failures+=1
	print("%s %s %s"%["[PASS]" if ok else "[FAIL]",label,str(values)])
func _actor(id:String)->Enemy:
	var e:Enemy=ENEMY.instantiate();e.definition=EnemyRegistry.get_enemy(id)
	add_child(e);e.set_physics_process(false);e.state=Enemy.State.CHASE
	return e
func _tip(view:Node3D,kind:String,k:int)->Vector3:
	if kind=="ruins_sentinel":
		var boot:MeshInstance3D=view._boots[k]
		return boot.to_global(Vector3.DOWN*.095)
	var branch:MeshInstance3D=view._roots[k]
	# The baked buttress tapers to its actual terminal vertex on +Y.
	return branch.to_global(Vector3.UP*branch.mesh.get_aabb().end.y)-Vector3.UP*view._tips[k].y
func _ready()->void:
	RunState.begin_run(RunState.Mode.RUN,141)
	for kind:String in ["ruins_sentinel","forest_rootsnarer"]:
		var e:=_actor(kind);var v=e._view
		for i in 65:v.update(e,1./60)
		var count:=2 if kind=="ruins_sentinel" else 4
		var distance:=0.;var rise:=0.;var min_height:=20.;var tested:=0
		var prev:Array[Vector3]=[];var prev_low:Array[bool]=[]
		for k in count:
			prev.append(_tip(v,kind,k));prev_low.append(false)
		for heading:Vector3 in [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK]:
			e.velocity=heading*(e.definition.chase_speed()*.8)
			for i in 95:
				e.position+=e.velocity/60.
				v.update(e,1./60)
				for k in count:
					var f:=_tip(v,kind,k)
					var low:=absf(f.y)<.0001
					if i>25 and prev_low[k] and low:
						distance=maxf(distance,prev[k].distance_to(f));tested+=1
					rise=maxf(rise,f.y);min_height=minf(min_height,f.y)
					prev[k]=f;prev_low[k]=low
		check(kind+" forward, sideways and backwards stance plants real mesh tip",tested>100 and distance<.001,[tested,distance])
		check(kind+" returning foot or root rises without sinking under floor",rise>.06 and rise<.14 and min_height>-.001,[rise,min_height])
		var pos:=e.position;var shape:Shape3D=e.get_node("Collision").shape;var hp:=e.health.hp
		e.velocity=Vector3.ZERO
		for i in 90:v.update(e,1./60)
		var stationary:=true
		for k in count:stationary=stationary and absf(_tip(v,kind,k).y)<.001
		check(kind+" all supports settle when standing; unchanged root/collider/HP",stationary and pos==e.position and shape==e.get_node("Collision").shape and hp==e.health.hp)
		e.free()
	for kind:String in ["graveyard_bellringer","marsh_lantern"]:
		var e:=_actor(kind);var v=e._view
		e.velocity=Vector3.ZERO
		for i in 120:v.update(e,1./60)
		var first:=Vector2.ZERO;var largest:=0.;var chain_error:=0.;var clapper_travel:=0.
		for i in 135:
			e.velocity=Vector3(-3.1,0,1.3) if i<60 else Vector3(.9,0,-1.7)
			v.update(e,1./60)
			if i==0:first=v._load_swing.swing
			largest=maxf(largest,v._load_swing.swing.length())
			if kind=="marsh_lantern":
				var start:Vector3=v.HANGER
				var current:=v._cage.position as Vector3
				chain_error=maxf(chain_error,absf(start.distance_to(current)-.54))
				for link:Node3D in v._chain:
					chain_error=maxf(chain_error,(link.position-start).cross(current-start).length())
			else:
				clapper_travel=maxf(clapper_travel,v._clapper.position.distance_to(Vector3(0,-.574,0)))
		check(kind+" load reacts to acceleration without detaching",largest>first.length()+.01 and largest<.61,largest)
		if kind=="marsh_lantern":check("three lamp links and cage remain on one suspension line",chain_error<.0001 and v._chain.size()==3,chain_error)
		else:check("clapper recoils independently within bell mouth",clapper_travel>.005 and clapper_travel<.074,clapper_travel)
		e.velocity=Vector3.ZERO
		for i in 200:v.update(e,1./60)
		check(kind+" spring settles rather than shaking forever",v._load_swing.swing.length()<.006 and v._load_swing.swing_speed.length()<.006)
		check(kind+" 500ms hitch does not inject a violent spring displacement",v._load_swing.hang(Vector3.ZERO,.5,Vector2(7,-9),Vector2.ZERO,false).length()<.60)
		check(kind+" reduced mode disables secondary swinging",v._load_swing.hang(Vector3(10,0,0),1./60,Vector2.ONE,Vector2.ONE,true)==Vector2.ZERO and v._load_swing.swing_speed==Vector2.ZERO)
		e.free()
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
