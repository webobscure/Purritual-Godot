class_name QuietBranchJourneyTree
extends "res://tests/forest_windfall_journey.gd"
## Real F5 from isolated EN/RU profiles with genuine quiet-road seeds. To
## compare ordinary admission under matched vacancy, newly *actually spawned*
## enemies are removed without rewards by a named test fixture. One deliberate
## Feral is left fully active to prove quiet does not grant immunity. No player
## teleport, dummy spawner, fabricated budget, manual pressure-clock tick or
## forced branch activation. A separate tired cat is a carry-clearance fixture.
const PLAN := preload("res://scripts/world/quiet_branch.gd")
var _enemy_spawner: Node
var _keep_next := false
var _old_enemy: Node3D
var _admitted := 0

func _new_enemy(e:Node3D) -> void:
	if _keep_next:
		_keep_next=false
		_old_enemy=e
		return
	_admitted+=1
	if is_instance_valid(_enemy_spawner):_enemy_spawner.remove(e)

func _attempts(waves:Node) -> int:
	return int(waves.spawned)+int(waves.spawn_failures)

func _label_bounds(label:Label3D) -> Rect2:
	var cam:=root.get_camera_3d()
	var quad:=label.generate_triangle_mesh()
	var vs:=quad.get_faces()
	var pad:=label.pixel_size*label.outline_size
	var points:=PackedVector2Array()
	for v in vs:
		for dx:float in [-pad,pad]:
			for dy:float in [-pad,pad]:
				var at:=label.global_position+cam.global_basis.x*(v.x+dx)+cam.global_basis.y*(v.y+dy)
				points.append(root.get_final_transform()*cam.unproject_position(at))
	var rect:=Rect2(points[0],Vector2.ZERO)
	for at in points:rect=rect.expand(at)
	return rect

func _mesh_bounds(node:MeshInstance3D) -> Rect2:
	var cam:=root.get_camera_3d()
	var box:=node.mesh.get_aabb()
	var p:=root.get_final_transform()*cam.unproject_position(node.to_global(box.position))
	var r:=Rect2(p,Vector2.ZERO)
	for i in 8:r=r.expand(root.get_final_transform()*cam.unproject_position(node.to_global(box.get_endpoint(i))))
	return r

func _approach(main:Node,p:CharacterBody3D,f:Dictionary) -> bool:
	if not expect(await _walk(p,f.approach,false),"physical walk from F5 player spawn down existing far-district approach"):return false
	await ticks(5)
	var chart:=main.get_node("PilgrimMapState")
	var guide:=main.get_node("World/QuietBranchGuide")
	var signs:Array=guide.signs
	var labels:Array=guide.labels
	var screen:=Rect2(Vector2.ZERO,Vector2(root.size))
	var glyph:=_mesh_bounds(signs[0])
	var words:=_label_bounds(labels[0])
	if not expect(chart.discovered_junctions().has(&"quiet_entry") and not chart.discovered_junctions().has(&"quiet_rejoin") and chart.overview_roads().size()==8,
			"map reveals the actually reached turn only, not the unvisited return/extra road in the atlas"):return false
	if not expect(labels[0].is_visible_in_tree() and screen.encloses(words) and screen.encloses(glyph) and glyph.size.x>=15 and words.size.y>=16,
			"distinct closed-eye marker and readable temporary label before crossing, %s: %s vs %s"%[root.size,glyph.size,words.size]):return false
	var lang:=root.get_node("Language")
	var correct: String="ТИХАЯ ТРОПА\nМЕНЬШЕ НОВЫХ ВРАГОВ · 9 С" if lang.current=="ru" else "QUIET WAY\nFEWER NEW FOES · 9 S"
	if not expect(labels[0].text==correct,"actual localized sign promises fewer NEW foes briefly, not immunity/heal"):return false
	root.get_node("ViewModes").props_changed.emit(false)
	if not expect(signs[0].is_visible_in_tree() and labels[0].is_visible_in_tree(),"essential quiet sign remains with optional props hidden"):return false
	root.get_node("ViewModes").props_changed.emit(true)
	return true

func _journey() -> void:
	if not expect(_isolated(),"real F5 isolated quiet road profile"):return
	var seed_id:=3 if OS.get_cmdline_user_args().has("--run-seed=3") else 6
	var wanted:="en" if seed_id==3 else "ru"
	root.size=Vector2i(800,600) if wanted=="en" else Vector2i(1280,720)
	await ticks(3)
	var main:=await arrival(MAIN)
	if not is_instance_valid(main):return
	var intro:=get_first_node_in_group("first_run_guide")
	var lang:=root.get_node("Language")
	if lang.current!=wanted:
		if not await click(intro._language):return
	if not await click(intro._skip):return
	if not await hunt(main):return
	var world:=root.get_node("World")
	var layout:RefCounted=world.layout
	var f:Dictionary=layout.quiet_branch
	var p:CharacterBody3D=main.player
	var waves:Node=main.waves
	var run:=root.get_node("RunState")
	var events:=root.get_node("Events")
	var map:=main.get_node("PilgrimMapState")
	if not expect(not f.is_empty() and layout.seed==seed_id and layout.expanded_run and main.has_node("World/QuietBranchGuide"),"actual rare seeded quiet way exists in %s"%f.get("zone",&"")):return
	if not expect(not waves.quiet_used and waves.quiet_remaining==0 and map.discovered_junctions().is_empty(),"new run has no free/timer quiet activation or known junction"):return
	# Navigation fixture keeps combat out until we reach the authored fork.
	# The comparison below re-enables the real wave clock and budget.
	waves.active=false
	main.enemy_spawner.clear()
	main.spawner.set_enabled(false)
	p.auto_attack=false
	if not await _approach(main,p,f):return
	var gate:=main.get_node("World/QuietBranchGuide")
	var road:PackedVector2Array=f.path
	var direct:PackedVector2Array=f.main
	var actual_core:PackedVector2Array=f.core
	var hp_before:int=p.health.hp
	var stats_before:Dictionary=run.stats.snapshot()
	var ledger_before:int=run.ledger.offerings
	var energy_before:int=main.pit.energy
	var xp_before:int=run.experience.total_xp
	_enemy_spawner=main.enemy_spawner
	events.enemy_spawned.connect(_new_enemy)
	# Mature buildup fixture uses the *real* phase/cycle clock, target, rate,
	# off-screen placement, kind selection and actors. Only the starting
	# elapsed time and removal after accepted creation isolate vacancy.
	waves.run_time=float(waves.cycle(3).start)+6.0
	waves.active=true
	var schedule_rng:RandomNumberGenerator=run.rng(run.STREAM_WAVES)
	var schedule_before:=schedule_rng.state
	var normal_attempts:=_attempts(waves)
	var normal_spawned:int=waves.spawned
	var start_time:float=waves.run_time
	await ticks(150)
	var baseline_count:=_attempts(waves)-normal_attempts
	var baseline_rate:float=baseline_count/(waves.run_time-start_time)
	if not expect(baseline_count>=5 and waves.spawned>normal_spawned and _admitted>0 and waves.quiet_opportunities==0 and not waves.quiet_used,
			"normal due and actual off-screen spawns before entering, %d opportunities at %.2f/s"%[baseline_count,baseline_rate]):return
	if not expect(await _walk(p,PackedVector2Array([direct[0].lerp(direct[1],.52),direct[0]]),false) and not waves.quiet_used and waves.quiet_opportunities==0,
			"same original road is untouched and never spends respite"):return
	var inner:=road[1].lerp(road[2],.24)
	if not expect(await _walk(p,PackedVector2Array([road[1],inner]),false) and layout.is_quiet_branch_at(p.global_position) and waves.quiet_active() and waves.quiet_used and waves.quiet_remaining<=PLAN.WINDOW_S and waves.quiet_remaining>6.0,
			"only physically stepping onto this sheltered core starts the single-use 9s window"):return
	if not expect(gate.status.is_visible_in_tree() and gate.status.text.contains(str(ceili(waves.quiet_remaining))),"actual in-world countdown follows the spent window"):return
	# Deliberate live existing actor, not a scheduled spawn and not a fake
	# damage call. It can still target/attack the normal vulnerable cultist.
	var enemies:Script=load("res://scripts/enemy/enemy_registry.gd")
	var enemy_at:=p.global_position+xyz(f.forward)*1.5
	if not expect(world.is_free(enemy_at,.60),"existing enemy fixture has a real free sighted position on the core"):return
	_keep_next=true
	var feral:Node=_enemy_spawner.spawn(enemies.get_enemy(&"shadow_creature"),enemy_at)
	var enemy_start:Vector3=feral.global_position
	for i in 125:
		if p.health.hp<hp_before:break
		await ticks(1)
	if not expect(is_instance_valid(feral) and feral==_old_enemy and p.health.hp<hp_before and waves.quiet_used and waves.quiet_remaining>0,
			"existing Feral actually pursued/struck player during quiet, no immunity (HP %d→%d; moved %.2fm)"%[hp_before,p.health.hp,feral.global_position.distance_to(enemy_start)]):return
	var hurt_hp:int=p.health.hp
	_enemy_spawner.remove(feral)
	await ticks(12)
	# Preserve a physically local comparison point even after normal knockback.
	if not layout.is_quiet_branch_at(p.global_position):
		if not await _walk(p,PackedVector2Array([inner]),false):return
	if not expect(waves.quiet_remaining>4.65,"enough real clock remains for matched admission observation and physical exit"):return
	var q0:int=waves.quiet_opportunities
	var suppressed0:int=waves.quiet_suppressed
	var admitted0:=_attempts(waves)
	var spawned0:int=waves.spawned
	var clock0:float=waves.run_time
	# Leave 3.6s after this observation for actual walking out and reentering.
	var sample_ticks:=mini(180,maxi(60,floori((waves.quiet_remaining-3.6)*60.0)))
	await ticks(sample_ticks)
	var q:int=waves.quiet_opportunities-q0
	var suppressed:int=waves.quiet_suppressed-suppressed0
	var admitted:=_attempts(waves)-admitted0
	var nominal_rate:float=q/(waves.run_time-clock0)
	var admitted_rate:float=admitted/(waves.run_time-clock0)
	var expected:=floori(waves.quiet_opportunities/4.0)-floori(q0/4.0)
	if not expect(waves.quiet_active() and q>=5 and admitted>=1 and waves.spawned>=spawned0 and admitted==expected and q==suppressed+admitted and admitted_rate<baseline_rate*.55,
			"actual due quiet=%d, consumed=%d, admitted=%d; nominal %.2f/s, admitted %.2f/s vs outside %.2f/s"%[q,suppressed,admitted,nominal_rate,admitted_rate,baseline_rate]):return
	if not expect(waves._budget<1.01 and waves.max_spawned_in_a_tick<=waves.MAX_PER_TICK and waves.phase==waves.phase_at(waves.run_time)[0]
			and schedule_rng.state==schedule_before and p.health.hp==hurt_hp,"no deferred burst, schedule alteration, or healing inside"):return
	await key(KEY_ESCAPE)
	var pause_left:float=waves.quiet_remaining
	var pause_clock:float=waves.run_time
	var paused_pos:=p.global_position
	var pause_opps:int=waves.quiet_opportunities
	await ticks(60)
	if not expect(paused and p.global_position==paused_pos and is_equal_approx(waves.quiet_remaining,pause_left) and is_equal_approx(waves.run_time,pause_clock) and waves.quiet_opportunities==pause_opps,"normal menu pause freezes the same gameplay timer and due-opportunity counter"):return
	await key(KEY_ESCAPE)
	if not expect(not paused,"ordinary resume after pause"):return
	var outside:=road[0].lerp(road[1],.20)
	if not expect(await _walk(p,PackedVector2Array([road[1],outside]),false) and not waves.quiet_active() and waves.quiet_remaining>0,"physical departure immediately makes normal pressure eligible, timer still running"):return
	var after_leave:float=waves.quiet_remaining
	var left_q:int=waves.quiet_opportunities
	var leave_attempts:=_attempts(waves)
	await ticks(36)
	if not expect(_attempts(waves)>leave_attempts and waves.quiet_opportunities==left_q and waves.quiet_remaining<after_leave and waves._budget<1.01,"unbanked ordinary spawn attempts resume while outside; countdown does not pause there"):return
	var prior:float=waves.quiet_remaining
	if not expect(await _walk(p,PackedVector2Array([actual_core[0]]),false) and waves.quiet_used and waves.quiet_remaining<prior and waves.quiet_remaining>0,"reentered physical core before expiry but did not reset the spent window"):return
	for i in 260:
		if waves.quiet_remaining<=0:break
		await ticks(1)
	await ticks(2)
	if not expect(waves.quiet_used and waves.quiet_remaining==0 and not waves.quiet_active() and gate.status.is_visible_in_tree() and gate.status.text==("ПЕРЕДЫШКА ОКОНЧЕНА" if wanted=="ru" else "RESPITE ENDED"),"expiry occurs at the real player inside the core, clear localized end cue"):return
	var expired_q:int=waves.quiet_opportunities
	var expired_attempts:=_attempts(waves)
	await ticks(70)
	if not expect(waves.quiet_opportunities==expired_q and _attempts(waves)>expired_attempts and waves._budget<1.01,"spent quiet road cannot delay or farm further admissions"):return
	if not expect(await _walk(p,PackedVector2Array([road[1],road[2],road[3]]),false) and map.discovered_junctions().has(&"quiet_rejoin"),"actual detour visits the opposite named exit, full physical route connected"):return
	# Declared heavy cat fixture at reached exit. Real E capture; unmodified
	# carry speed, real return through same expired branch to altar vicinity.
	var cats:Script=load("res://scripts/cat/cat_registry.gd")
	carry=main.spawner._spawn_at(xyz(road[3].lerp(road[2],.075)),cats.get_species(&"fat_cat"))
	carry.state=carry.State.TIRED
	carry._tired_ms=2000
	await key(KEY_E)
	for i in 100:
		if p.is_carrying():break
		await ticks(1)
	if not expect(p.is_carrying() and carry.get_parent()==p.carry_anchor,"real E catch at the reachable far quiet return"):return
	var home:=road.duplicate();home.reverse()
	distance=0
	frames=0
	max_speed=0
	if not expect(await _walk(p,home,true) and max_speed<=p.move_speed()*p._carry_factor()+.03 and waves.quiet_used and waves.quiet_remaining==0 and waves.quiet_opportunities==expired_q,"same heavy cat traverses spent quiet road at normal carry speed; no second window: %.1fm in %.2fs"%[distance,frames/60.0]):return
	var altar:PackedVector2Array=f.approach.duplicate();altar.reverse()
	altar.append(altar[-1].normalized()*5.4)
	if not expect(await _walk(p,altar,true) and p.health.hp==hurt_hp and main.pit.energy==energy_before and run.ledger.offerings==ledger_before and run.experience.total_xp==xp_before and run.stats.snapshot()==stats_before,
			"wet-free return with original hurt HP, no incidental health/energy/XP/stat/receipt changes from quiet exploration"):return
	# Real replay is a fresh run of the same seed. No spent quiet state or
	# discovery may leak, even when the previous cultist still holds a cat.
	events.enemy_spawned.disconnect(_new_enemy)
	await key(KEY_ESCAPE)
	var menu:=main.get_node("PauseMenu")
	var run_before:int=run.run_number
	if not await click(menu._replay):return
	for i in 240:
		if run.run_number>run_before and current_scene!=main and is_instance_valid(current_scene):break
		await ticks(1)
	var fresh:=current_scene
	if not expect(is_instance_valid(fresh) and fresh!=main and run.run_number==run_before+1,"actual menu replay creates fresh ordinary clearing"):return
	if not await hunt(fresh):return
	var fresh_wave:Node=fresh.waves
	if not expect(world.layout.seed==seed_id and world.layout.quiet_branch==f and not fresh_wave.quiet_used and fresh_wave.quiet_remaining==0 and fresh_wave.quiet_opportunities==0 and fresh.get_node("PilgrimMapState").discovered_junctions().is_empty(),"same-seed replay preserves actual rare geometry, resets only run-local respite/discovery like other state"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id])
	quit(0)
