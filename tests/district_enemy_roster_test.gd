extends Node
## D20-C. Real MAIN and WaveDirector; sample the actual picker at district
## centres, then ordinary physics-driven spawns at real free camera-tested points.
## The fixture supplies time/progress/position only; no replacement spawn code.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const ROSTER := preload("res://scripts/enemy/district_enemy_roster.gd")
const F := EnemyRegistry.SHADOW_CREATURE
const L := EnemyRegistry.FAST_SHADOW
const S := EnemyRegistry.SKELETON_CULTIST
const D := EnemyRegistry.TINY_DEMON
const LEGACY := [F, L, S, D]
const SPECIAL := [&"forest_rootsnarer",&"marsh_lantern",&"graveyard_bellringer",&"ruins_sentinel"]
const GATES := [90.0,120.0,165.0,195.0]
const DISTRICTS := [&"forest", &"swamp", &"graveyard", &"ruins"]
const N := 1800

var checks := 0
var failures := 0
var main: Node3D
var player: CharacterBody3D
var waves: WaveDirector
var spawner: EnemySpawner
var points: Dictionary = {}
var capture_births := false
var births: Array[Dictionary] = []

func check(label: String, yes: bool, detail := "") -> void:
	checks += 1
	if not yes:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if yes else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== NATIVE DISTRICT ENEMY ROSTERS (D20-C) ===")
	get_window().size = Vector2i(1280,720)
	Events.enemy_spawned.connect(_on_spawn)
	await _start(RunState.Mode.RUN, 642)
	_distribution()
	_rng_contract()
	_released_roster()
	_narrow_birth()
	await _live_roaming()
	await _live_caps()
	await _dispose()
	await _start(RunState.Mode.SLICE, 642)
	var before := spawner.alive_count()
	await _ticks(90)
	check("actual SLICE has no ordinary wave spawning or district enemy pressure", not waves.active and waves.spawned == 0 \
		and spawner.alive_count() == before and before == 0)
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _start(mode: RunState.Mode, seed: int) -> void:
	RunState.requested_mode = mode
	RunState.requested_seed = seed
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	for i in 240:
		if main.flow.state_name() == "HUNT":
			break
		await _ticks(1)
	check("actual entry scene reaches HUNT (%s)" % ["SLICE" if mode == RunState.Mode.SLICE else "RUN"], main.flow.state_name() == "HUNT")
	player = main.player
	player.auto_attack = false
	player.control_enabled = false
	player.health.grant_invulnerability(1e12)
	waves = main.waves
	spawner = main.enemy_spawner
	waves.active = false
	spawner.clear()
	main.spawner.set_enabled(false)
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	main.level_up.process_mode = Node.PROCESS_MODE_DISABLED
	main.blessing_screen.process_mode = Node.PROCESS_MODE_DISABLED
	main.modals.process_mode = Node.PROCESS_MODE_DISABLED
	points = {&"clearing": Vector3.ZERO}
	for district in World.layout.zones:
		var centre: Vector2 = district["centre"]
		points[district["id"]] = Vector3(centre.x,0,centre.y)
	await _ticks(2)

func _dispose() -> void:
	capture_births = false
	Pause.clear_all()
	HitStop.reset()
	if is_instance_valid(main):
		waves.active = false
		spawner.clear()
		get_tree().current_scene = self
		main.queue_free()
		while is_instance_valid(main):
			await get_tree().process_frame
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = -1
	await _ticks(2)

func _sample(zone: StringName, seconds: float, phase: WaveDirector.Phase, n: int) -> Dictionary:
	waves.run_time = seconds
	waves.phase = phase
	var counts := {F:0,L:0,S:0,D:0}
	for i in n:
		var kind := waves.pick_kind(points[zone])
		if kind != null:
			counts[kind.id] = int(counts.get(kind.id,0)) + 1
	return counts

func _share(counts: Dictionary, kind: StringName, n: int = N) -> float:
	return float(counts.get(kind,0))/float(n)

func _legacy_share(counts:Dictionary,kind:StringName)->float:
	var sum:=0
	for id in LEGACY: sum+=int(counts.get(id,0))
	return float(counts.get(kind,0))/maxf(1.0,float(sum))

func _expected(zone: StringName, seconds: float, breather: bool) -> Dictionary:
	var weights := {}
	var total := 0.0
	for kind in EnemyRegistry.all():
		var w: float = kind.spawn_weight(seconds,main.pit.fraction(),breather,zone) * ROSTER.multiplier(zone,kind.id)
		weights[kind.id] = w
		total += w
	for id in weights:
		weights[id] = float(weights[id])/maxf(total,0.0001)
	return weights

func _matches(counts: Dictionary, expected: Dictionary, n: int = N) -> bool:
	var total := 0
	for id in expected:
		total += int(counts.get(id,0))
		if absf(_share(counts,id,n)-float(expected[id])) > 0.045:
			return false
		if expected[id] == 0.0 and counts.get(id,0) != 0:
			return false
	return total == n

func _distribution() -> void:
	# Quiet test progress, not an offering: no level-up, rewards or extra wave.
	main.pit.energy = roundi(main.pit.target_energy * 0.45)
	var geography_ok := true
	for zone in points:
		geography_ok = geography_ok and World.zone_at(points[zone]) == zone
	check("all sampled district centres belong to their actual world zone", geography_ok)
	check("eight released archetypes; the original four caps and cat-theft mechanics unchanged", EnemyRegistry.all().size() == 8 \
		and EnemyRegistry.get_enemy(F).cap() == 0 and EnemyRegistry.get_enemy(L).cap() == 20 \
		and EnemyRegistry.get_enemy(S).cap() == 6 and EnemyRegistry.get_enemy(D).cap() == 3 \
		and EnemyRegistry.get_enemy(D).steals_cats and EnemyRegistry.get_enemy(D).weight_of(EnemyDefinition.Target.CARRIED_CAT) == 80.0 \
		and EnemyRegistry.get_enemy(L).attack_kind == &"lunge" and EnemyRegistry.get_enemy(S).attack_kind == &"ranged")
	var first_ok := true
	var gate_ok := true
	for zone in points:
		for t in [50.0,59.9]:
			var early := _sample(zone,t,WaveDirector.Phase.BUILDUP,60)
			first_ok = first_ok and early[F] == 60 and early[L] == 0 and early[S] == 0 and early[D] == 0
		var second := _sample(zone,89.9,WaveDirector.Phase.BUILDUP,120)
		var third := _sample(zone,149.9,WaveDirector.Phase.BUILDUP,120)
		gate_ok = gate_ok and second[D] == 0 and second[S] == 0 and third[S] == 0
	check("first minute everywhere remains familiar Feral; no premature specials", first_ok)
	check("no Demon before 90 s or Skeleton before 150 s anywhere",gate_ok)
	var mid2 := {}
	var mid3 := {}
	var theoretical_ok := true
	for zone in points:
		mid2[zone] = _sample(zone,120.0,WaveDirector.Phase.BUILDUP,N)
		mid3[zone] = _sample(zone,180.0,WaveDirector.Phase.BUILDUP,N)
		theoretical_ok = theoretical_ok and _matches(mid2[zone],_expected(zone,120,false)) \
			and _matches(mid3[zone],_expected(zone,180,false))
		print("DISTRICT_SAMPLE zone=%s at120=%s at180=%s" % [zone,str(mid2[zone]),str(mid3[zone])])
	check("18,000 actual picks from real zone points match weighted distributions and zero-weight exclusions", theoretical_ok)
	check("two minutes: forest rushes, swamp thieves, graveyard still common, ruins more lunges", \
		_legacy_share(mid2[&"forest"],L) > 0.10 and _legacy_share(mid2[&"swamp"],D) > 0.15 \
		and mid2[&"swamp"][L] == 0 and mid2[&"graveyard"][S] == 0 and _legacy_share(mid2[&"graveyard"],F) > 0.92 \
		and _legacy_share(mid2[&"ruins"],L) > 0.23 and _legacy_share(mid2[&"ruins"],L) > _legacy_share(mid2[&"forest"],L))
	var forest: Dictionary = mid3[&"forest"]
	var swamp: Dictionary = mid3[&"swamp"]
	var grave: Dictionary = mid3[&"graveyard"]
	var ruins: Dictionary = mid3[&"ruins"]
	check("three minutes: Feral woodland packs with Fast Shadows and no native Cultist", \
		_legacy_share(forest,F)>0.60 and _legacy_share(forest,L)>0.22 and forest[S]==0)
	check("three minutes: swamp has real cat-thief pressure and no native lunge/shooter", \
		_legacy_share(swamp,D)>0.22 and _legacy_share(swamp,D)>_legacy_share(forest,D)*4.0 and swamp[L]==0 and swamp[S]==0)
	check("three minutes: graveyard has real ranged Cultists and no native Fast Shadows", \
		_legacy_share(grave,S)>0.19 and grave[L]==0 and _legacy_share(grave,S)>_legacy_share(ruins,S)*2)
	check("three minutes: ruins mix lunges and ranged volleys instead of forest common packs", \
		_legacy_share(ruins,L)>0.33 and _legacy_share(ruins,S)>0.035 and _legacy_share(ruins,F)<_legacy_share(forest,F))
	check("roaming cat thieves remain eligible outside swamp, not a hard safe carry zone", \
		forest[D]>0 and grave[D]>0 and ruins[D]>0)
	var ample_grave := _sample(&"graveyard",300,WaveDirector.Phase.BUILDUP,N)
	check("later graveyard native Cultists become the dominant specialty before their global cap", _legacy_share(ample_grave,S)>0.50)
	var breath_ok := true
	for zone in points:
		var calm := _sample(zone,180,WaveDirector.Phase.BREATHER,N)
		breath_ok = breath_ok and _matches(calm,_expected(zone,180,true)) \
			and (N-int(calm[F])) < (N-int(mid3[zone][F])) * 0.70
	check("same local identities during breather but every special share thinned, no pacing buff", breath_ok)

# Direct diagnostics and the archive are separate from the live hunt table.
func _released_roster() -> void:
	var archive := preload("res://scripts/bestiary/catalog.gd").new()
	var released := EnemyRegistry.all().map(func(d:EnemyDefinition)->StringName:return d.id)
	var frozen := EnemyRegistry.archive_v1().map(func(d:EnemyDefinition)->StringName:return d.id)
	check("four natives released and now archived without expanding frozen v1 cohort", released.size()==8 and EnemyRegistry.all_registered().size()==8 and frozen==LEGACY and archive.pages.size()==16 and archive.shelves[1].size()==8 and SPECIAL.all(func(id:StringName)->bool:return released.has(id) and archive.pages.has("enemy/"+String(id))))
	var rng:=RunState.rng(RunState.STREAM_WAVE_KINDS)
	var state:=rng.state
	var prev_t:=waves.run_time
	var prev_phase:=waves.phase
	waves.phase=WaveDirector.Phase.BUILDUP
	var gated:=true
	var exclusive:=true
	var seen:={}
	for j in SPECIAL.size():
		var id:StringName=SPECIAL[j]
		var d:=EnemyRegistry.get_enemy(id)
		for zone in points:
			waves.run_time=GATES[j]-.01
			gated=gated and d.spawn_weight(waves.run_time,1.0,false,zone)==0
			for i in 48: gated=gated and waves.pick_kind(points[zone]).id!=id
		waves.run_time=GATES[j]+45
		var census:=_sample(DISTRICTS[j],waves.run_time,waves.phase,N)
		check("first natural window for "+String(id),int(census.get(id,0))>0 and _share(census,id)<.40,"%d/%d at %.0fs"%[int(census.get(id,0)),N,waves.run_time])
		exclusive=exclusive and ROSTER.multiplier(&"unknown",id)==0
	for zone in points:
		for i in 640:
			waves.run_time=900
			var picked:=waves.pick_kind(points[zone])
			if SPECIAL.has(picked.id):
				exclusive=exclusive and zone==DISTRICTS[SPECIAL.find(picked.id)]
				seen[picked.id]=true
	check("all staggered gates exclude specialties even at full ritual progress before unlock",gated)
	check("ordinary mature picks all four in their home zone only, no clearing/unknown leak",exclusive and seen.size()==4)
	for id:StringName in SPECIAL:
		waves.allowed_kinds.assign([id])
		var pick:=waves.pick_kind(points[&"clearing"])
		check("explicit diagnostic can still select "+String(id),pick!=null and pick.id==id)
	waves.allowed_kinds.clear()
	waves.run_time=prev_t
	waves.phase=prev_phase
	rng.state=state

func _narrow_birth() -> void:
	# Predict the ordinary next unseen candidate. Add a real registered thin
	# solid whose circle fits the default .70 but not the Sentinel's .87.
	var points_rng:=RunState.rng(RunState.STREAM_WAVE_POINTS)
	var kinds_rng:=RunState.rng(RunState.STREAM_WAVE_KINDS)
	var keep_point:=points_rng.state
	var keep_kind:=kinds_rng.state
	var keep_time:=waves.run_time
	waves.run_time=300
	waves.allowed_kinds.assign([&"ruins_sentinel"])
	var at:=Vector3.INF
	var pre:=keep_point
	for i in 64:
		pre=points_rng.state
		at=waves.spawn_point()
		if at!=Vector3.INF and World.is_free(at,1.3):break
	var after:=points_rng.state
	if at==Vector3.INF or not World.is_free(at,1.3):
		check("predicted real spawn ring admits wide test site",false)
	else:
		var body:=StaticBody3D.new()
		var hit:=CollisionShape3D.new()
		var pillar:=CylinderShape3D.new();pillar.radius=.20;pillar.height=1.6
		hit.shape=pillar;hit.position.y=.8;body.add_child(hit)
		main.add_child(body)
		body.global_position=at+Vector3.RIGHT*.99
		World.add_obstacle(body.global_position,.20)
		points_rng.state=pre
		var copy:=RandomNumberGenerator.new();copy.state=kinds_rng.state;copy.randf()
		var before:=spawner.alive_count()
		var spawned:=waves.spawned
		var fail_count:=waves.spawn_failures
		check("one predicted valid ordinary point is too narrow for actual Sentinel; no reroll or phantom birth",World.is_free(at,.70) and not World.is_free(at,.87) and waves._spawn_one()==null and spawner.alive_count()==before and waves.spawned==spawned and waves.spawn_failures==fail_count+1 and points_rng.state==after and kinds_rng.state==copy.state)
		World.remove_obstacle(body.global_position,.20);body.queue_free()
	waves.allowed_kinds.clear()
	waves.run_time=keep_time
	points_rng.state=keep_point
	kinds_rng.state=keep_kind

func _legacy_pick(at: Vector3, rng: RandomNumberGenerator, native:=false) -> StringName:
	var kinds := EnemyRegistry.archive_v1()
	kinds.sort_custom(func(a: EnemyDefinition,b: EnemyDefinition) -> bool: return String(a.id)<String(b.id))
	var zone := World.zone_at(at)
	var weights := []
	var total := 0.0
	for kind in kinds:
		var w: float = kind.spawn_weight(waves.run_time,main.pit.fraction(),waves.phase==WaveDirector.Phase.BREATHER,zone)
		if native:
			w*=ROSTER.multiplier(zone,kind.id)
			if kind.id==L and zone==&"forest" and waves.phase!=WaveDirector.Phase.BREATHER and WorldLayout.WINDFALL.on_game_trail(World.layout.forest_shortcut,Vector2(at.x,at.z)):w*=3.0
		weights.append(w)
		total += w
	var roll := rng.randf()*total
	for i in kinds.size():
		roll -= weights[i]
		if roll <= 0.0 and weights[i]>0.0:
			return kinds[i].id
	return kinds[-1].id

func _rng_contract() -> void:
	waves.run_time = 180.0
	waves.phase = WaveDirector.Phase.BUILDUP
	var kinds_rng := RunState.rng(RunState.STREAM_WAVE_KINDS)
	var copy := RandomNumberGenerator.new()
	copy.seed = kinds_rng.seed
	copy.state = kinds_rng.state
	var exact := true
	for i in 128:
		var expected := _legacy_pick(points[&"clearing"],copy)
		var actual := waves.pick_kind(points[&"clearing"])
		exact = exact and actual != null and actual.id==expected and kinds_rng.state==copy.state
	check("clearing uses byte-for-byte old seeded choice rule, one draw per pick", exact)
	var old_matches:=true
	for t in [50.,89.99]:
		waves.run_time=t
		for zone in points:
			for i in 128:
				var prior:=_legacy_pick(points[zone],copy,true)
				var now:=waves.pick_kind(points[zone])
				old_matches=old_matches and now!=null and prior==now.id and copy.state==kinds_rng.state
	check("all early native districts exactly reproduce original four picker and RNG state",old_matches)
	waves.run_time=180
	var state := kinds_rng.state
	var streams := [RunState.rng(RunState.STREAM_WAVES),RunState.rng(RunState.STREAM_WAVE_POINTS), \
		RunState.rng(RunState.STREAM_WAVE_RELOCATE),RunState.rng(RunState.STREAM_CATS_SPAWN)]
	var before := streams.map(func(r: RandomNumberGenerator) -> int: return r.state)
	var seq := []
	copy.state = state
	for i in 160:
		seq.append(waves.pick_kind(points[DISTRICTS[i%4]]).id)
		copy.randf()
	check("native picker still spends exactly one kind-stream draw, no point/wave/cat stream draws", \
		kinds_rng.state==copy.state and before==streams.map(func(r: RandomNumberGenerator) -> int: return r.state))
	kinds_rng.state = state
	var replay := []
	for i in 160:
		streams[1].randf()
		streams[3].randf()
		replay.append(waves.pick_kind(points[DISTRICTS[i%4]]).id)
	check("same seed/state and actual districts reproduce identical ordered kind picks despite unrelated RNG", seq==replay)
	waves.allowed_kinds = [S]
	waves.run_time = 180
	check("explicit sole-kind diagnostic can still select non-native Skeleton in forest", waves.pick_kind(points[&"forest"]).id==S)
	waves.run_time = 140
	copy.state = kinds_rng.state
	copy.randf()
	check("diagnostic sole-kind remains locked before old gate and still consumes one draw", \
		waves.pick_kind(points[&"forest"])==null and kinds_rng.state==copy.state)
	waves.allowed_kinds.clear()
	waves.run_time = 180

func _free_near(at: Vector3) -> Vector3:
	if World.is_free(at,1.0) and World.is_inside(at,2.0):
		return at
	for radius in [1.0,2.0,3.0,4.0,5.0]:
		for i in 16:
			var angle := TAU*float(i)/16.0
			var candidate := at+Vector3(cos(angle)*radius,0,sin(angle)*radius)
			if World.is_free(candidate,1.0) and World.is_inside(candidate,2.0):
				return candidate
	return Vector3.ZERO

func _place(at: Vector3) -> void:
	player.global_position = _free_near(at)
	player.velocity = Vector3.ZERO
	player._knockback = Vector3.ZERO

func _on_spawn(enemy: Node3D) -> void:
	if not capture_births:
		return
	var at := enemy.global_position
	var zone := World.zone_at(at)
	var id: StringName = enemy.definition.id
	var counts := {}
	for e in spawner.alive():
		counts[e.definition.id] = int(counts.get(e.definition.id,0))+1
	var in_caps := spawner.alive_count() <= WaveDirector.HARD_CAP
	for kind in EnemyRegistry.all():
		in_caps = in_caps and (kind.cap() <= 0 or int(counts.get(kind.id,0))<=kind.cap())
	var from := player.global_position
	var dist := Vector2(at.x-from.x,at.z-from.z).length()
	var legal_ground: bool = at.is_finite() and is_zero_approx(at.y) and World.is_inside(at,1.5) \
		and World.is_free(at,enemy.definition.body_radius()+0.19) \
		and dist>=WaveDirector.SPAWN_RING.x-0.01 and dist<=WaveDirector.SPAWN_RING.y+0.01 \
		and Vector2(at.x-main.pit.global_position.x,at.z-main.pit.global_position.z).length() >= Balance.pit_radius()+WaveDirector.PIT_CLEARANCE-0.01 \
		and not waves.is_visible(at)
	var native: bool = ROSTER.multiplier(zone,id)>0.0 and enemy.definition.spawn_weight(waves.run_time,main.pit.fraction(), \
		waves.phase==WaveDirector.Phase.BREATHER,zone)>0.0
	births.append({"at":at,"zone":zone,"player_zone":World.zone_at(from),"id":id,"legal_ground":legal_ground, \
		"native":native,"in_caps":in_caps})

func _prepare_live(seconds: float) -> void:
	# Pick a real non-breather time near the requested game age, rather than
	# altering the schedule or budget. Broad live sample spans several positions.
	while waves.phase_at(seconds)[0] == WaveDirector.Phase.BREATHER:
		seconds += 0.5
	waves.run_time = seconds
	waves._budget = 0.0
	waves._upkeep = 100.0   # no relocation during short birth-only sample
	waves.active = true

func _live_roaming() -> void:
	var started_energy: int = main.pit.energy
	births.clear()
	capture_births = true
	for zone in [&"clearing",&"forest",&"swamp",&"graveyard",&"ruins"]:
		_place(points[zone])
		await _ticks(3)
		var before := births.size()
		_prepare_live(180.0)
		for i in 360:
			if births.size()>=before+8:
				break
			await _ticks(1)
		waves.active = false
		spawner.clear()
		await _ticks(2)
	capture_births = false
	var by_zone := {}
	var by_kind := {}
	var cross := 0
	var ground_ok := true
	var native_ok := true
	var caps_ok := true
	for b in births:
		by_zone[b.zone] = int(by_zone.get(b.zone,0))+1
		by_kind[b.id] = int(by_kind.get(b.id,0))+1
		cross += int(b.zone!=b.player_zone)
		ground_ok = ground_ok and b.legal_ground
		native_ok = native_ok and b.native
		caps_ok = caps_ok and b.in_caps
	print("NATIVE_LIVE births=%d zones=%s kinds=%s cross=%d" % [births.size(),str(by_zone),str(by_kind),cross])
	check("real timed wave spawns reach all four native districts during middle-run traversal", \
		births.size()>=28 and DISTRICTS.all(func(zone: StringName) -> bool: return int(by_zone.get(zone,0))>0))
	check("every actual spawn obeys its own accepted ground district, not player district",native_ok and cross>0 \
		and by_kind.size()>=3,"%d births across player border" % cross)
	check("all real births unseen, on free ground and normal spawn ring/pit distance",ground_ok)
	check("actual timed births retain global and per-kind caps and max 3/tick (no free XP or energy)", caps_ok \
		and waves.max_spawned_in_a_tick <= WaveDirector.MAX_PER_TICK and RunState.ledger.offerings == 0 \
		and RunState.experience.total_xp == 0 and main.pit.energy == started_energy)
	# Existing pursuers are actors, not a district skin. Their identity is kept
	# even when normal relocation brings one through a different district.
	var demon := spawner.spawn(EnemyRegistry.get_enemy(D),_free_near(points[&"swamp"]))
	demon.set_physics_process(false)
	var serial := demon.serial
	demon.teleport_to(_free_near(points[&"forest"]))
	check("roaming thief keeps real definition, serial and steal appetite when crossing district", \
		demon.serial==serial and demon.definition.id==D and demon.definition.steals_cats \
		and demon.definition.weight_of(EnemyDefinition.Target.CARRIED_CAT)==80.0)
	spawner.clear()
	await _ticks(2)

func _live_caps() -> void:
	_place(Vector3(0,0,8))
	var slots := []
	for x in range(-10,11,2):
		for z in range(-10,11,2):
			var at := Vector3(x,0,z)
			if at.length()>4.5 and World.is_free(at,0.7):
				slots.append(at)
	var index := 0
	for id in [L,S,D]+SPECIAL:
		var definition := EnemyRegistry.get_enemy(id)
		for i in definition.cap():
			var e := spawner.spawn(definition,slots[index%slots.size()])
			e.set_physics_process(false)
			index += 1
	await _ticks(2)
	waves.run_time = 900
	waves.phase = WaveDirector.Phase.BUILDUP
	var only_feral := true
	for zone in points:
		for i in 24:
			var picked := waves.pick_kind(points[zone])
			only_feral = only_feral and picked!=null and picked.id==F
	check("all specialties at their true live global caps, every district still picks Feral", \
		spawner.alive_count()==40 and only_feral)
	for id:StringName in [L,S,D]+SPECIAL:
		waves.allowed_kinds.assign([id])
		check("diagnostic cannot exceed actual cap for "+String(id),waves.pick_kind(points[&"forest"])==null)
	waves.allowed_kinds.clear()
	births.clear()
	capture_births = true
	_prepare_live(900)
	for i in 300:
		if births.size()>=6:
			break
		await _ticks(1)
	waves.active = false
	capture_births = false
	check("actual wave fills normal vacancy with legal common enemies when every specialty is capped", births.size()>=6 \
		and births.all(func(b: Dictionary) -> bool: return b.id==F and b.native and b.in_caps and b.legal_ground))
	spawner.clear()
	await _ticks(2)
