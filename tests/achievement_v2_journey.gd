class_name AchievementV2JourneyTree
extends "res://tests/normal_ritual_journey.gd"
## Real F5, stock player motion along all four generated spokes, original
## ordinary route and genuine LevelFlow boss sighting/defeat. No direct
## coordinate changes, archive stamps, synthetic visits or forced boss.
## Enemy pressure disabled for movement isolation; documented pit energy / accepted
## Health fixtures shorten the unrelated ritual and damage economies.
const ARCHIVE:="user://bestiary_test_077_journey.json"
const REAL:="user://field_bestiary.json"
const SIDE:=ARCHIVE+".regions.json"
const DISTRICTS:=[&"forest",&"swamp",&"graveyard",&"ruins"]
const VISIT_ID:="FIELD_FOUR_DISTRICTS_VISITED_V2"
var recorder:Node
var archive:RefCounted
var menu:Node
var book:Control
var crossings:Array=[]
var notices:Array=[]
var sightings:=0
var falls:=0
var walked:=0.0
var layouts:=0

func _walk_goal(at:Vector2,limit:=1200)->bool:
	for i in limit:
		var old:=p.global_position
		var d:=at-_xy(old)
		if d.length()<.22:
			_drive(Vector2.ZERO);await ticks(4)
			return true
		_drive(_steer(d)*clampf(d.length(),.27,1.0))
		await ticks(1)
		walked+=p.global_position.distance_to(old)
	_drive(Vector2.ZERO)
	print("V2 walk blocked: ",p.global_position," -> ",at)
	return false

func _ring_toward(goal:Vector2)->bool:
	# Stay on physically clear inner ring, away from ritual pit and across
	# actual selected gate only when required. Real collision still resolves.
	var from:=_xy(p.global_position)
	var a:=from.angle()
	var final:=goal.angle()
	var radius:=9.0
	if not await _walk_goal(Vector2.from_angle(a)*radius):return false
	var delta:=wrapf(final-a,-PI,PI)
	var steps:=maxi(1,ceili(absf(delta)/.45))
	for j in range(1,steps+1):
		if not await _walk_goal(Vector2.from_angle(a+delta*float(j)/steps)*radius):return false
	return true

func _open_book(preview:=false)->bool:
	await key(KEY_ESCAPE)
	if not await click(menu._bestiary):return false
	book=menu._book
	return expect(book.visible and root.get_node("Pause").reasons()==[&"player_pause"] and book._regular!=preview and book.v2_summary.visible!=preview,"ordinary/preview book owns existing pause and honest V2 visibility")

func _close_book()->bool:
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"close book and resume actual hunt")

func _summary(seen:int,wins:int,regions:int)->String:
	var template:="V2 · Боги %d/5 · Победы %d/5 · Районы %d/4" if requested_language=="ru" else "V2 · Gods %d/5 · Wins %d/5 · Regions %d/4"
	return template%[seen,wins,regions]

func _geometry(expected:String)->bool:
	var access:=root.get_node("Accessibility")
	var ok:=true
	var min_font:=100.0
	for large in [false,true]:
		access.choose_large_text(large)
		for sz in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=sz;await ticks(4)
			var b:Rect2=book.panel.get_global_rect()
			var r:Rect2=book.v2_summary.get_global_rect()
			var f:Font=book.v2_summary.get_theme_font("font")
			var fs:int=book.v2_summary.get_theme_font_size("font_size")
			var phys:float=fs*root.get_final_transform().get_scale().x
			min_font=minf(min_font,phys)
			var good:bool=root.get_visible_rect().grow(.1).encloses(b) and b.grow(.1).encloses(r) and book.v2_summary.text==expected and fs>0 and phys>=12.0 and f.get_string_size(expected,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x<=r.size.x+.1 and f.get_height(fs)<=r.size.y+.1
			for c in [book.mast,book.collection]+book.tabs:
				good=good and not c.get_global_rect().intersects(r)
			ok=ok and good;layouts+=1
			if not good:print("V2 layout failure ",sz," large=",large," font=",phys," rect=",r," text=",expected)
	access.choose_large_text(false);root.size=Vector2i(850,480);await ticks(4)
	print("V2 HEADER samples=",layouts," min physical font=",min_font)
	return expect(ok,"actual localized counts fit headers in all six view/text combinations; no focus or overlap")

func _record_crossing(actor:CharacterBody3D,origin:Vector3,dest:Vector3,run:int)->void:
	crossings.append({"actor":actor,"from":w.zone_at(origin),"to":w.zone_at(dest),"delta":origin.distance_to(dest),"run":run})

func _journey()->void:
	if not expect(_isolated() and not Array(OS.get_cmdline_user_args()).any(func(a):return a=="--route-trial" or a.begins_with("--boss=")),"actual F5 ordinary no trials/forced god"):return
	root.size=Vector2i(850,480);await ticks(4)
	game=await arrival(MAIN)
	if game==null:return
	w=root.get_node("World");p=game.player;run_state=root.get_node("RunState");language=root.get_node("Language");events=root.get_node("Events")
	seed=run_state.run_seed;requested_language="en" if seed==42 else "ru"
	recorder=game.get_node("BestiaryRecorder");menu=game.get_node("PauseMenu")
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	# Pressure is explicitly isolated so measured crossing is not confounded
	# by death, scripted knockback or cat logic. No walking stat modified.
	game.waves.active=false;game.enemy_spawner.clear()
	await ticks(4)
	if not await _open_book(true):return
	if not expect(not FileAccess.file_exists(REAL+".regions.json") and not book.v2_summary.visible,"non-recording preview cannot display or create earned state"):return
	if not await _close_book():return
	if not expect(recorder.use_test_profile(ARCHIVE) and recorder.prepare(),"separate explicit headless recorder only"):return
	archive=recorder.profile
	events.player_district_crossed.connect(_record_crossing)
	events.boss_spawned.connect(func(_b:Node3D):sightings+=1)
	events.boss_defeated.connect(func():falls+=1)
	archive.v2_checkpoint_saved.connect(func(keys:PackedStringArray):notices.append(keys))
	if not expect(archive.v2_progress().districts==0 and archive.v2_progress().seen==0 and archive.milestones_v2().is_empty() and not FileAccess.file_exists(SIDE),"fresh real profile no earned or inferred visits"):return
	if not await _open_book():return
	if not await click(book.tabs[2]):return
	if not expect(book.title.text=="A sealed folio" and book.art.key.is_empty() and book.v2_summary.text==_summary(0,0,0),"sealed god shows aggregate progress only; no identity spoiler"):return
	if not await _geometry(_summary(0,0,0)) or not await _close_book():return
	# Genuine selected omen is in clearing, not a district visit.
	var route:=get_first_node_in_group("ordinary_omen_route")
	var option:Dictionary=route.options[0]
	if not expect(await _ring_toward(_xy(option.gate)) and await _walk_goal(_xy(option.gate)),"actual physical reach of omen gate"):return
	await ticks(55) # original gate requires a deliberate 0.65 s standing hold
	print("V2 OMEN selection=",route.selection," context=",route.last_chosen_omen()," zone=",w.zone_at(p.global_position)," progress=",archive.v2_progress().districts)
	if not expect(route.selection==0 and w.zone_at(p.global_position)==&"clearing" and archive.v2_progress().districts==0 and not FileAccess.file_exists(SIDE),"physical real omen selection does not pretend a region visited"):return
	# Invalid synthetic dispatch with false positions/run must not grant.
	events.player_district_crossed.emit(p,p.global_position,p.global_position+Vector3(30,0,0),run_state.run_number)
	events.player_district_crossed.emit(p,p.global_position-Vector3(35,0,0),p.global_position,run_state.run_number+1)
	await ticks(4);crossings.clear()
	if not expect(archive.v2_progress().districts==0 and not FileAccess.file_exists(SIDE),"spoofed crossing with wrong delta or run rejected"):return
	# Walk from the generated protected spoke start just inside the clearing
	# into a real native region point, return to its start, repeat.
	for i in DISTRICTS.size():
		var district:StringName=DISTRICTS[i]
		var path:Dictionary={}
		for q in w.layout.paths:
			if q.zone==district:path=q;break
		if not expect(not path.is_empty(),"actual generated spoke for "+String(district)):return
		var points:PackedVector2Array=path.points
		var start:Vector2=points[0]*.91 # just inside the noisy clearing boundary
		var goal:=Vector2.INF
		for j in range(2,10):
			var candidate:=start.lerp(points[1],j/10.0)
			if w.zone_at(_xyz(candidate))==district and w.is_free(_xyz(candidate),.46):
				goal=candidate;break
		if not expect(goal.is_finite() and await _ring_toward(start) and await _walk_goal(start) and w.zone_at(p.global_position)==&"clearing","physical generated approach starts within clearing"):return
		if not expect(await _walk_goal(goal) and w.zone_at(p.global_position)==district,"real resolved walking crosses "+String(district)):return
		await ticks(8)
		var just_recorded:=false
		for crossing in crossings:
			if crossing.actor==p and crossing.to==district and crossing.from!=district and crossing.run==run_state.run_number and crossing.delta>0.0 and crossing.delta<.35:
				just_recorded=true
				print("V2 crossing ",crossing.from," -> ",crossing.to," resolved m=",crossing.delta)
		var disk=(load("res://scripts/bestiary/profile.gd") as Script).new(ARCHIVE);disk.load_local()
		print("V2 observed ",district," actual=",archive.regions.durable_ids()," reloaded=",disk.regions.durable_ids()," event=",just_recorded)
		if not expect(just_recorded and archive.v2_progress().districts==i+1 and disk.v2_progress().districts==i+1 and disk.regions.durable_ids().has("region/"+String(district)),"real player boundary %s recorded and independently reloaded (%d/4)"%[district,i+1]):return
		if i<3 and not expect(not archive.milestones_v2().has(VISIT_ID) and notices.is_empty(),"partial physical district visits cannot earn complete milestone"):return
		var side_before:=FileAccess.get_file_as_string(SIDE)
		if not expect(await _walk_goal(start) and await _walk_goal(goal) and await _walk_goal(start),"actual repeated visit and return using stock movement"):return
		await ticks(6)
		if not expect(FileAccess.get_file_as_string(SIDE)==side_before and archive.v2_progress().districts==i+1,"duplicate crossing cannot rewrite or inflate durable progress"):return
	if not expect(archive.milestones_v2()==PackedStringArray([VISIT_ID]) and notices.size()==1 and notices[0]==PackedStringArray([VISIT_ID]) and archive.v2_progress().districts==4 and not FileAccess.file_exists(REAL+".regions.json"),"all four actual districts grant exactly one new stable ID; default profile untouched"):return
	if not await _open_book():return
	if not await _geometry(_summary(0,0,4)) or not await _close_book():return
	# Existing ordinary boss path. Explicit test-only progress checkpoint
	# shortens cat economy, no direct archive stamp or forced boss ID.
	game.pit.add_energy(game.pit.target_energy)
	for i in 750:
		if game.flow.state_name()=="BOSS_FIGHT":break
		await ticks(1)
	var boss:Node3D=game.flow.boss
	var id: String="boss/"+String(game.flow.selected_boss_id())
	await ticks(6)
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(boss) and sightings==1 and archive.bits(id)==1 and archive.v2_progress().seen==1 and archive.v2_progress().defeated==0 and archive.milestones_v2()==PackedStringArray([VISIT_ID]),"real ordinary selected deity event records exactly one seen fact; no complete pantheon"):return
	if not await _open_book():return
	if not expect(book.v2_summary.text==_summary(1,0,4),"actual localized boss progress after genuine summon"):return
	if not await _close_book():return
	for i in 110:
		if not boss.health.is_invulnerable():break
		await ticks(1)
	if not expect(boss.health.apply_damage(boss.health.hp,p),"explicit accepted existing Health damage fixture (not direct HP / defeat stamp)"):return
	await ticks(10)
	var final=(load("res://scripts/bestiary/profile.gd") as Script).new(ARCHIVE);final.load_local()
	if not expect(falls==1 and game.flow.state_name()=="VICTORY" and archive.bits(id)==9 and final.bits(id)==9 and final.v2_progress().seen==1 and final.v2_progress().defeated==1 and final.v2_progress().districts==4 and final.milestones_v2()==PackedStringArray([VISIT_ID]),"actual victory event and durable archive checkpoint preserve true counts and all four visits"):return
	if not expect(not FileAccess.file_exists(REAL) and not FileAccess.file_exists(REAL+".regions.json") and notices.size()==1,"only named test profile written, no duplicate achievement"):return
	print("V2 F5 seed=",seed," locale=",requested_language," walked=",walked," crossings=",crossings.size()," boss=",id," layouts=",layouts)
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit()
