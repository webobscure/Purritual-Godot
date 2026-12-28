class_name CultistRealismCapture
extends "res://tests/lunar_sickle_journey.gd"
## Staged actors on the actual seeded main scene. Full-size frame first, separate
## inspection camera/real inputs afterwards; not a claim of manual playtesting.
var output := ""
var review: Camera3D
var samples: Array[float] = []
func _isolated() -> bool:
	var target := OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	return not target.is_empty() and target!="." and OS.get_user_data_dir().simplify_path()==target and FileAccess.file_exists("user://.disposable-journey")
func _snap(label:String) -> void:
	if DisplayServer.get_name()=="headless" or output.is_empty():return
	RenderingServer.render_loop_enabled=true
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if not expect(not im.is_empty() and im.save_png(output.path_join(label+".png"))==OK,"saved frame "+label):return
	RenderingServer.render_loop_enabled=false
func _journey() -> void:
	if not expect(_isolated(),"isolated game profile"):return
	output=OS.get_environment("CULTIST_CAPTURE")
	root.size=Vector2i(850,480)
	RenderingServer.render_loop_enabled=false
	w=root.get_node("World");game=await arrival(MAIN);await ticks(6)
	var guide:Node=game.get_node("FirstRunGuide")
	if guide.visible and not await click(guide._skip):return
	if not await hunt(game):return
	p=game.player; p.auto_attack=false;game.waves.active=false;game.spawner.set_enabled(false)
	await _reset_actors()
	if not expect(_find_lane(),"clear ordinary lane"):return
	p.global_position=origin

	var old:=root.get_camera_3d()
	await ticks(36)
	await _snap("field")
	review=Camera3D.new();game.add_child(review)
	review.projection=Camera3D.PROJECTION_ORTHOGONAL;review.size=2.12
	var place:=func()->void:
		review.global_position=p.global_position+Vector3(-1.6,1.56,3.8)
		review.look_at(p.global_position+Vector3.UP*.66)
	place.call();review.make_current();game.get_node("HUD").hide()
	await ticks(3);await _snap("idle")
	var bodies:Array[Vector3]=[]
	var soles:Array[Array]=[[],[]]
	movement(aim)
	var sk:Skeleton3D=p._view.skeleton
	for j in 59:
		await ticks(1)
		place.call()
		if j>8:
			bodies.append(p.global_position)
			for leg in 2:
				var idx:=sk.find_bone("foot_L" if leg==0 else "foot_R")
				soles[leg].append(sk.global_transform*sk.get_bone_global_pose(idx).origin)
		if j>=19 and j<43 and (j-19)%3==0:await _snap("gait-%02d"%j)
	var body_speed:=0.
	for i in range(1,bodies.size()):body_speed+=bodies[i].distance_to(bodies[i-1])*60
	body_speed/=maxf(1,bodies.size()-1)
	for arr in soles:
		var low:float=10000.
		for pt:Vector3 in arr:low=minf(low,pt.y)
		for i in range(1,arr.size()):
			var a:Vector3=arr[i-1];var b:Vector3=arr[i]
			if maxf(a.y,b.y)<=low+.016:samples.append(Vector2(a.x-b.x,a.z-b.z).length()*60.)
	samples.sort()
	if not expect(samples.size()>=4 and body_speed>5.7,"full-speed straight run "+str(body_speed)):return
	print("CULTIST_STANCE count=",samples.size()," planted_world_speed_median=",samples[samples.size()/2]," body=",body_speed)
	if not expect(samples[samples.size()/2]<.16,"seed42 straight full-run median contact drift below 0.16 m/s"):return
	_stop_moving();await ticks(6);place.call()
	await _tap(p.global_position+Vector3(1.,0,2.),MOUSE_BUTTON_LEFT);await ticks(2);place.call();await _snap("cut")
	await ticks(40)
	# Support pose fixture: a real catchable ordinary cat, physical E.
	var cats:Script=load("res://scripts/cat/cat_registry.gd")
	var cat:CharacterBody3D=game.spawner.spawn_one(cats.get_species(cats.NORMAL))
	cat.global_position=p.global_position+Vector3(.32,0,.1)
	await ticks(2);await key(KEY_E);await ticks(22);place.call()
	if not expect(p.is_carrying() and p._view.cradle.valid,"real catch holds cat at both actual hands"):return
	await _snap("cradle")
	old.make_current();game.get_node("HUD").show();await ticks(3);await _snap("field-cradle")
	print("RESULT: ALL PASS (cultist-realism)");quit()
