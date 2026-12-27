class_name NaturalDeckJourneyTree
extends "res://tests/newcomer_journey.gd"
## 050: normal F5, ordinary waves/AI/HP/XP and actual first three level-up
## modals. No forced spawn, pool/clock/health changes, or XP grant. Read-only
## bot steering to actual enemies/orbs is a diagnostic, not blind human play.
var game: Node
var p: CharacterBody3D
var world: Node
var screen: Node
var field: Node
var births: Dictionary={}
var killed: Dictionary={}
var picks:Array=[]
var offered:Array=[]
var xp_at:Array=[]
var wounds:Array=[]
var heading_angle:=0.0
var frame_count:=0
var previous_xp:=0

func _xy(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func _xyz(v:Vector2)->Vector3:return Vector3(v.x,0,v.y)
func _drive(v:Vector2)->void:
	for a in ["move_left","move_right","move_up","move_down"]:Input.action_release(a)
	if absf(v.x)>.001:Input.action_press("move_right" if v.x>0 else "move_left",absf(v.x))
	if absf(v.y)>.001:Input.action_press("move_down" if v.y>0 else "move_up",absf(v.y))

func _birth(e:Node3D)->void:
	births[e.serial]=String(e.definition.id)

func _dead(e:Node3D,xp:int)->void:
	if births.has(e.serial) and e.is_dead() and not killed.has(e.serial):killed[e.serial]=xp

func _pick()->bool:
	_drive(Vector2.ZERO)
	var cards:Array=screen.offers.duplicate()
	var ids:Array=cards.map(func(d):return String(d.id))
	var unique:Dictionary={}
	for id in ids:unique[id]=true
	var pool:Dictionary=run_state.upgrades.owned()
	var expected_xp:int=[5,14,27][picks.size()]
	var actual_xp:int=run_state.experience.total_xp
	if not expect(cards.size()==3 and unique.size()==3 and cards.all(run_state.upgrades.is_eligible) and paused,"three distinct eligible normal cards in real paused popup"):return false
	if not expect(field.banked==actual_xp and actual_xp>=expected_xp and actual_xp>previous_xp and (killed.values().reduce(func(a,b):return a+b,0) as int)==field.dropped,"actual timer-born enemy deaths → XP orbs → bank → ordinary next rank"):return false
	var index:=0
	# All cards remain in the default pool, with all weights untouched. Use
	# a deterministic choice criterion (attack/speed first if present).
	for i in ids.size():
		if ids[i] in ["ritual_strength","frenzy","swift_feet","spirit_bolt","lunar_sickle"]:index=i;break
	var before:int=run_state.upgrades.level_of(cards[index].id)
	var id:String=ids[index]
	offered.append(ids);xp_at.append(actual_xp);previous_xp=actual_xp
	if not await click(screen._cards[index]):return false
	for i in 30:
		if not screen.is_open() and not paused:break
		await ticks(1)
	if not expect(run_state.upgrades.level_of(StringName(id))==before+1 and run_state.upgrades.owned().values().reduce(func(a,b):return a+b,0)==picks.size()+1 and not paused,"real mouse selection banks exactly one ordinary eligible rank and unpauses"):return false
	if not expect(run_state.upgrades.level_of(StringName(id))<=cards[index].max_level,"actual choice remains below its cap"):return false
	picks.append(id)
	print("NATURAL_LEVEL seed=",world.layout.seed," XP=",actual_xp," cards=",ids," chosen=",id," HP=",p.health.hp," born=",births.size()," kills=",killed.size()," hunt_game_s=",game.waves.run_time)
	return true

func _wish()->Vector2:
	var here:=_xy(p.global_position)
	var enemy:Node3D
	var best:=INF
	for e:Node3D in game.enemy_spawner.alive():
		if not is_instance_valid(e) or e.is_dead():continue
		var d:float=p.global_position.distance_to(e.global_position)
		if d<best and world.segment_clear(p.global_position,e.global_position,.18):enemy=e;best=d
	# Direct ordinary cast request uses the shipping manual-cast validation /
	# animation and real damage. Auto dagger remains fully enabled.
	if is_instance_valid(enemy) and best<4.9 and p.ritual_cast.is_available():
		p.try_ritual_cast((enemy.global_position-p.global_position).normalized())
	var goal:=Vector2.INF
	var nearest:=INF
	# Go to real unbanked XP when possible, unless a close melee enemy needs
	# room. No orb positions or values are ever modified.
	for i in field._pos.size():
		if field._pulled[i]!=0:continue
		var at:Vector3=field._pos[i]
		var d:=here.distance_to(_xy(at))
		if d<nearest and d<12. and world.segment_clear(p.global_position,at,.55):goal=_xy(at);nearest=d
	if is_instance_valid(enemy):
		var diff:=_xy(enemy.global_position)-here
		if best<1.3:
			var retreat:Vector2=-diff.normalized()
			if world.segment_clear(p.global_position,p.global_position+_xyz(retreat*1.6),.58):return retreat
		if best<3.0:return Vector2.ZERO if best>1.3 else -diff.normalized()*.4
		if goal==Vector2.INF and world.segment_clear(p.global_position,enemy.global_position,.55):
			goal=here+diff.normalized()*maxf(0.,diff.length()-2.35)
	if goal!=Vector2.INF:
		return (goal-here).normalized()*clampf((goal-here).length(),.2,1.)
	# Follow an ordinary curved tour inside open clearing if no reachable
	# foe/orb remains. Avoid pit and outside obstacle collisions.
	for j in 40:
		heading_angle+=.10
		var stop:=Vector2(cos(heading_angle),sin(heading_angle))*12.
		if here.distance_to(stop)>2.0 and world.segment_clear(p.global_position,_xyz(stop),.65):return (stop-here).normalized()
	return Vector2.ZERO

func _journey()->void:
	if not expect(_isolated(),"ordinary F5 with fresh isolated profile"):return
	root.size=Vector2i(1280,720)
	await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	var guide:=get_first_node_in_group("first_run_guide")
	run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	if language.current!=("en" if OS.get_cmdline_user_args().has("--run-seed=42") else "ru"):
		if not await click(guide._language):return
	p=game.player;world=root.get_node("World");screen=game.level_up;field=game.xp_field
	events.enemy_spawned.connect(_birth)
	events.enemy_died.connect(_dead)
	p.health.damaged.connect(func(amount:int,hp:int,src:Node):wounds.append({"game_s":game.waves.run_time,"hp":hp,"amount":amount}))
	if not await click(guide._skip) or not await hunt(game):return
	if not expect(game.waves.active and game.waves.allowed_kinds.is_empty() and p.auto_attack and run_state.experience.total_xp==0 and run_state.upgrades.owned().is_empty(),"fresh ordinary wave, exact zero XP/choices"):return
	while frame_count<36000 and picks.size()<3 and p.health.is_alive() and game.flow.state_name()=="HUNT":
		if screen.is_open():
			if not await _pick():return
		elif paused:
			# No offerings, settings or rerolls are involved.
			if not expect(false,"unexpected pause during ordinary first three levels"):return
		else:_drive(_wish())
		await ticks(1);frame_count+=1
	_drive(Vector2.ZERO)
	print("NATURAL_DECK_ENDPOINT seed=",world.layout.seed," XP=",run_state.experience.total_xp," born=",births.size()," kills=",killed.size()," HP=",p.health.hp," pos=",p.global_position," time=",game.waves.run_time)
	if not expect(picks.size()==3 and p.health.is_alive() and game.waves.active and game.waves.allowed_kinds.is_empty() and run_state.upgrades.owned().values().reduce(func(a,b):return a+b,0)==3,"three actually acquired ranks from live director and XP field, no scripted rarity or pool"):return
	print("NATURAL_DECK_SUMMARY ",JSON.stringify({"seed":world.layout.seed,"locale":language.current,"picks":picks,"cards":offered,"xp":xp_at,"final_xp":run_state.experience.total_xp,"born":births.size(),"killed":killed.size(),"dropped":field.dropped,"banked":field.banked,"hp":p.health.hp,"wounds":wounds,"hunt_game_s":game.waves.run_time}))
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,world.layout.seed]);quit(0)
