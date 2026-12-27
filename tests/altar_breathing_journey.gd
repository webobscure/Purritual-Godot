class_name AltarBreathingJourneyTree
extends "res://tests/altar_gifts_journey.gd"
## Ordinary F5. Actual registered cats, safe tired fixture, stock E capture,
## physical ballistic delivery, actual blessing confirmation and completion.
## Selected Golden species compress test duration: the real registered worth
## and genuine random gift are used, not a debug meter or forged receipt.
var breath: Node3D
var stages: Array[int]=[]
var menu: Node
const GOLD:=&"golden_cat"
func _bind_breath()->void:
	_bind()
	breath=pit.get_node("AltarBreathing")
	menu=main.get_node("PauseMenu")
func _state_breath()->Array:
	var transforms:=[]
	for m in breath._marks:transforms.append(m.transform)
	var materials:=[]
	for mat in breath._ink:materials.append([mat.albedo_color,mat.emission_energy_multiplier])
	var rings:=[]
	for ring in pit._rings:rings.append([ring.transform,ring.material_override.emission_energy_multiplier])
	return [breath.stage,breath.shown,breath.stage_mix,breath.phase,breath.beat,breath.frequency,breath.motion_weight,pit._pit_light.light_energy,pit._core_material.emission_energy_multiplier,transforms,materials,rings]
func _logic()->Dictionary:
	var rng:Dictionary={}
	for tag in run_state._streams:rng[tag]=run_state._streams[tag].state
	return {"seed":run_state.run_seed,"stats":run_state.stats.snapshot(),"hp":p.health.hp,"energy":pit.energy,"receipt_count":run_state.ledger.offerings,"rng":rng,"serials":run_state._serials.duplicate(),"upgrades":run_state.upgrades.owned()}
func _choose_blessings()->bool:
	# Only the actual queued ritual cards are accepted. No granting perks by
	# code and no clearing pause reasons to speed the test.
	for attempt in 14:
		await ticks(9)
		if main.blessing_screen.is_open():
			await key(KEY_1);await key(KEY_1);await ticks(45)
			continue
		if not paused and run_state.ledger.ready==0:return true
	return expect(false,"real earned blessing choices close normally")
func _offer_check(id:StringName)->bool:
	var old_energy:int=pit.energy
	var old_count:int=run_state.ledger.offerings
	if not expect(await _offer(id),"actual E capture/throw and accepted registry cat: "+String(id)):return false
	var accepted:Dictionary=actual[-1]
	if not expect(accepted.source==&"manual_throw" and accepted.species==id and accepted.before==old_energy and accepted.after==pit.energy and run_state.ledger.offerings==old_count+1 and pit.energy>old_energy,"genuine meter and exactly one receipt, no visual credit %d -> %d"%[old_energy,pit.energy]):return false
	return true
func _sample(frames:int)->Dictionary:
	var min_light:=INF;var max_light:=0.0;var min_core:=INF;var max_core:=0.0
	var min_r:=INF;var max_r:=0.0;var travel:=0.0;var max_delta:=0.0
	var last:float=pit._pit_light.light_energy;var prev:float=breath.phase
	var last_spin:float=pit._rings[0].rotation.y;var spin_travel:=0.0
	for i in frames:
		await ticks(1)
		var light:float=pit._pit_light.light_energy;var core:float=pit._core_material.emission_energy_multiplier
		var radial:float=Vector2(breath._marks[0].position.x,breath._marks[0].position.z).length()
		min_light=minf(min_light,light);max_light=maxf(max_light,light);min_core=minf(min_core,core);max_core=maxf(max_core,core)
		min_r=minf(min_r,radial);max_r=maxf(max_r,radial);max_delta=maxf(max_delta,absf(last-light));last=light
		travel+=angle_difference(prev,breath.phase);prev=breath.phase
		var spin:float=pit._rings[0].rotation.y;spin_travel+=absf(angle_difference(last_spin,spin));last_spin=spin
	return {"light":[min_light,max_light],"core":[min_core,max_core],"radial":max_r-min_r,"cycles_per_sec":travel/TAU/(float(frames)/60.0),"max_delta":max_delta,"spin_per_sec":spin_travel/(float(frames)/60.0)}
func _measure_stage(want:int)->bool:
	await ticks(95)
	var rate:float=breath.CADENCE[want]
	var shape:Dictionary=await _sample(300 if want==0 else 210)
	print("BREATH SAMPLE stage=",want," energy=",pit.energy," rate=",breath.frequency," data=",shape)
	var good:bool=breath.stage==want and pit._stage==want and is_equal_approx(breath.frequency,rate) and absf(shape.cycles_per_sec-rate)<.04 and shape.light[0]>=7.5 and shape.light[1]<=18.0 and shape.max_delta<.18 and shape.light[1]-shape.light[0]>(.08 if want==0 else .30) and shape.core[1]>shape.core[0] and shape.radial>.035 and shape.spin_per_sec>(.08+.07*want)
	return expect(good,"actual materials, integrated cadence, rim and arc movement reflect authored stage %d, no sharp change"%want)
func _project()->bool:
	var cam:=root.get_camera_3d()
	var screen_rect:Rect2=root.get_final_transform()*root.get_visible_rect()
	var valid:=true;var sizes:=[];var areas:=[]
	for mark:MeshInstance3D in breath._marks:
		var points:PackedVector3Array=mark.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
		var lo:=Vector2.INF;var hi:=-Vector2.INF;var projected:=PackedVector2Array()
		for v in points:
			var at:=mark.global_transform*v
			var px:=root.get_final_transform()*cam.unproject_position(at)
			lo=lo.min(px);hi=hi.max(px);projected.append(px)
			var r:=Vector2(at.x-pit.global_position.x,at.z-pit.global_position.z).length()
			valid=valid and cam.is_position_in_frustum(at) and screen_rect.has_point(px) and r<pit.pit_radius+.06 and at.y>=.10 and at.y<=.28
		var area:=0.0
		for i in range(0,projected.size(),3):area+=absf((projected[i+1]-projected[i]).cross(projected[i+2]-projected[i]))*.5
		sizes.append(hi-lo);areas.append(area)
		var material:=mark.get_surface_override_material(1) as StandardMaterial3D
		valid=valid and mark.is_visible_in_tree() and not material.no_depth_test and material.emission_enabled and material.emission_energy_multiplier>0.42 and mark.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("BREATH GEOMETRY window=",root.size," sizes=",sizes," colored triangle area=",areas," depth/rim=",valid)
	return valid and sizes.all(func(sz):return sz.x>5.0 and sz.y>2.5) and areas.all(func(a):return a>6.0)
func _open_settings()->bool:
	await key(KEY_ESCAPE)
	if not expect(paused and menu.is_open(),"actual ordinary pause"):return false
	return await click(menu._settings)
func _close_settings()->bool:
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused,"original settings return and resume")
func _journey()->void:
	if not expect(_isolated(),"real ordinary F5 isolated breathing test"):return
	root.size=Vector2i(850,480);await ticks(3)
	main=await arrival(MAIN)
	if main==null:return
	run_state=root.get_node("RunState");events=root.get_node("Events");language=root.get_node("Language");access=root.get_node("Accessibility");audio=root.get_node("AudioManager");registry=load("res://scripts/cat/cat_registry.gd")
	requested_language="en" if run_state.run_seed==42 else "ru"
	_observe();_bind_breath()
	events.ritual_stage_reached.connect(func(n:int):stages.append(n))
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(main):return
	await _quiet();p.auto_attack=false
	if not expect(pit.energy==0 and breath.stage==0 and breath._marks.size()==6 and breath.find_children("*","Light3D").is_empty() and gift._marks.size()==3 and gift.started==0,"one bounded altar representation, original species glyph tree separate"):return
	var untouched:=_logic()
	if not await _measure_stage(0):return
	if not expect(_logic()==untouched and stages.is_empty(),"idle visual breathing never touches stats/HP/seed/streams/serials/ledger or threshold events"):return
	# Both actual existing species gift responses still match their original
	# accepted scalar receipt and occur in their original outside rim lane.
	if not await _offer_check(ORANGE):return
	if not expect(_receipt_matches(actual[-1],SPEED) and breath.stage==0 and gift.started==1,"accepted Orange still owns its existing distinct glyph"):return
	if not await _offer_check(MUSHROOM):return
	if not expect(_receipt_matches(actual[-1],SPORE) and gift.started==2,"accepted Mushroom still owns the original independent glyph"):return
	if not await _choose_blessings():return
	var seen_stage:=0
	for i in 12:
		if pit._stage>=2:break
		var before:float=breath.shown
		if not await _offer_check(GOLD):return
		if not expect(breath.shown<=maxf(before,pit.fraction()) and breath.shown<=pit.fraction()+.001,"receipt updates authoritative meter; presentation never leads it"):return
		if not await _choose_blessings():return
		if pit._stage>seen_stage:
			seen_stage=pit._stage
			if not await _measure_stage(seen_stage):return
	if not expect(seen_stage==2 and stages==[1,2] and pit.energy<pit.target_energy and main.flow.state_name()=="HUNT" and breath._activation(2)==1.0 and breath._ink[2].albedo_color.get_luminance()>breath.DORMANT.get_luminance()+.20,"actual .34/.67 crossings once and all three bright inlay pairs visible before full target"):return
	for dimensions in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
		root.size=dimensions;await ticks(5)
		if not expect(_project(),"actual camera projects the six colored depth-tested inlays inside the pit at %s"%dimensions):return
	root.size=Vector2i(850,480);await ticks(5)
	# Paused clock freezes the actual mesh and light, including legacy ring spin.
	if not await _open_settings():return
	var frozen:=_state_breath();var gameplay:=_logic()
	await ticks(80)
	if not expect(_state_breath()==frozen and _logic()==gameplay,"actual menu pause freezes the breath and all gameplay/RNG state"):return
	if not await click(menu._motion):return
	if not expect(access.reduced,"actual localized reduced-effects setting changed through the existing menu"):return
	if not await _close_settings():return
	await ticks(35)
	var steady:=_state_breath();var quiet:Dictionary=await _sample(180)
	print("BREATH REDUCED data=",quiet)
	if not expect(_state_breath()==steady and quiet.cycles_per_sec==0.0 and quiet.radial==0.0 and quiet.spin_per_sec==0.0 and quiet.light[0]==quiet.light[1] and quiet.core[0]==quiet.core[1] and breath._activation(2)==1.0,"reduced actual run holds still and keeps readable near-final light/inlays, no periodic changes"):return
	if requested_language=="en":
		if not await _open_settings() or not await click(menu._motion) or not await _close_settings():return
		await ticks(40)
	# Continue real physical receipts all the way to full target; no synthetic
	# meter/topup. The previous reduced toggle remains in Russian run.
	for i in 12:
		if pit.energy>=pit.target_energy:break
		if not await _offer_check(GOLD):return
		if pit.energy<pit.target_energy and not await _choose_blessings():return
	if not expect(pit.energy==pit.target_energy and main.flow.state_name()=="RITUAL_COMPLETE" and stages==[1,2,3] and pit.breathing.visible and run_state.ledger.closed,"actual final accepted manual receipt caps original meter and emits genuine completion exactly once"):return
	await ticks(55)
	if not expect(main.flow.state_name()=="RITUAL_COMPLETE" and breath.stage==3 and breath.shown==1.0 and breath.motion_weight==0.0 and breath.beat==.5 and breath.visible,"full actual ritual hold signals completed state still, without a new flash or panel"):return
	for i in 180:
		if main.flow.state_name()=="BOSS_SUMMON":break
		await ticks(1)
	await ticks(20)
	if not expect(main.flow.state_name()=="BOSS_SUMMON" and pit._summoning and not breath.visible and not gift.visible and is_equal_approx(pit._pit_light.light_energy,14.0+pit._summon_t*access.flash_gain()*42.0) and is_equal_approx(pit._fur_light.light_energy,pit._pit_light.light_energy*pit.FUR_LIGHT_SHARE),"true summon hides rim/gift view, retains original cinematic light formula and fur split"):return
	var previous_id:=breath.get_instance_id();var old_run:int=run_state.run_number
	await key(KEY_R);await ticks(8)
	main=await arrival(MAIN)
	if main==null:return
	_bind_breath()
	if not expect(not is_instance_id_valid(previous_id) and run_state.run_number!=old_run and pit.energy==0 and breath.stage==0 and breath.shown==0.0 and run_state.ledger.offerings==0 and gift.started==0 and breath._marks.size()==6,"real R frees previous breathing geometry, clears stage/receipt state, only one new controller"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,int(OS.get_cmdline_user_args()[0].get_slice("=",1))])
	quit(0)
