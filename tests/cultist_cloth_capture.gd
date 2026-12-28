class_name CultistClothCapture
extends "res://tests/cultist_realism_capture.gd"
## Disposable seeded scene; fixed native camera & matched actor inputs. The
## pose dump is read inside skeleton_updated after IK and modifiers, not before.
var snapshots:Array=[]
var last_skin:Dictionary={}
var last_wrists:Array=[]
var actual_camera:Camera3D
var label:="idle"
var frames:=0
func _pose(sk:Skeleton3D)->void:
	last_skin.clear()
	for i in sk.get_bone_count():
		var matrix:=sk.get_bone_global_pose(i)*sk.get_bone_global_rest(i).affine_inverse()
		last_skin[sk.get_bone_name(i)]=[Array([matrix.basis.x.x,matrix.basis.x.y,matrix.basis.x.z]),Array([matrix.basis.y.x,matrix.basis.y.y,matrix.basis.y.z]),Array([matrix.basis.z.x,matrix.basis.z.y,matrix.basis.z.z]),Array([matrix.origin.x,matrix.origin.y,matrix.origin.z])]
	last_wrists=[]
	if is_instance_valid(p._view.cradle) and p._view.cradle.valid:
		for v in p._view.cradle.rendered_wrists: last_wrists.append([v.x,v.y,v.z])
func _inspect()->void:
	var fw:Vector3=-p._view.global_basis.z
	var side:Vector3=p._view.global_basis.x
	review.global_position=p.global_position+side*1.12+fw*(1.65 if OS.get_environment("CULTIST_CLOTH_BACK")!="1" else -1.65)+Vector3.UP*1.08
	review.look_at(p.global_position+Vector3.UP*.65)
func _record(n:int, stride:int, prefix:String, capture:bool=true)->void:
	label=prefix
	for i in n:
		await ticks(1)
		_inspect()
		if last_skin.is_empty(): continue
		var stage_pos:=p.global_position
		var row:Dictionary={"stage":prefix,"frame":Engine.get_physics_frames(),"skin":last_skin.duplicate(true),"wrists":last_wrists.duplicate(true),"position":[stage_pos.x,stage_pos.y,stage_pos.z]}
		snapshots.append(row)
		if capture and i%stride==0 and DisplayServer.get_name()!="headless":
			await _snap("%s-%02d"%[prefix,i])
			frames+=1
func _journey()->void:
	if not expect(_isolated(),"isolated marked native profile"):return
	output=OS.get_environment("CULTIST_CAPTURE")
	root.size=Vector2i(850,480);RenderingServer.render_loop_enabled=false
	w=root.get_node("World");game=await arrival(MAIN);await ticks(6)
	var guide:Node=game.get_node("FirstRunGuide")
	if guide.is_open() and not await click(guide._skip):return
	if not await hunt(game):return
	p=game.player; p.auto_attack=false;game.waves.active=false;game.spawner.set_enabled(false)
	await _reset_actors()
	var found:=false
	var best:=-1.
	for xi in range(-18,20,2):
		for zi in range(-18,20,2):
			var at:=Vector3(xi,0,zi)
			if at.length()<5. or not w.is_inside(at,6.):continue
			if not w.segment_clear(at,at+Vector3.RIGHT*3.6,.9):continue
			var distance:=99.
			for dx in [0.,1.5,3.0]:
				var c:Vector3=at+Vector3.RIGHT*float(dx)
				for circle:Vector3 in w.obstacles_near(c,12.):
					distance=minf(distance,Vector2(circle.x-c.x,circle.y-c.z).length()-circle.z)
			if distance>best:
				best=distance;origin=at;aim=Vector3.RIGHT;found=true
	if not expect(found and best>=2.6,"clear ordinary lane"):return
	p.global_position=origin
	actual_camera=root.get_camera_3d()
	await ticks(36)
	await _snap("game-idle")
	review=Camera3D.new();game.add_child(review)
	review.projection=Camera3D.PROJECTION_ORTHOGONAL;review.size=1.57
	_inspect();review.make_current();game.get_node("HUD").hide()
	var sk:Skeleton3D=p._view.skeleton
	sk.skeleton_updated.connect(_pose.bind(sk))
	await _record(8,7,"idle")
	movement(aim);await _record(26,3,"run")
	var old_yaw:float=p.model_root.rotation.y
	movement(Vector3.BACK);await _record(12,3,"turn")
	if not expect(absf(wrapf(p.model_root.rotation.y-old_yaw,-PI,PI))>0.8,"real direction change"):return
	_stop_moving();await _record(6,5,"settle")
	# Commit actual LMB/RMB through the current camera. The move is real and
	# uses no test-only rotations of either hand.
	await _tap(p.global_position-p._view.global_basis.z*3.,MOUSE_BUTTON_LEFT)
	if not expect(p.is_swinging(),"actual LMB committed"):return
	await _record(27,3,"slash")
	await _tap(p.global_position-p._view.global_basis.z*3.,MOUSE_BUTTON_RIGHT)
	if not expect(p.ritual_cast.pending,"actual RMB committed"):return
	await _record(24,2,"cast")
	await _record(30,10,"recover",false)
	# Real physical E, normal cat, actual supports.
	var reg:Script=load("res://scripts/cat/cat_registry.gd")
	game.spawner._spawn_at(p.global_position+Vector3(.32,0,.1),reg.get_species(&"normal_cat"))
	await ticks(2);await key(KEY_E);await _record(26,3,"catch")
	if not expect(p.is_carrying() and p._view.cradle.valid,"real E and active two-hand cradle"):return
	movement(aim);await _record(22,4,"carry");_stop_moving();await ticks(3)
	actual_camera.make_current();game.get_node("HUD").show()
	await _snap("game-carry")
	if OS.get_environment("CULTIST_EXTRA_MOTION")=="1":
		review.make_current();game.get_node("HUD").hide()
		await key(KEY_E);await _record(36,3,"throw")
		if not expect(not p.is_carrying(),"real second E throws cat"):return
		# Move to the original clear position, then perform a normal dash.
		p.global_position=origin;await ticks(5);movement(aim);await key(KEY_SHIFT)
		if not expect(p._dash_left>0.,"real SHIFT dash"):return
		await _record(22,3,"dash");_stop_moving();await ticks(10)
	var f:=FileAccess.open(output.path_join("skin.json"),FileAccess.WRITE);f.store_string(JSON.stringify(snapshots));f.close()
	print("CLOTH_SAMPLE count=",snapshots.size()," native frames=",frames)
	print("RESULT: ALL PASS (cultist cloth capture)");quit()
