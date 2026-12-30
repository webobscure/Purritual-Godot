extends RefCounted
## Presentation-only, event-driven intersection with the actual posed indexed skin.
## Offline median-split trees contain triangle numbers and conservative per-joint
## boxes, never proxies for the final hit. No per-frame vertex skinning or physics.
const TREE=preload("res://assets/models/great_one/oracle/standing/oracle_surface_tree.tres")
const LIFT:=.065
class Branch:
	var joints:PackedInt32Array
	var boxes:Array[AABB]=[]
	var left:int
	var right:int
	var triangles:PackedInt32Array
class Surface:
	var points:PackedVector3Array
	var joints:PackedInt32Array
	var weights:PackedFloat32Array
	var indices:PackedInt32Array
	var ids:PackedInt32Array
	var binds:Array[Transform3D]=[]
	var matrices:Array[Transform3D]=[]
	var nodes:Array[Branch]=[]
	var vertices:PackedVector3Array
	var touched:PackedInt32Array
	var stride:int
	func vertex(i:int,q:int)->Vector3:
		if touched[i]==q:return vertices[i]
		var p:=points[i];var hit:=Vector3.ZERO
		for k in range(i*stride,(i+1)*stride):
			if weights[k]>0.:hit+=(matrices[joints[k]]*p)*weights[k]
		vertices[i]=hit;touched[i]=q
		return hit
class Candidate:
	var source:Vector3
	var direction:Vector3
	var near:Vector3
	var end:Vector3
	var best:=INF
	var point:=Vector3.INF
	var ray:=true
var surfaces:Array[Surface]=[]
var chest:int
var generation:=0
var accepted_queries:=0
var closest_fallbacks:=0

func initialize(art:Node3D,sk:Skeleton3D,signature:String)->bool:
	var bytes:PackedByteArray=TREE.get_meta(&"_bvh")
	var raw:PackedByteArray=bytes.decompress(int(TREE.get_meta(&"_size")),FileAccess.COMPRESSION_DEFLATE)
	var decoded=JSON.parse_string(raw.get_string_from_utf8())
	if not decoded is Array or decoded.size()!=2 or decoded[0]!=signature:return false
	var meshes:=art.find_children("*","MeshInstance3D",true,false);var rows:Array=decoded[1]
	chest=sk.find_bone("Spine_02")
	if meshes.size()!=rows.size() or chest<0:return false
	for i in meshes.size():
		var m:MeshInstance3D=meshes[i];var row:Array=rows[i]
		if String(m.name)!=row[0] or m.mesh.get_surface_count()!=1 or m.skin==null:return false
		var s:=Surface.new();var a:=m.mesh.surface_get_arrays(0)
		s.points=a[Mesh.ARRAY_VERTEX];s.weights=a[Mesh.ARRAY_WEIGHTS];s.joints=a[Mesh.ARRAY_BONES];s.indices=a[Mesh.ARRAY_INDEX]
		if s.points.size()!=int(row[1]) or s.indices.size()!=3*int(row[2]):return false
		s.stride=int(s.joints.size()/s.points.size());s.touched.resize(s.points.size());s.vertices.resize(s.points.size())
		for b in m.skin.get_bind_count():
			var id:=m.skin.get_bind_bone(b)
			if id<0:id=sk.find_bone(m.skin.get_bind_name(b))
			if id<0:return false
			s.ids.append(id);s.binds.append(m.skin.get_bind_pose(b));s.matrices.append(Transform3D.IDENTITY)
		for record:Array in row[3]:
			var n:=Branch.new();n.left=int(record[1]);n.right=int(record[2]);n.triangles=PackedInt32Array(record[3]);s.nodes.append(n)
			for b:Array in record[0]:
				var lo:=Vector3(b[1],b[2],b[3]);var hi:=Vector3(b[4],b[5],b[6])
				n.joints.append(int(b[0]));n.boxes.append(AABB(lo,hi-lo))
		surfaces.append(s)
	return not surfaces.is_empty()

# The bound strong reference is held by the receipt, not by the live actor.
# Even freeing the display synchronously cannot invalidate the captured pose.
static func resolve_frozen(surface:RefCounted,rim:Transform3D,pose:Array[Transform3D])->Transform3D:
	return surface.resolve(rim,pose)

func resolve(rim:Transform3D,pose:Array[Transform3D])->Transform3D:
	if surfaces.is_empty() or chest>=pose.size():return rim
	var target:=pose[chest].origin
	var direction:=(target-rim.origin).normalized()
	if not direction.is_finite() or direction.is_zero_approx():return rim
	var hit:=Candidate.new();hit.source=target-direction*14.;hit.end=target+direction*14.;hit.direction=direction;hit.near=rim.origin
	generation+=1;accepted_queries+=1
	for s in surfaces:
		for k in s.ids.size():s.matrices[k]=pose[s.ids[k]]*s.binds[k]
		_walk(s,0,hit)
	if not hit.point.is_finite():
		# Safe exact nearest point fallback, including tangents and unusual poses.
		closest_fallbacks+=1;hit.ray=false
		for s in surfaces:_walk(s,0,hit)
	if not hit.point.is_finite():return rim
	var outward:Vector3=-direction if hit.ray else hit.near.direction_to(hit.point)*-1.
	if outward.is_zero_approx():outward=-direction
	return Transform3D(rim.basis,hit.point+outward*LIFT)

func _bounds(s:Surface,n:Branch)->AABB:
	var b:AABB=s.matrices[n.joints[0]]*n.boxes[0]
	for k in range(1,n.joints.size()):b=b.merge(s.matrices[n.joints[k]]*n.boxes[k])
	# Imported skin weights can sum to .9999084 instead of one. A convex
	# blend is bounded by the union above; scaling by the sum changes each
	# coordinate by at most .0002*max(abs(extrema)). Account for it and FP.
	return b.grow(.0002*maxf(b.position.length(),b.end.length())+.00002)

func _entry(s:Surface,n:Branch,h:Candidate)->float:
	var box:=_bounds(s,n)
	if not h.ray:return h.near.distance_squared_to(h.near.clamp(box.position,box.end))
	if box.has_point(h.source):return 0.
	var at=box.intersects_segment(h.source,h.end)
	return h.source.distance_squared_to(at) if at!=null else INF

func _walk(s:Surface,i:int,h:Candidate,entry:float=-1.)->void:
	var n:=s.nodes[i]
	if entry<0.:entry=_entry(s,n,h)
	if entry>=h.best:return
	if n.left>=0:
		# Near-first traversal quickly shortens the tested ray, particularly
		# across the folded body and densely tessellated head.
		var left:=_entry(s,s.nodes[n.left],h);var right:=_entry(s,s.nodes[n.right],h)
		if left<right:
			if left<h.best:_walk(s,n.left,h,left)
			if right<h.best:_walk(s,n.right,h,right)
		else:
			if right<h.best:_walk(s,n.right,h,right)
			if left<h.best:_walk(s,n.left,h,left)
		return
	for ti in n.triangles:
		var o:=ti*3;var a:=s.vertex(s.indices[o],generation);var b:=s.vertex(s.indices[o+1],generation);var c:=s.vertex(s.indices[o+2],generation)
		var p:Vector3
		if h.ray:
			var intersection=Geometry3D.segment_intersects_triangle(h.source,h.end,a,b,c)
			if intersection==null:continue
			p=intersection
			var d:=h.source.distance_squared_to(p)
			if d<h.best:h.best=d;h.point=p;h.end=p+h.direction*.00001
		else:
			p=_nearest(h.near,a,b,c)
			var d:=h.near.distance_squared_to(p)
			if d<h.best:h.best=d;h.point=p

static func _nearest(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->Vector3:
	var ab:=b-a;var ac:=c-a;var ap:=p-a;var d1:=ab.dot(ap);var d2:=ac.dot(ap)
	if d1<=0. and d2<=0.:return a
	var bp:=p-b;var d3:=ab.dot(bp);var d4:=ac.dot(bp)
	if d3>=0. and d4<=d3:return b
	var vc:=d1*d4-d3*d2
	if vc<=0. and d1>=0. and d3<=0. and d1>d3:return a+ab*(d1/(d1-d3))
	var cp:=p-c;var d5:=ab.dot(cp);var d6:=ac.dot(cp)
	if d6>=0. and d5<=d6:return c
	var vb:=d5*d2-d1*d6
	if vb<=0. and d2>=0. and d6<=0. and d2>d6:return a+ac*(d2/(d2-d6))
	var va:=d3*d6-d5*d4
	if va<=0. and d4>=d3 and d5>=d6 and d4-d3+d5-d6>0.:return b+(c-b)*((d4-d3)/(d4-d3+d5-d6))
	var den:=va+vb+vc
	if absf(den)<1e-20:
		var best:=a
		for pair:Array in [[a,b],[a,c],[b,c]]:
			var line:Vector3=pair[1]-pair[0];var ll:=line.length_squared()
			if ll>0.:
				var q:Vector3=pair[0]+line*clampf((p-pair[0]).dot(line)/ll,0.,1.)
				if q.distance_squared_to(p)<best.distance_squared_to(p):best=q
		return best
	return a+(ab*vb+ac*vc)/den
