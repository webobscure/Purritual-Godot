class_name BuildStylesJourneyTree
extends "res://tests/newcomer_journey.gd"
## 049 controlled equal-choice comparison, ordinary F5 + stock mechanics.
## Three separate disposable processes per style. The build fixture selects five
## *eligible* ranks through UpgradeManager.take rather than claiming lucky random
## offers. The route uses one tired-cat setup; crowd fixtures replace unrelated
## waves with identical legal placements and living AI; boss uses the existing
## debug summon/initial-position seam to compare a real phase-1 damage interval.
## No injected damage, health, immunity, combat timers, movement stats or forced
## attack/death. Both combat tasks use identical input rules for all three styles.
const BUILDS := {
	"speed": ["swift_feet","swift_feet","swift_feet","strong_arms","strong_arms"],
	"contact": ["ritual_strength","ritual_strength","ritual_strength","frenzy","frenzy"],
	"ritual": ["lunar_sickle","lunar_sickle","lunar_sickle","lunar_sickle","lunar_sickle"]
}
var game: Node
var p: CharacterBody3D
var world: Node
var style: String
var task: String
var elapsed := 0.0
var frame_count := 0
var measuring := false
var distance := 0.0
var prev: Vector3
var hits := 0
var accepted := 0
var damage_received := 0
var wounds: Array = []
var destroyed: Array = []
var placements: Array = []
var crowd: Array[Node3D] = []
var enemy_hps: Dictionary = {}
var enemy_sources: Dictionary = {}
var carry: Node3D
var carry_distance := 0.0
var report: Dictionary = {}

func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix+"="): return a.get_slice("=",1)
	return ""

func _count() -> void:
	if not measuring or paused: return
	elapsed += Engine.time_scale / float(Engine.physics_ticks_per_second)
	frame_count += 1
	distance += p.global_position.distance_to(prev)
	prev = p.global_position

func _begin() -> void:
	elapsed = 0.; frame_count = 0; distance = 0.; prev = p.global_position
	hits = 0; accepted = 0; damage_received = 0; wounds.clear(); report["hp_start"]=p.health.hp; measuring = true

func _finish() -> void:
	measuring = false
	_move(Vector2.ZERO)
	report.merge({"game_s":elapsed, "physics_frames":frame_count,"walked_m":distance,
		"hp_end":p.health.hp,"wounds":wounds.duplicate(true),
		"received":damage_received,"cast_requests_accepted":accepted})

func _move(v: Vector2) -> void:
	for a in ["move_left","move_right","move_up","move_down"]: Input.action_release(a)
	if absf(v.x)>.001: Input.action_press("move_right" if v.x>0 else "move_left",absf(v.x))
	if absf(v.y)>.001: Input.action_press("move_down" if v.y>0 else "move_up",absf(v.y))

func _xy() -> Vector2: return Vector2(p.global_position.x,p.global_position.z)
func _xyz(v: Vector2) -> Vector3: return Vector3(v.x,0,v.y)

func _walk(points: PackedVector2Array, loaded: bool) -> bool:
	for goal in points:
		var reached := false
		for i in 2400:
			if not p.health.is_alive() or (loaded and (not p.is_carrying() or carry.get_parent()!=p.carry_anchor)): return false
			var diff := goal-_xy()
			if diff.length()<.22:
				reached = true
				break
			_move(diff.normalized()*clampf(diff.length(),.22,1.0))
			await ticks(1)
		_move(Vector2.ZERO)
		if not reached:
			print("PATH BLOCK ",_xy()," to ",goal)
			return false
	return true

func _player_hit(amount: int, hp: int, source: Node) -> void:
	if not measuring: return
	var actual_lost:int = int(report.hp_start)-hp-damage_received
	damage_received += actual_lost
	wounds.append({"game_s":elapsed,"hp":hp,"amount":actual_lost,"reported_amount":amount,"source":str(source.definition.id) if is_instance_valid(source) and "definition" in source and source.definition!=null else (str(source.name) if is_instance_valid(source) else "none")})

func _hit(amount: int, remain: int, source: Node, serial: int) -> void:
	if not measuring: return
	var taken := int(enemy_hps[serial])-remain
	enemy_hps[serial] = remain
	hits += taken
	var tag: String = str(source.name) if is_instance_valid(source) else "none"
	enemy_sources[tag] = int(enemy_sources.get(tag,0))+taken

func _dead(_xp: int, serial: int) -> void:
	if measuring and not destroyed.has(serial): destroyed.append(serial)

func _observe(e: Node3D, serial:int) -> void:
	enemy_hps[serial] = e.health.hp
	e.health.damaged.connect(_hit.bind(serial))
	e.health.died.connect(func(): _dead(0,serial))

func _manual_cast(target: Node3D) -> void:
	# Production manual ritual entry point after aiming in real 3D space: the
	# same function that RMB calls. It validates phase/charges/cooldown and
	# schedules the actual release, not damage or hit injection.
	if not is_instance_valid(target) or not p.ritual_cast.is_available():return
	var aim := target.global_position-p.global_position
	aim.y=0.
	if aim.length()<=.001:return
	if p.try_ritual_cast(aim.normalized()): accepted+=1

func _select_build() -> bool:
	var taken: Array = []
	events.upgrade_taken.connect(func(id: StringName, rank:int): taken.append([String(id),rank]))
	for id in BUILDS[style]:
		var d: Resource = load("res://scripts/progression/upgrade_registry.gd").get_upgrade(StringName(id))
		if not expect(is_instance_valid(d) and run_state.upgrades.eligible().has(d) and run_state.upgrades.take(d),"one legal ordinary rank: "+id):
			return false
	if not expect(taken.size()==5 and run_state.upgrades.owned().values().reduce(func(a,b):return a+b,0)==5,"exactly five stock-manager choices and no additional modifiers"):return false
	report["picks"]=taken
	if not expect(p.health.hp==10 and p.health.max_hp==10,"same nominal and current HP after legal choices"):return false
	report["owned"]=run_state.upgrades.owned()
	return true

func _route() -> bool:
	var f: Dictionary = world.layout.forest_shortcut
	if not expect(not f.is_empty(),"real generated forest junction"):return false
	var approach: PackedVector2Array = f.approach
	var direct: PackedVector2Array=f.short
	var long_way: PackedVector2Array=f.long
	if not expect(await _walk(approach,false) and await _walk(long_way,false),"real outbound walk to identical far fork"):return false
	# Same test-only ordinary cat, tired at far fork (no hunting luck in this
	# traversal benchmark). It still uses actual E/capture attachment/throw.
	var cat_at: Vector3 = _xyz(direct[-1]+(direct[-2]-direct[-1]).normalized()*.60)
	var cat_reg:Script=load("res://scripts/cat/cat_registry.gd")
	if not expect(world.is_free(cat_at,.4),"ordinary cat fixture on valid trail"):return false
	carry=game.spawner._spawn_at(cat_at,cat_reg.get_species(&"normal_cat"))
	carry.state=carry.State.TIRED; carry._tired_ms=2000.
	var catch_ids: Array=[];var offer_ids: Array=[]
	events.cat_captured.connect(func(c:Node3D):catch_ids.append(c.serial))
	events.cat_sacrificed.connect(func(c:Node3D,_v:int):offer_ids.append(c.serial))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	var serial: int=carry.serial
	await key(KEY_E)
	for i in 150:
		if p.is_carrying(): break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor and catch_ids==[serial],"same-cat real E catch"):return false
	report["start"]=str(p.global_position)
	report["route_layout"]=[Array(direct).map(func(a):return str(a)),Array(approach).map(func(a):return str(a))]
	_begin()
	direct.reverse();approach.reverse()
	if not expect(await _walk(direct,true) and await _walk(approach,true),"loaded through same real cut and road"):return false
	if not expect(await _walk(PackedVector2Array([approach[-1].normalized()*5.45]),true),"walk facing real pit from approach"):return false
	carry_distance=distance
	await key(KEY_E)
	for i in 150:
		if not receipts.is_empty():break
		await ticks(1)
	_finish()
	if not expect(receipts.size()==1 and receipts[0].id==serial and receipts[0].source==&"manual_throw" and offer_ids==[serial] and game.pit.energy==3 and run_state.ledger.offerings==1,"one real same-cat delivery +3 energy"):return false
	report.merge({"carry_m":carry_distance,"energy":game.pit.energy,"serial":serial,"offering_source":receipts[0].source})
	return true

func _crowd_task() -> bool:
	# Fixed encounter in open clearing, far enough from pit collision. Real
	# enemies, no disabled AI; same actors/coordinates/HP in every profile.
	var site:=Vector3(0,0,9)
	if not expect(await walk_to(p,site,.15,600),"walk to crowd staging point"):return false
	p.global_position=site # <= .15 m exact fixture equalizes start coordinates
	p.velocity=Vector3.ZERO
	var reg:Script=load("res://scripts/enemy/enemy_registry.gd")
	var def:Resource=reg.get_enemy(&"shadow_creature")
	var offsets: Array[Vector3]=[Vector3(-1.5,0,2.1),Vector3(-.5,0,2.7),Vector3(.5,0,2.7),Vector3(1.5,0,2.1),Vector3(-1.0,0,3.8),Vector3(1.0,0,3.8)]
	for off in offsets:
		var at:=site+off
		if not expect(world.is_free(at,def.body_radius()+.15),"legal dense enemy position"):return false
		var e:Node3D=game.enemy_spawner.spawn(def,at)
		crowd.append(e);placements.append(str(at))
		_observe(e,e.serial)
	var initial: int=enemy_hps.values().reduce(func(a,b):return a+b,0)
	_begin()
	while elapsed<8.0 and frame_count<3600 and destroyed.size()<crowd.size() and p.health.is_alive():
		var target:Node3D;var best:=INF
		for e in crowd:
			if not is_instance_valid(e) or not e.health.is_alive():continue
			var d:float=p.global_position.distance_to(e.global_position)
			if d<best:best=d;target=e
		if is_instance_valid(target):
			_manual_cast(target)
			# Work the same short distance band in all builds. No avoidance or
			# targeting handicaps. Let stock auto blade attack current enemies.
			var dir:=Vector2(target.global_position.x,target.global_position.z)-_xy()
			_move(dir.normalized()*clampf((dir.length()-1.6)*1.3,-1.,1.) if dir.length()>.10 else Vector2.ZERO)
		await ticks(1)
	_finish()
	var remainder: int=enemy_hps.values().reduce(func(a,b):return a+b,0)
	report.merge({"initial_enemy_hp":initial,"remaining_enemy_hp":remainder,"damage":initial-remainder,"targets":crowd.size(),"killed":destroyed.size(),"positions":placements,"damage_sources":enemy_sources.duplicate(),"complete":destroyed.size()==crowd.size()})
	return expect(initial==180 and initial-remainder==hits and destroyed.size()>0 and report.hp_end==report.hp_start-damage_received and (elapsed>=8.0 or destroyed.size()==crowd.size() or not p.health.is_alive()),"authentic dense combat deaths, damage accounting and timed endpoint")

func _boss_task() -> bool:
	# Existing summon test seam; zero boss damage before sample. Start every
	# style in identical phase and standoff; active boss, ordinary Health.
	game.flow.boss_roster_trial=true
	game.flow.boss_trial_override=&"great_one"
	game.flow.debug_force_summon()
	for i in 1000:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=game.flow.boss
	if not expect(is_instance_valid(boss) and boss.boss_id()==&"great_one" and game.flow.state_name()=="BOSS_FIGHT" and boss.health.hp==boss.health.max_hp,"real full-health Great One, phase-one interval"):return false
	p.global_position=boss.global_position+Vector3.BACK*6.2
	p.velocity=Vector3.ZERO
	for i in 90:
		if Engine.time_scale>=.99 and boss.current_state_name()!="hit":break
		await ticks(1)
	var before:int=boss.health.hp
	_observe(boss,-1)
	_begin()
	while elapsed<12.0 and frame_count<6000 and p.health.is_alive() and boss.health.is_alive():
		var dir:=Vector2(boss.global_position.x,boss.global_position.z)-_xy()
		var radial:=dir.normalized()
		var move:=radial*clampf((dir.length()-6.2)/.7,-1.,1.)
		if boss.current_state_name()=="paw_swipe" and (boss.telegraph.visible or boss.hitbox.is_open()):
			move=(move*.6+radial.orthogonal()*.85).limit_length(1.)
		_move(move)
		_manual_cast(boss)
		await ticks(1)
	_finish()
	report.merge({"boss_start":before,"boss_end":boss.health.hp,"damage":before-boss.health.hp,"damage_sources":enemy_sources.duplicate(),"phase_end":boss.phase_index+1,"terminal_state":game.flow.state_name()})
	return expect(before-boss.health.hp==hits and before-boss.health.hp>0 and report.hp_end==report.hp_start-damage_received and (elapsed>=12.0 or not p.health.is_alive() or not boss.health.is_alive()),"actual boss health reduction/received damage and genuine timed endpoint")

func _journey() -> void:
	if not expect(_isolated(),"ordinary F5 with isolated disposable profile"):return
	style=_arg("--bench-build");task=_arg("--bench-task")
	if not expect(BUILDS.has(style) and task in ["route","crowd","boss"],"known benchmark variant"):return
	root.size=Vector2i(1280,720)
	await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	var guide:=get_first_node_in_group("first_run_guide")
	run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	if language.current!="en":
		if not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	p=game.player;world=root.get_node("World")
	report={"seed":world.layout.seed,"style":style,"task":task}
	if not expect(world.layout.seed==42 and p.health.hp==10 and p.auto_attack,"same seed, unaltered stock player/autoattack"):return
	# Isolate the fixture tasks themselves; not a claim about wave survival or
	# randomly granted builds. XP drops are ordinary but do not form more ranks.
	game.waves.active=false
	game.spawner.set_enabled(false)
	game.enemy_spawner.clear()
	for c in get_nodes_in_group("cats"):c.queue_free()
	game.xp_field.set_physics_process(false)
	await ticks(3)
	if not _select_build():return
	p.health.damaged.connect(_player_hit)
	physics_frame.connect(_count)
	var ok:=false
	match task:
		"route":ok=await _route()
		"crowd":ok=await _crowd_task()
		"boss":ok=await _boss_task()
	if not ok:return
	if not expect(run_state.upgrades.owned().values().reduce(func(a,b):return a+b,0)==5,"same five choices retained at endpoint"):return
	var sickle:Node=p.weapons.weapon(&"lunar_sickle")
	if is_instance_valid(sickle):
		report["sickle_rank"]=sickle.level
		report["sickle_accepted_hits"]=sickle.accepted_hits
		report["sickle_launches"]=sickle.launches
	print("STYLE_RESULT ",JSON.stringify(report))
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s/%s)"%[checks,style,task]);quit(0)
