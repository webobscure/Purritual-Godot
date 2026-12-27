class_name DistinctMapCacheJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real ordinary new map/native R cache regression. Distinct seeds cannot be
## masked by a repeated-seed warm benchmark. Check actual retained key sets
## against the previous/current generation requests, not an arbitrary RSS cap.
var samples:Array[Dictionary]=[]
func _journey()->void:
	if not expect(_isolated(),"actual distinct-map cache test disposable profile"):return
	root.size=Vector2i(850,480);run_state=root.get_node("RunState");language=root.get_node("Language")
	var resources:=root.get_node("Resources")
	var previous_mesh:Dictionary={};var previous_material:Dictionary={};var old_keys:Dictionary={}
	var retired:=0;var old_ids:Array[int]=[]
	for i in range(10):
		var game:=await arrival(MAIN)
		if game==null or not await hunt(game):return
		await key(KEY_ESCAPE);await ticks(4);await process_frame
		if not expect(run_state.run_seed==101+i and paused,"actual unique map + paused F5 sample"):return
		var current_mesh:Dictionary=resources._mesh_used.duplicate();var current_material:Dictionary=resources._material_used.duplicate()
		if i>0:
			var valid:=true
			for k in resources._meshes:
				valid=valid and (current_mesh.has(k) or previous_mesh.has(k))
			for k in resources._materials:
				valid=valid and (current_material.has(k) or previous_material.has(k))
			for k in old_keys:
				if not current_mesh.has(k) and not previous_mesh.has(k) and not resources._meshes.has(k):retired+=1
			if not expect(valid and resources._meshes.size()<=current_mesh.size()+previous_mesh.size() and resources._materials.size()<=current_material.size()+previous_material.size(),"actual retained primitive/material keys bounded to current + preceding generation"):return
		var sample:Dictionary={"seed":run_state.run_seed,"meshes":resources._meshes.size(),"materials":resources._materials.size(),"mesh_used":current_mesh.size(),"material_used":current_material.size(),"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),"nodes":get_node_count(),"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}
		samples.append(sample);print("DISTINCT CACHE ",JSON.stringify(sample))
		if not expect(sample.orphans==0,"no orphan nodes in actual map checkpoint"):return
		if i<9:
			# Paused, no simulation or extra resource requests between receipt
			# of this generation's used keys and the native restart.
			old_keys=previous_mesh;previous_mesh=current_mesh;previous_material=current_material
			var old_id:int=game.get_instance_id();var old_run:int=run_state.run_number;old_ids.append(old_id)
			run_state.requested_seed=102+i;await key(KEY_R)
			for f in 500:
				if run_state.run_number==old_run+1 and is_instance_valid(current_scene) and current_scene.get_instance_id()!=old_id:break
				await ticks(1)
			if not expect(not is_instance_id_valid(old_id) and run_state.run_number==old_run+1,"actual R freed prior scene on distinct map"):return
	var growing:=true
	for i in range(2,samples.size()):growing=growing and int(samples[i].meshes)>int(samples[i-1].meshes)
	if not expect(retired>0 and not growing and old_ids.all(func(id:int)->bool:return not is_instance_id_valid(id)),"real retired primitive keys removed, no strictly monotone warmed cache count, all previous scene IDs disposed"):return
	print("DISTINCT CACHE SUMMARY ",JSON.stringify({"retired_key_observations":retired,"samples":samples}))
	print("checks: %d    failures: 0\nRESULT: ALL PASS (distinct maps)"%checks);quit(0)
