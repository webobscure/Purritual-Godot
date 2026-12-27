class_name CriticalGameplayJourneyTree
extends "res://tests/normal_ritual_journey.gd"
## Short mandatory CI journey: real configured F5, native guide/keyboard,
## actual spell commitment and pause, one unforced timer-born Normal catch,
## physical carry and real receipt. Full combat/route/boss matrix separate.
func _journey()->void:
	if not expect(_isolated(),"disposable configured ordinary F5"):return
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	w=root.get_node("World");p=game.player;run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	seed=run_state.run_seed
	requested_language="en" if seed%2==0 else "ru"
	var guide:=get_first_node_in_group("first_run_guide")
	if not expect(is_instance_valid(guide) and guide.is_open() and paused,"fresh visible grimoire is active on ordinary F5"):return
	if language.current!=requested_language and not await click(guide._language):return
	if not expect(language.current==requested_language and guide._title.tr(guide._title.text)!="","actual localized first page"):return
	events.cat_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):caught.append(c.get_instance_id()))
	events.cat_thrown.connect(func(c:Node3D):thrown.append(c.get_instance_id()))
	events.cat_sacrificed.connect(func(c:Node3D,_amount:int):accepted.append(c.get_instance_id()))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false
	game.enemy_spawner.clear() # isolate this short first-ritual check, no extra XP or bonus
	if not expect(run_state.is_ordinary_clearing() and game.pit.energy==0 and game.spawner._enabled and p.health.is_alive(),"ordinary stock HUNT with live cat timer and empty altar"):return
	var released: Array[bool] = []
	p.ritual_cast.gesture_release.connect(func():released.append(true))
	if not expect(p.ritual_cast.is_available(),"stock ritual cast ready"):return
	await key(KEY_C)
	if not expect(not p.ritual_cast.is_available(),"physical C starts real ritual cast cooldown"):return
	await ticks(18)
	if not expect(released.size()==1,"one real spell release after windup"):return
	await key(KEY_ESCAPE)
	if not expect(paused and game.get_node("PauseMenu").is_open(),"native pause opens and freezes run"):return
	var before: int = released.size()
	await key(KEY_C);await ticks(8)
	if not expect(paused and released.size()==before,"paused input cannot release another spell"):return
	await key(KEY_ESCAPE)
	if not expect(not paused,"native pause resumes ordinary HUNT"):return
	if not await _deliver("critical"):return
	if not expect(receipts.size()==1 and run_state.ledger.offerings==1 and run_state.ledger.deliveries==1 and actual_credit==3 and game.pit.energy==3,"one true delivery / three credit, no synthetic meter checkpoint"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
