extends RefCounted
## One original opaque faceted blade shared by the hand, the pickup and cinematics.
## The origin is the centre of the leather grip; local +Y runs toward the point.
const Craft := preload("res://scripts/presentation/field_armament_models.gd")
static var _mesh: ArrayMesh

static func geometry() -> ArrayMesh:
	if _mesh != null: return _mesh
	var steel := Color("637487")
	var edge := Color("dce5e8")
	var brass := Color("bb935f")
	var leather := Color("39313c")
	var wrap := Color("865963")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.3
	mat.roughness = 0.58
	st.set_material(mat)
	Craft._lathe(st,Vector3.ZERO,[Vector2(0,-.17),Vector2(.024,-.166),Vector2(.021,-.15),Vector2(.021,.097),Vector2(0,.098)],leather,8)
	for i in 8:
		var y := -.146+.030*i
		# Two woven diagonals, not a row of floating rings.
		for side in [-1,1]:
			Craft._rod(st,Vector3(-.015,y,.015*side),Vector3(.015,y+.020,.015*side),.004,.004,wrap,5)
	Craft._lathe(st,Vector3.ZERO,[Vector2(0,-.17),Vector2(.025,-.173),Vector2(.025,-.153),Vector2(.020,-.15)],brass,8)
	Craft._lathe(st,Vector3.ZERO,[Vector2(0,.096),Vector2(.063,.096),Vector2(.067,.104),Vector2(.063,.113),Vector2(0,.113)],brass,10)
	# Broad front face, steel spine and polished edge. The original short,
	# gold skinned core sits inside the base of this blade rather than floating alongside it.
	var centres := PackedFloat32Array([0,0,.002,.013,.039,.071,.091])
	var heights := PackedFloat32Array([.104,.167,.26,.45,.65,.82,.894])
	var widths := PackedFloat32Array([.024,.029,.029,.027,.024,.021,0])
	for i in centres.size()-1:
		for side in [-1,1]:
			var a := Vector3(centres[i]-widths[i],heights[i],0)
			var b := Vector3(centres[i+1]-widths[i+1],heights[i+1],0)
			var c := Vector3(centres[i]+widths[i],heights[i],0)
			var d := Vector3(centres[i+1]+widths[i+1],heights[i+1],0)
			var ridge := Vector3(centres[i]-.004,heights[i],.012*side)
			var next := Vector3(centres[i+1]-(.004 if widths[i+1]>0 else 0.0),heights[i+1],(.012 if widths[i+1]>0 else 0.0)*side)
			Craft._quad(st,a,b,next,ridge,Vector3.BACK*side,brass if i==0 else steel)
			Craft._quad(st,ridge,next,d,c,Vector3.BACK*side,brass if i==0 else edge)
	_mesh = st.commit()
	return _mesh
