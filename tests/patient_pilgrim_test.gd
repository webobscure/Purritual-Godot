extends Node3D
## Historical pool and the precise one-notice rule on actual Cat scenes. The F5
## journey separately earns the choice through real deliveries and uses E.
const CAT := preload("res://scenes/entities/cat.tscn")
const PLAYER := preload("res://scenes/entities/player.tscn")
const ID := BlessingRegistry.PATIENT_PILGRIM
const OLD := [&"consecrated_ground",&"ghost_whisperer",&"heavy_devotion",&"purring_snare",&"salt_circle",&"scent_of_the_offered",&"the_pit_remembers",&"warding_bell"]
const FIRST := {77:[&"ghost_whisperer",&"purring_snare",&"scent_of_the_offered"],515:[&"consecrated_ground",&"salt_circle",&"purring_snare"],2026:[&"consecrated_ground",&"heavy_devotion",&"ghost_whisperer"]}
var checks:=0
var failures:=0
var p:Node3D
var world:Node3D

func check(label:String,ok:bool,detail:="") -> void:
	checks+=1
	if not ok:failures+=1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL",label,detail])

func ticks(n:int) -> void:
	for i in n:await get_tree().physics_frame

func ids(a:Array) -> Array:
	return a.map(func(d:BlessingDefinition):return d.id)

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _start(mode:RunState.Mode=RunState.Mode.RUN,seed:=77) -> void:
	RunState.requested_mode=mode;RunState.requested_seed=seed;RunState.begin_run(mode,seed)

func _registry() -> void:
	var d:=BlessingRegistry.get_blessing(ID)
	check("explicit frozen D1 eight and all twelve unique definitions",ids(BlessingRegistry.original())==OLD and ids(BlessingRegistry.all()).size()==12 and d!=null)
	check("new card rank one HUNT relative weight and after-prior gate",d.max_level==1 and d.tags==[BlessingDefinition.Tag.HUNT] and d.weight==1.0 and d.requires_prior_blessing and not d.requires_leash)
	for seed in FIRST:
		_start(RunState.Mode.RUN,seed)
		var m:=RunState.blessings
		var rng:=RunState.rng(RunState.STREAM_BLESSINGS)
		var before:=rng.state
		check("first RUN pool and direct take gate seed %d"%seed,ids(m.eligible())==OLD and not m.take(d) and rng.state==before)
		check("exact old first D2 seed %d snapshot"%seed,ids(m.offers())==FIRST[seed])
		m.take(BlessingRegistry.get_blessing(BlessingRegistry.WARDING_BELL))
		check("next RUN choice admits Patient as ninth, not locked leash cards",ids(m.eligible()).size()==9 and m.is_eligible(d) and m.eligible().all(func(e:BlessingDefinition):return e.weight==1.0))
		var old_rng:=RunState.rng(RunState.STREAM_UPGRADES).state
		var totals:Dictionary={}
		var hit:=0
		for i in 2000:
			var list:=ids(m.offers())
			if ID in list:hit+=1
			for id in list:totals[id]=int(totals.get(id,0))+1
		check("ordinary equal-weight later pool (all nine sampled, no XP RNG)",totals.size()==9 and hit>=540 and hit<=800 and totals.values().all(func(n:int):return n>=540 and n<=800) and RunState.rng(RunState.STREAM_UPGRADES).state==old_rng,str(totals))
		check("one rank accepted once, then not offered",m.take(d) and not m.take(d) and m.level_of(ID)==1 and not ID in ids(m.eligible()))
	for mode in [RunState.Mode.SLICE,RunState.Mode.PRACTICE]:
		_start(mode)
		RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.WARDING_BELL))
		check("%s cannot obtain Patient even after direct prior blessing"%RunState.mode_name(),not RunState.blessings.take(d) and not RunState.blessings.is_eligible(d) and not BlessingRules.patient_alert_enabled())

func _cat(species:StringName,at:Vector3) -> Node3D:
	var c:=CAT.instantiate()
	c.definition=CatRegistry.get_species(species);c.personality_id=CatPersonality.COWARD
	world.add_child(c);c.global_position=at
	return c

func _wait_alert(c:Node3D) -> bool:
	for i in 120:
		if c.state==c.State.ALERT:return true
		await ticks(1)
	return false

func _run() -> void:
	_registry();_start()
	World.use_layout(WorldLayout.new())
	world=Node3D.new();world.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(world)
	p=PLAYER.instantiate();world.add_child(p);p.control_enabled=false;p.global_position=Vector3(0,0,8)
	var d:=BlessingRegistry.get_blessing(ID)
	var c:=_cat(CatRegistry.NORMAL,Vector3(2,0,8))
	check("pre-choice actual natural alert uses old timing",await _wait_alert(c) and is_equal_approx(c._timer,BlessingRules.CAT_ALERT_S) and not c._patient_notice_used)
	var old_timer:float=c._timer
	RunState.blessings.take(BlessingRegistry.get_blessing(BlessingRegistry.WARDING_BELL));RunState.blessings.take(d)
	check("choice never mutates an alert already underway",c._timer==old_timer and not c._patient_notice_used)
	c.queue_free();await ticks(2)
	var manual:=_cat(CatRegistry.NORMAL,Vector3(2,0,8))
	manual._alert() # Exact external call used by Player._try_catch, before AI tick.
	check("explicit grab alarm is original duration, never steals natural benefit",manual._timer==BlessingRules.CAT_ALERT_S and not manual._patient_notice_used)
	manual.queue_free();await ticks(2)
	var ghost:=_cat(CatRegistry.GHOST,Vector3(2,0,8))
	var phase:CatAbility=ghost.abilities[0]
	phase._set_ethereal(true)
	check("real Ghost alert can be long yet ethereal and uncatchable",await _wait_alert(ghost) and ghost._timer==BlessingRules.PATIENT_ALERT_S and ghost._patient_notice_used and not ghost.can_be_caught() and not ghost.is_rescue_protected())
	var saved_timer:float=ghost._timer
	var rng:int=ghost._rng.state
	Pause.request(&"test_patience");await ticks(60)
	check("ordinary pause freezes real cat clock with no ability RNG mutation",ghost._timer==saved_timer and ghost._rng.state==rng)
	Pause.release(&"test_patience")
	ghost.queue_free();await ticks(2)
	var fresh:=_cat(CatRegistry.NORMAL,Vector3(2,0,8))
	check("new identity independently receives its first natural opening",await _wait_alert(fresh) and fresh._timer==BlessingRules.PATIENT_ALERT_S and fresh._patient_notice_used)
	var rng_state:int=fresh._rng.state
	await ticks(20)
	check("no extra cat RNG or catch/stamina changes during extended alert",fresh.state==fresh.State.ALERT and fresh._rng.state==rng_state and fresh._stamina_ms==fresh._stamina_full_ms and fresh.catch_windup_factor()==Balance.CATCH_WINDUP_BASE_SHARE+fresh.definition.catch_difficulty*Balance.CATCH_WINDUP_PER_DIFFICULTY)
	var stable:int=fresh.get_instance_id()
	check("actual ownership can still take cat in opening",fresh.capture() and fresh.attach_to(p.carry_anchor))
	fresh.drop_at(Vector3(2,0,8));await ticks(1)
	check("same captured and dropped identity has no second long notice",fresh.get_instance_id()==stable and fresh._patient_notice_used and fresh.state==fresh.State.ALERT and fresh._timer==BlessingRules.CAT_ALERT_S)
	print("checks: %d    failures: %d\nRESULT: %s" % [checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
