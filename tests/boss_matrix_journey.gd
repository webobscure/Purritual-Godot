class_name BossMatrixJourneyTree
extends "res://tests/newcomer_journey.gd"
## 069 terminal playtest matrix, not an AI model or a human playtest claim.
## Real ordinary F5, normal released roster chosen by seed, same legal build
## choices and fixed pilot across styles. Explicit stage flags only in the
## disclosed development mode. Quiet hunt fixture and real energy-completion
## summon; never modifies Health, collision, invulnerability or attack clocks.
## Pilot reads visible floor marks (not a boss's next move), reacts after .15
## game seconds, and uses actual WASD/Shift/LMB/RMB through the InputMap.
const BUILDS := {
	"base": [],
	"mobility": [&"swift_feet",&"swift_feet",&"swift_feet",&"quick_recovery",&"quick_recovery",&"quick_recovery"],
	"attack": [&"ritual_strength",&"ritual_strength",&"ritual_strength",&"frenzy",&"frenzy",&"frenzy"],
}
const IDS := [&"great_one",&"veiled_oracle",&"briar_regent",&"bengal_huntress",&"lunar_guardian"]
const REACTION := .15
const MARGIN := .18
const GAME_CAP := 300.0
const STALL_CAP := 45.0
const TICK_CAP := 48000
const CLICK_S := .20
const DIRECTIONS := 16
const DISTANCES := [.35,.65,.95,1.30,1.65,2.0,2.35,2.70,3.10,3.60,4.10,4.70,5.30,6.0]
const BODY_GAP := .12
class PilotTick extends Node:
	var step: Callable
	func _physics_process(delta: float) -> void:
		if step.is_valid(): step.call(delta)

var main: Node
var p: CharacterBody3D
var boss: CharacterBody3D
var world: Node
var balance: Node
var pilot: PilotTick
var style := ""
var expected_id := &""
var development := false
var seed := 0
var report: Dictionary = {}
var started := false
var measuring := false
var terminal := ""
var cap_reason := ""
var marker: Dictionary = {}
var marker_age := 0.0
var escape_goal := Vector3.INF
var last_replan := -10.0
var last_motion := Vector3.ZERO
var last_path_progress := 0.0
var last_click := -10.0
var last_cast_click := -10.0
var last_contact := 0.0
var previous_boss_hp := 0
var previous_player_hp := 0
var previous_position := Vector3.ZERO
var pending_wound: Array = []
var orbit_sign := 1.0
var host_start := 0
var released_this_marker := false

func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix+"="):return a.get_slice("=",1)
	return ""

func _flat(v: Vector3) -> Vector3:return Vector3(v.x,0.0,v.z)
func _v2(v: Vector3) -> Vector2:return Vector2(v.x,v.z)
func _distance() -> float:return _v2(p.global_position-boss.global_position).length()
func _body_radius() -> float:return balance.boss_radius_for(boss)
func _player_radius() -> float:return balance.player_radius()
func _melee_limit() -> float:return _body_radius()+run_state.value(run_state.ATTACK_RANGE)
# Stay just inside the intended approach standoff as well as within actual
# dagger reach. The separate 069 Lunar-pressure gate tests its legal outer
# reach deliberately; this full-fight pilot must not kite in that boundary band.
func _comfort() -> float:
	return maxf(_body_radius()+_player_radius()+BODY_GAP,minf(_melee_limit()-.30,boss.preferred_range()-.22))
func _cast_limit() -> float:return _body_radius()+balance.RITUAL_CAST_REACH_M
func _floor_point() -> Vector3:return _flat(p.global_position)

func _key_motion(dir: Vector3) -> void:
	# The real eight-direction physical keyboard path, camera-relative.
	var before := held.duplicate()
	movement(dir.rotated(Vector3.UP,-float(p._camera_yaw)))
	for k in held:
		if not before.has(k):report["move_key_presses"]+=1
	last_motion=dir

func _mouse_tap(at: Vector3, button: MouseButton) -> bool:
	var cam := root.get_camera_3d()
	if cam == null or cam.is_position_behind(at):return false
	var logical := cam.unproject_position(at)
	if not root.get_visible_rect().grow(-4.0).has_point(logical):return false
	var physical := root.get_final_transform()*logical
	# Mouse movement and actual click at the projected ground bearing. No
	# model yaw assignment, direct cast call or fabricated weapon activation.
	var motion := InputEventMouseMotion.new()
	motion.position=physical;motion.global_position=physical
	Input.parse_input_event(motion);Input.flush_buffered_events()
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index=button;e.position=physical;e.global_position=physical;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
	return true

func _try_dash(dir: Vector3, goal: Vector3) -> bool:
	if dir.length_squared()<.4 or not p.dash_available():return false
	var forward:Vector3=p.ritual_cast_facing()
	# Keyboard Shift uses current actual facing, including a committed
	# swing's yaw. Never turn it programmatically for a perfect evade.
	if forward.dot(dir.normalized())<.90:return false
	if _floor_point().distance_to(goal)<.85:return false
	var end:Vector3=_floor_point()+forward*run_state.value(run_state.DASH_DISTANCE)
	if not _walkable(_floor_point(),end):return false
	if not marker.is_empty() and _clearance(end,marker)<MARGIN:return false
	var before:Dictionary=p.dash_status()
	report["dash_presses"]+=1
	key_state(KEY_SHIFT,true);key_state(KEY_SHIFT,false)
	if float(p.dash_status().remaining)>float(before.remaining)+.05:
		report["dash_accepted"]+=1
		return true
	return false

## Snapshot the actually VISIBLE committed markings. No reading the player's
## future target, hidden phase wait, attack RNG or future variants.
func _seen_mark() -> Dictionary:
	if boss.boss_id()==&"great_one":
		var decal:MeshInstance3D=boss.telegraph
		if not decal.is_visible_in_tree():return {}
		var size:Vector3=decal.mesh.size
		return {"shape":"box","origin":_flat(decal.global_position),"basis":decal.global_basis,
			"half":Vector2(size.x,size.z)*.5,"progress":boss._paw_tell.charge,"active":boss._paw_tell.mode==boss._paw_tell.Mode.ACTIVE,"kind":"paw"}
	var tell:Node3D=boss._tell
	if not is_instance_valid(tell) or not tell.is_visible_in_tree():return {}
	var kind:=String(boss.boss_id())
	match boss.boss_id():
		&"veiled_oracle":
			kind="disc" if tell.inner_radius<=.01 else "ring"
			return {"shape":"annulus","origin":_flat(tell.global_position),"inner":tell.inner_radius,"outer":tell.outer_radius,"progress":tell.progress,"active":tell.mode==tell.Mode.ACTIVE,"kind":kind}
		&"briar_regent":
			return {"shape":"capsule","a":_flat(tell.global_position),"b":_flat(tell._end),"r":tell.R,
				"progress":tell.progress,"active":tell.mode==tell.Mode.ACTIVE,"kind":"lane"}
		&"bengal_huntress":
			kind="counter_pounce" if tell.get("pattern")==1 else "pounce"
			return {"shape":"disc","origin":_flat(tell.global_position),"r":tell.radius,"progress":tell.progress,"active":tell.mode==tell.Mode.AIR,"kind":kind}
		&"lunar_guardian":
			return {"shape":"crescent","origin":_flat(tell.global_position),"inner":tell.inner_radius,"outer":tell.outer_radius,
				"heading":tell.gap_heading,"half_angle":tell.gap_half,"progress":tell.progress,"active":tell.mode==tell.Mode.ACTIVE,"kind":String(tell.variant)}
	return {}

## Signed distance to the initial visible dangerous footprint, less the real
## player capsule. Positive means outside. Holding the *whole warning* clear
## during a moving wave/lane is deliberately conservative, not predicting a
## hidden per-tick damage band, and keeps the same pilot for all three builds.
func _clearance(at: Vector3, mark: Dictionary) -> float:
	var radius:=_player_radius()
	match String(mark.shape):
		"box":
			var basis:Basis=mark.basis
			var local:=basis.inverse()*(_flat(at)-Vector3(mark.origin))
			var half:Vector2=mark.half
			var d:=Vector2(absf(local.x)-half.x,absf(local.z)-half.y)
			return Vector2(maxf(d.x,0.),maxf(d.y,0.)).length()+minf(maxf(d.x,d.y),0.)-radius
		"capsule":
			var q:=_v2(at)
			return q.distance_to(Geometry2D.get_closest_point_to_segment(q,_v2(mark.a),_v2(mark.b)))-float(mark.r)-radius
		"disc":
			return _v2(at-Vector3(mark.origin)).length()-float(mark.r)-radius
		"annulus","crescent":
			var q:=_v2(at-Vector3(mark.origin))
			var d:=q.length()
			var inner:float=mark.inner
			var outer:float=mark.outer
			if mark.shape=="crescent":
				var heading:float=mark.heading
				var half:float=mark.half_angle
				var a:=absf(wrapf(q.angle()-heading,-PI,PI))
				if a<half:
					var shortest:=INF
					for sign_value:float in [-1.,1.]:
						var lip:=Vector2.from_angle(heading+sign_value*half)
						shortest=minf(shortest,q.distance_to(lip*clampf(q.dot(lip),inner,outer)))
					return shortest-radius
			return (d-outer if inner<=.001 else maxf(inner-d,d-outer))-radius
	return -INF

func _walkable(from: Vector3,to: Vector3) -> bool:
	var r:=_player_radius()+.055
	if not world.is_inside(to,r) or not world.segment_clear(from,to,r) or not world.is_free(to,r):return false
	# This pilot never deliberately dives into an invulnerable pocket under
	# a boss's body. If a legal pounce landed on us, let it step back OUT.
	var centre:=_v2(boss.global_position)
	var body_clear:=_body_radius()+_player_radius()+BODY_GAP
	var a:=_v2(from);var b:=_v2(to)
	if b.distance_to(centre)<body_clear:return false
	if a.distance_to(centre)>=body_clear and Geometry2D.get_closest_point_to_segment(centre,a,b).distance_to(centre)<body_clear:return false
	var pose:=p.global_transform
	pose.origin=from+Vector3.UP*.03
	return not p.test_move(pose,to-from,null,.002,false)

func _find_escape() -> Vector3:
	var from:=_floor_point()
	if _clearance(from,marker)>=MARGIN:return from
	var best:=Vector3.INF
	var best_cost:=INF
	var engage:=_flat(boss.global_position)
	if boss.boss_id()==&"bengal_huntress":engage=Vector3(marker.origin)
	for i in DIRECTIONS:
		# Four cardinal and diagonal paths plus intermediate goal bearings;
		# actual keyboard may zig-zag, never teleport to these goal points.
		var a:=TAU*float(i)/DIRECTIONS
		var dir:=Vector3(cos(a),0,sin(a))
		for distance:float in DISTANCES:
			var to:=from+dir*distance
			if _clearance(to,marker)<MARGIN:continue
			if not _walkable(from,to):continue
			# Shortest walk, with a modest preference for returning to reach
			# and the open central altar clearing rather than fleeing forever.
			var cost:=distance+.16*absf(to.distance_to(engage)-_comfort())+ .65*maxf(0.,to.length()-(world.layout.clearing_radius-2.0))
			if cost<best_cost:
				best_cost=cost;best=to
			break
	return best

func _normal_move() -> Vector3:
	var at:=_floor_point()
	var radial:=_flat(at-boss.global_position)
	var distance:=radial.length()
	radial=radial.normalized() if distance>.001 else Vector3.BACK
	var goal:=_comfort()
	var tangent:=Vector3.UP.cross(radial)*orbit_sign
	var dir:=Vector3.ZERO
	if distance<_body_radius()+_player_radius()+BODY_GAP:
		dir=radial
	elif distance>goal+.42:
		dir=(-radial+tangent*.18).normalized()
	elif distance<goal-.32:
		dir=(radial+tangent*.45).normalized()
	else:
		dir=(tangent+radial*clampf((goal-distance)/.46,-.65,.65)).normalized()
	# When the fight drifts toward scenery, choose the inward-moving orbit
	# without abandoning melee range. The same choice runs on every build.
	if at.length()>world.layout.clearing_radius-2.6 and tangent.dot(-at.normalized())<-.20:
		orbit_sign=-orbit_sign
		dir=(Vector3.UP.cross(radial)*orbit_sign+radial*clampf((goal-distance)/.50,-.74,.74)).normalized() if distance>goal-.32 and distance<goal+.42 else dir
	if not world.segment_clear(at,at+dir*1.1,_player_radius()+.05):
		# A human pilot sees the real scenery and can choose another direction.
		for ang:float in [.65,-.65,1.2,-1.2,1.7,-1.7]:
			var candidate:=dir.rotated(Vector3.UP,ang)
			if world.segment_clear(at,at+candidate*1.1,_player_radius()+.05) and world.is_inside(at+candidate*1.1,_player_radius()+.05):return candidate
	return dir

func _escape_move() -> Vector3:
	var at:=_floor_point()
	var c:=_clearance(at,marker)
	if c>=MARGIN and (not escape_goal.is_finite() or at.distance_to(escape_goal)<.48):
		return Vector3.ZERO
	if not escape_goal.is_finite() or (report.game_s-last_path_progress>.34 and report.game_s-last_replan>.22):
		last_replan=report.game_s
		escape_goal=_find_escape()
		last_path_progress=report.game_s
	if escape_goal.is_finite():
		var diff:=escape_goal-at
		return diff.normalized() if diff.length()>.12 else Vector3.ZERO
	# If no complete legal exit is found in the actual terrain, keep moving
	# toward increasing visible clearance and record this difficult cue.
	var best:=Vector3.ZERO
	var score:=c
	for i in DIRECTIONS:
		var a:=TAU*float(i)/DIRECTIONS
		var dir:=Vector3(cos(a),0,sin(a))
		var to:=at+dir*.85
		var value:=_clearance(to,marker)
		if value>score and _walkable(at,to):
			score=value;best=dir
	return best

func _observe_damage() -> void:
	p.attack_started.connect(func(_yaw:float,target:Node):
		if started:report["dagger_starts"]+=1;report["manual_dagger_starts"]+=1 if target==null else 0)
	p.attack_area.hit_landed.connect(func(_target:Node,amount:int):
		if started:report["dagger_hits"]+=1;report["dagger_nominal"]+=amount)
	p.ritual_cast.gesture_windup.connect(func(_windup:float):
		if started:report["cast_starts"]+=1)
	p.ritual_cast.gesture_release.connect(func():
		if started:report["cast_releases"]+=1)
	boss.health.damaged.connect(func(amount:int,remaining:int,source:Node):
		if not started:return
		var actual:=previous_boss_hp-remaining
		report["boss_damage"]+=actual;report["boss_nominal"]+=amount
		report["other_damage"]+=actual if source!=p else 0
		report["boss_hits"]+=1
		report["max_no_contact_s"]=maxf(report["max_no_contact_s"],report.game_s-last_contact)
		last_contact=report.game_s
		previous_boss_hp=remaining)
	p.health.wound_accepted.connect(func(id:StringName,kind:StringName,run:int):
		if started:pending_wound=[String(id),String(kind),run])
	p.health.damaged.connect(func(amount:int,remaining:int,_source:Node):
		if not started:return
		var actual:=previous_player_hp-remaining
		report["received"]+=actual;report["wound_nominal"]+=amount
		report.wounds.append({"game_s":report.game_s,"amount":actual,"requested":amount,
			"source":pending_wound[0] if not pending_wound.is_empty() else "",
			"kind":pending_wound[1] if not pending_wound.is_empty() else "",
			"run":pending_wound[2] if not pending_wound.is_empty() else -1})
		previous_player_hp=remaining;pending_wound=[])
	boss.phase_changed.connect(func(i:int,_name:String):
		if started and not report.phases.has(i):report.phases.append(i))

func _on_flow(state: String) -> void:
	if state=="BOSS_FIGHT" and not started:
		boss=main.flow.boss
		if not is_instance_valid(boss):return
		report.merge({"boss_id":String(boss.boss_id()),"boss_scene":boss.scene_file_path,"start":str(p.global_position),
			"boss_start_at":str(boss.global_position),"boss_hp_start":boss.health.hp,"boss_hp_max":boss.health.max_hp,
			"hp_start":p.health.hp,"hp_max":p.health.max_hp,"invuln_start":p.health.is_invulnerable(),
			"run":run_state.run_number,"move_speed":p.move_speed(),"dagger_hz":run_state.value(run_state.ATTACK_SPEED),
			"dagger_damage_stat":p.attack_area.damage,"dash_cooldown":run_state.value(run_state.DASH_COOLDOWN),
			"range":run_state.value(run_state.ATTACK_RANGE),"phases":[boss.phase_index]},true)
		previous_boss_hp=boss.health.hp;previous_player_hp=p.health.hp;previous_position=p.global_position
		started=true;measuring=true;host_start=Time.get_ticks_msec()
		_observe_damage()
	elif started and state in ["VICTORY","DEFEAT"]:
		terminal=state;measuring=false

func _step(delta: float) -> void:
	if not measuring or not is_instance_valid(boss):return
	report.game_s+=delta;report.physics_ticks+=1
	report["slow_ticks"]+=1 if delta+.001<1.0/Engine.physics_ticks_per_second else 0
	var movement_distance:=_flat(p.global_position-previous_position).length()
	report.move_m+=movement_distance;previous_position=p.global_position
	if movement_distance>.02:last_path_progress=report.game_s
	if p.auto_target()==boss:report.melee_s+=delta
	if _distance()<=_cast_limit():report.cast_s+=delta
	report.max_player_radius=maxf(report.max_player_radius,_v2(p.global_position).length())
	report.max_no_contact_s=maxf(report.max_no_contact_s,report.game_s-last_contact)
	# Long headless trials report checkpoints without treating them as rows.
	if int(report.game_s/30.0)>int((report.game_s-delta)/30.0):
		print("MATRIX_PROGRESS ",expected_id,"/",style," game_s=",roundf(report.game_s),
			" HP=",p.health.hp," boss=",boss.health.hp," melee=",report.dagger_hits,
			" dash=",report.dash_accepted," wounds=",report.wounds.size())
	if report.game_s>=GAME_CAP or report.physics_ticks>=TICK_CAP:
		cap_reason="TIME_CAP";return
	if report.game_s-last_contact>=STALL_CAP:
		cap_reason="CONTACT_STALL";return
	var visible:=_seen_mark()
	if visible.is_empty():
		marker.clear();marker_age=0.;escape_goal=Vector3.INF;released_this_marker=false
	elif marker.is_empty():
		marker=visible.duplicate(true);marker_age=0.;escape_goal=Vector3.INF;released_this_marker=false
		report.cues[visible.kind]=int(report.cues.get(visible.kind,0))+1
	else:
		marker_age+=delta
	if not visible.is_empty() and visible.active and not released_this_marker:
		released_this_marker=true
		report.releases[visible.kind]=int(report.releases.get(visible.kind,0))+1
	var dir:=_normal_move()
	if not marker.is_empty() and marker_age>=REACTION:
		dir=_escape_move()
		report.evasion_s+=delta
		if not escape_goal.is_finite() and dir==Vector3.ZERO and _clearance(_floor_point(),marker)<0:
			report.blocked_evasion_s+=delta
	_key_motion(dir)
	var dash_goal:=escape_goal if not marker.is_empty() else _floor_point()+dir*5.2
	var urgent:=not visible.is_empty() and marker_age>=REACTION and float(visible.progress)>=.30 and _clearance(_floor_point(),marker)<MARGIN
	if (urgent or (marker.is_empty() and _distance()>_comfort()+2.6)) and dash_goal.is_finite():
		_try_dash(dir,dash_goal)
	var target:=_flat(boss.global_position)
	target.y=p.global_position.y
	# Four-to-five clicks per second, real cursor path and autoattack buffer
	# share their existing cooldown. The RMB readiness cue is the HUD gate.
	if report.game_s-last_click>=CLICK_S and _distance()<=_melee_limit()+.08:
		last_click=report.game_s
		if _mouse_tap(target,MOUSE_BUTTON_LEFT):report.lmb_presses+=1
	if report.game_s-last_cast_click>=.14 and p.ritual_cast.is_available() and _distance()<=_cast_limit()-.12:
		last_cast_click=report.game_s
		if _mouse_tap(target,MOUSE_BUTTON_RIGHT):report.rmb_presses+=1

func _select_build() -> bool:
	var choices:Script=load("res://scripts/progression/upgrade_registry.gd")
	var picked:=BUILDS[style] as Array
	for id:StringName in picked:
		var d:Resource=choices.get_upgrade(id)
		if not is_instance_valid(d) or not run_state.upgrades.is_eligible(d) or not run_state.upgrades.take(d):
			return false
	report["picks"]=picked.duplicate()
	report["owned"]=run_state.upgrades.owned()
	var total:int=report.owned.values().reduce(func(a,b):return a+b,0)
	return total==picked.size() and p.health.hp==10 and p.health.max_hp==10

## Extension points for the native campaign journal witness. The normal matrix
## intentionally has no persistent journal; both hooks are observational.
func _observe_before_fight() -> bool:
	return true

func _observe_after_fight() -> bool:
	return true

func _journey() -> void:
	style=_arg("--matrix-build")
	expected_id=StringName(_arg("--matrix-boss"))
	development=OS.get_cmdline_user_args().has("--route-trial")
	if not expect(_isolated() and BUILDS.has(style) and expected_id in IDS and (not development or _arg("--boss")==String(expected_id)),"disposable actual F5 and declared matrix build/expected boss"):return
	root.size=Vector2i(1280,720)
	await ticks(3)
	main=await arrival(MAIN)
	if main==null:return
	run_state=root.get_node("RunState");events=root.get_node("Events");language=root.get_node("Language")
	world=root.get_node("World");balance=root.get_node("Balance")
	seed=run_state.run_seed
	var guide:=get_first_node_in_group("first_run_guide")
	if guide.is_open():
		if language.current!="en" and not await click(guide._language):return
		if not await click(guide._skip):return
	elif language.current!="en":language.choose("en")
	if not await hunt(main):return
	p=main.player
	if not _observe_before_fight(): return
	# Controlled boss-only comparison of otherwise unchanged actor builds,
	# not a claim about surviving hunt waves or randomly receiving these ranks.
	main.waves.active=false;main.spawner.set_enabled(false);main.enemy_spawner.clear()
	for c:Node in get_nodes_in_group("cats"):c.queue_free()
	await ticks(4)
	report={"expected_boss":String(expected_id),"seed":seed,"style":style,"development_trial":development,
		"game_s":0.0,"physics_ticks":0,"slow_ticks":0,"move_m":0.0,"move_key_presses":0,
		"lmb_presses":0,"rmb_presses":0,"dash_presses":0,"dash_accepted":0,"dagger_starts":0,"manual_dagger_starts":0,
		"dagger_hits":0,"dagger_nominal":0,"cast_starts":0,"cast_releases":0,"boss_damage":0,"boss_nominal":0,"boss_hits":0,"other_damage":0,
		"received":0,"wound_nominal":0,"wounds":[],"melee_s":0.0,"cast_s":0.0,"evasion_s":0.0,"blocked_evasion_s":0.0,
		"cues":{},"releases":{},"max_player_radius":0.0,"max_no_contact_s":0.0}
	if not expect(_select_build() and p.auto_attack and run_state.blessings.order.is_empty() and run_state.experience.total_xp==0,"legal documented manager ranks, full stock HP, ordinary auto blade, no hidden blessing/XP/perk"):return
	var roster:Script=load("res://scripts/bosses/boss_roster.gd")
	if not development and not expect(run_state.is_ordinary_clearing() and not main.flow.boss_roster_trial and roster.eligible(false).size()==5 and not roster.definition(expected_id).is_empty(),"final only: native released five-boss ordinary RUN, no override"):return
	pilot=PilotTick.new()
	pilot.process_physics_priority=-100
	pilot.step=_step
	main.add_child(pilot)
	events.level_state_changed.connect(_on_flow)
	# The same actual ritual-completion boundary, original cinema and actual
	# Health for each case. No boss instance is manually made or moved.
	main.pit.add_energy(main.pit.target_energy)
	for i in 750:
		if started:break
		await ticks(1)
	if not expect(started and is_instance_valid(boss) and boss.boss_id()==expected_id and main.flow.selected_boss_id()==expected_id and report.boss_hp_start==report.boss_hp_max and report.hp_start==10 and report.hp_max==10 and not report.invuln_start,"actual full-health native boss summon and stock player, correct seed/ID"):return
	if not development and not expect(main.flow._boss_route==&"" and main.flow._boss_zone==&"","neutral ordinary generated seed (no selected omen or forced boss)"):return
	while measuring and cap_reason.is_empty():
		await ticks(1)
	# Stop requesting moves/attacks BEFORE summarizing the actual endpoint.
	_stop_moving()
	measuring=false
	p.auto_attack=false
	var end_hp:int=p.health.hp
	var end_boss:int=boss.health.hp
	var outcome:=terminal if not terminal.is_empty() else cap_reason
	var snap:RefCounted=main.flow.terminal_snapshot()
	report.merge({"outcome":outcome,"flow":main.flow.state_name(),"hp_end":end_hp,"boss_hp_end":end_boss,
		"phase_end":boss.phase_index,"game_dps":float(report.boss_damage)/maxf(.001,report.game_s),
		"melee_pct":100.*report.melee_s/maxf(.001,report.game_s),"wall_s":(Time.get_ticks_msec()-host_start)/1000.,
		"magic_nominal":report.boss_nominal-report.dagger_nominal,"recap_boss":String(snap.boss_id) if snap!=null else "",
		"recap_outcome":String(snap.outcome) if snap!=null else "","recap_wound":String(snap.last_wound) if snap!=null else "",
		"victory_reveal":false},true)
	if terminal=="VICTORY":
		for i in 650:
			if is_instance_valid(main._kitten) and p.control_enabled:break
			await ticks(1)
		report.victory_reveal=is_instance_valid(main._kitten) and p.control_enabled
	print("BOSS_MATRIX_ROW ",JSON.stringify(report))
	var accounted:bool=report.boss_damage==report.boss_hp_start-end_boss and report.received==report.hp_start-end_hp and report.other_damage==0 and report.received==report.wounds.reduce(func(a,b):return a+int(b.amount),0) and report.wounds.all(func(w):return w.source==String(expected_id) and w.run==report.run and not String(w.kind).is_empty())
	if not expect(accounted,"only actual accepted boss/player Health deltas and exact wound provenance agree"):return
	if not expect(report.dagger_hits>0 and report.cast_starts>0 and report.boss_damage>0 and report.lmb_presses>0 and report.rmb_presses>0 and report.move_key_presses>0 and not report.cues.is_empty(),"real reachable dagger and ritual contact, physical inputs and visible boss attacks"):return
	if not expect((terminal=="VICTORY" and end_boss==0 and end_hp>0 and report.victory_reveal) or (terminal=="DEFEAT" and end_hp==0 and end_boss>0),"bounded fight ends in actual victory or defeat, not an unfinished cap/stall"):return
	if not expect(snap!=null and snap.boss_id==expected_id and String(snap.outcome)==terminal and main.flow.state_name()==terminal,"real terminal recap and LevelFlow agree with measured outcome"):return
	if not await _observe_after_fight(): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s/%s)"%[checks,expected_id,style])
	quit(0)
