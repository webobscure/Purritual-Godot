class_name CultistFieldFilm
extends "res://tests/cultist_realism_capture.gd"
var timeline:Array=[]
var camera:Camera3D
var actor_cat:Node3D
var shot_num:=0
func _shotfield()->void:
	RenderingServer.render_loop_enabled=true
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var pos:=root.get_final_transform()*camera.unproject_position(p.global_position+Vector3.UP*.66)
	if img.save_jpg(output.path_join("f%04d.jpg"%shot_num),.96)!=OK:expect(false,"could not save frame");return
	timeline.append([Engine.get_physics_frames(),pos.x,pos.y]);shot_num+=1
	RenderingServer.render_loop_enabled=false
func _sample(n:int)->void:
	for i in n:
		await ticks(3);await _shotfield()
func _journey()->void:
	if not expect(_isolated() and DisplayServer.get_name()=="X11","disposable marked native capture"):return
	output=OS.get_environment("CULTIST_CAPTURE")
	root.size=Vector2i(850,480);RenderingServer.render_loop_enabled=false
	w=root.get_node("World");game=await arrival(MAIN);await ticks(6)
	var guide:Node=game.get_node("FirstRunGuide")
	if guide.is_open() and not await click(guide._skip):return
	if not await hunt(game):return
	p=game.player; p.auto_attack=false;game.waves.active=false;game.spawner.set_enabled(false)
	await _reset_actors()
	camera=root.get_camera_3d()
	var fwd:=camera.global_basis.z;fwd.y=0.;fwd=fwd.normalized()
	var best:=-1.;var place:=p.global_position
	for xi in range(-18,20,2):
		for zi in range(-18,20,2):
			var v:=Vector3(xi,0,zi)
			var d:=100.
			if v.length()<5. or not w.is_inside(v,5.) or not w.segment_clear(v,v+Vector3.RIGHT*5.,1.):continue
			for dx in [0.,3.]:
				for off in [0.,3.,6.,9.]:
					var center:Vector3=v+fwd*float(off)+Vector3.RIGHT*float(dx)
					for circle:Vector3 in w.obstacles_near(center,14.):
						d=minf(d,Vector2(circle.x-center.x,circle.y-center.z).length()-circle.z)
			if d>best:best=d;place=v
	p.global_position=place;await ticks(36)
	if not expect(best>2.5,"unobstructed repeatable original camera lane"):return
	await _sample(3);movement(Vector3.RIGHT);await _sample(12)
	_stop_moving();await _tap(p.global_position+Vector3(-1,0,2.1),MOUSE_BUTTON_LEFT);await _sample(8)
	var reg:Script=load("res://scripts/cat/cat_registry.gd")
	actor_cat=game.spawner._spawn_at(p.global_position+Vector3(.34,0,.16),reg.get_species(&"normal_cat"))
	await ticks(2);await key(KEY_E);await _sample(8)
	if not expect(p.is_carrying() and p._view.cradle.valid,"real E and two supporting hands"):return
	movement(Vector3.LEFT);await _sample(12);_stop_moving();await _sample(3)
	if not expect(root.get_camera_3d()==camera and shot_num==46,"46 original camera frames; no custom view"):return
	var f:=FileAccess.open(output.path_join("timeline.json"),FileAccess.WRITE);f.store_string(JSON.stringify(timeline));f.close()
	print("RESULT: ALL PASS (cultist field film)");quit()
