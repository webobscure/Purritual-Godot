class_name LunarChasePressureJourneyTree
extends "res://tests/newcomer_journey.gd"
## 069 targeted regression: real ordinary released seed0 summons Lunar.
## At legal OUTER melee orbit (outside movement preferred/chase threshold),
## the stock player must not indefinitely suppress all visible boss attacks.
## No pose/HP/cooldown override. Real keyboard orbit, auto blade + mouse
## attacks, and stock no-dash movement into the already visible gap.
class Tick extends Node:
	var step:Callable
	func _physics_process(delta:float)->void:
		if step.is_valid():step.call(delta)

var main:Node
var p:CharacterBody3D
var boss:CharacterBody3D
var balance:Node
var elapsed:=0.0
var close_s:=0.0
var hits:=0
var damage:=0
var wounds:=0
var started:=false
var done:=false
var prev_state:=""
var committed_from:=""
var outer_cues:=0
var dangerous_cues:=0
var released:=0
var marker:Dictionary={}
var marker_age:=0.0
var last_click:=-5.0
var last_cast:=-5.0
var last_release_count:=0
var safe_at_release:=false
var safe_after_wave:=false
var boss_hp0:=0
var visible_commit:Array=[]
var progress_log:Array=[]

func _flat(v:Vector3)->Vector3:return Vector3(v.x,0,v.z)
func _dist()->float:return _flat(p.global_position-boss.global_position).length()
func _limit()->float:return boss.body_radius+balance.player_attack_range()
func _drive(d:Vector3)->void:movement(d.rotated(Vector3.UP,-float(p._camera_yaw)))

func _tap(button:MouseButton)->void:
	var cam:=root.get_camera_3d()
	var pos:=_flat(boss.global_position)
	var uv:=root.get_final_transform()*cam.unproject_position(pos)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=button;e.position=uv;e.global_position=uv;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()

func _overlaps(at:Vector3)->bool:
	return boss.circle_overlaps_arc(at,balance.player_radius(),marker.origin,marker.inner,marker.outer,marker.heading,marker.half)

func _step(dt:float)->void:
	if not started or done:return
	elapsed+=dt
	var distance:=_dist()
	var actual_goal:=_limit()-.15 # legal 3.87m; tight outer contact orbit
	if boss.current_state_name()=="chase" and distance>boss.preferred_range()+.05 and distance<=_limit():
		close_s+=dt
	var radial:=_flat(p.global_position-boss.global_position).normalized()
	var tangent:=Vector3.UP.cross(radial)
	var dir:=Vector3.ZERO
	if distance>actual_goal+.08:dir=(-radial+tangent*.08).normalized()
	elif distance<actual_goal-.10:dir=(radial+tangent*.15).normalized()
	else:dir=tangent
	var tell:Node3D=boss._tell
	if tell.is_visible_in_tree() and marker.is_empty():
		marker={"origin":_flat(tell.global_position),"inner":tell.inner_radius,"outer":tell.outer_radius,"heading":tell.gap_heading,"half":tell.gap_half}
		marker_age=0.
		var outer:bool=committed_from=="chase" and distance>boss.preferred_range()+.05 and distance<=_limit()+.001
		if outer:outer_cues+=1
		var dangerous:=_overlaps(p.global_position)
		if outer and dangerous:dangerous_cues+=1
		if outer:
			visible_commit.append({"distance":distance,"dangerous":dangerous,"origin":str(marker.origin),"profile":boss.committed_wave(),"from":committed_from})
	elif not marker.is_empty():
		marker_age+=dt
	# Actual visible safe gap, never future hidden direction or a teleported
	# escape. Leave ample capsule margin at the central bearing.
	if not marker.is_empty() and tell.is_visible_in_tree() and marker_age>=.15:
		var r:=maxf(_flat(p.global_position-Vector3(marker.origin)).length(),boss.body_radius+balance.player_radius()+.15)
		var heading:float=marker.heading
		var goal:=Vector3(marker.origin)+Vector3(cos(heading),0,sin(heading))*r
		var diff:=_flat(goal-p.global_position)
		dir=diff.normalized() if diff.length()>.20 and _overlaps(p.global_position) else Vector3.ZERO
	_drive(dir)
	if elapsed-last_click>=.20 and distance<=_limit()+.08:
		last_click=elapsed;_tap(MOUSE_BUTTON_LEFT)
	if elapsed-last_cast>=.14 and p.ritual_cast.is_available() and distance<=boss.body_radius+balance.RITUAL_CAST_REACH_M-.12:
		last_cast=elapsed;_tap(MOUSE_BUTTON_RIGHT)
	if boss.wave_releases>last_release_count:
		released+=boss.wave_releases-last_release_count
		last_release_count=boss.wave_releases
		if not marker.is_empty() and dangerous_cues>0:safe_at_release=not _overlaps(p.global_position)
	if not tell.is_visible_in_tree() and not marker.is_empty():
		if dangerous_cues>0 and released>0 and safe_at_release and wounds==0:safe_after_wave=true
		marker.clear()
		if safe_after_wave and outer_cues>0 and close_s>.20 and hits>0:done=true
	if elapsed>=22.0:done=true

func _journey()->void:
	if not expect(_isolated() and not OS.get_cmdline_user_args().has("--route-trial"),"disposable ordinary native F5, no trial override"):return
	root.size=Vector2i(1280,720)
	await ticks(3)
	main=await arrival(MAIN)
	if main==null:return
	run_state=root.get_node("RunState");language=root.get_node("Language");balance=root.get_node("Balance")
	var guide:=get_first_node_in_group("first_run_guide")
	if guide.is_open():
		if language.current!="en" and not await click(guide._language):return
		if not await click(guide._skip):return
	if not await hunt(main):return
	p=main.player
	main.waves.active=false;main.spawner.set_enabled(false);main.enemy_spawner.clear()
	for c:Node in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	if not expect(run_state.run_seed==0 and run_state.is_ordinary_clearing() and p.auto_attack and run_state.upgrades.owned().is_empty() and p.health.hp==10 and p.health.max_hp==10,"native seed0 stock player, no perks or preconditioning"):return
	main.pit.add_energy(main.pit.target_energy)
	for i in 750:
		if main.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	boss=main.flow.boss
	if not expect(is_instance_valid(boss) and boss.boss_id()==&"lunar_guardian" and main.flow.selected_boss_id()==&"lunar_guardian" and boss.health.hp==boss.health.max_hp and not p.health.is_invulnerable(),"actual ordinary Lunar summon, full Health; no forced actor or immunity"):return
	boss_hp0=boss.health.hp
	prev_state=boss.current_state_name()
	boss.state_changed.connect(func(s:String):
		if s=="arc_windup":committed_from=prev_state
		prev_state=s)
	boss.health.damaged.connect(func(n:int,remaining:int,source:Node):
		if source==p:hits+=1;damage=boss_hp0-remaining)
	p.health.wound_accepted.connect(func(_id:StringName,_kind:StringName,_r:int):wounds+=1)
	var tick:=Tick.new();tick.process_physics_priority=-100;tick.step=_step
	main.add_child(tick);started=true
	for i in 3800:
		if done:break
		await ticks(1)
	started=false;_stop_moving();p.auto_attack=false
	print("LUNAR_PRESSURE ",JSON.stringify({"seed":0,"game_s":elapsed,"legal_outer_chase_s":close_s,"accepted_player_hits":hits,"boss_damage":damage,"boss_phase":boss.phase_index,"outer_cues":outer_cues,"dangerous_outer_cues":dangerous_cues,"actual_wave_releases":released,"wounds":wounds,"stock_walk_safe_at_release":safe_at_release,"safe_after_wave":safe_after_wave,"commits":visible_commit}))
	if not expect(close_s>.20 and hits>5 and damage>0 and boss.health.hp==boss_hp0-damage and p.health.max_hp==10,"actual legal outer melee orbit sustained accepted contacts during chase"):return
	if not expect(outer_cues>0 and dangerous_cues>0 and released>0,"outer melee chase cannot suppress boss: actual dangerous visible wave commits directly from chase"):return
	if not expect(safe_after_wave and p.health.hp==10 and wounds==0,"actual stock-speed no-dash walk follows visible safe gap through real wave, not artificial immunity"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (0)"%checks);quit(0)
