extends RefCounted
## Low-poly leather gloves for the equipped hands. Original GLB mittens become the
## wrists; they remain intact for the authored two-handed cat cradle. The rigid
## meshes are shared, generated once, and never participate in combat or physics.
const LEATHER := Color("#694b48")
const FINGERS := Color("#81605a")
const THUMB := Color("#936b5c")
const SEAM := Color("#a07c61")
const HILT := Color("#493538")
const BRASS := Color("#d0a669")
const EDGE := Color("#c4d2cc")
const SPINE := Color("#787d85")
# Staff basis: +Y points up the shaft and +Z faces the player's front.
# Wrist returns into the dark mitten at the open end of the left sleeve.
const LEFT_WRIST := Vector3(0.079, 0.036, -0.104)
# These corrections are authored in the rig's +Z-forward rest space. The grip
# moves out of the gold cuff, and the blade pitches forward rather than being
# collinear with the forearm. They are applied in the PARENT arm's local space.
const DAGGER_OFFSET := Vector3(0.014,-0.030,0.062)
const DAGGER_PITCH := -35.0
const RIGHT_MITTEN := Vector3(0.302,0.433,0.065)
static var _left: ArrayMesh
static var _right: ArrayMesh

class DaggerWrist extends SkeletonModifier3D:
	var joint := -1
	var offset := Vector3.ZERO
	var twist := Quaternion.IDENTITY
	func setup(sk: Skeleton3D) -> void:
		joint = sk.find_bone("dagger")
		if joint < 0: return
		var arm := sk.get_bone_parent(joint)
		var parent_basis := sk.get_bone_global_rest(arm).basis.orthonormalized()
		offset = parent_basis.inverse() * DAGGER_OFFSET
		twist = (parent_basis.inverse() * Basis(Vector3.RIGHT, deg_to_rad(DAGGER_PITCH)) * parent_basis).get_rotation_quaternion()
	func _process_modification() -> void:
		var sk := get_skeleton()
		if joint < 0 or sk == null: return
		# SkeletonModifier3D applies this to the current frame only. The authored
		# carry scale, all nine clips, every arm and the cat anchor are untouched.
		sk.set_bone_pose_position(joint, sk.get_bone_pose_position(joint) + offset)
		sk.set_bone_pose_rotation(joint, (twist * sk.get_bone_pose_rotation(joint)).normalized())

static func left() -> MeshInstance3D:
	if _left == null:
		_left = _build(LEFT_WRIST, 0.027, false)
	return _instance("StaffHand", _left)

static func attach_right(view: Node3D, sk: Skeleton3D) -> MeshInstance3D:
	var i := sk.find_bone("dagger")
	if i < 0: return null
	var modifier := DaggerWrist.new()
	modifier.name = "DaggerWrist"
	modifier.setup(sk)
	sk.add_child(modifier)
	var rest := sk.get_bone_global_rest(i)
	var corrected := Basis(Vector3.RIGHT, deg_to_rad(DAGGER_PITCH)) * rest.basis.orthonormalized()
	var axis := corrected.y
	var across := Vector3.RIGHT.slide(axis).normalized()
	var frame := Basis(across, axis, across.cross(axis))
	var wrist := frame.inverse() * (RIGHT_MITTEN - rest.origin - DAGGER_OFFSET)
	if _right == null:
		_right = _build(wrist, 0.017, true)
	var socket := BoneAttachment3D.new()
	socket.name = "DaggerSocket"
	view.add_child(socket)
	socket.use_external_skeleton = true
	socket.external_skeleton = socket.get_path_to(sk)
	socket.bone_name = "dagger"
	var hand := _instance("DaggerHand", _right)
	socket.add_child(hand)
	hand.basis = corrected.inverse() * frame
	return hand

static func _instance(label: String, geometry: ArrayMesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = label
	m.mesh = geometry
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

# Clockwise faces for Godot, with explicit outward normals (no two-sided or
# transparent material to hide winding bugs). Linear vertex colours share one
# leather draw surface rather than allocating materials for individual fingers.
static func _tri(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3,outside: Vector3,colour: Color) -> void:
	var n := (b-a).cross(c-a).normalized()
	if n.is_zero_approx(): return
	if n.dot(outside) < 0.0:
		var swap := b; b = c; c = swap; n = -n
	st.set_color(colour.srgb_to_linear())
	st.set_normal(n)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)

static func _loft(st: SurfaceTool, path: PackedVector3Array, widths: PackedFloat32Array,
		heights: PackedFloat32Array, hint: Vector3, colour: Color, sides: int = 6) -> void:
	var rings: Array[PackedVector3Array] = []
	for i in path.size():
		var axis := (path[mini(i+1,path.size()-1)] - path[maxi(i-1,0)]).normalized()
		var v := hint.slide(axis).normalized()
		var u := axis.cross(v).normalized()
		var ring := PackedVector3Array()
		for j in sides:
			var a := TAU*float(j)/float(sides)
			ring.append(path[i] + u*cos(a)*widths[i] + v*sin(a)*heights[i])
		rings.append(ring)
	for i in path.size()-1:
		for j in sides:
			var k := (j+1)%sides
			var n := (rings[i][j]+rings[i][k])*0.5-path[i]
			_tri(st,rings[i][j],rings[i][k],rings[i+1][k],n,colour)
			_tri(st,rings[i][j],rings[i+1][k],rings[i+1][j],n,colour)
	for j in sides:
		var k := (j+1)%sides
		_tri(st,rings[0][j],rings[0][k],path[0],path[0]-path[1],colour)
		_tri(st,rings[-1][j],rings[-1][k],path[-1],path[-1]-path[-2],colour)

static func _finger(st: SurfaceTool, radial: Vector3, tangent: Vector3, radius: float,
		y: float, slope: float, angles: Array, widths: PackedFloat32Array, colour: Color) -> void:
	var path := PackedVector3Array()
	for i in angles.size():
		var a := deg_to_rad(float(angles[i]))
		path.append((radial*cos(a)+tangent*sin(a))*radius + Vector3.UP*(y+slope*float(i)/(angles.size()-1)))
	_loft(st,path,widths,widths,Vector3.UP,colour,6)

static func _material(metal: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.48 if metal else 0.86
	mat.metallic = 0.26 if metal else 0.0
	return mat

static func _build(wrist: Vector3, radius: float, knife: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(_material(false))
	var normal := wrist.slide(Vector3.UP).normalized()
	var across := normal.cross(Vector3.UP) * (-1.0 if knife else 1.0)
	var palm := normal*(radius+0.009)
	# Tapered wrist into a broad palm, under-wrapped fingers on one side and
	# an opposing thumb crossing diagonally on the other (not a torus/fist).
	_loft(st,[wrist,wrist.lerp(palm,0.52),palm],[0.021,0.031,0.033],[0.022,0.030,0.040],Vector3.UP,LEATHER,8)
	_loft(st,[wrist.lerp(palm,0.28),wrist.lerp(palm,0.36)],[0.028,0.030],[0.028,0.029],Vector3.UP,SEAM,8)
	# Four staggered fingers, an opposing thumb, and a tapered little finger:
	# knuckles wrap the existing handle without moving either weapon socket.
	for i in 4:
		var gauge := [0.0112,0.0118,0.0105,0.0086]
		var g: float = gauge[i]
		var widths := PackedFloat32Array([g,g*1.14,g*.96,g*.79])
		_finger(st,normal,across,radius+0.006,0.023-i*0.0178,-0.004,[22,71,122,168-i*7],widths,FINGERS)
	_finger(st,normal,across,radius+0.009,0.034,-0.024,[-8,-53,-98,-142],[0.015,0.016,0.014,0.010],THUMB)
	st.commit(mesh)
	if knife:
		st.clear(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_material(_material(true))
		# The original gold dagger is still skinned to this same joint. A short
		# leather-bound grip, hooked guard and two distinct faces widen its
		# silhouette. No tube down the edge; the point is an actual point.
		_loft(st,[Vector3.DOWN*0.078,Vector3.DOWN*0.056,Vector3.UP*0.049],[0.014,0.019,0.017],[0.012,0.016,0.016],Vector3.BACK,HILT)
		_loft(st,[Vector3.DOWN*0.084,Vector3.DOWN*0.070],[0.013,0.021],[0.012,0.020],Vector3.BACK,BRASS)
		_loft(st,[Vector3(-0.056,0.056,0),Vector3(-0.032,0.030,0.003),Vector3(0,0.031,0.003),Vector3(0.032,0.031,0.003),Vector3(0.055,0.051,0.003)],
			[0.004,0.010,0.013,0.010,0.004],[0.005,0.011,0.019,0.011,0.005],Vector3.BACK,BRASS)
		var heel := Vector3(0,0.031,0)
		var point := Vector3(0.010,0.241,0)
		var left := Vector3(-0.029,0.064,0); var right_edge := Vector3(0.029,0.064,0)
		for s in [-1.0,1.0]:
			var ridge := Vector3(0,0.069,0.024*s)
			_tri(st,heel,left,ridge,Vector3.BACK*s,SPINE); _tri(st,heel,ridge,right_edge,Vector3.BACK*s,EDGE)
			_tri(st,left,point,ridge,Vector3.BACK*s,SPINE); _tri(st,ridge,point,right_edge,Vector3.BACK*s,EDGE)
		st.commit(mesh)
	return mesh
