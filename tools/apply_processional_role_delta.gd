extends SceneTree
## Offline role-local merge, e.g.
## godot --headless --path . --script res://tools/apply_processional_role_delta.gd --
##   --role=slim --data=res://tools/fast_shadow_v1/fast_meshes.json
##   --in=res://assets/models/processional/export/actors.res
##   --out=res://tests/temp/actors_with_fast.res
const D=preload("res://tools/mesh_role_delta.gd")
func _initialize()->void:
	var opts:Dictionary={}
	for arg:String in OS.get_cmdline_user_args():
		var kv:=arg.split("=",false,1)
		if kv.size()==2:opts[kv[0]]=kv[1]
	for name:String in ["--role","--data","--in","--out"]:
		if not opts.has(name):printerr("missing ",name);quit(1);return
	var role:=StringName(opts["--role"])
	var source:=D.read(opts["--data"],role)
	# Geometry-only by default. When an approved role comes with a separate
	# authored StandardMaterial3D, explicit --material assigns it only to that
	# role. This keeps surface material/flash restoration correct for both.
	var ink:Material=null
	if opts.has("--material"):
		ink=load(opts["--material"]) as Material
		assert(ink!=null and ink is StandardMaterial3D and ink.vertex_color_use_as_albedo)
	var lib:=load(opts["--in"]) as MeshLibrary
	assert(lib!=null and lib.get_item_list().size()==28)
	var original:Dictionary={}
	for id:int in lib.get_item_list():
		var m:=lib.get_item_mesh(id)
		original[id]=hash(m.surface_get_arrays(0))
	var changed:=0
	for key:String in source:
		var id:int=lib.find_item_by_name(key)
		assert(id>=0 and key.begins_with(String(role)+"/"))
		var old:=lib.get_item_mesh(id)
		var fresh:=D.mesh(source[key],ink if ink!=null else old.surface_get_material(0))
		fresh.resource_scene_unique_id=old.resource_scene_unique_id
		lib.set_item_mesh(id,fresh)
		if hash(fresh.surface_get_arrays(0))!=original[id]:changed+=1
	for id:int in lib.get_item_list():
		if not lib.get_item_name(id).begins_with(String(role)+"/"):
			assert(hash(lib.get_item_mesh(id).surface_get_arrays(0))==original[id])
	var count:int=D.triangles(lib)
	assert(count<=20000 and count>=10000)
	var error:=ResourceSaver.save(lib,opts["--out"],ResourceSaver.FLAG_COMPRESS)
	print("ROLE_DELTA role=",role," changed=",changed," unique_triangles=",count," result=",error)
	quit(0 if error==OK else 1)
