class_name AshKatanaJourneyTree
extends "res://tests/lunar_sickle_journey.gd"
## F5 entry + real WaveDirector birth, physical key/mouse and actual Health
## transactions. Seed selects the cohort; no item grant and no forced loot roll.
## For repeatability the observed first two actors are staged on clear ground.
var observed_kills := 0
var first: Node3D
var second: Node3D

func _isolated() -> bool:
	if super._isolated():return true
	var sandbox:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	return "--katana-capture" in OS.get_cmdline_user_args() and not sandbox.is_empty() and sandbox!="." \
		and OS.get_user_data_dir().simplify_path()==sandbox and FileAccess.file_exists("user://.disposable-journey")

func _shot(label: String) -> void:
	if not "--katana-capture" in OS.get_cmdline_user_args():return
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img!=null and not img.is_empty():img.save_png("user://katana-%s.png" % label)

func _journey() -> void:
	if not expect(_isolated(),"disposable F5 profile"): return
	root.size = Vector2i(1280,720)
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language = root.get_node("Language"); run_state = root.get_node("RunState"); w = root.get_node("World")
	events = root.get_node("Events")
	game = await arrival(MAIN)
	await ticks(6)
	var guide: Node = game.get_node("FirstRunGuide")
	if language.current != requested_language:
		if not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(game): return
	p = game.player
	if "--katana-cohort" in OS.get_cmdline_user_args():
		await _cohort();return
	var relic: Node = p.katana
	if not expect(not relic.owned and not relic.offered and not relic.equipped and p.attack_area.damage==12 and not is_instance_valid(p._view.katana_blade),"no starting katana or mesh; real dagger 12"): return
	if not expect(_find_lane(),"clear playable lane"):return
	# Stand still until the native clock has admitted serial 0, not spawner.spawn() in the harness.
	p.global_position=origin;p.auto_attack=false
	for i in 2400:
		for e in get_nodes_in_group("enemies"):
			if e.serial==0:first=e
			if e.serial==1:second=e
		if is_instance_valid(first) and is_instance_valid(second):break
		await ticks(1)
	if not expect(is_instance_valid(first) and is_instance_valid(second) and first.wave_loot_run==run_state.run_number and second.wave_loot_run==run_state.run_number and run_state.is_ordinary_clearing(),"ordinary wave created first two qualified enemies"):return
	game.waves.active=false
	var negative: bool = run_state.run_seed!=1016
	# No world motion during a physical damage test; no assigned death/HP/loot outcomes.
	first.set_physics_process(false);second.set_physics_process(false)
	second.global_position=origin-aim*5
	first.global_position=origin+aim*1.05
	for i in 4:
		if not is_instance_valid(first) or first.is_dead():break
		await _tap(origin+aim*4,MOUSE_BUTTON_LEFT);await ticks(30)
	if not expect(relic.rolls==1 and relic.offered!=negative,"real dagger defeat rolled once, expected %s" % ("miss" if negative else "hit")):return
	if not expect(not run_state._streams.has(&"loot_ash_katana"),"private per-entity roll left no shared stream"):return
	if negative:
		# A live enemy notification and a duplicate real death must not reroll.
		events.enemy_died.emit(second,1)
		var excluded := _enemy(origin+aim*1.1);excluded.health.hp=1
		await ticks(36);await _tap(origin+aim*4,MOUSE_BUTTON_LEFT);await ticks(30)
		if not expect(not is_instance_valid(excluded) and relic.rolls==1,"non-wave fixture death and spoofed living enemy are ineligible"):return
		if not expect(not is_instance_valid(relic.drop) and not relic.owned,"losing roll cannot be collected"):return
		_finish();return
	if not expect(is_instance_valid(relic.drop) and not relic.owned and relic.drop.global_position.distance_to(origin+aim*1.05)<.3,"visible physical drop at genuine death, not auto-granted"):return
	if not expect(relic.caption.text==("E  Взять пепельную катану" if requested_language=="ru" else "E  Take ash katana") and relic.caption.visible,"localized remap-aware pickup prompt"):return
	await _shot("drop")
	await key(KEY_E)
	if not expect(relic.owned and relic.equipped and not is_instance_valid(relic.drop) and p.attack_area.damage==21 and p._view.katana_blade.is_visible_in_tree(),"physical E equips 21-damage blade on right-hand rig"):return
	var tip: Vector3=p._view.katana_blade.global_transform * Vector3(.091,.894,0)
	print("KATANA_RIG idle hand/tip/floor ",p._view.katana_blade.global_position," ",tip," ",p.global_position.y)
	if not expect(p._view.katana_blade.get_parent()==p._view.dagger_hand and p._view.katana_blade.global_position.distance_to(p._view.dagger_hand.global_position)<.001 and p._view.ritual_staff.is_visible_in_tree(),"grip under actual animated hand; independent staff still drawn"):return
	if "--katana-capture" in OS.get_cmdline_user_args():
		await _shot("held-game")
		# Additional inspection camera only after the actual physical pickup,
		# never a separate asset viewer or substitute weapon/rig.
		var old:=root.get_camera_3d()
		var camera:=Camera3D.new();game.add_child(camera)
		camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=2.1
		camera.global_position=p.global_position+Vector3(2.0,1.8,3.8)
		camera.look_at(p.global_position+Vector3.UP*.67)
		camera.make_current()
		game.get_node("HUD").hide()
		await ticks(3);await _shot("held-close")
		game.get_node("HUD").show()
		old.make_current();camera.queue_free()
		_finish();return
	second.global_position=origin+aim*1.05
	second.health.max_hp=80;second.health.hp=80
	_watch(second)
	await ticks(38);await _tap(origin+aim*5,MOUSE_BUTTON_LEFT);await ticks(32)
	if not expect(_log(second).has(21),"native LMB actually lands 21 on another real normal enemy"):return
	for i in 4:
		if not is_instance_valid(second) or second.is_dead():break
		await ticks(46);await _tap(origin+aim*5,MOUSE_BUTTON_LEFT);await ticks(18)
	if not expect((not is_instance_valid(second) or second.is_dead()) and relic.rolls==1 and not is_instance_valid(relic.drop),"second genuine wave defeat can never create another relic"):return
	var menu: Node=game.get_node("PauseMenu")
	await key(KEY_ESCAPE)
	if not await click(menu._equipment):return
	var folio: Node=menu._loadout
	if not expect(folio._names[1].text==("Пепельная катана · Ультраредкая" if requested_language=="ru" else "Ash katana · Ultra-rare") and folio._values[1].text.contains("21"),"real EN/RU loadout shows owned rarity and actual damage"):return
	if not await click(folio._switch_blade):return
	if not expect(not relic.selected and not relic.equipped and not p._view.katana_blade.is_visible_in_tree() and p.attack_area.damage==12,"real Equipment button restores baseline dagger without discarding relic"):return
	if not await click(folio._back):return
	await key(KEY_ESCAPE)
	if not expect(not paused,"return from actual pause UI"):return
	# Four equal-budget builds. The instrumented ordinary enemy retains real
	# Health/mitigation and the player's native attack clock; only its HP and pose are fixtures.
	game.enemy_spawner.clear();await ticks(4)
	var target:=_enemy(origin+aim*1.0);target.health.max_hp=100000;target.health.hp=100000
	var registry:Script=load("res://scripts/progression/upgrade_registry.gd")
	for build in ["base","frenzy3","mixed","damage5"]:
		if build=="frenzy3":
			for i in 3:run_state.upgrades.take(registry.get_upgrade(&"frenzy"))
		if build=="mixed":
			for i in 3:run_state.upgrades.take(registry.get_upgrade(&"ritual_strength"))
		if build=="damage5":
			for i in 2:run_state.upgrades.take(registry.get_upgrade(&"ritual_strength"))
		var values: Array[int]=[]
		for kat in [false,true]:
			p.auto_attack=false
			await ticks(70)
			relic.choose(kat)
			var start:int=target.health.hp
			var log_id:int=target.get_instance_id();logs[log_id]=[]
			p.auto_attack=true;await ticks(600);p.auto_attack=false
			values.append(start-target.health.hp)
			print("KATANA_BENCH ",build," katana=",kat," hits=",logs[log_id].size()," per_hit=",p.attack_area.damage," hp_removed_600ticks=",values[-1])
		if not expect(values[0]>0 and values[1]>values[0]*.97 and values[1]<values[0]*1.23,"10s measured melee HP across both primaries, bounded damage for "+build):return
	await key(KEY_R);await ticks(100)
	game=await arrival(MAIN)
	if not expect(not game.player.katana.owned and not game.player.katana.offered and game.player.attack_area.damage==12,"real R clears blade/drop and restores the dagger"):return
	_finish()

func _finish() -> void:
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,requested_language])
	quit()

func _cohort() -> void:
	# Observational only: ordinary seed, normal HP/waves/cats, no reposition
	# or grants. Pursue nearest living enemy, autoattack, aim magic, choose
	# first offered upgrade. Not a completed human run or a general mean.
	events.enemy_died.connect(func(enemy: Node3D, xp: int) -> void:
		if xp>0 and enemy.wave_loot_run==run_state.run_number: observed_kills+=1)
	var start: float=game.waves.run_time
	var time: float=start
	for i in 14400:
		if not p.health.is_alive() or game.flow.state_name()!="HUNT" or time-start>=120: break
		if game.level_up._open:
			await key(KEY_1);continue
		if i%12==0:
			var nearest:Node3D=null
			var distance:=INF
			for enemy in get_nodes_in_group("enemies"):
				var d:float=p.global_position.distance_to(enemy.global_position)
				if d<distance and not enemy.is_dead() and not enemy.is_leaving():
					distance=d;nearest=enemy
			if is_instance_valid(nearest):
				movement(nearest.global_position-p.global_position if distance>1.3 else Vector3.ZERO)
				if distance<5.0 and p.ritual_cast.is_available(): await _tap(nearest.global_position,MOUSE_BUTTON_RIGHT)
			else:_stop_moving()
		await ticks(1)
		time=game.waves.run_time
	_stop_moving()
	print("KATANA_COHORT seed=",run_state.run_seed," elapsed_hunt_seconds=",snappedf(time-start,.01)," kills=",observed_kills," live_spawns=",game.waves.spawned," hp=",p.health.hp," phase=",game.flow.state_name())
	_finish()
