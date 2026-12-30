extends SceneTree
const SkinDriver = preload("res://scripts/bosses/lunar_guardian_skin.gd")
const Bank = preload("res://scripts/bosses/lunar_sternal_meshes.gd")
const OUT := "res://scripts/bosses/lunar_sternal_meshes.res"
func _initialize():call_deferred("_go")
func _go():
	var art=(load(SkinDriver.ASSET) as PackedScene).instantiate()
	root.add_child(art)
	var sk:Skeleton3D=art.find_children("*","Skeleton3D",true,false)[0]
	if SkinDriver.native_signature(art,sk)!=SkinDriver.EXPECTED_NATIVE_SIGNATURE:
		push_error("Not the signed blue cat");quit(2);return
	var bank:=Bank.new()
	for mesh:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		var out:=ArrayMesh.new();var changed:=false
		var bi:Array[int]=[];var to_native:Array[int]=[];var src:=mesh.skin
		for i in 12:bi.append(-1)
		for j in src.get_bind_count():
			var b:int=src.get_bind_bone(j)
			if b<0:b=sk.find_bone(src.get_bind_name(j))
			var named:=SkinDriver.NAMES.find(String(sk.get_bone_name(b)))
			assert(named>=0);bi[named]=j;to_native.append(named)
		for surf in mesh.mesh.get_surface_count():
			var a:Array=mesh.mesh.surface_get_arrays(surf)
			var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var joints:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			var stride:int=joints.size()/pos.size()
			assert(stride==4)
			for idx in pos.size():
				var p:Vector3=pos[idx]
				var old:=PackedFloat32Array();old.resize(12)
				for k in 4:old[to_native[joints[idx*4+k]]]+=w[idx*4+k]
				var weights:=PackedFloat32Array();weights.resize(12);weights[0]=1.
				for k in 4:
					var centre:float=-.91 if k<2 else 1.09
					var side:float=1. if k%2 else -1.
					# Below 1.32 m the actual mesh has four completely separate
					# components. A rear leg cannot reach the opposite shoulder.
					var limb:float=(1.-smoothstep(1.05,1.66,p.y))*(1.-smoothstep(.37,.85,absf(p.z-centre)))*smoothstep(.02,.23,p.x*side)
					var upper_weight:=smoothstep(.65,1.27,p.y)
					weights[2+k]=limb*upper_weight;weights[6+k]=limb*(1.-upper_weight)
					weights[0]-=limb
				var head:float=old[1]
				var tail:=smoothstep(1.15,1.86,p.z)*smoothstep(1.62,1.86,p.y)*clampf(old[10]+old[11],0.,1.)
				weights[0]=maxf(0.,weights[0]-head-tail);weights[1]=head
				weights[11]=tail*old[11]/maxf(.00001,old[10]+old[11]);weights[10]=tail-weights[11]
				var picks: Array[int]=[]
				for k in 12:
					if weights[k]>.0000001:picks.append(k)
				picks.sort_custom(func(i:int,j:int):return weights[i]>weights[j])
				var n:=mini(4,picks.size());var total:=0.
				for k in n:total+=weights[picks[k]]
				for k in 4:
					var j:int=bi[picks[k]] if k<n else bi[0]
					var value:float=weights[picks[k]]/total if k<n else 0.
					joints[idx*4+k]=j;w[idx*4+k]=value
					if k<n and absf(value-old[picks[k]])>.00005:changed=true
			a[Mesh.ARRAY_BONES]=joints;a[Mesh.ARRAY_WEIGHTS]=w
			out.add_surface_from_arrays(mesh.mesh.surface_get_primitive_type(surf),a)
			out.surface_set_name(surf,mesh.mesh.surface_get_name(surf))
		if changed:
			# Godot's public array decoder/encoder may round the imported
			# normal/tangent encoding one more time. Reuse its signed packed
			# surface bytes verbatim; replace *only* its four weights/binds.
			var raw:Array=mesh.mesh.get("_surfaces").duplicate(true)
			var fitted:Array=out.get("_surfaces")
			for j in raw.size():
				assert(raw[j].has("skin_data") and fitted[j].has("skin_data"))
				assert(raw[j].skin_data.size()==fitted[j].skin_data.size())
				raw[j].skin_data=fitted[j].skin_data
				# Active #103 materials are retained on the actual mesh node.
				raw[j].erase("material")
			out=ArrayMesh.new();out.set("_surfaces",raw)
		if changed:
			bank.nodes.append(art.get_path_to(mesh));bank.meshes.append(out)
	print("fitted native surfaces on ",bank.nodes.size()," originals: ",bank.nodes)
	if bank.nodes.is_empty() or ResourceSaver.save(bank,OUT,ResourceSaver.FLAG_COMPRESS)!=OK:quit(3);return
	art.free();quit()
