class_name LongFightEffectsJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 effect stress. Fixtures compress ten seeded wave peaks and stage
## extra actors at known free points; all births use the genuine scheduler/
## spawner, Health acceptance, weapon inputs, ballistic pit scan and receipts.
## No synthetic damage-number/receipt/tell events. A separate cosmetic-only
## colour flood diagnoses material admission. Not ten minutes of human play.
var game:Node
var p:CharacterBody3D
var dn:Node
var fx:Node
var bless:Node
var cf:Node
var w:Node
var pooled:=false
var origin:=Vector3.ZERO
var aim:=Vector3.FORWARD
var enemy_events:=0
var enemy_amount:=0
var deaths:=0
var xp_total:=0
var direct_events:Dictionary={"player":0,"boss":0}
var direct_amount:Dictionary={"player":0,"boss":0}
var receipts_seen:Array[Dictionary]=[]
var births:Array=[]
var peaks:Array=[]
var maximum:=0
var resource_before:int=0
var resource_after:int=0
var upgrades:Script
var blessing_registry:Script
var enemy_registry:Script
var cat_registry:Script
var palette:Script

func _tap(at:Vector3,button:MouseButton) -> void:
	var mouse:=root.get_final_transform()*root.get_camera_3d().unproject_position(at)
	var motion:=InputEventMouseMotion.new();motion.position=mouse;motion.global_position=mouse
	Input.parse_input_event(motion);Input.flush_buffered_events()
	for down in [true,false]:
		var e:=InputEventMouseButton.new();e.button_index=button;e.position=mouse;e.global_position=mouse;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await ticks(1)

func _connect_events() -> void:
	events.enemy_hit_number.connect(func(_enemy:Node3D,a:int)->void:enemy_events+=1;enemy_amount+=a)
	events.enemy_died.connect(func(_enemy:Node3D,xp:int)->void:deaths+=1;xp_total+=xp)
	events.damage_number.connect(func(_at:Vector3,a:int,colour:Color)->void:
		var lane:="player" if colour==palette.DAMAGE_PLAYER else "boss"
		direct_events[lane]+=1;direct_amount[lane]+=a)
	events.offering_made.connect(func(r:Dictionary)->void:receipts_seen.append(r.duplicate(true)))

func _visible_children(node:Node,kind:String="") -> int:
	var n:=0
	for c in node.get_children():
		if c is Node3D and c.is_visible_in_tree() and (kind.is_empty() or c.is_class(kind)):n+=1
	return n

func _displayed_critical_sum(lane:String) -> int:
	var total:=0
	var prefix:=lane.capitalize()+"Damage"
	for label in dn.get_children():
		if label is Label3D and label.is_visible_in_tree() and String(label.name).begins_with(prefix):
			total+=int(label.text)
	return total

func _snapshot() -> Dictionary:
	var waves:Array=bless.get_children().filter(func(c):return c is MeshInstance3D and c.name!="SaltCircle")
	return {"labels_nodes":dn.get_child_count(),"labels_active":_visible_children(dn,"Label3D"),
		"enemy_labels":dn.enemy_labels(),"waves_nodes":waves.size(),"waves_active":waves.filter(func(c):return c.is_visible_in_tree()).size(),
		"emitters":fx._emitters.size(),"burst_active":fx.active(),"burst_visible":_visible_children(fx,"GPUParticles3D"),
		"tweens":get_processed_tweens().size(),"nodes":get_node_count(),
		"materials":root.get_node("Resources").stats().materials,
		"meshes":root.get_node("Resources").stats().meshes,
		"audio":root.get_node("AudioManager").active_voices(),"dash":p._dash_trail.segments_showing(),
		"censer":p.weapons.weapon(&"pilgrim_censer").active_count() if is_instance_valid(p.weapons.weapon(&"pilgrim_censer")) else 0,
		"contact":cf.impact_marks.marks_showing(),"armament":cf.armament_feedback.marks_showing(),"death_rings":cf.rings_showing()}

func _quiet() -> void:
	game.waves.active=false
	game.enemy_spawner.clear()
	game.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"):c.queue_free()
	p.auto_attack=false
	await ticks(6)

func _free_lane() -> bool:
	for z in [8.,-8.,10.,-10.,12.,-12.]:
		for x in [0.,5.,-5.,8.,-8.]:
			var at:=Vector3(x,0,z)
			for d in [Vector3.FORWARD,Vector3.BACK,Vector3.RIGHT,Vector3.LEFT]:
				if at.length()>5.0 and w.is_free(at,.85) and w.segment_clear(at,at+d*9.5,.85):
					origin=at;aim=d;return true
	return false

func _place() -> void:
	_stop_moving();p.global_position=origin;p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO
	await ticks(9)

func _rank_fixture() -> bool:
	# Set the stress configuration through genuine managers and their stock
	# upgrade callbacks; not a claim of naturally earning 40 XP levels here.
	for id in p.weapons.WEAPONS:
		var d:Resource=upgrades.get_upgrade(id)
		for _rank in d.max_level:
			if not run_state.upgrades.take(d):return expect(false,"eligible max rank "+String(id))
		if not expect(run_state.upgrades.level_of(id)==d.max_level and p.weapons.weapon(id).level==d.max_level,"real max-rank armament "+String(id)):return false
	for id in [upgrades.FRENZY,upgrades.QUICK_RECOVERY,upgrades.RITUAL_STRENGTH,upgrades.THICK_SKIN]:
		var d:Resource=upgrades.get_upgrade(id)
		for _rank in d.max_level:
			if not run_state.upgrades.take(d):return false
	for id in [blessing_registry.HEAVY_DEVOTION,blessing_registry.CONSECRATED_GROUND]:
		var d:Resource=blessing_registry.get_blessing(id)
		for _rank in d.max_level:
			if not run_state.blessings.take(d):return false
	return expect(run_state.blessings.level_of(blessing_registry.HEAVY_DEVOTION)==2 and run_state.blessings.level_of(blessing_registry.CONSECRATED_GROUND)==2,"actual rank2 offering modifiers via their manager")

func _birth(index:int) -> Node3D:
	var director:Node=game.waves
	var timing:Dictionary=director.cycle(index)
	# Compress only the HUNT clock to the next true seeded peak, not the
	# scheduler's spawn placement, kind selection or per-tick admission.
	director.run_time=float(timing.start)+float(timing.buildup)+.1
	director._budget=1.0;director.active=true
	var n:int=director.spawned
	for i in 200:
		if director.spawned>n:break
		await ticks(1)
	director.active=false
	var pack:Array=game.enemy_spawner.alive()
	if not expect(director.phase==director.Phase.PEAK and director.cycle_index==index and director.spawned>n and pack.size()==1,"seeded genuine WaveDirector peak %d admits actual hostile birth"%(index+1)):return null
	var e:Node3D=pack[0]
	births.append([index,String(e.definition.id),e.serial,roundi(e.global_position.x*100),roundi(e.global_position.z*100),roundi(float(timing.start)*1000),roundi(float(timing.buildup)*1000)])
	e.set_active(false)
	return e

func _settle() -> void:
	# Old corpse animations finish at 2.5s, all burst/label/wave lives shorter.
	var played:=0
	for i in 320:
		if paused:
			await key(KEY_1)
			await ticks(2)
		else:
			await ticks(1);played+=1
		if played>=185:break

func _cohort(index:int) -> bool:
	await _place()
	var born:Node3D=await _birth(index)
	if born==null:return false
	var count:=42 if index in [0,9] else 12
	var pack:Array[Node3D]=[born]
	born.global_position=origin+aim*2.7
	var types=[enemy_registry.SHADOW_CREATURE,enemy_registry.FAST_SHADOW,enemy_registry.SKELETON_CULTIST,enemy_registry.TINY_DEMON]
	for i in range(1,count):
		var rad:=float(i)*2.39996323
		var distance:=1.6+float(i%5)*1.25
		var at:=origin+Vector3(cos(rad),0,sin(rad))*distance
		if not w.is_free(at,.55):at=origin+aim*3.0
		var e:Node3D=game.enemy_spawner.spawn(enemy_registry.get_enemy(types[i%types.size()]),at,0)
		e.set_active(false);pack.append(e)
	# The native scheduled hostile has its normal XP reward; prevent XP
	# pickup/level-up during the diagnostic by ensuring it dies away from the
	# player. Extra cohort uses the spawner's native zero-XP fixture option.
	for e in pack:
		e.health.max_hp=1000;e.health.hp=1000
	await ticks(5)
	var before_events:=enemy_events;var before_amount:=enemy_amount
	for e in pack:
		if not expect(e.health.apply_damage_amount(1,p)==1,"actual accepted Health tick %d/%d"%[index+1,e.serial]) :return false
	if not expect(enemy_events-before_events==count and enemy_amount-before_amount==count,"all %d actual simultaneous enemy amounts accepted and delivered to feedback"%count):return false
	var sample:=_snapshot()
	maximum=maxi(maximum,int(sample.labels_nodes))
	if not expect(sample.enemy_labels<=36 and sample.burst_active<=fx.POOL,"crowd feedback cap, no authority loss"):return false
	# Actual LMB/RMB and brief walking/dash on max armaments; accepted health
	# events after the direct diagnostic tick come from real gameplay.
	var attacks:=enemy_events
	await _tap(origin+aim*3.2,MOUSE_BUTTON_LEFT);await _tap(origin+aim*5.,MOUSE_BUTTON_RIGHT)
	movement(aim);await ticks(15);_stop_moving();await key(KEY_SHIFT);await ticks(30)
	if not expect(enemy_events>attacks,"max-rank actual dagger/magic/automatic weapon contacts in peak "+str(index+1)):return false
	var busy:=_snapshot()
	peaks.append(busy)
	# All actors genuinely die through Health, emit one death, and finish
	# their own fading lifecycle. No direct feedback or death signal emits.
	var old_deaths:=deaths
	for e in pack:
		if is_instance_valid(e) and e.health.is_alive():e.health.apply_damage(e.health.hp,p)
	if not expect(deaths-old_deaths==count,"all %d marked hostiles actually died once"%count):return false
	await _settle()
	if not expect(pack.all(func(e):return not is_instance_valid(e)),"all peak actors naturally retired after their death view"):return false
	var after:=_snapshot()
	if not expect(after.labels_active==0 and after.burst_active==0 and after.contact==0 and after.armament==0 and after.death_rings==0 and after.dash==0 and after.censer==0,"peak %d active temporary feedback returns to idle: %s"%[index+1,after]):return false
	if pooled and not expect(after.labels_nodes==46 and after.waves_nodes==6 and after.burst_visible==0,"fixed retained label/wave/emitter nodes never accumulate"):return false
	print("FX_PEAK ",JSON.stringify({"index":index,"busy":busy,"after":after}))
	return true

func _manual_offer() -> bool:
	await _quiet()
	p.global_position=game.pit.global_position+Vector3(0,0,6.5);p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO;p.model_root.rotation=Vector3.ZERO
	var cat:Node3D=game.spawner.spawn_one(cat_registry.get_species(&"orange_cat"))
	cat.global_position=p.global_position+Vector3(.64,0,0);cat.begin_ability_rest(8.);await ticks(3)
	await key(KEY_E)
	for i in 120:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and p._carried_cat==cat,"physical E captured actual Orange Cat"):return false
	p.model_root.rotation=Vector3.ZERO
	# Saturate low priority emitters while the genuine throw becomes a receipt.
	for i in 50:fx.spark(p.global_position+Vector3.UP*.5,Color.PURPLE,Vector3.RIGHT,.5,fx.Priority.LOW)
	var previous:int=run_state.ledger.offerings
	await key(KEY_E)
	for i in 150:
		if run_state.ledger.offerings>previous:break
		await ticks(1)
	if not expect(run_state.ledger.offerings==previous+1 and receipts_seen[-1].species==&"orange_cat" and receipts_seen[-1].source==&"manual_throw" and receipts_seen[-1].after==game.pit.energy,"physical E ballistic gift accepted once, intact energy receipt"):return false
	var gift:Node=game.pit.presentation.get_node("AltarGiftResponse")
	if not expect(gift.active_receipt().get("species")==&"orange_cat","actual committed gift cue visible despite emitter flood"):return false
	await ticks(75)
	return true

func _offering_burst() -> bool:
	if not await _manual_offer():return false
	# Controlled multiple legitimate captures/releases at pit edge; genuine
	# THROWN physics and RitualPit scan, never _swallow/event injection.
	var helper:=Node3D.new();game.add_child(helper)
	var count:=6
	var prior:int=run_state.ledger.offerings
	var use_heavy:int=bless.uses.get(blessing_registry.HEAVY_DEVOTION,0)
	var use_hallow:int=bless.uses.get(blessing_registry.CONSECRATED_GROUND,0)
	var wave_before:int=bless.wave_started if pooled else 0
	var merge_before:int=bless.wave_merged if pooled else 0
	for i in count:
		var c:Node3D=game.spawner.spawn_one(cat_registry.get_species(&"fat_cat"))
		c.begin_ability_rest(8.)
		if not expect(c.capture() and c.attach_to(helper),"real Fat capture/attach fixture"):return false
		c.throw_from(Transform3D(Basis.IDENTITY,game.pit.global_position+Vector3(.06*i,.8,.2)),Vector3.FORWARD)
	helper.queue_free()
	for i in 60:
		if run_state.ledger.offerings>=prior+count:break
		await ticks(1)
	if not expect(run_state.ledger.offerings==prior+count and bless.uses.get(blessing_registry.HEAVY_DEVOTION,0)==use_heavy+count and bless.uses.get(blessing_registry.CONSECRATED_GROUND,0)==use_hallow+count,"all six real ballistic acceptances retain every heavy shot/ground effect and receipt"):return false
	var s:=_snapshot()
	print("FX_OFFER ",JSON.stringify(s))
	if pooled and not expect(bless.wave_started==wave_before+count*2 and bless.wave_merged==merge_before+6 and bless.waves_showing()<=6 and s.waves_nodes==6,"overflow coalesces only same colour, both blessing waves and all receipts retained"):return false
	# Game's actual blessing choice can pause after the batch crosses 19 energy.
	for i in 50:
		if not paused:break
		await key(KEY_1)
		await ticks(2)
	await ticks(80)
	return expect(_snapshot().waves_active==0,"actual blessing waves expire with no child accumulation")

func _wound_priority() -> bool:
	await _place()
	var hostile:Node3D=game.enemy_spawner.spawn(enemy_registry.get_enemy(&"forest_rootsnarer"),origin+aim*5.2,0)
	hostile.health.max_hp=100000;hostile.health.hp=100000
	for i in 360:
		if hostile.windup_kind()==&"root_snare" and hostile._root_snare.armed:break
		await ticks(1)
	if not expect(hostile._root_snare.armed and hostile._root_snare.warning.is_visible_in_tree(),"actual ordinary Rootsnarer's committed tell is visible"):return false
	for i in 75:fx.spark(origin+Vector3.UP*.6,Color.from_hsv(float(i)/75.0,.8,1.),Vector3.UP,.6,fx.Priority.LOW)
	var hp:int=p.health.hp
	await key(KEY_ESCAPE)
	if not expect(paused and hostile._root_snare.warning.is_visible_in_tree(),"real pause preserves authoritative tell under particle pressure"):return false
	var timer:float=hostile._timer;var active:int=fx.active()
	await ticks(55)
	if not expect(is_equal_approx(hostile._timer,timer),"paused hostile clock held"):return false
	if not expect(fx.active()==active and hostile._root_snare.warning.is_visible_in_tree(),"paused burst expiry and warning held together"):return false
	await key(KEY_ESCAPE)
	p.health._invuln_left=0.
	var before:int=direct_events.player
	for i in 180:
		if hostile._root_snare.release_count>0:break
		await ticks(1)
	if not expect(hostile._root_snare.release_count==1 and p.health.hp<=hp and direct_events.player>before,"real ordinary committed attack accepts player wound + number"):return false
	var old:int=p.health.hp
	if not expect(not p.health.apply_damage(1,hostile) and p.health.hp==old,"existing i-frame rejects duplicate wound"):return false
	# Saturate real direct player amounts intentionally with zero i-frame
	# test configuration; authoritative Health, not synthetic feedback.
	var inv:float=p.health.invulnerable_ms
	p.health.invulnerable_ms=0.;p.health._invuln_left=0.;p.health.max_hp=10000;p.health.hp=10000
	var sum:int=direct_amount.player
	var ctr:int=direct_events.player
	var visible_before:=_displayed_critical_sum("player")
	for i in 12:p.health.apply_described_damage_amount(2,hostile,&"forest_rootsnarer",&"root_snare",run_state.run_number)
	if not expect(direct_amount.player==sum+24 and direct_events.player==ctr+12 and p.health.hp==9976,"12 accepted actual player wounds preserve all 24 points"):return false
	if pooled and not expect(dn.critical_events[&"player"]==direct_events.player and dn.critical_amounts[&"player"]==direct_amount.player and dn.critical_total(&"player")==visible_before+24 and _displayed_critical_sum("player")==visible_before+24 and dn.active_count(&"player")<=4,"reserved player wound lane aggregates all accepted amounts under saturation"):return false
	p.health.invulnerable_ms=inv
	game.enemy_spawner.remove(hostile)
	await ticks(100)
	return true

func _boss_stress() -> bool:
	game.pit.add_energy(game.pit.target_energy-game.pit.energy)
	for i in 900:
		if game.flow.state_name()=="BOSS_FIGHT":break
		if paused:await key(KEY_1)
		await ticks(1)
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(game.flow.boss),"genuine ordinary seeded boss summoned and fight active"):return false
	var boss:Node3D=game.flow.boss
	boss.set_physics_process(false)
	boss.health.max_hp=100000;boss.health.hp=100000;boss.health.invulnerable_ms=0.;boss.health._invuln_left=0.
	await ticks(5)
	var before:int=direct_amount.boss;var old_events:int=direct_events.boss
	var hp:int=boss.health.hp
	var visible_before:=_displayed_critical_sum("boss")
	var accepted:=0
	for k in 64:accepted+=boss.health.apply_damage_amount(2,p)
	if not expect(accepted>=64 and direct_amount.boss==before+accepted and direct_events.boss==old_events+64 and boss.health.hp==hp-accepted,"64 genuine boss Health hits, all %d accepted damage and events preserved"%accepted):return false
	var peak:=_snapshot();print("FX_BOSS ",JSON.stringify(peak))
	if pooled and not expect(dn.critical_amounts[&"boss"]==direct_amount.boss and dn.critical_total(&"boss")==visible_before+accepted and _displayed_critical_sum("boss")==visible_before+accepted and dn.active_count(&"boss")<=6 and dn.critical_merged>0,"separate boss lane preserves full numerical amount without adding nodes"):return false
	boss.global_position=origin-aim*24.0
	await ticks(160)
	return expect(_snapshot().labels_active==0 and fx.active()==0,"boss storm expires without lingering temporary labels/bursts")

func _journey() -> void:
	if not expect(_isolated(),"isolated F5 disposable profile only"):return
	run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	root.size=Vector2i(850,480)
	game=await arrival(MAIN)
	if game==null:return
	if not await hunt(game):return
	p=game.player;w=root.get_node("World")
	upgrades=load("res://scripts/progression/upgrade_registry.gd")
	blessing_registry=load("res://scripts/ritual/blessing_registry.gd")
	enemy_registry=load("res://scripts/enemy/enemy_registry.gd")
	cat_registry=load("res://scripts/cat/cat_registry.gd")
	palette=load("res://scripts/core/palette.gd")
	dn=get_first_node_in_group("damage_numbers");fx=get_first_node_in_group("effects");bless=get_first_node_in_group("blessing_effects");cf=fx.get_node("CombatFeedback")
	pooled=dn.has_method("active_count")
	await _quiet();_connect_events()
	if not expect(_free_lane(),"actual seeded free approach for controlled combat"):return
	var mode:=OS.get_environment("EFFECT_LIMIT_MODE")
	if mode=="seed":
		for index in 10:
			await _place()
			var born:=await _birth(index)
			if born==null:return
			game.enemy_spawner.remove(born)
			await ticks(3)
		print("FX_SEED_SIGNATURE ",JSON.stringify(births))
		print("checks: %d    failures: 0\nRESULT: ALL PASS"%checks)
		TestExit.quit(self,0);return
	if not _rank_fixture():return
	await ticks(20)
	var initial:=_snapshot()
	print("FX_BASE ",JSON.stringify({"pooled":pooled,"initial":initial,"seed":run_state.run_seed}))
	if mode!="post":
		for index in 10:
			if not await _cohort(index):return
		print("FX_COHORT_SIGNATURE ",JSON.stringify({"births":births,"enemy_events":enemy_events,"enemy_amount":enemy_amount,"deaths":deaths,"xp":xp_total}))
	# A controlled cosmetic-only stress sample establishes cache behaviour
	# independently from the genuine combat/receipt tests above.
	resource_before=root.get_node("Resources").stats().materials
	for frame in 8:
		for i in 10:fx.spark(origin+Vector3.UP,Color.from_hsv(float(frame*10+i)/80.,.57,.82),Vector3.RIGHT,.5,fx.Priority.LOW)
		await process_frame
	resource_after=root.get_node("Resources").stats().materials
	if pooled and not expect(resource_before==resource_after,"80 differently coloured burst requests reuse slot materials, shared cache unchanged"):return
	await ticks(50)
	if not await _offering_burst():return
	if not await _wound_priority():return
	if not await _boss_stress():return
	var old_dn:=dn;var old_fx:=fx;var old_run:int=run_state.run_number
	await key(KEY_R)
	var fresh:=await arrival(MAIN)
	if fresh==null:return
	await ticks(15)
	if not expect(run_state.run_number!=old_run and not is_instance_valid(old_dn) and not is_instance_valid(old_fx) and run_state.ledger.offerings==0,"physical R disposes old feedback pools and accepted run receipts"):return
	var fresh_numbers:=get_first_node_in_group("damage_numbers")
	if not expect(fresh_numbers!=null and _visible_children(fresh_numbers,"Label3D")==0,"restart retains no previous active labels"):return
	print("FX_SIGNATURE ",JSON.stringify({"births":births,"enemy_events":enemy_events,"enemy_amount":enemy_amount,"deaths":deaths,"xp":xp_total,"receipts":receipts_seen.size(),"direct_events":direct_events,"direct_amount":direct_amount,"material_delta":resource_after-resource_before,"max_labels":maximum,"pooled":pooled}))
	print("checks: %d    failures: 0\nRESULT: ALL PASS"%checks)
	TestExit.quit(self,0)
