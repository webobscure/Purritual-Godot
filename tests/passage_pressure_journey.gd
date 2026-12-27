class_name PassagePressureJourneyTree
extends "res://tests/forest_rootsnarer_journey.gd"
## Real F5, stock movement, carry, enemy AI, projectiles, tickets and waves.
## Fixture: one tired cat, two solid corridor walls on an actual swamp crossing
## and seven legal spawns with zero initial cooldown. Damage is never overridden.
func _make_enemy(id:StringName,at:Vector3)->Node3D:
	if not _world.is_free(at,.40):return null
	var e:Node3D=_game.enemy_spawner.spawn(_registry.get_enemy(id),at)
	e._cooldown=0
	return e

func _journey()->void:
	if not expect(_isolated(),"isolated F5 pressure journey"):return
	var seed_id:=42 if OS.get_cmdline_user_args().has("--run-seed=42") else 83
	root.size=Vector2i(850,480) if seed_id==42 else Vector2i(1280,720)
	await ticks(3)
	_game=await arrival(MAIN)
	if not is_instance_valid(_game):return
	var guide:=get_first_node_in_group("first_run_guide")
	var lng:=root.get_node("Language")
	var lang:="ru" if seed_id==42 else "en"
	if lng.current!=lang and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(_game):return
	_p=_game.player
	_world=root.get_node("World")
	_registry=load("res://scripts/enemy/enemy_registry.gd")
	var gate:Script=load("res://scripts/enemy/passage_pressure.gd")
	var waves:Node=_game.waves
	waves.active=false
	_game.enemy_spawner.clear()
	_game.spawner.set_enabled(false)
	for c:Node in get_nodes_in_group("cats"):c.queue_free()
	_p.auto_attack=false
	var cross:Dictionary=_world.layout.swamp_crossing
	var f:Vector2=cross.forward
	var side:=Vector2(-f.y,f.x)
	if not expect(await _walk(_p,cross.approach,false),"physically followed real swamp approach"):return
	var cats:Script=load("res://scripts/cat/cat_registry.gd")
	carry=_game.spawner._spawn_at(_p.global_position+xyz(f*.55),cats.get_species(&"fat_cat"))
	carry.state=carry.State.TIRED
	carry._tired_ms=2000
	await key(KEY_E)
	for i in 100:
		if _p.is_carrying():break
		await ticks(1)
	if not expect(_p.is_carrying() and carry.get_parent()==_p.carry_anchor,"actual E captured heavy cat"):return
	if not expect(await _walk(_p,PackedVector2Array([cross.centre]),true) and _world.layout.swamp_speed_factor(_p.global_position)<.53,"same cat carried to real mud"):return
	await ticks(12)
	var at:=_p.global_position
	var hp:int=_p.health.hp
	var speed:float=gate._speed(_p)*_world.layout.swamp_speed_factor(at)
	if not expect(absf(speed-1.5862)<.01,"actual stock heavy-cat mud walking pace: %.4f m/s"%speed):return
	_wall(at+xyz(side*1.72),side,14)
	_wall(at-xyz(side*1.72),side,14)
	await ticks(4)
	if not expect(gate._narrow(_p),"physical-only constriction detected by carried .77m envelope"):return
	var a:=_make_enemy(&"forest_rootsnarer",at+xyz(f*3.9))
	var b:=_make_enemy(&"forest_rootsnarer",at-xyz(f*3.9))
	var bell:=_make_enemy(&"graveyard_bellringer",at+xyz(f*3.2+side*.52))
	var bell2:=_make_enemy(&"graveyard_bellringer",at-xyz(f*3.2+side*.52))
	var shooter:=_make_enemy(&"skeleton_cultist",at+xyz(f*5.7))
	var sprinter:=_make_enemy(&"fast_shadow",at-xyz(f*3.8-side*.5))
	var lamp_at:=Vector3.INF
	for signum:float in [1.0,-1.0]:
		for m in range(8,50):
			var q:=at+xyz(f*(m*.10*signum))
			if _world.is_free(q,2.65):
				lamp_at=q
				break
		if lamp_at.is_finite():break
	if not expect(lamp_at.is_finite(),"real site would pass original lantern annulus"):return
	var lamp:=_make_enemy(&"marsh_lantern",lamp_at)
	if not expect(a!=null and b!=null and bell!=null and bell2!=null and lamp!=null and shooter!=null and sprinter!=null,"seven native scene actors staged on actual legal ground"):return
	var before_births:int=waves.spawned
	waves.run_time=300
	waves.active=true
	var records:Array[Dictionary]=[]
	var witness:Dictionary={}
	for i in 230:
		var root_count:=int(a._root_snare.armed)+int(b._root_snare.armed)
		if root_count>0 and bell.pressure_denials+bell2.pressure_denials>0 and lamp.pressure_denials>0:
			records=gate.snapshot(self,_p.global_position)
			witness=gate.escape(_p,records)
			break
		await ticks(1)
	if not expect((a._root_snare.armed!=b._root_snare.armed) and a.pressure_denials+b.pressure_denials>0,"two real roots contest one mark; no second silent cast"):return
	var caster:Node3D=a if a._root_snare.armed else b
	var mark:Vector3=caster._root_snare.center
	if not expect(waves.bell_pending_count()==1 and bell.pressure_denials+bell2.pressure_denials>=1 and lamp.pressure_denials>0,"one actual bell ticket, other caller and overlapping area denied before commitment"):return
	if not expect(records.size()>=2 and witness.get("allowed",false),"actual commitments admit a physically sampled stock walking direction"):return
	print("pressure records=",records," witness dir=",witness.dir," duration=",witness.duration)
	var sampled_ms:float=caster._timer
	await key(KEY_ESCAPE)
	var frozen:float=caster._timer
	var tickets:int=waves.bell_pending_count()
	await ticks(40)
	if not expect(paused and caster._timer==frozen and tickets==waves.bell_pending_count(),"pause freezes actual promise/tickets"):return
	await key(KEY_ESCAPE)
	# The two normal ESC key press/release pairs consume some real ticks
	# while unpaused. Do not erroneously restart the .2s reaction window.
	var elapsed:float=(sampled_ms-caster._timer)*.001
	if not expect(not paused and caster._root_snare.armed and caster._root_snare.center==mark and elapsed>=0 and elapsed<.2,"resume preserves the same committed centre and original reaction window"):return
	await ticks(maxi(0,roundi((.2-elapsed)*60)))
	_drive(witness.dir)
	await ticks(ceili((float(witness.duration)-.2)*60))
	_release_moves()
	if not expect(caster.strike_count()>0 and caster.last_strike=="out_of_reach" and _p.global_position.distance_to(mark)>1.55,"actual marked root releases and misses same walking carrier"):return
	if not expect(_p.health.hp==hp and _p.is_carrying() and carry.get_parent()==_p.carry_anchor,"no dash, HP loss or forced drop during full witness"):return
	if not expect(waves.spawned>before_births and _game.enemy_spawner.alive_count()<=waves.HARD_CAP,"ordinary mature wave births continued during fixture"):return
	print("walked ",_p.global_position.distance_to(mark),"m; denials root ",a.pressure_denials+b.pressure_denials," bell ",bell.pressure_denials+bell2.pressure_denials," lamp ",lamp.pressure_denials," lane ",shooter.pressure_denials+sprinter.pressure_denials)
	_p.health._invuln_left=0
	_p.health.apply_damage(1000)
	if not expect(_game.flow.state_name()=="DEFEAT" and gate.snapshot(self,_p.global_position).is_empty() and waves.bell_pending_count()==0,"terminal cancels commitments without lingering damage or tickets"):return
	var run:int=root.get_node("RunState").run_number
	if not expect(root.get_node("RunState").replay_clearing(seed_id),"actual replay accepted"):return
	await ticks(12)
	_game=await arrival(MAIN)
	if _game==null or not await hunt(_game):return
	if not expect(root.get_node("RunState").run_number!=run and gate.snapshot(self,_game.player.global_position).is_empty(),"fresh hunt has no old commitment"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
