extends RefCounted
## Short rise-to-standing floor support on the actual native model, never a
## collider proxy. Freeze final-pose Y rows once and incrementally prepare
## immutable vertex support while the cinematic is still playing. The same
## mesh/skin/node references survive reparent; query actual current poses.
## Independent full-skin captures audit the lower envelope after adoption.
const RenderedFloor:=preload("res://scripts/presentation/unbinding/rendered_floor.gd")
const Geometry:=preload("res://scripts/presentation/unbinding/visible_geometry.gd")
const VERTEX_BUDGET:=1024
const STEP_BUDGET_US:=1600
class MeshWork extends RefCounted:
	var mesh:MeshInstance3D
	var sk:Skeleton3D
	var ids:Array[int]=[]
	var binds:Array[Transform3D]=[]
	var limbs:Array[bool]=[]
	var basis_y:=PackedVector4Array()
	var rigid:Dictionary={}
	var coeff:=PackedVector4Array()
	var joint:=PackedInt32Array()
	var offsets:=PackedInt32Array([0])
	var stride:=0
	var surface:=0
	var cursor:=0
	var loaded:=false
	var points:=PackedVector3Array()
	var bones:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	var size:=0
var groups:Array[Dictionary]=[]
var pending:Array[MeshWork]=[]
var rows_count:=0
var prepare_us:=0
var peak_step_us:=0
var finish_us:=0
var query_us:=0
var fallback:=false
var ready:=false
var model:Node3D
var _limit_y:=0.
var surface_shift:=0.
var surface_exact_shift:=0.
var contact_radius:=1.2

## `scale` is the actual planned uniform final scale RELATIVE to this
## exact giant's terminal pose; mathematically the same 3.5cm adult world
## threshold the old eager cache used after reparenting, but no hitch.
func begin(root:Node3D,terminal_floor:float,adult_floor:float,scale:float)->void:
	var before:=Time.get_ticks_usec()
	model=root;groups.clear();pending.clear();rows_count=0;fallback=false;ready=false
	prepare_us=0;peak_step_us=0;finish_us=0;query_us=0
	_limit_y=terminal_floor+.055/maxf(.025,scale)
	# Keep a scale-relative low envelope plus ALL the existing limb/low
	# rows; a visual floor bias must not make these rows disappear.
	for m in Geometry.visible_meshes(root):
		var work:=MeshWork.new();work.mesh=m
		work.sk=m.get_node_or_null(m.skeleton) as Skeleton3D if m.skin!=null else null
		if work.sk!=null:
			for k in m.skin.get_bind_count():
				var b:=m.skin.get_bind_bone(k);if b<0:b=work.sk.find_bone(m.skin.get_bind_name(k))
				if b<0:b=0
				work.ids.append(b);work.binds.append(m.skin.get_bind_pose(k))
				var name:=String(work.sk.get_bone_name(b)).to_lower()
				work.limbs.append("paw" in name or "lower" in name or "hock" in name or "foot" in name)
			work.basis_y=_rows(work.sk,work.ids,work.binds)
		if m.mesh.get_blend_shape_count()>0:
			for bs in m.mesh.get_blend_shape_count():
				if absf(m.get_blend_shape_value(bs))>.00001:fallback=true
		pending.append(work)
	prepare_us=Time.get_ticks_usec()-before;peak_step_us=prepare_us
	ready=pending.is_empty()

func advance(max_vertices:=VERTEX_BUDGET,max_usec:=STEP_BUDGET_US)->void:
	if ready:return
	var before:=Time.get_ticks_usec();var deadline:=before+max_usec;var left:=max_vertices
	while left>0 and not pending.is_empty() and Time.get_ticks_usec()<deadline:
		var w:MeshWork=pending[0]
		if not is_instance_valid(w.mesh):pending.pop_front();continue
		if w.surface>=w.mesh.mesh.get_surface_count():
			_finish_mesh(w);pending.pop_front();continue
		if not w.loaded:
			var a:Array=w.mesh.mesh.surface_get_arrays(w.surface)
			w.points=a[Mesh.ARRAY_VERTEX];w.bones=a[Mesh.ARRAY_BONES] if a[Mesh.ARRAY_BONES]!=null else PackedInt32Array();w.weights=a[Mesh.ARRAY_WEIGHTS] if a[Mesh.ARRAY_WEIGHTS]!=null else PackedFloat32Array();w.cursor=0;w.loaded=true
			w.size=int(w.bones.size()/maxi(1,w.points.size()))
			if w.sk!=null and w.size>0 and w.stride!=0 and w.stride!=w.size:fallback=true;w.cursor=w.points.size()
			if w.sk!=null and w.size>0:w.stride=w.size
			if w.sk==null or w.size==0:
				if not w.rigid.has(-1):w.rigid[-1]={}
		if w.cursor>=w.points.size():
			w.surface+=1;w.loaded=false;continue
		var finish_at:=mini(w.points.size(),w.cursor+mini(left,128))
		var n:=finish_at-w.cursor
		for i in range(w.cursor,finish_at):
			var point:=w.points[i]
			if w.sk==null or w.size==0:
				w.rigid[-1][point]=true;continue
			var total:=0.;var y:=0.;var limb:=false;var heavy:=-1;var count:=0
			for j in w.size:
				var k2:=i*w.size+j;var ww:=w.weights[k2];var idx:=w.bones[k2]
				if ww<=.000001 or idx<0 or idx>=w.ids.size():continue
				var yy:Vector4=w.basis_y[idx];y+=(yy.x*point.x+yy.y*point.y+yy.z*point.z+yy.w)*ww;total+=ww
				if w.limbs[idx] and ww>.05:limb=true
				heavy=idx;count+=1
			if total<=.000001:continue
			if not (limb and point.y<1.10) and point.y>.35 and y/total>_limit_y:continue
			if count==1:
				if not w.rigid.has(heavy):w.rigid[heavy]={}
				w.rigid[heavy][point]=true
			else:
				# Precompute normalized sparse coefficients once. Exactly the
				# same weighted Y expression, but the live query only uses a
				# native Vector4.dot for nonzero influences (usually 2–3).
				for j in w.size:
					var k:=i*w.size+j;var mass:=w.weights[k];var idx:=w.bones[k]
					if mass<=.000001 or idx<0 or idx>=w.ids.size():continue
					w.joint.append(idx);w.coeff.append(Vector4(point.x,point.y,point.z,1.)*(mass/total))
				w.offsets.append(w.coeff.size())
		w.cursor=finish_at;left-=n
	ready=pending.is_empty()
	var elapsed:=Time.get_ticks_usec()-before;prepare_us+=elapsed;peak_step_us=maxi(peak_step_us,elapsed)

func _finish_mesh(w:MeshWork)->void:
	var rigid_rows:Array=[]
	for idx in w.rigid:
		var points:=PackedVector3Array(w.rigid[idx].keys());rigid_rows.append([idx,points]);rows_count+=points.size()
	rows_count+=w.offsets.size()-1;groups.append({"mesh":w.mesh,"sk":w.sk,"ids":w.ids,"binds":w.binds,"rigid":rigid_rows,"coeff":w.coeff,"joint":w.joint,"offsets":w.offsets})

## Only an immediate skip before any cinematic frames have elapsed may
## need to finish synchronously. A normal/quiet scene has ample frame ticks.
func finish()->void:
	if ready:return
	var before:=Time.get_ticks_usec()
	while not ready:advance(1000000,1000000000)
	finish_us=Time.get_ticks_usec()-before

static func _yrow(t:Transform3D)->Vector4:return Vector4(t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y)
static func _rows(sk:Skeleton3D,ids:Array[int],binds:Array[Transform3D])->PackedVector4Array:
	var rows:=PackedVector4Array()
	for k in ids.size():rows.append(_yrow(sk.global_transform*sk.get_bone_global_pose(ids[k])*binds[k]))
	return rows
static func _xyzrows(sk:Skeleton3D,ids:Array[int],binds:Array[Transform3D])->Array[PackedVector4Array]:
	var x:=PackedVector4Array();var y:=PackedVector4Array();var z:=PackedVector4Array()
	for k in ids.size():
		var t:=sk.global_transform*sk.get_bone_global_pose(ids[k])*binds[k]
		x.append(Vector4(t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x))
		y.append(_yrow(t))
		z.append(Vector4(t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z))
	return [x,y,z]

func minimum_y(terrain:RefCounted=null,physical_y:=0.)->float:
	var before:=Time.get_ticks_usec()
	var cells:Dictionary={}
	var exact:= -INF
	var uniform:=0.
	if terrain!=null:uniform=terrain.uniform_at(Vector2(model.global_position.x,model.global_position.z),contact_radius)
	var varying:=terrain!=null and not is_finite(uniform)
	# In the only nonuniform case sample actual low weighted world positions
	# (not the actor origin / paw marker). Keep the original cheap Y-only
	# path in the middle of the pit and on ordinary arena floor.
	var cutoff:=physical_y+(.12 if terrain==null else float(terrain.max_height)+.12)
	if fallback:
		var pts:Array[Vector3]=[Vector3.INF] if varying else []
		var y:=Geometry.bounds(model,[],false,Vector3.ZERO,[],pts).position.y
		if varying:
			for i in range(1,pts.size()):
				if pts[i].y<=y+terrain.max_height+.02:
					RenderedFloor.remember_low(cells,pts[i],RenderedFloor.LIVE_GRID)
					exact=maxf(exact,terrain.exact_contact_height(pts[i])+RenderedFloor.CLEARANCE-pts[i].y)
			surface_shift=terrain.correction(cells,y,RenderedFloor.LIVE_GRID)
			surface_exact_shift=maxf(physical_y+RenderedFloor.CLEARANCE-y,exact)
		else:
			surface_shift=maxf(physical_y,uniform)+RenderedFloor.CLEARANCE-y
			surface_exact_shift=surface_shift
		query_us=Time.get_ticks_usec()-before
		return y
	var low:=INF
	for group in groups:
		var mesh:MeshInstance3D=group.mesh
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree():continue
		var sk:Skeleton3D=group.sk
		var rows:=PackedVector4Array()
		var xs:=PackedVector4Array();var zs:=PackedVector4Array()
		if sk!=null:
			if varying:
				var xyz:=_xyzrows(sk,group.ids,group.binds)
				xs=xyz[0];rows=xyz[1];zs=xyz[2]
			else:rows=_rows(sk,group.ids,group.binds)
		for rr in group.rigid:
			var yy:Vector4=_yrow(mesh.global_transform) if int(rr[0])<0 else rows[rr[0]]
			var pp:PackedVector3Array=rr[1]
			var axis:=Vector3(yy.x,yy.y,yy.z)
			var xx:=Vector4.ZERO;var zz:=Vector4.ZERO
			if varying:
				if int(rr[0])<0:
					var t:=mesh.global_transform
					xx=Vector4(t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x)
					zz=Vector4(t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z)
				else:xx=xs[rr[0]];zz=zs[rr[0]]
			for p in pp:
				var y:=axis.dot(p)+yy.w
				low=minf(low,y)
				if varying and y<=cutoff:
					var v:=Vector4(p.x,p.y,p.z,1.)
					var point:=Vector3(xx.dot(v),y,zz.dot(v))
					RenderedFloor.remember_low(cells,point,RenderedFloor.LIVE_GRID)
					exact=maxf(exact,terrain.exact_contact_height(point)+RenderedFloor.CLEARANCE-point.y)
		var coef:PackedVector4Array=group.coeff;var bb:PackedInt32Array=group.joint;var offsets:PackedInt32Array=group.offsets
		for i in offsets.size()-1:
			var y:=0.
			for j in range(offsets[i],offsets[i+1]):y+=rows[bb[j]].dot(coef[j])
			low=minf(low,y)
			if varying and y<=cutoff:
				var x:=0.;var z:=0.
				for j in range(offsets[i],offsets[i+1]):
					x+=xs[bb[j]].dot(coef[j]);z+=zs[bb[j]].dot(coef[j])
				var point:=Vector3(x,y,z)
				RenderedFloor.remember_low(cells,point,RenderedFloor.LIVE_GRID)
				exact=maxf(exact,terrain.exact_contact_height(point)+RenderedFloor.CLEARANCE-point.y)
	if varying:
		surface_shift=maxf(physical_y+RenderedFloor.CLEARANCE-low,terrain.correction(cells,low,RenderedFloor.LIVE_GRID))
		surface_exact_shift=maxf(physical_y+RenderedFloor.CLEARANCE-low,exact)
	else:
		surface_shift=maxf(physical_y,uniform)+RenderedFloor.CLEARANCE-low
		surface_exact_shift=surface_shift
	query_us=Time.get_ticks_usec()-before
	return low
