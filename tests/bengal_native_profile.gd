extends Node
const Boss=preload("res://scenes/entities/bosses/bengal_huntress.tscn")
const Legacy=preload("res://scripts/bosses/bengal_huntress_model.gd")
func run(native:bool)->Dictionary:
	var boss=Boss.instantiate();var model=boss.get_node("ModelRoot/BengalHuntressModel")
	if not native:model.set_script(Legacy)
	var t:=Time.get_ticks_usec();add_child(boss);var startup:=Time.get_ticks_usec()-t
	boss.set_physics_process(false);model.set_process(false)
	if native:assert(model.native_ok)
	var costs:Array=[]
	for i in 420:
		if i==0:model.play_state(BossModel.STATE_CHASE)
		if i==180:model.play_state(BossModel.STATE_WINDUP,960.)
		if i==238:model.play_state(BossModel.STATE_RELEASE,520.)
		if i==270:model.play_state(BossModel.STATE_RECOVERY,1150.)
		if i==339:model.play_state(BossModel.STATE_DEFEAT,1800.)
		if i<180:boss.position.z-=2.55/60.
		var start:=Time.get_ticks_usec();model._process(1./60.);costs.append(int(Time.get_ticks_usec()-start))
	boss.free();return {"startup_us":startup,"tick_us":costs}
func _ready()->void:
	var results:Dictionary={}
	for i in 3:results[str(i)]=[run(false),run(true)]
	var f:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE);f.store_string(JSON.stringify(results));f.close();get_tree().quit()
