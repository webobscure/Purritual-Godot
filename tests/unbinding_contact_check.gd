extends SceneTree
# Fix regression if the shipped C2 topology, morphs, floor fit, or recovery changes.
# Uses all actual imported weighted vertices as the independent slow oracle.
func _initialize()->void: call_deferred("_test")
func _test()->void:
	var geometry=load("res://scripts/presentation/unbinding/visible_geometry.gd")
	var feline=load("res://scripts/presentation/unbinding/ordinary_feline.gd")
	var max_error:=0.
	var counts:=0
	var prepare_us:=[]
	for breed in [&"great_one",&"veiled_oracle",&"briar_regent",&"bengal_huntress",&"lunar_guardian"]:
		var cat=feline.new();cat.configure(breed);cat.cinematic=true;root.add_child(cat)
		var start:=Time.get_ticks_usec()
		cat.prepare_rest()
		prepare_us.append(Time.get_ticks_usec()-start)
		for j in 65:
			var amount:=float(j)/64.
			cat.rest_pose.set_amount(amount)
			var floor_y:float=geometry.bounds(cat.rig).position.y
			var solve_y:float=cat.rest_pose._sole_floor()
			max_error=maxf(max_error,maxf(absf(floor_y),absf(solve_y-floor_y)))
			counts+=1
		cat.finish_rest();cat.queue_free();await process_frame
	print("C2 exact contact: ",counts," all-skin checks, max floor error ",max_error," m, rest prepare usec ",prepare_us)
	quit(0 if counts==325 and max_error<.0005 else 1)
