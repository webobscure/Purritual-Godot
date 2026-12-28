extends Node
## Opt-in visual QA: original runtime scene and portrait scripts, no game simulation.
## F5 lifecycle proofs are separate (unbinding_journey). Fixed instants for comparison.
const Film:=preload("res://scripts/presentation/unbinding/unbinding.gd")
const Roster:=preload("res://scripts/bosses/boss_roster.gd")

func _ready()->void:
	var path:=OS.get_environment("PURRITUAL_JOURNEY_USER").simplify_path()
	if DisplayServer.get_name()=="headless" or path!=OS.get_user_data_dir().simplify_path() or not FileAccess.file_exists("user://.disposable-journey"):
		get_tree().quit(2);return
	Language.choose("ru")
	for entry in Roster.CATALOG:
		var actor:Node=load(entry.scene).instantiate()
		var script:Script=actor.get_node("ModelRoot").get_child(0).get_script()
		actor.free()
		var f:=Film.new();f.configure(entry.id,script);add_child(f)
		f.set_process(false);f._cat.set_process(false)
		await get_tree().process_frame
		var movie:bool=entry.id==&"bengal_huntress"
		var times:Array=[.75,2.60,5.75]
		if movie:
			times=[]
			for i in 57:times.append(float(i)/8.)
		for i in times.size():
			var t:float=times[i];f.age=t;f._cat.age=t;f._cat._process(0.);f._pose()
			await RenderingServer.frame_post_draw
			var im:=get_viewport().get_texture().get_image()
			if im.save_jpg("user://%s_%03d.jpg"%[entry.id,i],.92)!=OK:
				get_tree().quit(3);return
		f.queue_free();await get_tree().process_frame
		# Two frames to dispose previous root flags before the next scene sets up.
		await get_tree().process_frame
	print("RESULT: ALL PASS (five real rendered portrait rigs; timed capture fixture)")
	get_tree().quit()
