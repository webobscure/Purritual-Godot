class_name StartupPreparationJourneyTree
extends SceneTree
## Test-only real ordinary F5 profiling: no fixed delta or simulation cheats.
## `--max-fps 60` is real wall pacing; measure actual frame-to-frame time.
var boot:=0
var previous:=0
var start_frame:=true
var hunt:=false
var hunt_at:=0
var intro_frames:Array[int]=[]
var post_frames:Array[int]=[]
var first_frame_us:=0
var physics_intro:=0
var physics_count:=0
var hunt_control_us:=0
var hunt_frame_us:=0
var last_state:=""
var births:Array=[]
var all_births:=0
var early_births:=0
var observed_spawn:=false
var p:Node
var phase_at:=0
var mode_expected:=""
var first_pause_frames:=0
var first_pause_us:=0
var first_pause_no_work:=true
var guide_clicked:=false
var pause_profile:=false
var prewarm_before_birth:=false
var prewarm_reported:=false
var main:Node
var checked_isolation:=false
var world:Node
var run_state:Node
func _initialize()->void:
	boot=Time.get_ticks_usec();previous=boot
	pause_profile=OS.get_cmdline_user_args().has("--startup-pause-probe")
	# Same real first-launch bridge as NewcomerJourney: headless normally
	# suppresses the guide; only this exact disposable profile stands in for
	# a display. No fake pause request or alternate game state.
	var sandbox:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	if pause_profile and DisplayServer.get_name()=="headless" and sandbox!="." and not sandbox.is_empty() and OS.get_user_data_dir().simplify_path()==sandbox and FileAccess.file_exists("user://.disposable-journey"):
		set_meta(&"disposable_first_launch_display",true)
	process_frame.connect(_frame);physics_frame.connect(_physics)
func _physics()->void:
	physics_count+=1
	if is_instance_valid(current_scene) and current_scene.has_node("LevelFlow"):
		var state:String=current_scene.get_node("LevelFlow").state_name()
		if state=="INTRO" and not paused:physics_intro+=1
func _birth(cat:Node3D)->void:
	all_births+=1
	if main.flow.state_name()!="HUNT":early_births+=1
	if births.size()>=3:return
	var warmed:bool=bool(main.get("_intro_asset_attempted")) if "_intro_asset_attempted" in main else false
	var stream_states:Dictionary={}
	for key in run_state._streams:stream_states[String(key)]=str(run_state._streams[key].state)
	births.append({"species":String(cat.definition.id),"personality":String(cat.personality_id),"serial":cat.serial,"at":str(cat.global_position),"intro_ticks":physics_intro,"state":main.flow.state_name(),"control":main.player.control_enabled,"rng":stream_states})
	if births.size()==1:prewarm_before_birth=warmed and main.get("_intro_cat_scene")!=null
	print("PREP_BIRTH ",JSON.stringify(births[-1]))
func _hash(value:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(value));return h.finish().hex_encode()
func _legacy_ground_colour(layout:WorldLayout, p2:Vector2)->Color:
	var total:=0.0;var colour:=Color(0,0,0)
	for z in layout.zones:
		var center:Vector2=z["centre"]
		var s:=p2.distance_to(center)/float(z["radius"])+layout.noise(p2+Vector2(31.7,-12.3)*float(z["radius"]))*layout.border_wobble
		var w:=exp(-6.0*s)
		var tone:Color=(z["ground"] as Color).lerp(z["ground_alt"],clampf(0.5+layout.noise(p2*3.1)*1.4,0.,1.))
		colour+=tone*w;total+=w
	colour=colour/maxf(total,1e-6)
	var r:=p2.length()
	colour=Palette.GROUND_BASE.lerp(colour,smoothstep(layout.clearing_radius-.5,layout.clearing_radius+7.,r))
	var d:=layout.local_path_distance(p2)
	colour=colour.lerp(Palette.PATH_EARTH,(1.-smoothstep(layout.path_width*.3,layout.path_width*.6,d))*.8)
	colour=colour.lerp(Palette.FAR_FOREST,smoothstep(layout.world_radius-1.,layout.world_radius+6.,r))
	return Color(colour.r,colour.g,colour.b,1.)
func _signatures()->void:
	var builder:=get_first_node_in_group("world_builder")
	var ground:MeshInstance3D=builder.get_node("Ground")
	var arrays:Array=ground.mesh.surface_get_arrays(0)
	var decor_plan:Script=builder.get_script()
	var plan:Array=decor_plan.plan(world.layout)
	var max_colour_delta:=0.
	# Compare the actual algorithm over the whole geometry against the old
	# formula, not just a handful of sampled colors (GPU color packing can
	# quantize both identically or differently at a 1/255 boundary).
	for v:Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var q:=Vector2(v.x,v.z)
		var a:Color=builder._ground_colour(q)
		var b:=_legacy_ground_colour(world.layout,q)
		max_colour_delta=maxf(max_colour_delta,absf(a.r-b.r));max_colour_delta=maxf(max_colour_delta,absf(a.g-b.g));max_colour_delta=maxf(max_colour_delta,absf(a.b-b.b))
	var report:Dictionary={"plan":_hash(plan),"obstacles":_hash(world._grid),"walkways":_hash(world.layout.walkways()),"ground_vertices":_hash(arrays[Mesh.ARRAY_VERTEX]),"ground_indices":_hash(arrays[Mesh.ARRAY_INDEX]),"ground_colors":_hash(arrays[Mesh.ARRAY_COLOR]),"plan_count":plan.size(),"obstacle_count":world._count,"ground_vertices_n":arrays[Mesh.ARRAY_VERTEX].size(),"color_delta":max_colour_delta}
	print("PREP_SIGNATURE ",JSON.stringify(report))
	if max_colour_delta>0.000002:push_error("ground formula changed beyond float tolerance");quit(2);return
	# Actual noisy border rule and depth must be the same at every sampled
	# point; the planner helper must not change authored zones or RNG.
	var checked:=0
	for ix in range(-95,96,3):
		for iz in range(-95,96,3):
			var at:=Vector2(ix,iz)
			var sample:Dictionary=world.layout.zone_plan_sample_xz(at)
			if sample.id!=world.layout.zone_at_xz(at) or absf(float(sample.depth)-world.layout.zone_depth_xz(at))>0.000002:
				push_error("planner sample differs from original world district/depth");quit(2);return
			checked+=1
	print("PREP_DISTRICTS checked=",checked," equal=true")
	if not prewarm_before_birth or (pause_profile and (not first_pause_no_work or not guide_clicked or first_pause_frames<2)):
		push_error("prewarm missing before first actual birth or occurred under guide pause");quit(2);return
	print("checks: 6    failures: 0\nRESULT: ALL PASS (startup preparation)")
	quit(0)
func _skip_guide()->void:
	var g:=get_first_node_in_group("first_run_guide")
	var b:BaseButton=g._skip
	var at:=root.get_final_transform()*b.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at;Input.parse_input_event(motion);Input.flush_buffered_events()
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at;Input.parse_input_event(ev);Input.flush_buffered_events()
func _frame()->void:
	var now:=Time.get_ticks_usec();var elapsed:=now-previous;previous=now
	if start_frame:
		start_frame=false;first_frame_us=elapsed
		print("PREP_FRAME first_frame_us=",first_frame_us)
	if not is_instance_valid(current_scene) or not current_scene.has_node("LevelFlow"):return
	if not checked_isolation:
		checked_isolation=true
		var expected:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
		if expected.is_empty() or OS.get_user_data_dir().simplify_path()!=expected or not FileAccess.file_exists("user://.disposable-journey"):
			push_error("startup test needs an exact disposable profile");quit(2);return
	if not observed_spawn:
		observed_spawn=true;main=current_scene;p=main.player;world=root.get_node("World");run_state=root.get_node("RunState")
		root.get_node("Events").cat_spawned.connect(_birth)
		phase_at=now
		root.size=Vector2i(1280,720)
		if not run_state.is_ordinary_clearing() or not root.get_node("World").layout.expanded_run:
			push_error("expected ordinary actual F5");quit(2);return
	var state:String=main.flow.state_name()
	if state!=last_state:
		print("PREP_STATE ",state," wall_us=",now-boot," physics_intro=",physics_intro," paused=",paused," nodes=",get_node_count());last_state=state
	if paused:
		if not pause_profile:
			push_error("returning-user profile unexpectedly paused");quit(2);return
		if not guide_clicked:
			first_pause_frames+=1
			if first_pause_us==0:first_pause_us=now
			first_pause_no_work=first_pause_no_work and not p.control_enabled and all_births==0 and get_nodes_in_group("cats").is_empty() and not bool(main.get("_intro_asset_attempted")) and main.get("_intro_cat_scene")==null
			if now-first_pause_us>=300000:
				if not first_pause_no_work:push_error("hidden prewarm or gameplay happened while guide paused");quit(2);return
				print("PREP_PAUSE pass=true frames=",first_pause_frames," no_hidden_work=true")
				guide_clicked=true;_skip_guide();phase_at=Time.get_ticks_usec()
		return
	if state=="INTRO":intro_frames.append(elapsed)
	if state=="HUNT" and not hunt:
		hunt=true;hunt_at=now;hunt_control_us=now-boot;hunt_frame_us=elapsed
		print("PREP_HUNT frame_us=",elapsed," control=",p.control_enabled," births=",births.size()," obstacles=",world._count)
	if hunt:post_frames.append(elapsed)
	if hunt and now-hunt_at>=500000 and births.size()>=3:
		var max_intro:=0
		for x:int in intro_frames:max_intro=maxi(max_intro,x)
		var max_running_intro:=0
		for i in intro_frames.size():
			if i==0 and intro_frames[i]==first_frame_us:continue
			max_running_intro=maxi(max_running_intro,intro_frames[i])
		var max_post:=0
		for x:int in post_frames:max_post=maxi(max_post,x)
		var report:Dictionary={"first_frame_us":first_frame_us,"max_intro_us":max_intro,"hunt_frame_us":hunt_frame_us,"max_early_hunt_us":max_post,"max_running_intro_us":max_running_intro,"worst_after_loaded_us":maxi(max_running_intro,max_post),"intro_frames":intro_frames.size(),"intro_physics":physics_intro,"hunt_wall_us":hunt_control_us,"intro_wall_us":now-phase_at-(now-hunt_at),"births":births,"all_births":all_births,"early_births":early_births,"control":p.control_enabled,"prewarmed_before_birth":prewarm_before_birth,"pause_pass":first_pause_no_work,"node_count":get_node_count()}
		print("PREP_RESULT ",JSON.stringify(report))
		if not p.control_enabled or physics_intro!=84 or births.size()!=3 or all_births!=3 or early_births!=0 or not births.all(func(b):return b["state"]=="HUNT" and b["control"]):push_error("startup control/birth timing regression");quit(2);return
		_signatures()
