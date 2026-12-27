class_name LunarRhythmJourneyTree
extends "res://tests/lunar_guardian_journey.gd"
## Actual staged F5 boss, inherited stock physical world/capsule helpers and
## floor mesh inspection. Meter fixture only to reach the real summon; the
## rhythm opens via accepted Boss Health damage, never a phase assignment.
## Ordinary WASD dodges both kinds; no modified speed, dash, or immunity.
const WIDE := &"wide"
const NARROW := &"narrow"
var phase_signals: Array[Dictionary] = []
var accepted_boss_hits: Array[Vector2i] = []
var actual_releases: Array[StringName] = []
var widths: Dictionary = {}
var pose_samples: Dictionary = {}
var initial_streams: Dictionary = {}
var initial_stats: Dictionary = {}
var _last_profile: Dictionary = {}

func _stream_states() -> Dictionary:
	var snapshot := {}
	for tag in run_state._streams:
		snapshot[tag] = (run_state._streams[tag] as RandomNumberGenerator).state
	return snapshot

func _profile(c: Dictionary, kind: StringName) -> bool:
	var data: Dictionary = bal.LUNAR_GUARDIAN_WAVE if kind==WIDE else bal.LUNAR_GUARDIAN_NARROW_WAVE
	var same: bool = c.size()==data.size()+2 and c.has("origin") and c.has("heading")
	for key in data:same = same and c.get(key)!=null and c[key]==data[key]
	if kind==WIDE:
		same = same and data.start==2.35 and data.limit==9. and data.thickness==.85 and data.speed==5.2 and data.gap_half==deg_to_rad(43.) and data.windup==1.20 and data.recovery==.90 and data.interval==2.0
	else:
		same = same and data.start==2.35 and data.limit==9. and data.thickness==.44 and data.speed==8. and data.gap_half==deg_to_rad(34.) and data.gap_offset==deg_to_rad(60.) and data.windup==1.05 and data.recovery==.72 and data.interval==1.60
	return same

## Read the actual brighter starting strip sent to the renderer. The last two
## surfaces are the true initial launch fill and outer boundary inside the
## same full danger sector. Physical pixels use the real active game camera.
func _launch(c: Dictionary) -> bool:
	if not _view(c,c.start,c.limit,true) or not _mesh_footprint(c,c.start,c.limit):return false
	var tell: Node3D=b._tell
	var mesh: Mesh=tell._draw.mesh
	if tell.variant!=c.kind or not is_equal_approx(tell.launch_width,float(c.thickness)) or mesh.get_surface_count()!=7:return false
	var arrays:Array=mesh.surface_get_arrays(5)
	var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var ink:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	if vs.size()<300 or ink.size()!=vs.size():return false
	var lo:=INF;var hi:=0.
	for i in vs.size():
		var radius:=Vector2(vs[i].x,vs[i].z).length()
		lo=minf(lo,radius);hi=maxf(hi,radius)
		if ink[i].a<.32 or absf(wrapf(atan2(vs[i].z,vs[i].x)-float(c.heading),-PI,PI))<float(c.gap_half)-.0001:return false
	var material:StandardMaterial3D=mesh.surface_get_material(5)
	if material==null or material.shading_mode!=BaseMaterial3D.SHADING_MODE_UNSHADED or not material.vertex_color_use_as_albedo or material.no_depth_test:return false
	var camera:Camera3D=game.get_node("CameraRig/Pivot/Camera3D")
	var min_px:=INF;var max_px:=0.;var screen:=root.get_final_transform()
	for i in range(0,vs.size(),6):
		var a:Vector2=screen*camera.unproject_position(tell.to_global(vs[i]))
		var z:Vector2=screen*camera.unproject_position(tell.to_global(vs[i+5]))
		min_px=minf(min_px,a.distance_to(z));max_px=maxf(max_px,a.distance_to(z))
	print("LUNAR_RHYTHM_PREVIEW ",c.kind," real launch ",lo,"-",hi," projected physical px ",min_px,"..",max_px," camera ",root.size)
	if not widths.has(c.kind):widths[c.kind]=max_px
	return absf(lo-float(c.start))<.001 and absf(hi-float(c.start)-float(c.thickness))<.001 and max_px>=(7. if c.kind==WIDE else 4.)

func _windup(kind: StringName) -> bool:
	if not await _wait_state("arc_windup"):return false
	_last_profile=b.committed_wave()
	if not expect(_profile(_last_profile,kind) and b._tell.variant==kind and b._model.wave_variant()==kind and _launch(_last_profile),"actual pre-release %s has exact committed profile, real gap, distinct textured launch thickness and visual stance"%kind):return false
	# Querying the next profile repeatedly and mutating copies cannot pick,
	# advance a variant, retarget, or rewrite an already committed wave.
	var c:Dictionary=b.committed_wave();var next:Dictionary=b.wave_profile()
	var next_copy:Dictionary=b.wave_profile();next_copy.speed=999.
	var clone:Dictionary=b.committed_wave();clone.gap_half=0.;clone.kind=&"invalid"
	return expect(b.committed_wave()==c and b.wave_profile()==next and b._tell.mode==b._tell.Mode.WINDUP,"copy and selector reads do not consume cadence or mutate the actual warning")

func _stock_gap(c: Dictionary) -> bool:
	var hp:int=p.health.hp;var before:Vector3=p.global_position
	var at:=_gap_at(c,c.heading)
	if not expect(before.distance_to(at)>.9 and b._walkable_gap(p,c.origin,c.heading,c.windup) and is_equal_approx(run_state.value(run_state.MOVE_SPEED),bal.player_speed()) and not p.health.is_invulnerable(),"%s real lateral route stock movement, no dash or immunity"%c.kind):return false
	if not await walk_to(p,at,.20,72):return expect(false,"real stock %s walk reached legal gap before release"%c.kind)
	var distance:float=p.global_position.distance_to(before)
	if not expect(distance>.85 and b.current_state_name()=="arc_windup" and p._dash_left<=0. and not p.health.is_invulnerable() and p.health.hp==hp and not boss_script.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.limit,c.heading,c.gap_half),"%s genuine WASD %.2fm into still-unreleased capsule-safe gap"%[c.kind,distance]):return false
	var left:float=absf(b._model._upper[0].rotation.x);var right:float=absf(b._model._upper[1].rotation.x)
	pose_samples[c.kind]=Vector2(left,right)
	return expect(right>.045 and (left>.045 if c.kind==WIDE else left<.040),"%s real late warning pose: wide both forelegs or narrow one, not color-only %s"%[c.kind,pose_samples[c.kind]])

func _cross_threshold(c: Dictionary) -> bool:
	var maximum:int=b.health.max_hp;var threshold:=floori(float(maximum)*.65)
	var pre_age:float=b._wave_age;var band:Vector2=b.active_band();var old_aura:Color=b._tell._aura;var old_model_aura:Color=b._model._phase
	var chip:int=b.health.hp-threshold-1
	if not expect(chip>0 and b.health.apply_damage(chip,p) and b.health.hp==threshold+1 and b.phase_index==0 and phase_signals.is_empty(),"real accepted hp chip to one above threshold stays in original rhythm"):return false
	if not expect(not b.health.apply_damage(0,p) and b.health.hp==threshold+1 and b.phase_index==0,"rejected Health hit does not start new phase"):return false
	if not expect(b.health.apply_damage(1,p) and b.health.hp==threshold and b.phase_index==1 and phase_signals.size()==1 and phase_signals[0]=={"index":1,"name":"THE CHANGING MOON"} and accepted_boss_hits.size()==2,"one real accepted damage at exact 65% opens phase once; no HP assignment"):return false
	var hud:Label=game.get_node("HUD").boss_name
	var name_v: String="ПЕРЕМЕНЧИВАЯ ЛУНА" if requested_language=="ru" else "THE CHANGING MOON"
	if not expect(hud.text=="THE CHANGING MOON" and hud.tr(hud.text)==name_v and game.get_node("HUD").boss_bar.value==threshold,"actual boss HUD phase and HP localized in "+requested_language):return false
	if not expect(b.committed_wave()==c and b._wave_age==pre_age and b.active_band()==band and b._tell._aura==old_aura and b._model._phase==old_model_aura and b._tell.variant==WIDE and b._model.wave_variant()==WIDE and b._committed_recovery==c.recovery and b._committed_interval==c.interval and _mesh_footprint(c,band.x,band.y),"mid-active phase change leaves exact wide speed/geometry/heading/width/colour/pose and rest snapshot intact"):return false
	return expect(b.wave_profile().kind==NARROW,"only the next new warning sees narrow selection")

## Each stock physics tick uses the unchanged 066 swept-band equation. This
## checks actual arrays at release, through expansion, and at the final edge.
## Pause samples are explicitly rebased after the ESC key travel frames.
func _watch(c: Dictionary, damage: bool=false, phase_cross: bool=false, pause_live: bool=false) -> bool:
	var hp:int=p.health.hp;var attempts:int=b.wave_attempts;var accepted:int=b.wave_accepted_hits;var wound_count:=wounds.size();var releases:int=b.wave_releases
	if not await _wait_state("arc_active",150):return false
	actual_releases.append(StringName(c.kind))
	var prev_age:=0.;var prev_band:=Vector2(c.start,minf(c.limit,c.start+c.thickness))
	var samples:=0;var audits:=0;var crossed:=false;var frozen:=false;var all_exact:=true;var all_mesh:=true
	for i in 300:
		if b.current_state_name()!="arc_active":break
		var age:float=b._wave_age;var band:Vector2=b.active_band()
		var back:=minf(float(c.limit),float(c.start)+prev_age*float(c.speed));var front:=minf(float(c.limit),float(c.start)+age*float(c.speed)+float(c.thickness))
		all_exact=all_exact and absf(band.x-back)<.001 and absf(band.y-front)<.001 and band.x>=prev_band.x-.001 and band.y>=prev_band.y-.001 and b.committed_wave()==c and _view(c,band.x,band.y,false) and b._tell.variant==c.kind
		if samples%12==0 or front>=float(c.limit):
			all_mesh=all_mesh and _mesh_footprint(c,band.x,band.y) and b._tell._draw.mesh.get_surface_count()==5
			audits+=1
		if phase_cross and not crossed and age>=.21:
			if not await _cross_threshold(c):return false
			crossed=true
		if pause_live and not frozen and age>=.20:
			await key(KEY_ESCAPE)
			var age0:float=b._wave_age;var band0:Vector2=b.active_band();var hp0:int=p.health.hp
			await ticks(30)
			if not expect(paused and b._wave_age==age0 and b.active_band()==band0 and b.committed_wave()==c and p.health.hp==hp0 and _mesh_footprint(c,band0.x,band0.y),"actual active %s ESC pauses immutable time/footprint/no hit"%c.kind):return false
			await key(KEY_ESCAPE)
			frozen=true
			if not expect(not paused and b.current_state_name()=="arc_active" and b.committed_wave()==c,"same active %s resumes without a replacement wave"%c.kind):return false
			# Skip only the ESC input travel frames, re-base actual last back.
			prev_age=(float(b.active_band().x)-float(c.start))/float(c.speed)
			prev_band=b.active_band()
			continue
		prev_age=age;prev_band=band;samples+=1
		await ticks(1)
	var dur:float=(float(c.limit)-float(c.start))/float(c.speed)
	print("LUNAR_RHYTHM_WAVE ",c.kind," speed=",c.speed," duration=",prev_age," expected=",dur," samples=",samples," audits=",audits," HP=",hp,"->",p.health.hp," releases=",b.wave_releases)
	if not expect(samples>20 and all_exact and all_mesh and audits>=3 and absf(prev_age-dur)<.001 and is_equal_approx(prev_band.y,float(c.limit)) and b.current_state_name()=="recovery" and not b._wave_live and b.active_band()==Vector2.ZERO and not b._tell.visible and b._tell._draw.mesh.get_surface_count()==0 and b.wave_releases==releases+1 and (crossed or not phase_cross) and (frozen or not pause_live),"%s actual exact swept speed, duration, closed gap, mesh and disappearance"%c.kind):return false
	if damage:
		return expect(p.health.hp==hp-1 and b.wave_attempts==attempts+1 and b.wave_accepted_hits==accepted+1 and wounds.size()==wound_count+1 and wounds[-1]=={"id":&"lunar_guardian","kind":&"lunar_arc","run":run_state.run_number},"%s accepted actual Health wound exactly once, same localized source"%c.kind)
	return expect(p.health.hp==hp and b.wave_attempts==attempts and b.wave_accepted_hits==accepted and wounds.size()==wound_count,"%s full actual wave safely traversed without attempted damage, dash or immunity"%c.kind)

func _rest(c: Dictionary, next: StringName) -> bool:
	if not expect(b.current_state_name()=="recovery" and is_equal_approx(b._left,float(c.recovery)) and b._committed_interval==c.interval and b.wave_profile().kind==next,"%s holds its exact committed %.2fs recovery/%.2fs rest; next %s"%[c.kind,c.recovery,c.interval,next]):return false
	if not await _wait_state("idle",150):return false
	return expect(is_equal_approx(b._attack_wait,float(c.interval)) and not b._wave_live and not b._tell.visible and b.committed_wave().is_empty(),"only after actual %s recovery does its frozen rest %.2fs begin"%[c.kind,c.interval])

func _danger(c: Dictionary) -> bool:
	if not boss_script.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.limit,c.heading,c.gap_half):
		if not await _walk_danger(c):return false
	return expect(b.current_state_name()=="arc_windup" and p.health.is_alive() and not p.health.is_invulnerable() and boss_script.circle_overlaps_arc(p.global_position,bal.player_radius(),c.origin,c.start,c.limit,c.heading,c.gap_half),"deliberately lit %s sector, no warning damage or active immunity"%c.kind)

func _journey() -> void:
	if not expect(_isolated(),"real F5 explicit Lunar rhythm trial disposable run"):return
	root.size=Vector2i(850,480)
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language");language.choose(requested_language)
	run_state=root.get_node("RunState");world=root.get_node("World");bal=root.get_node("Balance");events=root.get_node("Events")
	boss_script=load("res://scripts/bosses/lunar_guardian.gd");roster=load("res://scripts/bosses/boss_roster.gd");staged=load("res://scripts/bosses/staged_bosses.gd")
	if not expect(roster.definition(&"lunar_guardian").scene=="res://scenes/entities/bosses/lunar_guardian.tscn" and roster.eligible(false).size()==5 and roster.eligible(true).size()==5 and staged.definition(&"lunar_guardian").is_empty(),"released Lunar in ordinary catalog exactly once; explicit trial remains isolated"):return
	if not await _start():return
	b.phase_changed.connect(func(i:int,n:String)->void:phase_signals.append({"index":i,"name":n}))
	b.health.damaged.connect(func(amount:int,remaining:int,_source:Node)->void:accepted_boss_hits.append(Vector2i(amount,remaining)))
	initial_streams=_stream_states();initial_stats=run_state.stats.snapshot()
	# First genuine wide warning: physically dodge and open phase only AFTER
	# the emitted wide band has already been expanding for .21 game seconds.
	if not await _windup(WIDE):return
	var c:=_last_profile
	if not await _stock_gap(c):return
	if not await _watch(c,false,true,false):return
	if not await _rest(c,NARROW):return
	# First narrow: stock no-dash escape, active pause and true faster band.
	if not await _windup(NARROW):return
	c=_last_profile
	if not expect(widths[NARROW]<widths[WIDE]*.74,"actual projected narrow band is distinctly slimmer before release %s"%widths):return
	if not await _stock_gap(c):return
	if not await _watch(c,false,false,true):return
	if not await _rest(c,WIDE):return
	# Real deliberate contacts on BOTH kinds, original one-wound gate.
	if not await _windup(WIDE):return
	c=_last_profile
	if not await _danger(c):return
	if not await _watch(c,true,false,false):return
	if not await _rest(c,NARROW):return
	if not await _windup(NARROW):return
	c=_last_profile
	if not await _danger(c):return
	if not await _watch(c,true,false,false):return
	if not await _rest(c,WIDE):return
	if not expect(actual_releases==[WIDE,NARROW,WIDE,NARROW] and phase_signals.size()==1 and _stream_states()==initial_streams and run_state.stats.snapshot()==initial_stats,"actual alternating rhythm W/N/W/N after one accepted phase; unchanged run RNG/stats"):return
	# Cancel an actual wide warning before it releases: this consumes its
	# own rest but not a rhythm slot, and never opens hidden damage.
	if not await _windup(WIDE):return
	c=_last_profile
	var releases:int=b.wave_releases;var cnt:int=b.wave_attempts;var hp:int=p.health.hp
	b.show_telegraph(false);await ticks(3)
	if not expect(b.current_state_name()=="recovery" and not b._wave_live and not b._tell.visible and b.wave_releases==releases and b.wave_attempts==cnt and p.health.hp==hp and b.wave_profile().kind==WIDE,"cancelled unreleased wide warning cannot wound or advance rhythm"):return
	if not await _wait_state("idle",150):return
	if not expect(b._attack_wait==c.interval,"cancelled committed wide retains captured rest"):return
	if not await _windup(WIDE):return
	c=_last_profile
	# A real released wave whose view disappears early stops authority,
	# even when old painted dangerous ground is still under the player.
	# First enter already-visible safe corridor so there is no prior hit.
	if not await _stock_gap(c):return
	if not await _wait_state("arc_active",150):return
	actual_releases.append(WIDE)
	var before_hidden:int=b.wave_attempts;var safe_hp:int=p.health.hp
	b._tell.hide();await ticks(4)
	if not expect(b.current_state_name()=="recovery" and not b._wave_live and b.active_band()==Vector2.ZERO and b._tell._draw.mesh.get_surface_count()==0 and b.wave_attempts==before_hidden and p.health.hp==safe_hp and b.wave_profile().kind==NARROW,"removed actual active view closes all damage; only real emitted wave advanced"):return
	if not await _wait_state("idle",150):return
	if not await _windup(NARROW):return
	c=_last_profile
	var hidden_release:int=b.wave_releases;var hidden_attempts:int=b.wave_attempts
	b._tell.hide_tell()
	if not await _wait_state("recovery",150):return
	if not expect(b.wave_releases==hidden_release and b.wave_attempts==hidden_attempts and p.health.hp==safe_hp and b.wave_profile().kind==NARROW,"disappeared pre-release narrow cannot create unseen release/contact or skip cadence"):return
	if not await _rest(c,NARROW):return
	# Actual terminal outcome with the new faster variant, stage remains
	# trial-only. EN uses documented low-player-HP fixture; RU genuine boss
	# accepted death during the live sweep, both normal LevelFlow transitions.
	if not await _windup(NARROW):return
	c=_last_profile
	if requested_language=="en":
		p.health.hp=1 # deterministic low-HP terminal fixture (not a synthetic hit)
		if not await _danger(c):return
		for i in 220:
			if game.flow.state_name()=="DEFEAT":break
			await ticks(1)
		if not expect(game.flow.state_name()=="DEFEAT" and p.health.hp==0 and not b._wave_live and not b._tell.visible and b._tell._draw.mesh.get_surface_count()==0,"actual accepted fatal narrow crescent closes fight and all visual/attack authority"):return
	else:
		if not await _stock_gap(c):return
		if not await _wait_state("arc_active",150):return
		if not expect(b.health.apply_damage(b.health.hp,p),"actual accepted lethal boss hit during live narrow"):return
		await ticks(2)
		if not expect(game.flow.state_name()=="VICTORY" and b.current_state_name()=="defeat" and not b._wave_live and not b._tell.visible and b._tell._draw.mesh.get_surface_count()==0,"real Lunar defeat cancels fast band before victory"):return
	var terminal=game.flow.terminal_snapshot()
	if not expect(terminal!=null and terminal.boss_id==&"lunar_guardian" and terminal.last_attacker==&"lunar_guardian" and terminal.last_wound==&"lunar_arc","actual immutable recap retains the same real Lunar wound, not a fictional new attack"):return
	var old_run:int=run_state.run_number
	await key(KEY_R);await ticks(12);game=await arrival(MAIN)
	if game==null or not await hunt(game):return
	if not expect(run_state.run_number!=old_run and not is_instance_valid(b) and game.flow.terminal_snapshot()==null and get_nodes_in_group("boss").is_empty(),"normal R restart no retained Lunar rhythm/marker/wound"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit(0)
