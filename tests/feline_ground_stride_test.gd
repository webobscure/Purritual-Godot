extends Node3D
const Meter := preload("res://scripts/presentation/feline_ground_stride.gd")
const Roster := preload("res://scripts/bosses/boss_roster.gd")
var checks := 0
var failures := 0
func check(label:String, yes:bool) -> void:
	checks += 1
	failures += 0 if yes else 1
	print("[PASS] " if yes else "[FAIL] ", label)
func _ready() -> void:
	var a:=Meter.new()
	var b:=Meter.new()
	for i in 121: a.update(Vector3(0,0,-float(i)*.027),true,1./60.,1.55)
	for i in 61: b.update(Vector3(0,0,-float(i)*.054),true,1./30.,1.55)
	check("stride phase depends on travelled metres, not render rate",absf(a.phase-b.phase)<.00001)
	var was:=a.phase
	for i in 100:a.update(Vector3(0,0,-3.24),true,1./60.,1.55)
	check("no marching in place at a wall",is_zero_approx(a.weight) and is_equal_approx(was,a.phase))
	a.update(Vector3(84.,0,-3.24),true,1./60.,1.55)
	check("teleport is not a stride",is_zero_approx(a.weight) and is_equal_approx(was,a.phase))
	a.weight=1.
	var support:=true
	var continuous:=true
	var planted:=true
	for i in 600:
		a.phase=float(i)/600.;var count:=0
		for leg in 4:
			var start:=a.paw(leg,1.55,.23)
			var local:=fposmod(a.phase+float(a.OFFSETS[leg]),1.)
			if is_zero_approx(start.y):count+=1
			a.phase+=.0001;var next:=a.paw(leg,1.55,.23);a.phase-=.0001
			continuous=continuous and start.distance_to(next)<.001
			if local<a.STANCE-.001:
				planted=planted and absf(next.x-start.x-1.55*.0001)<.000002 and next.y==0.
		support = support and count>=2
	check("all sampled gait phases retain at least two support paws",support)
	check("heel/toe transitions have no step in position",continuous)
	check("planted pads exactly counter forward travel in support",planted)
	var origin_glb:=load("res://assets/models/cats/c2_cat/export/c2_cat.glb") as PackedScene
	var origin_cat:=origin_glb.instantiate()
	var src:=origin_cat.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	for id in [&"normal_cat",&"fat_cat",&"black_cat",&"golden_cat",&"mushroom_cat",&"orange_cat",&"ghost_cat"]:
		var definition:=CatRegistry.get_species(id)
		var view:=CatModelView.new()
		add_child(view);view.apply_look(definition.look,id)
		view.observe_floor_speed(1.7);view.set_pose("walk",.37)
		check("%s uses measured walking with shared authored take"%id,view._uses_footfalls and view._player.get_animation("walk")==view.Footfalls.get_animation("walk") and float(view._tree.get("parameters/walk_steps/scale"))>1.3)
		view.observe_floor_speed(0.);view.set_pose("walk",.37)
		check("%s blocked motion stops its clip; capture and throw still original"%id,is_zero_approx(float(view._tree.get("parameters/walk_steps/scale"))) and view._player.get_animation("carried")==src.get_animation("carried") and view._player.get_animation("thrown")==src.get_animation("thrown") and view._player.get_animation("captured")==src.get_animation("captured"))
		view.free()
	var future:=CatModelView.new();add_child(future);future.apply_look({"fur":Color.RED},&"void_kitten")
	check("unreleased catalogue and frozen source retain original gait",not future._uses_footfalls and future._player.get_animation("walk")==src.get_animation("walk"))
	future.free();origin_cat.free()
	for entry in Roster.CATALOG:
		var actor:CharacterBody3D=(load(entry.scene) as PackedScene).instantiate()
		add_child(actor)
		var model:Node=actor.get_node("ModelRoot").get_child(0)
		var before:Array=[actor.collision_layer,actor.collision_mask,actor.get_node("Collision").shape.get_instance_id(),actor.get_node("Health").hp]
		actor.set_physics_process(false);model.set_process(false);model._process(1./60.);model.play_state("chase")
		for i in 50:
			actor.position.z-=.038
			model._process(1./60.)
		check("%s real production model follows body distance"%entry.id,model.ground_stride.weight>.99 and absf(model.ground_stride.speed-2.28)<.001 and model.ground_stride.phase>0.)
		var held:float=model.ground_stride.phase
		for i in 60:model._process(1./60.)
		check("%s waits without treadmill movement"%entry.id,is_equal_approx(held,model.ground_stride.phase) and is_zero_approx(model.ground_stride.weight))
		model.play_state("paw_swipe_windup",750.);model._process(.25)
		check("%s attack/actor authority unchanged"%entry.id,model.current_state()=="paw_swipe_windup" and (entry.id!=&"great_one" or is_equal_approx(model._anim.speed_scale,1.)) and before==[actor.collision_layer,actor.collision_mask,actor.get_node("Collision").shape.get_instance_id(),actor.get_node("Health").hp])
		actor.free()
	print("checks: %d    failures: %d"%[checks,failures])
	print("RESULT: ","ALL PASS" if failures==0 else "FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)
