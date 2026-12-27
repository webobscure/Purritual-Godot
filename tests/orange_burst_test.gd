extends Node3D
## Physical obstacle and separate-ability-stream gate. A real cat chooses
## its FLEE/rush; fixture keeps a real stock player nearby. No direct cat
## motion/phase/Health call to manufacture the rush or catchable recovery.
const CAT := preload("res://scenes/entities/cat.tscn")
const PLAYER := preload("res://scenes/entities/player.tscn")
var checks:=0
var failures:=0
var p:CharacterBody3D
var world:Node3D

func check(label:String,ok:bool,detail:="") -> void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL",label,detail])

func ticks(n:int) -> void:
	for i in n:await get_tree().physics_frame

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _fresh() -> void:
	if is_instance_valid(world):world.queue_free();await ticks(2)
	RunState.requested_mode=RunState.Mode.RUN;RunState.requested_seed=95;RunState.begin_run()
	World.use_layout(WorldLayout.new())
	world=Node3D.new();world.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(world)
	var floor_body:=StaticBody3D.new();var col:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(200,1,200)
	col.shape=box;floor_body.add_child(col);world.add_child(floor_body);floor_body.position.y=-.5
	p=PLAYER.instantiate();world.add_child(p);p.control_enabled=false;p.global_position=Vector3(-1.2,0,9)
	await ticks(2)

func _cat() -> CharacterBody3D:
	var cat:CharacterBody3D=CAT.instantiate();cat.definition=CatRegistry.get_species(CatRegistry.ORANGE)
	cat.personality_id=CatPersonality.CHAOTIC;cat.serial=17;world.add_child(cat);cat.global_position=Vector3(0,0,9)
	return cat

func _follow(c:Node3D) -> void:
	var d:=c.global_position-p.global_position;d.y=0
	if d.length_squared()<.0001:d=Vector3.RIGHT
	p.global_position=c.global_position-d.normalized()*1.2

func _first_burst(c:CharacterBody3D) -> int:
	for i in 550:
		_follow(c);await ticks(1)
		if c.abilities[0].is_bursting():return i
	return -1

func _run() -> void:
	await _fresh()
	var c:=_cat();var a:CatAbility=c.abilities[0]
	var initial:float=a._wait_s;var initial_state:=a.rng.state
	var first:=await _first_burst(c)
	check("actual FLEE starts separate-stream burst naturally",first>=0 and a.bursts==1 and c.get_collision_mask_value(1),str(first))
	# A real unregistered solid directly ahead of already committed rush.
	var heading:Vector3=a._heading;var start:=c.global_position
	var barrier:=StaticBody3D.new();barrier.collision_layer=1
	var col:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(5,2,.22);col.shape=shape;barrier.add_child(col);world.add_child(barrier)
	barrier.global_transform=Transform3D(Basis.looking_at(heading,Vector3.UP),start+heading*.85+Vector3.UP)
	var plane:Vector3=start+heading*.85;var farthest:=-INF;var max_step:=0.0;var prev:=c.global_position
	for i in 70:
		if not a.is_bursting():break
		_follow(c);await ticks(1)
		farthest=maxf(farthest,(c.global_position-plane).dot(heading));max_step=maxf(max_step,c.global_position.distance_to(prev));prev=c.global_position
	check("actual solid wall stops the dash before the cat crosses it, with no teleport",a.is_resting() and farthest<-.25 and max_step<.2 and c.get_collision_mask_value(1),"plane %.3f step %.3f" % [farthest,max_step])
	var at:=c.global_position;var still:=true;var rest_ticks:=0
	while a.is_resting() and rest_ticks<180:
		_follow(c);await ticks(1);rest_ticks+=1
		if a.is_resting():still=still and c.global_position.distance_to(at)<.003
	check("ordinary TIRED window holds still then recovers on actual clock",still and rest_ticks>=65 and rest_ticks<=75 and not a.is_resting(),str(rest_ticks))
	var next_wait:float=a._wait_s;var next_state:=a.rng.state
	await _fresh()
	# Unrelated named-stream consumption is a test-only perturbation; it may
	# not influence this cat's own initial or next ability timing.
	for i in 23:
		RunState.rng(RunState.STREAM_CATS_SPAWN).randf();RunState.rng(RunState.STREAM_UPGRADES).randf()
	var c2:=_cat();var a2:CatAbility=c2.abilities[0]
	check("unrelated stream draws cannot change a same seed/serial ability",a2._wait_s==initial and a2.rng.state==initial_state)
	var second:=await _first_burst(c2)
	check("same seed/serial/chase yields same real first burst timing",second==first,str(second))
	for i in 80:
		if a2.is_resting():break
		_follow(c2);await ticks(1)
	while a2.is_resting():_follow(c2);await ticks(1)
	check("re-arm consumes exactly the same per-cat ability draw",a2._wait_s==next_wait and a2.rng.state==next_state)
	# Wait for the next real rush, then actual capture protocol must stop it.
	var again:=await _first_burst(c2)
	check("fresh timed rush can be caught by ordinary capture, no invulnerability",again>=0 and c2.can_be_caught() and c2.capture() and not a2.is_bursting() and not a2.is_resting())
	c2.attach_to(p.carry_anchor);c2.drop_at(Vector3(0,0,9));await ticks(1)
	check("ordinary drop keeps same cat and re-arms without residue",c2.is_available() and not a2.is_bursting() and not a2.is_resting() and c2.get_collision_mask_value(1))
	var by:=Node3D.new();world.add_child(by);by.global_position=Vector3(0,0,8);var anchor:=Node3D.new();by.add_child(anchor)
	check("ordinary theft can take same available Orange",c2.steal_by(by,anchor))
	c2.release_from_holder(Vector3(0,0,9),true)
	var original:float=BlessingRules.tired_ms()
	check("genuine rescue uses existing tired/grace only, never Orange extension",c2.is_tired() and c2.is_rescue_protected() and c2._tired_ms==original and c2._rescue_ms==original and not a2.is_resting() and not a2.is_bursting())
	await ticks(120)
	check("original grace expires, no infinite rest or theft protection",not c2.is_rescue_protected() and c2.can_be_caught())
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
