class_name PatientPilgrimJourneyTree
extends "res://tests/newcomer_journey.gd"
## Ordinary F5, actual physical cat catches and throws, actual ledger thresholds
## and actual modal input. For repeatability only: quiet waves/spawner, place
## registered cats in known clearing lanes, deterministic eligible offer pool.
## The measured cat alarms are natural AI transitions, never forced.
const ID := &"patient_pilgrim"
const WARD := &"warding_bell"
var game:Node
var p:Node3D
var registry:Script
var cats:Script
var world:Node
var point := Vector3(0,0,-4.6)
var measure:Node3D

func _quiet() -> void:
	game.waves.active=false;game.spawner.set_enabled(false);game.enemy_spawner.clear()
	p.auto_attack=false;p.health.grant_invulnerability(1e9)
	for c in get_nodes_in_group("cats"):c.queue_free()
	await ticks(3)

func _world_cat(id:StringName,at:Vector3,personality:=&"") -> Node3D:
	# Actual shipped Cat scene and registry definition; controlled fixture positions
	# (not a natural-spawn assertion), not state changes during measured notices.
	var c:Node3D=load("res://scenes/entities/cat.tscn").instantiate()
	c.serial=run_state.next_serial(&"cat");c.definition=cats.get_species(id);c.personality_id=personality
	game.add_child(c);c.global_position=at
	return c

func _notice(c:Node3D) -> bool:
	for i in 100:
		if c.state==c.State.ALERT:return true
		await ticks(1)
	return false

func _alert_ticks(c:Node3D) -> int:
	var count:=0
	while c.state==c.State.ALERT and count<80:
		await ticks(1);count+=1
	return count

func _relax(c:Node3D) -> bool:
	# Controlled observation lane: place the player well outside ordinary notice.
	p.global_position=Vector3(0,0,13);_stop_moving();p.velocity=Vector3.ZERO
	for i in 500:
		if c.state in [c.State.IDLE,c.State.WANDER]:return true
		await ticks(1)
	return false

func _approach(c:Node3D) -> void:
	p.global_position=c.global_position + Vector3(0,0,1.3);p.velocity=Vector3.ZERO
	_stop_moving()

func _delivery(id:StringName) -> bool:
	# Real captured/held/ballistic cat. Pre-tired fixture removes only chase
	# variability for the four prerequisite offerings, not the measured actor.
	p.global_position=Vector3(0,0,-6.5);p.velocity=Vector3.ZERO
	var c:=_world_cat(id,p.global_position+Vector3.BACK*.65)
	c.state=c.State.TIRED;c._tired_ms=20000
	var serial:int=c.serial;var before:int=game.pit.energy;var count:=receipts.size()
	await key(KEY_E)
	for i in 90:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and p._carried_cat==c,"real E captured prerequisite %s"%id):return false
	if not expect(await walk_to(p,point,.14,180),"physical loaded approach aligned to pit"):return false
	await key(KEY_E)
	for i in 100:
		if receipts.size()>count:break
		await ticks(1)
	return expect(receipts.size()==count+1 and receipts[-1].id==serial and receipts[-1].species==id and receipts[-1].source==&"manual_throw" and receipts[-1].before==before and receipts[-1].after==game.pit.energy and game.pit.energy==before+receipts[-1].energy,"real accepted manual %s, energy %d"%[id,game.pit.energy])

func _pick(id:StringName,inspect_card:=false) -> bool:
	var screen:Node=game.blessing_screen
	for i in 120:
		if screen.is_open() and not screen._closing:break
		await ticks(1)
	if not expect(paused and screen.is_open() and not screen._closing,"real earned ritual modal owns pause"):return false
	var index:=-1
	for i in screen.offers.size():
		if screen.offers[i].id==id:index=i
	if not expect(index>=0 and run_state.blessings.level_of(id)==0,"eligible new choice in actual earned offer"):return false
	if inspect_card:
		await ticks(75)
		var card:Button=screen._tablets[index]
		var box:Control=card.get_node("Box")
		var d:Resource=registry.get_blessing(id)
		var translated:String=card._text.tr(card._text.text)
		if not expect(card.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(card.get_global_rect()) and box.get_combined_minimum_size().y<=card.size.y-box.offset_top+box.offset_bottom+1 and card._title.tr(card._title.text)==tr(d.title) and translated==tr(d.text_for(0)) and translated.contains("0,6" if requested_language=="ru" else "0.6") and translated.contains("0,18" if requested_language=="ru" else "0.18") and card._rune.blessing==id,"actual localized readable tablet with original hourglass rune at %s"%root.size):return false
	await key([KEY_1,KEY_2,KEY_3][index])
	for i in 90:
		if not paused and not screen.is_open():break
		await ticks(1)
	return expect(not paused and not screen.is_open() and run_state.blessings.level_of(id)==1,"real numbered input chose %s exactly once"%id)

func _journey() -> void:
	if not expect(_isolated(),"isolated ordinary F5 Patient Pilgrim test"):return
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE");root.size=Vector2i(850,480)
	run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events");world=root.get_node("World")
	registry=load("res://scripts/ritual/blessing_registry.gd");cats=load("res://scripts/cat/cat_registry.gd")
	await ticks(4)
	game=await arrival(MAIN)
	if game==null:return
	await ticks(4)
	var guide:Node=game.get_node("FirstRunGuide")
	print("GUIDE_SIZE ",root.size," ",root.get_visible_rect()," skip ",guide._skip.get_global_rect())
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	p=game.player;await _quiet()
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	var d:Resource=registry.get_blessing(ID)
	if not expect(run_state.blessings.eligible().size()==8 and not run_state.blessings.is_eligible(d),"actual first ordinary pool remains original eight, Patient locked"):return
	measure=_world_cat(cats.NORMAL,Vector3(0,0,-12),&"coward")
	_approach(measure)
	var serial:int=measure.serial;var identity:int=measure.get_instance_id()
	if not expect(await _notice(measure) and not measure._patient_notice_used and is_equal_approx(measure._timer,.18),"same living cat first observed before benefit, original natural ALERT"):return
	var old:=await _alert_ticks(measure)
	if not expect(old>=10 and old<=12 and await _relax(measure),"original actual alert %d ticks then ordinary FLEE/relax"%old):return
	measure.set_physics_process(false) # Keep this pre-choice identity, away from fixture throws.
	# First ordinary grant: original choice at a genuine three-delivery threshold.
	run_state.blessings.pool=func():return [registry.get_blessing(WARD)]
	for id in [cats.NORMAL,cats.NORMAL,cats.GOLDEN]:
		if not await _delivery(id):return
	if not expect(run_state.ledger.granted==1 and run_state.ledger.deliveries==3 and game.pit.energy>=19 and game.pit.energy<52,"real 19 threshold / third delivery granted first blessing"):return
	if not await _pick(WARD):return
	run_state.blessings.pool=func():return registry.all()
	if not expect(run_state.blessings.is_eligible(d) and run_state.blessings.eligible().filter(func(option):return not option.requires_leash).size()==9 and not measure._patient_notice_used,"ordinary subsequent pool now contains Patient, not applied yet"):return
	# Pool-only deterministic offer fixture; no ledger writes or direct take.
	run_state.blessings.pool=func():return [d,registry.get_blessing(&"scent_of_the_offered"),registry.get_blessing(&"consecrated_ground")]
	if not await _delivery(cats.GOLDEN):return
	var energy:int=game.pit.energy;var xp:int=run_state.experience.total_xp;var before_stats:Array=[]
	for id in [run_state.CATCH_RANGE,run_state.CATCH_SPEED,run_state.ATTACK_DAMAGE,run_state.ATTACK_SPEED,run_state.RITUAL_ENERGY_GAIN]:before_stats.append(run_state.value(id))
	if not expect(run_state.ledger.granted==2 and run_state.ledger.deliveries==4 and energy>=52 and energy<86,"real second 52 threshold owes one blessing after four manual deliveries"):return
	if not await _pick(ID,true):return
	run_state.blessings.pool=func():return registry.all()
	var after_stats:Array=[]
	for id in [run_state.CATCH_RANGE,run_state.CATCH_SPEED,run_state.ATTACK_DAMAGE,run_state.ATTACK_SPEED,run_state.RITUAL_ENERGY_GAIN]:after_stats.append(run_state.value(id))
	if not expect(before_stats==after_stats and game.pit.energy==energy and run_state.experience.total_xp==xp and not run_state.blessings.is_eligible(d),"choice changes no XP/energy/combat/catch stats; max rank absent"):return
	var hud:Node=game.get_node("HUD")
	if not expect(hud.ritual_runes().has(ID) and hud._runes[1].tooltip_text.contains(tr(d.title)) and hud._runes[1].mouse_filter==Control.MOUSE_FILTER_IGNORE,"same owned tier has localized HUD rune, gameplay input not intercepted"):return
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not await click(menu._equipment):return
	var equipment:Node=menu._loadout
	if not await click(equipment._tabs[2]):return
	if not expect(equipment._names[1].text==tr(d.title) and equipment._names[1].get_parent().tooltip_text==tr(d.text_for(0)) and equipment._values[1].text==(tr("Rank %d/%d")%[1,1]),"real paused equipment entry explains the owned rank in selected language"):return
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	if not expect(not paused,"back to same ordinary hunt"):return
	var states:Dictionary={}
	for tag in [run_state.STREAM_CATS_SPAWN,run_state.STREAM_UPGRADES,run_state.STREAM_BLESSINGS,run_state.STREAM_SACRIFICE_EFFECTS]:states[tag]=run_state.rng(tag).state
	_approach(measure);measure.set_physics_process(true)
	if not expect(await _notice(measure) and measure.get_instance_id()==identity and measure.serial==serial and measure._patient_notice_used and is_equal_approx(measure._timer,.6),"same pre-choice cat now naturally notices you for first time after earn"):return
	var behavior:int=measure._rng.state
	await key(KEY_ESCAPE);var frozen:float=measure._timer;var at:Vector3=measure.global_position
	await ticks(45)
	if not expect(paused and measure._timer==frozen and measure.global_position==at and measure._rng.state==behavior,"actual ESC freezes extended noticed-cat clock and actor"):return
	await key(KEY_ESCAPE)
	var consumed:=roundi((.60-float(measure._timer))*60.0)
	var left:=await _alert_ticks(measure)
	var actual_ticks:=consumed+left
	if not expect(not paused and actual_ticks>=36 and actual_ticks<=37 and measure.get_instance_id()==identity,"actual extended window %d unpaused ticks, not immunity or permanent stop"%actual_ticks):return
	if not expect(await _relax(measure),"same cat naturally calms down after extended reaction"):return
	_approach(measure)
	if not expect(await _notice(measure) and is_equal_approx(measure._timer,.18) and measure._patient_notice_used,"a second natural notice of same cat uses old .18sec timing, no farming"):return
	# Put player in actual catch range, E before the ordinary alarm runs out.
	p.global_position=measure.global_position+Vector3.BACK*.43;p.velocity=Vector3.ZERO
	await key(KEY_E)
	for i in 90:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and p._carried_cat==measure and measure.get_instance_id()==identity,"real E captures same measured cat, not a surrogate"):return
	# Face away from pit with real movement and deliberately miss. Used flag persists.
	movement(Vector3.FORWARD);await ticks(13);_stop_moving();await ticks(4);await key(KEY_E)
	for i in 120:
		if not measure.is_thrown():break
		await ticks(1)
	if not expect(measure.is_available() and not measure.is_thrown() and measure._patient_notice_used and game.pit.energy==energy and receipts.size()==4 and run_state.experience.total_xp==xp,"actual missed throw returns same already-used cat, never XP or energy"):return
	if not expect(await _relax(measure),"same released cat relaxes naturally"):return
	_approach(measure)
	if not expect(await _notice(measure) and is_equal_approx(measure._timer,.18) and measure.get_instance_id()==identity and states.keys().all(func(tag):return run_state.rng(tag).state==states[tag]),"same released cat still uses .18sec; unrelated RNG streams unchanged"):return
	var old_run:int=run_state.run_number;var seed_before:int=run_state.run_seed
	await key(KEY_ESCAPE)
	if not await click(menu._replay):return
	await ticks(100);game=await arrival(MAIN)
	if not expect(game!=null and run_state.run_number>old_run and run_state.run_seed==seed_before and not is_instance_id_valid(identity) and run_state.blessings.owned().is_empty() and run_state.ledger.offerings==0 and run_state.blessings.eligible().size()==8,"ordinary same-seed replay resets actor, blessing and first pool"):return
	old_run=run_state.run_number;await key(KEY_R);await ticks(100);game=await arrival(MAIN)
	if not expect(game!=null and run_state.run_number>old_run and run_state.blessings.owned().is_empty() and run_state.ledger.offerings==0 and run_state.blessings.eligible().size()==8,"ordinary R restart also starts clean, no restored benefit"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit()
