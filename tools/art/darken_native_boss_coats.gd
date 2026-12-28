extends SceneTree
## Offline dyer for the anatomical candidate. Refuses any other input; modifies
## COLOR RGB bytes only, preserving original UV, position, normal/tangent, alpha,
## surface metadata and embedded authored/recompressed-by-the-original-baker textures.
const SOURCE := "res://assets/models/great_one/export/boss_feline_anatomy.res"
const EXPECTED := "a370f992bff336ae93ec9c0d3241f67cee96b2b0411e55427fa8542a29dd66e1"

func _dye(name: String, c: Color, p: Vector3, n: Vector3) -> Color:
	var s:=c.linear_to_srgb()
	var l:=s.get_luminance()
	var sky:=pow(maxf(n.y,0.0),1.2)
	var gain:Vector3
	if "Eyes" in name:
		gain=Vector3(.91,.88,.79) if "regent" in name else Vector3(.84,.91,.85)
	elif "Coronet" in name or "Crescent" in name:
		gain=Vector3(.68,.65,.59) if "Coronet" in name else Vector3(.74,.80,.85)
	elif "bengal" in name:
		if "RosetteCoat" in name:
			# The original toroidal UV and real periodic rosette map are not repainted.
			# Counter-shaded soot mantle, exposed copper undercoat belly and flanks.
			var ridge:=smoothstep(1.70,2.52,p.y);var rim:=smoothstep(.20,.93,absf(n.x))
			gain=Vector3(.71,.64,.59).lerp(Vector3(.57,.53,.52),ridge)
			gain+=Vector3(.043,.043,.048)*rim
		else:
			var pale:=smoothstep(.49,.85,l)
			gain=Vector3(.64,.59,.56).lerp(Vector3(.82,.77,.71),.58*pale+.20*sky)
	elif "regent" in name:
		var pale:=smoothstep(.25,.79,l)
		# Concentrate silver at the tips of the smoke ruff/whisker pads, not an
		# indiscriminate gray overlay over the entire boss.
		var v:=clampf(.17+.52*pale+.26*sky,0.,1.)
		gain=Vector3(.56,.60,.67).lerp(Vector3(.83,.84,.83),v)
	else:
		var pale:=smoothstep(.26,.75,l)
		gain=Vector3(.59,.65,.73).lerp(Vector3(.89,.92,.96),.19+.45*pale+.36*sky)
	var v:=Vector3(s.r,s.g,s.b)*gain
	return Color(v.x,v.y,v.z,1.).srgb_to_linear()

func _initialize()->void:
	if FileAccess.get_sha256(SOURCE)!=EXPECTED:
		printerr("Exact undyed native anatomy is required.");quit(1);return
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var lib:=ResourceLoader.load(SOURCE,"MeshLibrary",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as MeshLibrary
	var total:=0
	for id in lib.get_item_list():
		var old:=lib.get_item_mesh(id) as ArrayMesh
		var draw:=old.get("_surfaces") as Array
		if draw.size()!=1:quit(1);return
		var s:=draw[0] as Dictionary
		var fmt:=int(s.format);var count:=int(s.vertex_count)
		var offset:=RenderingServer.mesh_surface_get_format_offset(fmt,count,Mesh.ARRAY_COLOR)
		var stride:=RenderingServer.mesh_surface_get_format_attribute_stride(fmt,count)
		if offset!=0 or stride!=12:quit(1);return
		var original:=s.attribute_data as PackedByteArray
		var data:=original.duplicate()
		var channels:=old.surface_get_arrays(0)
		var namestr:=lib.get_item_name(id)
		for i in count:
			var j:=i*stride+offset
			var c:Color=channels[Mesh.ARRAY_COLOR][i]
			var pigment:=_dye(namestr,c,channels[Mesh.ARRAY_VERTEX][i],channels[Mesh.ARRAY_NORMAL][i])
			data[j]=roundi(255*clampf(pigment.r,0.,1.));data[j+1]=roundi(255*clampf(pigment.g,0.,1.));data[j+2]=roundi(255*clampf(pigment.b,0.,1.))
			if original.slice(j+3,j+stride)!=data.slice(j+3,j+stride):quit(1);return
		s.attribute_data=data
		var model:=ArrayMesh.new();model.resource_name=old.resource_name;model.resource_scene_unique_id=old.resource_scene_unique_id
		model.set("_surfaces",draw)
		model.surface_set_material(0,old.surface_get_material(0))
		lib.set_item_mesh(id,model);total+=count
	var out:=OS.get_environment("RITUAL_DYED_LIBRARY")
	if total!=49272 or out.is_empty() or ResourceSaver.save(lib,out,ResourceSaver.FLAG_COMPRESS)!=OK:
		printerr("Failed to save 48 original dyed meshes");quit(1);return
	print("Dyed ",lib.get_item_list().size()," native meshes / ",total," vertices. ",out)
	quit()
