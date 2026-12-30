extends RefCounted
## Private victory-only articulation for legacy single-bone limbs.
## A rigid bind is split at the elbow/hock and wrist. At activation the
## three matrices are identical: no mesh swap, changed silhouette or pose pop.
static func ease(t:float)->float:
	var x := clampf(t,0.,1.)
	return x*x*x*(x*(x*6.-15.)+10.)

# All landmarks in skeleton-rest coordinates; no import scales or new art.
static func chain(sk:Skeleton3D, upper:int, knee:Vector3, ankle:Vector3)->Dictionary:
	var shoulder := sk.get_bone_global_rest(upper).origin
	var ids:Array[int]=[upper]
	var pivots := [shoulder,knee,ankle]
	for i in [1,2]:
		var parent:int=ids[-1]
		var new_index:=sk.get_bone_count()
		sk.add_bone(String(sk.get_bone_name(upper))+("_Elbow" if i==1 else "_Pad"))
		sk.set_bone_parent(new_index,parent)
		var xf:=Transform3D(Basis.IDENTITY, Vector3(pivots[i])-Vector3(pivots[i-1]))
		sk.set_bone_rest(new_index,xf)
		sk.reset_bone_pose(new_index)
		ids.append(new_index)
	return {"sk":sk,"ids":ids,"a":shoulder,"k":knee,"p":ankle}

# Accept either an originally rigid local mesh or an existing glTF skin.
# Mesh, bind resource and geometry arrays are per-instance; original source
# and every non-defeat instance remain unmodified. Keep every texture channel.
static func add_articulation(m:MeshInstance3D,sk:Skeleton3D,chains:Array,rigid:bool)->void:
	var old_mat:Array=[]
	for i in m.mesh.get_surface_count():old_mat.append(m.get_surface_override_material(i))
	var skin:Skin=Skin.new() if rigid else m.skin.duplicate()
	if rigid:skin.add_named_bind(sk.get_bone_name(0),Transform3D.IDENTITY)
	var splits:Dictionary={}
	for leg:Dictionary in chains:
		var upper:int=leg.ids[0]
		for old in skin.get_bind_count():
			if skin.get_bind_name(old)!=sk.get_bone_name(upper) and skin.get_bind_bone(old)!=upper:continue
			var children:Array[int]=[]
			for child:int in [leg.ids[1],leg.ids[2]]:
				children.append(skin.get_bind_count())
				skin.add_named_bind(sk.get_bone_name(child),sk.get_bone_global_rest(child).affine_inverse())
			splits[old]=[leg,children]
			break
	var newmesh:=ArrayMesh.new()
	for i in m.mesh.get_surface_count():
		var surf:=m.mesh.surface_get_arrays(i)
		var vs:PackedVector3Array=surf[Mesh.ARRAY_VERTEX]
		var jb:PackedInt32Array=PackedInt32Array() if rigid else surf[Mesh.ARRAY_BONES]
		var wt:PackedFloat32Array=PackedFloat32Array() if rigid else surf[Mesh.ARRAY_WEIGHTS]
		var stride:=1 if rigid else int(jb.size()/vs.size())
		var new_stride:=4 if rigid else 8
		var bi:=PackedInt32Array();var weights:=PackedFloat32Array()
		bi.resize(vs.size()*new_stride);weights.resize(vs.size()*new_stride)
		for n in vs.size():
			var cursor:=n*new_stride
			for c in stride:
				var w:=1. if rigid else wt[n*stride+c]
				if w<=0.:continue
				var j:=0 if rigid else jb[n*stride+c]
				var next:=j;var split:=0.
				if splits.has(j):
					var d:Array=splits[j];var l:Dictionary=d[0]
					var mid:=lerpf(l.p.y,l.k.y,.48)
					if vs[n].y>mid:
						next=d[1][0];split=1.-smoothstep(l.k.y-.22,l.k.y+.22,vs[n].y)
					else:
						j=d[1][0];next=d[1][1];split=1.-smoothstep(l.p.y+.01,l.p.y+.22,vs[n].y)
				if w*(1.-split)>.0000001:
					bi[cursor]=j;weights[cursor]=w*(1.-split);cursor+=1
				if w*split>.0000001:
					bi[cursor]=next;weights[cursor]=w*split;cursor+=1
		surf[Mesh.ARRAY_BONES]=bi;surf[Mesh.ARRAY_WEIGHTS]=weights
		newmesh.add_surface_from_arrays(m.mesh.surface_get_primitive_type(i),surf,[],{},Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if new_stride==8 else 0)
		newmesh.surface_set_material(i,m.mesh.surface_get_material(i))
	m.mesh=newmesh;m.skeleton=m.get_path_to(sk);m.skin=skin
	for i in old_mat.size():m.set_surface_override_material(i,old_mat[i])

# Place a flat wrist above the support plane. Use a true length-conserving
# two-link reach, solving in 3D so a deep crouch cannot send the elbow/hock
# through the ground. The fore elbow folds back, hind stifle folds forward.
static func pose(leg:Dictionary, target:Vector3, front:bool, side:float, floor_local:float, body_pitch:float, weight:float, initial:Quaternion)->void:
	var sk:Skeleton3D=leg.sk
	var a:Vector3=leg.a;var k:Vector3=leg.k;var p:Vector3=leg.p
	var v1:=k-a;var v2:=p-k
	var l1:=v1.length();var l2:=v2.length()
	var dir:=(target-a).normalized()
	var d:=clampf(target.distance_to(a),absf(l1-l2)+.0001,l1+l2-.0001)
	var end:=a+d*dir
	var centre:=a+((l1*l1-l2*l2+d*d)/(2.*d))*dir
	var radius:=sqrt(maxf(0.,l1*l1-(centre-a).length_squared()))
	var bend:=Vector3(0,0,1. if front else -1.).slide(dir).normalized()
	var up:=Vector3.UP.slide(dir)
	if radius>.001 and up.length()>.001 and centre.y+bend.y*radius<floor_local+.24:
		var ycoef:=clampf((floor_local+.24-centre.y)/(radius*up.length()),-1.,1.)
		up=up.normalized()
		var lateral:=dir.cross(up)
		if lateral.x*side<0.:lateral=-lateral
		bend=up*ycoef+lateral*sqrt(maxf(0.,1.-ycoef*ycoef))
	var elbow:=centre+radius*bend
	var q1:=Quaternion(v1.normalized(),(elbow-a).normalized())
	var q2:=Quaternion(v2.normalized(),(end-elbow).normalized())
	var absolute1:=initial.slerp(q1,weight)
	var absolute2:=initial.slerp(q2,weight)
	var foot:=initial.slerp(Quaternion(Vector3.RIGHT,-body_pitch),weight)
	sk.set_bone_pose_rotation(leg.ids[0],absolute1)
	sk.set_bone_pose_rotation(leg.ids[1],absolute1.inverse()*absolute2)
	sk.set_bone_pose_rotation(leg.ids[2],absolute2.inverse()*foot)
