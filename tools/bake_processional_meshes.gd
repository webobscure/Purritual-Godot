extends SceneTree
## Baking tool, not shipped. All geometry is original; no external source.
## godot --headless --path . --script res://tools/bake_processional_meshes.gd
const Sculpt=preload("res://tools/processional_sculpt.gd")
const OUTPUT="res://assets/models/processional/export/actors.res"

func _initialize()->void:
	var lib:=MeshLibrary.new()
	var id:=0
	var count:=0
	for role:StringName in [&"slim",&"skeleton",&"imp"]:
		for what:StringName in [&"body",&"arm",&"upper",&"lower",&"foot",&"tail",&"staff"]:
			if what==&"staff" and role!=&"skeleton":continue
			for s:int in ([-1,1] if what in [&"arm",&"upper",&"lower"] else [1]):
				var m:Mesh=Sculpt.part(role,what,s)
				m.resource_scene_unique_id="ProcessionMesh%d"%id
				m.surface_get_material(0).resource_scene_unique_id="ProcessionInk"
				lib.create_item(id)
				lib.set_item_name(id,"%s/%s/%d"%[role,what,s])
				lib.set_item_mesh(id,m)
				count+=int(m.surface_get_array_index_len(0)/3.0)
				id+=1
	var error:=ResourceSaver.save(lib,OUTPUT,ResourceSaver.FLAG_COMPRESS)
	print("PROCESSION_BAKE parts=",id," triangles(unique)=",count," result=",error)
	quit(0 if error==OK else 1)
