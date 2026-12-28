extends SceneTree
## External QA host. NOT a game entry point: only run with an immutable shipped PCK,
## empty cwd, pinned editor host, explicit --dev and disposable profile.
## Records actual Input calls once; replay uses the same tape without steering.
const TITLE := "res://scenes/ui/title_menu.tscn"
const MAIN := "res://scenes/world/ritual_clearing.tscn"
const NORMAL := &"normal_cat"
const SEED := 42
const TARGET := 155
const SIZE := Vector2i(1280,720)
const MOVEMENT := ["move_left","move_right","move_up","move_down"]
var game:Node
var p:Node3D
var w:Node
var state:Node
var events:Node
var frame_index:=0
var tape:Array=[]
var mode:String
var tape_path:String
var result_path:String
var births:Dictionary={}
var caught:Array=[]
var thrown:Array=[]
var accepted:Array=[]
var receipts:Array=[]
var phases:Array=[]
var reports:Array=[]
var bosses:Array=[]
var target:Node3D
var hunt_frame:=-1
var checks:=0
var failed:=false

func _initialize()->void:
	call_deferred("_journey")

func _isolated()->bool:
	var marker:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	return DisplayServer.get_name()=="headless" and marker!="." and not marker.is_empty() \
		and OS.get_user_data_dir().simplify_path()==marker and FileAccess.file_exists("user://.disposable-journey") \
		and OS.get_cmdline_user_args().has("--dev") and OS.get_cmdline_user_args().has("--run-seed=42")

func expect(ok:bool,what:String)->bool:
	checks+=1
	print("%s %s (frame %d)"%["[PASS]" if ok else "[FAIL]",what,frame_index])
	if not ok:
		failed=true
		quit(1)
	return ok

func ticks(n:int)->void:
	for _i in n:
		await physics_frame
		frame_index+=1

func action(kind:String,args:Array)->void:
	if mode=="record":tape.append([frame_index,kind,args])
	_apply(kind,args)

func _apply(kind:String,args:Array)->void:
	match kind:
		"drive":
			for a in MOVEMENT:Input.action_release(a)
			var x:=float(args[0]);var y:=float(args[1])
			if absf(x)>.001:Input.action_press("move_right" if x>0 else "move_left",absf(x))
			if absf(y)>.001:Input.action_press("move_down" if y>0 else "move_up",absf(y))
		"key":
			var e:=InputEventKey.new()
			e.physical_keycode=int(args[0]) as Key;e.keycode=e.physical_keycode;e.pressed=bool(args[1])
			Input.parse_input_event(e);Input.flush_buffered_events()
		"motion":
			var e:=InputEventMouseMotion.new()
			e.position=Vector2(float(args[0]),float(args[1]));e.global_position=e.position
			Input.parse_input_event(e);Input.flush_buffered_events()
		"mouse":
			var e:=InputEventMouseButton.new()
			e.position=Vector2(float(args[0]),float(args[1]));e.global_position=e.position
			e.button_index=MOUSE_BUTTON_LEFT;e.pressed=bool(args[2])
			Input.parse_input_event(e);Input.flush_buffered_events()
		"report":_observe_report(String(args[0]))
		_:expect(false,"unknown tape action")

func key(code:Key)->void:
	action("key",[int(code),true]);await ticks(2)
	action("key",[int(code),false]);await ticks(2)

func click(b:BaseButton)->bool:
	if not expect(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled \
		and root.get_visible_rect().grow(1).encloses(b.get_global_rect()),"reachable real control "+str(b.name if is_instance_valid(b) else "missing")):return false
	var at:=root.get_final_transform()*b.get_global_rect().get_center()
	action("motion",[at.x,at.y])
	for down in [true,false]:
		action("mouse",[at.x,at.y,down]);await ticks(2)
	return true

func drive(d:Vector2)->void:
	action("drive",[d.x,d.y])

func _birth(cat:Node3D)->void:
	births[cat.serial]={"object":cat.get_instance_id(),"id":String(cat.definition.id),"frame":frame_index}
	print("PACK BIRTH serial=",cat.serial," kind=",cat.definition.id," frame=",frame_index)

func _capture(c:Node3D)->void:caught.append([c.serial,String(c.definition.id)])
func _throw(c:Node3D)->void:thrown.append([c.serial,String(c.definition.id)])
func _accept(c:Node3D,_amount:int)->void:accepted.append([c.serial,String(c.definition.id)])
func _receipt(r:Dictionary)->void:
	receipts.append({"id":r.id,"species":String(r.species),"source":String(r.source),"manual":r.manual,"before":r.before,"after":r.after,"energy":r.energy})
	print("PACK receipt ",receipts.back())
func _phase(s:String)->void:
	phases.append(s)
	if s=="HUNT":hunt_frame=frame_index
func _boss(b:Node3D)->void:
	bosses.append(String(b.boss_id()))
	print("PACK BOSS ",bosses.back())

func _observe_report(phase:String)->void:
	var menu:=game.get_node("PauseMenu")
	var card:Node=menu._settings_page.get_node_or_null("RunReport")
	if not expect(card!=null and card._line.is_visible_in_tree() and card._line.get_selected_text()==card._line.text and card._line.text==game.flow.report_line() \
		and game.flow.state_name()==phase and card._line.text.ends_with(" phase="+phase),"actual Copy run report button produced selected fallback "+phase):return
	var line:String=card._line.text
	if not expect(line.begins_with("PURRITUAL version=") and not line.contains("source-unversioned") and line.contains(" seed=42 mode=RUN district="),"real stamped packaged report identity"):return
	reports.append(line);print("PACK REPORT ",line)

func report(phase:String)->bool:
	await key(KEY_ESCAPE)
	var menu:=game.get_node("PauseMenu")
	if not expect(menu.is_open(),"pause opened through ESC for "+phase):return false
	if not await click(menu._settings):return false
	var card:Node=menu._settings_page.get_node_or_null("RunReport")
	if not expect(card!=null,"real settings report exists"):return false
	if not await click(card._button):return false
	await ticks(3)
	action("report",[phase])
	if failed:return false
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"closed settings and resumed through ESC")

func _xy(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func _xyz(v:Vector2)->Vector3:return Vector3(v.x,0,v.y)
func _steer(diff:Vector2)->Vector2:
	if diff.length()<.05:return Vector2.ZERO
	var toward:=diff.normalized()
	for angle:float in [0.,.42,-.42,.85,-.85,1.3,-1.3,1.8,-1.8,2.4,-2.4]:
		var d:=toward.rotated(angle)
		if w.segment_clear(p.global_position,p.global_position+_xyz(d*minf(1.3,diff.length())),.46):return d
	return toward

func _ordinary(c:Node3D)->bool:
	return is_instance_valid(c) and not c.is_queued_for_deletion() and c.definition.id==NORMAL \
		and births.has(c.serial) and births[c.serial].object==c.get_instance_id() \
		and births[c.serial].frame>hunt_frame+60 and not c.get_meta(&"omen_target",false) and c.is_available()

func _nearest()->Node3D:
	var best:Node3D;var dist:=INF
	for c:Node3D in get_nodes_in_group("cats"):
		if not _ordinary(c):continue
		var d:=p.global_position.distance_squared_to(c.global_position)
		if not w.segment_clear(p.global_position,c.global_position,.46):d+=25.
		if d<dist:dist=d;best=c
	return best

func _maintenance()->bool:
	if not p.health.is_alive():return false
	if game.blessing_screen.is_open():
		drive(Vector2.ZERO)
		var screen:Node=game.blessing_screen
		if not screen._closing and not screen.offers.is_empty():
			var chosen:=-1
			for id in [&"ghost_whisperer",&"heavy_devotion",&"consecrated_ground",&"salt_circle",&"warding_bell",&"the_pit_remembers",&"scent_of_the_offered"]:
				for j in screen.offers.size():
					if chosen<0 and screen.offers[j].id==id:chosen=j
			if chosen<0:return false
			await key([KEY_1,KEY_2,KEY_3][chosen]);await key(KEY_ENTER)
	elif game.level_up.is_open():
		drive(Vector2.ZERO);await key(KEY_1);await key(KEY_ENTER)
	elif not paused and game.flow.state_name()=="HUNT" and frame_index%30<2 and not get_nodes_in_group("enemies").is_empty():
		# Explicit shipped --dev fixture: remove enemies without awarding XP.
		await key(KEY_K)
	return true

func _hunt()->bool:
	target=null
	for i in 2700:
		if p.is_carrying():drive(Vector2.ZERO);return p._carried_cat==target
		if not await _maintenance():break
		if not _ordinary(target) or (i%120==0 and p.catch_target()==null):target=_nearest()
		var ready:Node3D=p.catch_candidate()
		if _ordinary(ready) and p.catch_target()==null:
			target=ready;drive(Vector2.ZERO);await key(KEY_E)
		elif is_instance_valid(target):
			var diff:=_xy(target.global_position-p.global_position)
			drive(_steer(diff)*clampf(diff.length(),0.,1.) if diff.length()>.62 else Vector2.ZERO)
		else:drive(Vector2.ZERO)
		await ticks(1)
	drive(Vector2.ZERO);return false

func _go(goal:Vector2,limit:=1800)->bool:
	for _i in limit:
		if not p.is_carrying() or p._carried_cat!=target:break
		if not await _maintenance():break
		var diff:=goal-_xy(p.global_position)
		if diff.length()<.23:drive(Vector2.ZERO);return true
		drive(_steer(diff)*clampf(diff.length(),.27,1.));await ticks(1)
	drive(Vector2.ZERO);return false

func _return_to_pit()->bool:
	var goal:=_xy(p.global_position).normalized()*5.45
	if await _go(goal,1100):return true
	var selected:Dictionary={};var index:=-1;var best:=INF
	for path:Dictionary in w.layout.paths:
		var pts:PackedVector2Array=path.points
		for i in pts.size():
			var d:=_xy(p.global_position).distance_squared_to(pts[i])
			if d<best and w.segment_clear(p.global_position,_xyz(pts[i]),.46):best=d;selected=path;index=i
	if selected.is_empty():return false
	var road:PackedVector2Array=selected.points
	for i in range(index,-1,-1):
		if not await _go(road[i]):return false
	return await _go(road[0].normalized()*5.45)

func _deliver(before:int)->bool:
	var n:=receipts.size()
	if not expect(game.pit.energy==before and await _hunt(),"real ordinary timer-born Normal captured via E"):return false
	var serial:int=target.serial
	if not expect(caught.back()==[serial,String(NORMAL)] and target.definition.ritual_energy==3,"same actual cat worth 3"):return false
	if not expect(await _return_to_pit() and game.pit.energy==before,"carried same cat physically back into real throw range"):return false
	await key(KEY_E)
	for i in 240:
		if receipts.size()>n:break
		await ticks(1)
	var after:=mini(before+3,TARGET)
	if not expect(receipts.size()==n+1 and thrown.back()==[serial,String(NORMAL)] and accepted.back()==[serial,String(NORMAL)] \
		and receipts[n]=={"id":serial,"species":String(NORMAL),"source":"manual_throw","manual":true,"before":before,"after":after,"energy":3} \
		and state.ledger.deliveries==n+1 and game.pit.energy==after,"real E throw accepted with exact receipt %d→%d"%[before,after]):return false
	return true

func _record()->bool:
	for i in 300:
		if game.flow.state_name()=="HUNT":break
		await ticks(1)
	if not expect(game.flow.state_name()=="HUNT" and game.pit.energy==0,"actual ordinary HUNT entered"):return false
	if not await report("HUNT"):return false
	await key(KEY_F1)
	if not expect(game.debug_overlay.visible,"actual shipped developer debug overlay toggled"):return false
	if not await _deliver(0):return false
	for i in 15:
		await key(KEY_F2)
		if not await _maintenance():return false
	if not expect(game.pit.energy==153 and receipts.size()==1 and state.ledger.deliveries==1,"explicit F2 fixture +150, no fabricated offering"):return false
	if not await _deliver(153):return false
	drive(Vector2.ZERO)
	for i in 1000:
		if game.flow.state_name()=="BOSS_FIGHT":break
		if not await _maintenance():return false
		await ticks(1)
	if not expect(game.flow.state_name()=="BOSS_FIGHT" and state.ledger.closed and bosses.size()==1,"natural ritual completion and actual seeded boss summon (no F3)"):return false
	return await report("BOSS_FIGHT")

func _write(path:String,data:Variant)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_string(JSON.stringify(data,"  ",true,true)+"\n")
	f.close();return true

func _summary()->Dictionary:
	return {"seed":state.run_seed,"size":[root.size.x,root.size.y],"phases":phases,"caught":caught,"thrown":thrown,"accepted":accepted, \
		"receipts":receipts,"bosses":bosses,"reports":reports,"energy":game.pit.energy,"deliveries":state.ledger.deliveries,"phase":game.flow.state_name(),"final_frame":frame_index}

func _journey()->void:
	mode=OS.get_environment("PURRITUAL_PACKED_MODE");tape_path=OS.get_environment("PURRITUAL_PACKED_TAPE");result_path=OS.get_environment("PURRITUAL_PACKED_RESULT")
	if not expect(_isolated() and mode in ["record","replay"] and tape_path.is_absolute_path() and result_path.is_absolute_path() \
		and not FileAccess.file_exists("user://first_run_guide.cfg") and not FileAccess.file_exists("user://field_bestiary.json"),"isolated empty fresh profiles, external packed host"):return
	if not expect(ProjectSettings.get_setting("application/config/name")=="PURRITUAL 3D Slice" and ProjectSettings.get_setting("application/run/main_scene")==TITLE,"configured main from packed project"):return
	state=root.get_node("RunState");events=root.get_node("Events");w=root.get_node("World")
	events.cat_spawned.connect(_birth);events.cat_captured.connect(_capture);events.cat_thrown.connect(_throw);events.cat_sacrificed.connect(_accept)
	events.offering_made.connect(_receipt);events.level_state_changed.connect(_phase);events.boss_spawned.connect(_boss)
	root.size=SIZE
	if current_scene==null:
		if not expect(change_scene_to_file(TITLE)==OK,"load configured main scene from PCK"):return
	for i in 250:
		if is_instance_valid(current_scene) and current_scene.scene_file_path==MAIN:break
		await ticks(1)
	game=current_scene
	if not expect(is_instance_valid(game) and game.scene_file_path==MAIN and state.run_seed==SEED,"actual shipped clearing and exact seed"):return
	p=game.player
	await ticks(6)
	var guide:=get_first_node_in_group("first_run_guide")
	if not expect(is_instance_valid(guide) and not guide.is_open() and not paused and root.size==SIZE,"actual clean developer launch, guide correctly suppressed, fixed window"):return
	frame_index=0
	if mode=="record":
		if not await _record():quit(1);return
		if not expect(_write(tape_path,{"schema":1,"final_frame":frame_index,"actions":tape}),"recorded exact Input tape"):return
	else:
		var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(tape_path))
		if not expect(data is Dictionary and data.get("schema")==1 and data.get("actions") is Array,"read immutable input tape"):return
		var entries:Array=data.actions;var pos:=0
		while frame_index<=int(data.final_frame):
			while pos<entries.size() and int(entries[pos][0])==frame_index:
				_apply(String(entries[pos][1]),entries[pos][2]);pos+=1
				if failed:return
			if frame_index==int(data.final_frame):break
			await ticks(1)
		if not expect(pos==entries.size(),"every recorded Input action replayed on same simulation frame"):return
	if not expect(caught.size()==2 and caught==thrown and thrown==accepted and receipts.size()==2 and receipts[0].before==0 and receipts[0].after==3 and receipts[1].before==153 and receipts[1].after==155 \
		and phases==["INTRO","HUNT","RITUAL_COMPLETE","BOSS_SUMMON","BOSS_FIGHT"] and bosses.size()==1 and reports.size()==2 \
		and game.pit.energy==155 and state.ledger.deliveries==2 and game.flow.state_name()=="BOSS_FIGHT" and state.ledger.closed,"stable complete event/receipt/report sequence"):return
	if not expect(_write(result_path,_summary()),"saved actual observed semantic result"):return
	print("RESULT: ALL PASS (%d), %s; external editor-hosted shipped PCK, not native release input"%[checks,mode]);quit(0)
