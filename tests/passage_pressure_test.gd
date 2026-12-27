extends Node
## Deterministic edge cases covering the domain actually tested by the bounded
## walking witness. The journey separately drives the real game and actors.
const Gate := preload("res://scripts/enemy/passage_pressure.gd")
var checks:=0
var failed:=0
func ck(value:bool,message:String)->void:
	checks+=1
	failed+=int(not value)
	print("[%s] %s"%["PASS" if value else "FAIL",message])
func path(from:Vector2,to:Vector2)->PackedVector2Array:
	var pts:=PackedVector2Array()
	for i in 21:pts.append(from.lerp(to,i/20.0))
	return pts
func safe(p:PackedVector2Array,r:Dictionary)->bool:
	var records:Array[Dictionary]=[r]
	return Gate._safe(p,records,2.0)
func _ready()->void: _run.call_deferred()
func _run()->void:
	var still:=path(Vector2.ZERO,Vector2.ZERO)
	var outward:=path(Vector2.ZERO,Vector2(4,0))
	var sidestep:=path(Vector2.ZERO,Vector2(0,5))
	var root:={"kind":&"root_snare","at":Vector2.ZERO,"radius":1.55,"start":1.4,"end":1.4}
	ck(not safe(still,root),"a stationary centre is caught by the fixed root")
	ck(safe(outward,root),"a real centre outside the boundary at release is clear")
	var marsh:={"kind":&"marsh_lantern","at":Vector2(2,0),"radius":1.1,"start":.5,"end":4.7}
	ck(not safe(outward,marsh),"walking through an island while live is rejected")
	ck(safe(sidestep,marsh),"nonintersecting side road remains open")
	var bolt:={"kind":&"bolt","at":Vector2(-3,0),"dir":Vector2.RIGHT,"radius":.55,"speed":5.2,"start":0.0,"end":2.5}
	ck(not safe(still,bolt),"swept bolt crosses stationary player")
	ck(safe(sidestep,bolt),"timed sidestep clears the bolt")
	var tail:=bolt.duplicate()
	tail.at=Vector2(-12,0)
	ck(not safe(still,tail),"remaining bolt tail checked beyond moving horizon")
	var lunge:={"kind":&"lunge","at":Vector2(-3,0),"dir":Vector2.RIGHT,"radius":.8,"speed":11.0,"start":.45,"end":.77}
	ck(not safe(still,lunge),"actual lunge sweep crosses stationary path")
	ck(safe(sidestep,lunge),"side walk clears timed swept lunge")
	var melee:={"kind":&"melee","at":Vector2(-1,0),"dir":Vector2.RIGHT,"radius":1.5,"arc":PI/3,"start":.32,"end":.32}
	ck(not safe(still,melee),"melee tests actual sector/range")
	melee.dir=Vector2.LEFT
	ck(safe(still,melee),"rear of actual aimed melee is clear")
	var bell:={"kind":&"bell_summon","at":Vector2.ZERO,"radius":0.0,"start":0.0,"end":1.15}
	ck(safe(still,bell),"a real call is pressure but not an imaginary damage disc")
	var owner:=Node3D.new()
	add_child(owner)
	var shots:=EnemyProjectiles.of(get_tree())
	ck(shots.fire(Vector3(-3,0,0),Vector3.RIGHT,5.2,2.5,.1,1,owner,&"skeleton_cultist"),"stock projectile accepted")
	owner.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var records:=Gate.snapshot(get_tree(),Vector3.ZERO)
	ck(records.size()==1 and records[0].kind==&"bolt" and not is_instance_valid(owner),"real flying bolt remains pressure after its source leaves")
	shots.clear()
	ck(Gate.snapshot(get_tree(),Vector3.ZERO).is_empty(),"clearing actual shot leaves no imaginary pressure")
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failed,"ALL PASS" if failed==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failed>0))
