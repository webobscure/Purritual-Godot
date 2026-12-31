extends Node3D
## Retained visual-only altar stonework. The CylinderMesh cap in RitualPit,
## its opaque top, collision, original rim placement and seed draws stay authoritative.
## Thin engraved layers never raise the closed cap (.07m), and never score a cat.
const GRAIN:=preload("res://assets/environment/pilgrim/arena_chalk.png")
const BASE_Y:=.07035
const INK_Y:=.07070
const EMBER_Y:=.07085
var _stone:StandardMaterial3D
var _ember:StandardMaterial3D
var _seal:MeshInstance3D
var _vein:MeshInstance3D
var _vein_material:StandardMaterial3D
var _radius:=0.0
var _age:=1.0
var _response:=0.0
var _last_sequence:=0
var _run:=-1
var started:=0

static func _chip(i:int,j:int)->float:
	return .5+.5*sin(float(i*29+j*71+3)*1.61803398875)
static func _v(a:float,r:float,y:float)->Vector3:
	return Vector3(cos(a)*r,y,sin(a)*r)
static func _start()->SurfaceTool:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	return s
static func _triangle(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,col:Color,up:bool=false)->void:
	var n:Vector3=Vector3.UP if up else (c-a).cross(b-a).normalized()
	s.set_normal(n);s.set_color(col);s.add_vertex(a)
	s.set_normal(n);s.set_color(col);s.add_vertex(b)
	s.set_normal(n);s.set_color(col);s.add_vertex(c)
static func _quad(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color,up:bool=false)->void:
	_triangle(s,a,b,c,col,up);_triangle(s,a,c,d,col,up)

func _weathered(col:Color,vertex:bool)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=col
	m.albedo_texture=GRAIN
	m.uv1_triplanar=true
	m.uv1_world_triplanar=true
	m.uv1_scale=Vector3(1.7,1.7,1.7)
	m.roughness=.98
	m.metallic_specular=.13
	m.vertex_color_use_as_albedo=vertex
	if vertex:m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

func cap_material()->StandardMaterial3D:
	# Keep the original cap opaque and CylinderMesh geometry untouched.
	return _weathered(Color("3e3a35"),false)

func _flat(vertex:bool,glow:bool=false)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color(1,1,1,.97)
	m.vertex_color_use_as_albedo=vertex
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.render_priority=2 if glow else 1
	return m

func _piece(label:String,s:SurfaceTool,mat:StandardMaterial3D)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=label
	node.mesh=s.commit()
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## Every vertex fits inside the original sampled box in local space. The
## original rotation and position are preserved, so this cannot occupy extra
## physical space. Four cut courses, tapered cap, different asymmetric chips.
func rim_stone(size:Vector3,id:int)->MeshInstance3D:
	if _stone==null:_stone=_weathered(Color.WHITE,true)
	var s:=_start()
	var rows:Array[PackedVector3Array]=[]
	for l in range(5):
		var outline:=PackedVector3Array()
		var height:float=[-.5,-.41,-.09,.29,.46][l]
		var width:float=[.74,.94,1.0,.88,.71][l]
		for i in 9:
			var a:=TAU*float(i)/9.0+_chip(id,11)*.4+(_chip(id+17,i)-.5)*.24
			var d:=.78+.22*_chip(id,i)
			var chip:float=(.028 if l<3 else .064)*(_chip(id+i,l)-.5)
			outline.append(Vector3(cos(a)*size.x*.5*width*d,clampf(height+chip,-.5,.5)*size.y,sin(a)*size.z*.5*width*d))
		rows.append(outline)
	for l in 4:
		for i in 9:
			var j:=(i+1)%9
			var col:=Color("272625").lerp(Color("504842"),_chip(id,i+l*17)*.84)
			if l==1:col=col.darkened(.28)
			if l==2 and _chip(id,i)>.84:col=col.lerp(Color("5b473d"),.37)
			_quad(s,rows[l][i],rows[l][j],rows[l+1][j],rows[l+1][i],col)
	for i in 9:
		var col:=Color("4a4741").lerp(Color("6e6053"),_chip(id,i)*.65)
		_triangle(s,Vector3((_chip(id,33)-.5)*size.x*.16,size.y*.45,(_chip(id,25)-.5)*size.z*.16),rows[4][(i+1)%9],rows[4][i],col,true)
	var n:=MeshInstance3D.new()
	n.name="WeatheredBasalt%02d"%id
	n.mesh=s.commit()
	n.material_override=_stone
	return n

## Convex clipping at the stone's neighbours, no external texture and no RNG use.
## Keep each slab entirely within the inscribed cap. Broken edges are genuinely
## authored polygons, not a regular decorative sigil painted over the floor.
static func _clip(poly:PackedVector2Array,normal:Vector2,mid:Vector2)->PackedVector2Array:
	var out:=PackedVector2Array()
	if poly.size()<3:return out
	var previous:=poly[-1]
	var last:float=(previous-mid).dot(normal)
	for current in poly:
		var dist:float=(current-mid).dot(normal)
		if (last<=0.)!=(dist<=0.):
			out.append(previous.lerp(current,last/(last-dist)))
		if dist<=0.:out.append(current)
		previous=current;last=dist
	return out

static func _xyz(v:Vector2,y:float)->Vector3:
	return Vector3(v.x,y,v.y)

static func _tint(s:SurfaceTool,v:Vector3,c:Color)->void:
	s.set_normal(Vector3.UP);s.set_color(c);s.add_vertex(v)

func _split_stone(s:SurfaceTool,ring:PackedVector2Array,sites:Array[Vector2],id:int)->void:
	var cell:=ring
	var site:Vector2=sites[id]
	for j in sites.size():
		if j==id:continue
		cell=_clip(cell,sites[j]-site,(site+sites[j])*.5)
		if cell.size()<3:return
	var center:=Vector2.ZERO
	for point in cell:center+=point
	center/=cell.size()
	var border:=PackedVector2Array()
	var contraction:=.94+.026*_chip(id,14)
	for i in cell.size():
		var a:=center.lerp(cell[i],contraction)
		var b:=center.lerp(cell[(i+1)%cell.size()],contraction)
		border.append(a)
		var length:=a.distance_to(b)
		if length>.09:
			border.append(a.lerp(b,.23+.24*_chip(id,i)).lerp(center,.025+.075*_chip(id+17,i)))
	# Every chipped point remains inside its own convex parent cell.
	var triangles:=Geometry2D.triangulate_polygon(border)
	var tone:=Color("2e2d2c").lerp(Color("615a50"),.30+.55*_chip(id,2))
	for index in triangles:
		var v:=border[index]
		# Dim ash highlights and exposed oxidised stone on the weathered edge.
		_tint(s,_xyz(v,BASE_Y),tone.lerp(Color("6e6254"),.12*_chip(id,index)))

static func _cut_points(points:PackedVector2Array,radius:float,y:float)->PackedVector3Array:
	var out:=PackedVector3Array()
	for p in points:out.append(_xyz(p*radius,y))
	return out

## Uneven chiseled grooves. One width envelope, with a different tooth at
## each joint; a wide dark cut plus a narrow eroded wall rather than a gold bar.
static func _stroke(s:SurfaceTool,points:PackedVector3Array,width:float,col:Color,seed:int)->void:
	for i in range(points.size()-1):
		var a:=points[i];var b:=points[i+1]
		var d:=b-a
		if d.length_squared()<.0000001:continue
		var side:=Vector3(-d.z,0,d.x).normalized()*width*.5
		var start:=.62+.38*_chip(seed,i)
		var finish:=.58+.42*_chip(seed,i+1)
		if i==points.size()-2:finish*=.37
		_quad(s,a-side*start,b-side*finish,b+side*finish,a+side*start,col,true)

## Real acceptance is carried by a dim banked coal-red fissure, with the
## hotter interior exactly between its uneven dark shoulders. No extra
## radius, floating particles or screen flash; one prebuilt retained surface.
static func _ember_cut(s:SurfaceTool,points:PackedVector3Array,width:float,id:int)->void:
	for i in range(points.size()-1):
		var a:=points[i];var b:=points[i+1];var d:=b-a
		if d.length_squared()<.000001:continue
		var side:=Vector3(-d.z,0,d.x).normalized()*width*.5
		var start:=.60+.40*_chip(id,i+1)
		var finish:=.60+.40*_chip(id,i+2)
		if i==points.size()-2:finish*=.29
		var edges:=[-1.,-.28,.12,.43,1.]
		var colors:=[Color("60271f"),Color("b43b24"),Color("db7541"),Color("97392a"),Color("54271f")]
		for j in 4:
			# Vertex colours integrate the hot interior into the charred edges.
			var u:float=edges[j];var v:float=edges[j+1]
			var a0:=a+side*start*u;var b0:=b+side*finish*u
			var a1:=a+side*start*v;var b1:=b+side*finish*v
			_tint(s,a0,colors[j]);_tint(s,b0,colors[j]);_tint(s,b1,colors[j+1])
			_tint(s,a0,colors[j]);_tint(s,b1,colors[j+1]);_tint(s,a1,colors[j+1])

func build(radius:float)->void:
	_radius=radius
	_run=RunState.run_number
	var plate:=_start()
	var seam:=_start()
	var glow:=_start()
	var veins:=_start()
	# Asymmetric uneven slabs atop the same opaque cap, kept inside the 12-gon.
	var border:=PackedVector2Array()
	for i in 28:
		var theta:=TAU*float(i)/28.
		border.append(Vector2(cos(theta),sin(theta))*radius*(.921+.017*_chip(i,11)))
	var sites:Array[Vector2]=[
		Vector2(-.43,-.53),Vector2(.16,-.67),Vector2(.63,-.44),
		Vector2(-.69,.06),Vector2(-.17,-.16),Vector2(.25,-.19),Vector2(.79,.12),
		Vector2(-.48,.57),Vector2(-.06,.27),Vector2(.16,.71),Vector2(.49,.43)]
	for i in sites.size():sites[i]*=radius
	for i in sites.size():_split_stone(plate,border,sites,i)
	# Hand-authored fractures, irregular forked cuts and broken ritual claw
	# inscribed deliberately off centre. No geometric gold/teal ornament.
	var cuts:Array[PackedVector2Array]=[
		PackedVector2Array([Vector2(-.83,.24),Vector2(-.64,.12),Vector2(-.51,.18),Vector2(-.36,.015),Vector2(-.20,.08),Vector2(-.095,-.08),Vector2(.10,-.04),Vector2(.24,-.25),Vector2(.40,-.18),Vector2(.56,-.39),Vector2(.76,-.44)]),
		PackedVector2Array([Vector2(-.36,.015),Vector2(-.39,-.18),Vector2(-.58,-.32),Vector2(-.70,-.47)]),
		PackedVector2Array([Vector2(.10,-.04),Vector2(.19,.13),Vector2(.36,.22),Vector2(.40,.38),Vector2(.65,.48)]),
		PackedVector2Array([Vector2(-.20,.08),Vector2(-.13,.32),Vector2(-.25,.50),Vector2(-.19,.74)]),
		PackedVector2Array([Vector2(.24,-.25),Vector2(.18,-.43),Vector2(.27,-.63),Vector2(.23,-.76)])]
	for i in cuts.size():
		var path:=cuts[i]
		var width:=.12 if i==0 else .084
		_stroke(seam,_cut_points(path,radius,INK_Y),width,Color("1e1917"),i+2)
		_stroke(glow,_cut_points(path,radius,EMBER_Y),width*.29,Color("78513d"),i+2)
		_ember_cut(veins,_cut_points(path,radius,.07089),width*.70,i+2)
	# Weathered claw-like chisel scratches cut unevenly around the heart.
	# Short indistinct older marks are singly worn, not a repeated design.
	var old:Array[PackedVector2Array]=[
		PackedVector2Array([Vector2(-.30,-.60),Vector2(-.24,-.47),Vector2(-.25,-.32),Vector2(-.18,-.27)]),
		PackedVector2Array([Vector2(-.22,-.64),Vector2(-.16,-.52),Vector2(-.14,-.38),Vector2(-.09,-.34)]),
		PackedVector2Array([Vector2(.37,.47),Vector2(.27,.53),Vector2(.23,.66)]),
		PackedVector2Array([Vector2(.45,.44),Vector2(.40,.57),Vector2(.43,.64)]),
		PackedVector2Array([Vector2(-.68,.37),Vector2(-.53,.39),Vector2(-.46,.49)]),
		PackedVector2Array([Vector2(.47,-.61),Vector2(.51,-.47),Vector2(.62,-.49)])]
	for i in old.size():
		_stroke(seam,_cut_points(old[i],radius,INK_Y),.073,Color("221c19"),31+i)
		_stroke(glow,_cut_points(old[i],radius,EMBER_Y),.023,Color("6d5f50").darkened(_chip(i,21)*.17),31+i)
	# Reuse the game's existing weathered stone; no new packed texture, image,
	# light or higher floor. The stone layer is lit by the native world.
	var weather:=_weathered(Color(1.,1.,1.,.96),true)
	weather.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	weather.render_priority=1
	_piece("FracturedBlackBasalt",plate,weather)
	_piece("CharredChiselGrooves",seam,_flat(true))
	_ember=_flat(true,true)
	_seal=_piece("OxidisedSeams",glow,_ember)
	_vein_material=_flat(true,true)
	_vein_material.render_priority=3
	_vein=_piece("AcceptedCoalFissures",veins,_vein_material)
	_sync()

## Partial, eroded metallic arc strips in the old torus' exact radial bounds.
## Actual existing transforms, fade and summon timings still own these nodes.
func arc_mesh(radius:float,index:int)->ArrayMesh:
	var s:=_start()
	for k in 3:
		var start:=TAU*float(k)/3.+float(index)*.53+_chip(index,k)*.19
		var length:=.62+.42*_chip(index+3,k+5)
		for j in 17:
			var u:=float(j)/17.
			var v:=float(j+1)/17.
			var a:=start+length*u;var b:=start+length*v
			var wa:=.010+.018*sin(PI*u)+.003*sin(u*41.+float(k))
			var wb:=.010+.018*sin(PI*v)+.003*sin(v*41.+float(k))
			for side in 5:
				var p:=TAU*float(side)/5.
				var q:=TAU*float(side+1)/5.
				var wobble_a:=sin(u*14.+float(k))*.012
				var wobble_b:=sin(v*14.+float(k))*.012
				var a0:=_v(a,radius+wobble_a+cos(p)*wa,sin(p)*wa)
				var a1:=_v(a,radius+wobble_a+cos(q)*wa,sin(q)*wa)
				var b0:=_v(b,radius+wobble_b+cos(p)*wb,sin(p)*wb)
				var b1:=_v(b,radius+wobble_b+cos(q)*wb,sin(q)*wb)
				_quad(s,a0,a1,b1,b0,Color.WHITE)
	return s.commit()

## Only the already accepted, exact transaction may call this presentation.
## Repeated signal, echoed perk, old run, fake input, etc cannot start a pulse.
func receipt(pit:Node3D,run:int,id:int,sequence:int,source:StringName)->void:
	if run!=_run or run!=RunState.run_number or not pit.is_scoring_offering() or pit._level_state!="HUNT" \
		or RunState.ledger==null or RunState.ledger.offerings!=sequence or sequence<=_last_sequence \
		or not RunState.ledger.has_offering(id) or source not in [&"manual_throw",&"spectral_leash"]:return
	_last_sequence=sequence
	_age=0.0
	started+=1
	_sync()

func advance(dt:float,pre_summon:bool)->void:
	if not pre_summon:_age=1.
	else:_age=minf(1.,_age+maxf(dt,0.)/.78)
	_sync()

func _sync()->void:
	if _ember==null:return
	# High contrast static in reduced mode, not a lingering burst; unchanged
	# silhouette and opacity. A bounded warm/cool rise and decay only at receipt.
	_response=0. if Accessibility.reduced else smoothstep(0.,.16,_age)*(1.-smoothstep(.38,1.,_age))
	var shade:=Color(.88,.81,.76,.93).lerp(Color(1.0,.88,.80,.97),.55*_response)
	if Accessibility.reduced:shade=Color(1.00,.92,.84,.96)
	_ember.albedo_color=shade
	if is_instance_valid(_vein):
		_vein.visible=_response>.008
		_vein_material.albedo_color=Color(1.,.91,.76,_response*.79)
