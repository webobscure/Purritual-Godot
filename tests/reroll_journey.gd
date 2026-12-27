class_name RerollJourneyTree
extends "res://tests/gamepad_menu_journey.gd"
## Real F5, ordinary timer-born cat, real E capture and ballistic offering.
## Fixtures: isolate waves and award the exact XP for levels; no fake ledger
## delivery or token. An explicit late pool fixture covers the bounded repeat
## fallback independently of the ordinary seeded offer sequence.
var game:Node
var screen:Node
var manager:RefCounted
var captured:Array[int]=[]
var accepted:Array[int]=[]

func ids(cards:Array)->Array[StringName]:
	var out:Array[StringName]=[]
	for d:UpgradeDefinition in cards: out.append(d.id)
	return out

func _weighted(count:int,left:Array,rng:RandomNumberGenerator)->Array:
	# Independent mirror of the published rarity*weight rule. Do not borrow the
	# production draw or change the live stream to predict the result.
	var out:=[]
	while out.size()<count and not left.is_empty():
		var total:=0.
		for d:UpgradeDefinition in left:total+=[60.0,28.0,10.0,2.0][d.rarity]*d.weight
		var roll:=rng.randf()*total
		var chosen:UpgradeDefinition=left[-1]
		for d:UpgradeDefinition in left:
			roll-=[60.0,28.0,10.0,2.0][d.rarity]*d.weight
			if roll<=0.:chosen=d;break
		out.append(chosen);left.erase(chosen)
	return out

func prediction(state_value:int,old:Array[StringName])->Dictionary:
	var copy:=RandomNumberGenerator.new();copy.state=state_value
	var available:Array=manager.eligible()
	var outsiders:=available.filter(func(d:UpgradeDefinition)->bool:return not old.has(d.id))
	var picked:=_weighted(3,available,copy)
	var repeated:=not old.is_empty() and picked.size()==old.size() and ids(picked).all(func(x:StringName)->bool:return old.has(x))
	if repeated:picked[-1]=_weighted(1,outsiders,copy)[0]
	return {"ids":ids(picked),"state":copy.state,"fallback":repeated}

func _open_level()->bool:
	if not screen.is_open():run_state.experience.add_xp(run_state.experience.to_next()-run_state.experience.xp)
	for i in 200:
		if screen.is_open():
			await ticks(28)
			return true
		await ticks(1)
	return false

func _same(old:Array[StringName],state_value:int,used:=false)->bool:
	return screen.is_open() and paused and ids(screen.offers)==old and manager.reroll_used==used and run_state.rng(run_state.STREAM_UPGRADES).state==state_value

func _mouse_at(at:Vector2)->void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new();e.position=at;e.global_position=at;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)

func _reachable(c:Control)->bool:
	return c.is_visible_in_tree() and root.get_visible_rect().grow(1.).encloses(c.get_global_rect())

func _layouts()->bool:
	for large in [false,true]:
		root.get_node("Accessibility").choose_large_text(large)
		for dims in [Vector2i(850,480),Vector2i(1280,720)]:
			root.size=dims;await ticks(8)
			var ok:=_reachable(screen._hint) and _reachable(screen._reroll_button)
			for c:Button in screen._cards:
				ok=ok and _reachable(c) and c._col.get_combined_minimum_size().y<=c._col.size.y+2 and c._col.get_combined_minimum_size().x<=c._col.size.x+2
				ok=ok and c.get_global_rect().end.y<=screen._hint.get_global_rect().position.y+1
			if not expect(ok,"actual %s large=%s: three cards, text, hint and reroll fit without overlap"%[dims,large]):return false
			if not await click(screen._reroll_button):return false
			var prompt:Rect2=screen._reroll_prompt.get_global_rect()
			var no:Rect2=screen._reroll_no.get_global_rect();var yes:Rect2=screen._reroll_yes.get_global_rect()
			if not expect(screen._confirming_reroll and screen._reroll_no.has_focus() and _reachable(screen._reroll_prompt) and _reachable(screen._reroll_no) and _reachable(screen._reroll_yes) and not no.intersects(yes) and prompt.end.y<=no.position.y+1 and prompt.end.y<=yes.position.y+1,"actual %s large=%s: explicit confirm/cancel fit, default Cancel"%[dims,large]):return false
			await key(KEY_ESCAPE)
			if not expect(not screen._confirming_reroll and screen._reroll_button.has_focus(),"ESC restores same footer focus"):return false
	root.size=Vector2i(850,480);await ticks(4)
	return true

func _boot_current()->bool:
	game=await arrival(MAIN)
	if game==null or not await hunt(game):return false
	# Combat isolation only: the regular cat timer and all player/cat physics
	# stay live. The actual level-up queue is exercised via explicit XP below.
	game.waves.active=false;game.enemy_spawner.clear()
	screen=game.level_up;manager=run_state.upgrades
	return true

func _deliver()->bool:
	var before:int=run_state.ledger.deliveries
	if not expect(await _pursue_cat(game),"actual E catches a naturally timer-born cat"):return false
	var p:Node3D=game.player
	var id:int=p._carried_cat.get_instance_id()
	var start:Vector3=p.global_position
	var approach:=Vector3.ZERO
	var axis_index:=0 if absf(start.x)>absf(start.z) else 2
	approach[axis_index]=10.*signf(start[axis_index])
	if not expect(await walk_to(p,approach,.40,1000) and await walk_to(p,Vector3.ZERO,7.05),"carried that cat to genuine pit approach"):return false
	await key(KEY_E);await ticks(100)
	return expect(run_state.ledger.deliveries==before+1 and receipts[-1].source==&"manual_throw" and accepted[-1]==id and game.pit.energy>0,"one actual accepted manual throw unlocks the refusal")

func _fresh()->bool:
	var prev:int=run_state.run_number
	await key(KEY_R);await ticks(20)
	if not await _boot_current():return false
	return expect(run_state.run_number!=prev and not manager.reroll_used and run_state.ledger.deliveries==0 and not screen.is_open() and not paused,"restart has fresh locked refusal, empty ledger and no stale pause")

func _journey()->void:
	if not expect(_isolated(),"real F5 on a disposable profile"):return
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	var seed:int=run_state.run_seed
	requested_language="en" if seed==42 else "ru"
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip):return
	if not await _boot_current():return
	events.cat_captured.connect(func(c:Node3D):captured.append(c.get_instance_id()))
	events.cat_sacrificed.connect(func(c:Node3D,_value:int):accepted.append(c.get_instance_id()))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	var rng:RandomNumberGenerator=run_state.rng(run_state.STREAM_UPGRADES)
	var expected:=prediction(rng.state,[])
	if not expect(await _open_level(),"actual pre-delivery level modal opens"):return
	var old:=ids(screen.offers);var before:=rng.state
	if not expect(old==expected.ids and rng.state==expected.state and manager.reroll_status(screen.offers)==&"locked" and not screen._reroll_button.visible and _reachable(screen._reroll_status),"unchanged first seeded offers; real delivery prerequisite visibly locked"):return
	var locked_copy:="Брось кота в алтарь, чтобы открыть один переброс за забег." if requested_language=="ru" else "Throw a cat into the pit to unlock one reroll this run."
	if not expect(language.current==requested_language and screen._reroll_status.text==locked_copy,"actual localized prerequisite in "+requested_language):return
	await key(KEY_DOWN);await press(DOWN)
	if not expect(_same(old,before) and manager.reroll(screen.offers).is_empty() and rng.state==before and not screen._reroll_button.has_focus(),"locked attempt cannot focus, consume or draw"):return
	await key(KEY_1)
	if not expect(not screen.is_open() and not paused,"selection still mandatory and normal 1 choice resumes"):return
	if not await _deliver():return
	if not expect(await _open_level() and manager.reroll_status(screen.offers)==&"ready" and _reachable(screen._reroll_button),"subsequent level offers exactly one earned refusal"):return
	old=ids(screen.offers);before=rng.state
	var ready_copy:="Переброс карт · 1 раз" if requested_language=="ru" else "Reroll cards · 1 left"
	if not expect(screen._reroll_button.tr(screen._reroll_button.text)==ready_copy,"actual localized earned button in "+requested_language):return
	var owned:Dictionary=manager.owned();var xp:int=run_state.experience.total_xp;var pit:int=game.pit.energy
	var pending:int=run_state.experience.pending;var level:int=run_state.experience.level
	var at:Vector3=game.player.global_position
	var original_pool:Callable=manager.pool
	var same_pool:Array=screen.offers.duplicate()
	manager.pool=func():return same_pool.duplicate()
	if not expect(manager.reroll_status(screen.offers)==&"unavailable" and manager.reroll(screen.offers).is_empty() and _same(old,before),"exhausted equal-only deck keeps the token and exact RNG"):return
	if not await click(screen._reroll_button):return
	if not expect(not screen._confirming_reroll and _same(old,before),"a stale visible button cannot spend an unavailable deck"):return
	manager.pool=original_pool
	if not await _layouts():return
	if not expect(_same(old,before) and manager.owned()==owned,"layout and four confirmations/cancels preserve the exact pending offer"):return
	# Real second click at invoking-button coordinates cannot hit the lower
	# confirmation row. Numeric and movement input remains owned by modal.
	var invoke_at:Vector2=root.get_final_transform()*screen._reroll_button.get_global_rect().get_center()
	await _mouse_at(invoke_at);await _mouse_at(invoke_at)
	await key(KEY_1);await key(KEY_W)
	if not expect(screen._confirming_reroll and _same(old,before) and screen._reroll_no.has_focus() and game.player.global_position==at,"double-click invoke and behind-card/input attempts do not confirm or choose"):return
	await key(KEY_ESCAPE)
	# Pad capture follows the focused button, not held A through navigation.
	await press(UP);await press(DOWN);raw(A,true);await ticks(2);await press(UP);raw(A,false);await ticks(2)
	if not expect(not screen._confirming_reroll and _same(old,before),"held A then focus away never opens confirmation"):return
	await press(DOWN);await press(A)
	if not expect(screen._confirming_reroll and screen._reroll_no.has_focus(),"native pad opens confirmation with Cancel focused"):return
	raw(A,true);await ticks(2);await press(RIGHT);raw(A,false);await ticks(2)
	if not expect(screen._confirming_reroll and screen._reroll_yes.has_focus() and _same(old,before),"held A moving between Cancel and Replace does not commit"):return
	await press(B)
	if not expect(not screen._confirming_reroll and _same(old,before),"pad B cancels same offer without advancing RNG"):return
	await key(KEY_ENTER)
	if not expect(screen._confirming_reroll and screen._reroll_no.has_focus(),"keyboard Enter reopens from footer" ):return
	await key(KEY_ENTER)
	if not expect(not screen._confirming_reroll and _same(old,before),"default keyboard confirmation is safe Cancel"):return
	if not await click(screen._reroll_button):return
	expected=prediction(before,old)
	var yes_at:Vector2=root.get_final_transform()*screen._reroll_yes.get_global_rect().get_center()
	var confirm_copy:="Заменить эти карты? Один переброс за забег." if requested_language=="ru" else "Replace these cards? One reroll per run."
	if not expect(screen._reroll_prompt.tr(screen._reroll_prompt.text)==confirm_copy,"actual localized confirmation in "+requested_language):return
	if seed==42:
		await key(KEY_RIGHT);await key(KEY_ENTER) # real keyboard confirmation
	await _mouse_at(yes_at);await _mouse_at(yes_at) # real mouse confirm on RU; repeated click on both
	var after:=rng.state
	var new_ids:=ids(screen.offers)
	if not expect(screen.is_open() and paused and not screen._confirming_reroll and manager.reroll_used and new_ids==expected.ids and after==expected.state and after!=before and new_ids.size()==3 and not new_ids.all(func(x:StringName)->bool:return old.has(x)),"one actual confirm + repeated click draws the precise distinct seeded replacement once: %s → %s"%[old,new_ids]):return
	if not expect(screen.offers.all(func(d:UpgradeDefinition)->bool:return manager.is_eligible(d)) and manager.owned()==owned and run_state.experience.total_xp==xp and run_state.experience.pending==pending and run_state.experience.level==level and game.pit.energy==pit and root.get_node("Pause").holds(&"level_up"),"reroll applies no perk, spends no XP/energy, and cannot skip selection"):return
	await _mouse_at(invoke_at);await key(KEY_DOWN)
	if not expect(manager.reroll(screen.offers).is_empty() and _same(new_ids,after,true) and not screen._reroll_button.visible,"used token never confirms or draws a second time"):return
	await key(KEY_1)
	if not expect(not screen.is_open() and not paused and manager.level_of(new_ids[0])==int(owned.get(new_ids[0],0))+1,"one real new card choice finally resumes play"):return
	if not expect(await _open_level() and manager.reroll_status(screen.offers)==&"used" and not screen._reroll_button.visible,"next level cannot unlock a second refusal"):return
	if not await _fresh():return
	if not await _deliver():return
	if seed==42:
		# Fixture: four genuine definition copies, three with overwhelming
		# weight. Both standard rolls must repeat those three on this seed;
		# the explicit fallback takes one weighted outsider, not endless draws.
		var tiny:Array=[]
		for d:UpgradeDefinition in manager.eligible():
			var copy:UpgradeDefinition=d.duplicate(true)
			copy.weight=1000000. if tiny.size()<3 else .000001
			tiny.append(copy)
			if tiny.size()==4:break
		manager.pool=func():return tiny.duplicate()
		if not expect(await _open_level(),"fresh earned reroll, explicit four-card weighted fixture"):return
		rng=run_state.rng(run_state.STREAM_UPGRADES);old=ids(screen.offers);before=rng.state;expected=prediction(before,old)
		if not expect(expected.fallback,"independent ordinary reroll roll repeats all three high-weight cards"):return
		await press(DOWN);await press(A);await press(RIGHT);await press(A)
		if not expect(manager.reroll_used and ids(screen.offers)==expected.ids and rng.state==expected.state and ids(screen.offers).has(tiny[3].id),"bounded repeat consumes exactly one extra weighted outsider draw"):return
		await key(KEY_1)
	else:
		if not expect(await _open_level(),"fresh actual earned refusal after restart"):return
		rng=run_state.rng(run_state.STREAM_UPGRADES);old=ids(screen.offers);before=rng.state
		if not await click(screen._reroll_button):return
		# Explicit lethal terminal fixture invokes actual Health and flow.
		game.player.health.apply_damage(game.player.health.hp,null)
		await ticks(5)
		if not expect(game.flow.state_name()=="DEFEAT" and not screen.is_open() and not screen._confirming_reroll and not manager.reroll_used and rng.state==before and not root.get_node("Pause").holds(&"level_up"),"defeat during confirmation clears choice without spending/drawing"):return
	# Fresh manager modes refuse even a retained old offer. No practice or
	# SLICE deck is enlarged by the ordinary-run-only refusal mechanism.
	for mode in [run_state.Mode.SLICE,run_state.Mode.PRACTICE]:
		run_state.begin_run(mode,seed)
		var m:RefCounted=run_state.upgrades
		var cards:Array=m.offers(3)
		var state_value:int=run_state.rng(run_state.STREAM_UPGRADES).state
		if not expect(m.reroll_status(cards)==&"hidden" and m.reroll(cards).is_empty() and not m.reroll_used and run_state.rng(run_state.STREAM_UPGRADES).state==state_value,"%s has no refusal or draw"%run_state.mode_name()):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit(0)
