extends RefCounted
## Offline original mesh authoring. Typed role-local overlay, not a game-pack
## dependency. Keeping key identity permits independent, order-independent art
## patches. A full bake and local merge use the same conversion.
const ROLES := {&"slim": true, &"skeleton": true, &"imp": true}
static func read(path: String, role: StringName) -> Dictionary:
	assert(ROLES.has(role) and FileAccess.file_exists(path))
	var value: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(value is Dictionary)
	var source: Dictionary=value
	var names:=PackedStringArray()
	for what: StringName in [&"body",&"arm",&"upper",&"lower",&"foot",&"tail",&"staff"]:
		if what==&"staff" and role!=&"skeleton":continue
		for side:int in ([-1,1] if what in [&"arm",&"upper",&"lower"] else [1]):
			names.append("%s/%s/%d"%[role,what,side])
	assert(source.size()==names.size())
	for key:String in names:
		assert(source.has(key))
	return source

static func mesh(row: Dictionary, material: Material) -> ArrayMesh:
	assert(row.has("p") and row.has("n") and row.has("c") and row.has("idx"))
	assert(row.p.size()>0 and row.p.size()==row.n.size() and row.p.size()==row.c.size())
	assert(row.idx.size()>0 and row.idx.size()%3==0)
	var pos:=PackedVector3Array()
	var normal:=PackedVector3Array()
	var pigment:=PackedColorArray()
	for i:int in row.p.size():
		var p:Array=row.p[i];var n:Array=row.n[i];var c:Array=row.c[i]
		var point:=Vector3(p[0],p[1],p[2])
		var direction:=Vector3(n[0],n[1],n[2])
		assert(point.is_finite() and direction.is_finite() and direction.length_squared()>.97)
		pos.append(point)
		normal.append(direction.normalized())
		pigment.append(Color(c[0],c[1],c[2]))
	for index:Variant in row.idx:
		assert(index==int(index) and index>=0 and int(index)<pos.size())
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	if row.has("uv"):
		var uv:=PackedVector2Array()
		assert(row.uv.size()==pos.size())
		for q:Array in row.uv:
			var v:=Vector2(q[0],q[1]);assert(v.is_finite() and v.x>=0 and v.x<=1 and v.y>=0 and v.y<=1)
			uv.append(v)
		arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=normal
	arrays[Mesh.ARRAY_COLOR]=pigment
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array(row.idx)
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	result.surface_set_material(0,material)
	if row.has("uv"):
		# Normal maps need a valid per-corner tangent frame, including mirrored charts.
		var st:=SurfaceTool.new()
		st.create_from(result,0)
		st.generate_tangents()
		result=st.commit()
		result.surface_set_material(0,material)
	return result

static func triangles(lib: MeshLibrary) -> int:
	var count:=0
	for id:int in lib.get_item_list():
		var m:=lib.get_item_mesh(id)
		for s:int in m.get_surface_count():
			count+=int(m.surface_get_array_index_len(s)/3.0)
	return count
