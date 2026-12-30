extends RefCounted
## Exact support of the new Sphynx native imported weighted skin. All
## blend rows remain original. Fingerprinted rigid convex witnesses and
## conservative grouped intervals avoid repeated scans of impossible
## contact vertices. No changes to pose or physical authority.
const PAW_NAMES:=["Leg_FrontL_Paw","Leg_FrontR_Paw","Leg_HindL_Paw","Leg_HindR_Paw"]
const RIGID_WITNESSES:={"Hips":{"sha":"09dff21af96f2ddc84324ac62921c06647269ba84de1862ffc8211b2464f7361","indices":[0,1,2,3,4,6,7,8,9,10,11,12,13,14,15,17,19,20,21,22,25,26],"margin":1e-07},"Head":{"sha":"305d6a2786ac45a3f2df3593aa29e03e2c38133061ed77eba92ce4efe9300bb5","indices":[38,79,88,92,97,105,147,176,183,242,246,274,282,327,329,344,367,535,864,885,927,947,1047,1050,1051,1052,1155,1164,1165,1166,1168,1174,1176,1216,1219,1221,1238,1240,1242,1246,1254,1257,1274,1286,1321,1344,1349,1369,1417,1419,1422,1429,1434,1439,1445,1452,1496,1498,1499,1500,1510,1511,1532,1534,1557,1558,1585,1613,1615,1638,1639,1641,1688,1691],"margin":1e-07},"Jaw":{"sha":"80a4180eea257956f12b891d64b91e2080ab6165f133656031569af305d48201","indices":[0,2,3,4,5,6,8,9,10,11,12,13,15,16,17,18,21,22,23,24,25,26,32,35,37,38,47,49,52,53,78,96,97,98,104,116,124,129,142,151,164,177,182,189,207,208,211,221,256,257,258,259,271,282,283,284,345,347,364,366,367,368,370,371,381,384,385,386,392,406,407,409,410,413,474,475,476,477,478,480,481,482,483,488,489,490,491],"margin":1e-07},"Ear_R":{"sha":"73cda07a00bc356138593d91b39cf6973132aaadb90dafb16a677a61758baa0b","indices":[1,2,3,4,5,6,7,8,9,11,12,14,17,18,19,22,23,25,26,30,32,33,34,35,36,37,38,40,41,46,47,48,49,50,53,55,57,58,61,62,63,66,67,68,69,70,75,79,80,81,94,95,96,97,98,99,100,101,102,103,104,105,106,107],"margin":1e-07},"Eye_R":{"sha":"e81b6028e28aa95e3516f2c7a4595a941020d1cde0b18cd2bf5bf208b932b5d2","indices":[0,1,5,6,7,9,10,11,12,18,20,26,27,28,29,30,31,32,33,34,35,36,37,39,40,41,42,43,44,45,46,47,48,52,54,57,58,59,60,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,81,82,83,84,85,86,87,88,89,90,102,103,104,105,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,123,124,125,126,127,128,129,130,131,132,133,134,135,136,137,138,139,140,141,142,143,144,145,146,147,148,149,150,151,152,153,154,155,156,157,158,159,160,162,163,164,166,177,180,181,182,183,184,185,186,187,188,189,190,191,192,193,194,195,196,197,198,199,200,201,202,203,204,205,206,207,208,209,211,212,213,215,218,221,222,223,224,231,234,236,237,238,239,240,241,242,243,245,258,261,262,263,264,265,266,267,268,269,270,271,272,273,274,287,302,305,306,307,309,311,312,313,318,319,320,321,325,326,327,330,331,332,333,334,335,336,337,338,339,358,387,389,392,393,394,395,396,397,398,399,400,401,402,403,404,407,429,430,431,432,433,434,435,436,437,438,439,440,441,442,443,487,488,489,490,491,492,493,494,495,496,497,498,499,500,501,502,503,504,505,506,507,508],"margin":1e-07},"Ear_L":{"sha":"b41bde21aa09be7ddbf260284d217156a506e70a9efce27508317e98f811d948","indices":[1,3,4,5,6,7,8,10,11,12,13,14,16,17,18,20,21,22,24,25,26,27,29,30,31,32,33,34,37,39,40,41,42,44,48,51,54,55,56,58,60,63,64,65,66,67,70,73,74,75,76,77,78,83,84,85,86,87,92,93,94,95],"margin":1e-07},"Eye_L":{"sha":"219486788afbcb61e6d4660a767d9283dbca5d682c67f512458ae846c29bb758","indices":[0,1,2,3,9,10,11,12,13,16,17,20,21,22,23,24,30,31,32,33,34,35,38,39,40,41,42,43,44,45,46,47,48,49,55,56,57,58,59,60,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,81,82,83,84,85,86,87,88,89,90,96,98,99,100,101,102,103,104,105,106,107,108,114,115,116,117,118,119,120,121,122,123,124,125,126,127,128,129,130,131,133,134,135,137,138,139,142,153,156,157,158,159,160,161,162,163,164,165,166,167,168,169,170,171,172,173,174,175,176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,192,193,194,195,196,197,198,200,202,203,204,205,206,207,208,209,210,211,212,213,215,218,220,225,226,228,229,235,236,238,241,242,244,245,247,268,275,276,277,278,279,280,281,282,283,286,287,288,289,290,298,299,300,301,302,303,304,305,306,310,312,313,315,316,317,318,320,321,322,323,324,325,326,329,334,335,339,386,390,391,392,394,395,396,398,400,402,403,404,405,406,407,408,410,411,412,413,414,415,416,417,419,421,422,423,424,425,427,428,429,430,431,490,491,492,493,494,498,499,511,513,514,515,527,528,529,530,531,532,546,547,548,549],"margin":1e-07},"Leg_FrontR_Lower":{"sha":"0257e02d3fddddd2c301795baf3ceabb27f94116a6630ecddad479155fd2ce41","indices":[0,1,4,6,7,8,9,10,11,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,32,35,36,37,38,39,40,41,42,43,44,45,47,48,51,53,56,57,58,61,64,65,66,67,69,70],"margin":1e-07},"Leg_FrontR_Paw":{"sha":"4b065fd2476e9f5ab21dab499576e964558599957e6cdc426041bee0e5980718","indices":[0,17,19,28,33,41,43,44,53,54,56,60,61,62,71,74,82,101,111,112,117,131,132,141,143,148,150,151,152,165,203,204,215,224,226,230,250,251,253,256,257,258,259,260,261,262,266,270,272,285,288,289,290,294,325,329,330,334,364,368,377,379,384,392,393,394,401,403,408,409,412,413,414,448,450,451,452,455,459,460,461,462,464,465,466,467,468,469,470,472,475,505,509,512,539,541,595,598,602,603,661,663,664,684,685,686,687,704,705,707,712,715,716,717,718,719,722,723,724,725,726,727,728,729,730,766,769,771,794,795,806,808,813,834,837,848,869,871,873,874,888,891,895,896,906,913,930],"margin":1e-07},"Leg_FrontL_Lower":{"sha":"e708a818ffec8f167820e73560ff1f1722add1e20051e755c0756e4a46b41b10","indices":[0,1,2,3,4,5,6,7,8,9,10,11,13,15,16,17,20,21,22,23,24,25,27,28,29,30,31,34,35,36,39,40,41,42,43,44,45,50,51,53,56,58,59,61,63,64,65,66,67],"margin":1e-07},"Leg_FrontL_Paw":{"sha":"68441f4f32b6a6214ac12013490d8fa34a677cda4441cb9b3cd8047486001484","indices":[0,7,15,17,20,32,36,38,44,57,59,60,64,69,70,84,98,116,118,121,146,149,150,151,152,154,159,175,191,192,195,202,216,217,237,245,246,264,267,269,272,273,274,276,283,289,290,291,296,297,299,300,326,328,330,338,339,356,404,405,406,411,412,413,414,417,444,445,446,467,470,472,496,498,524,526,527,549,576,579,580,581,584,585,586,587,589,595,598,599,600,601,602,604,605,607,610,611,613,615,616,617,618,619,620,622,623,624,625,629,630,631,632,633,635,636,637,638,640,644,660,662,668,700,734,747,748,749,754,755,769,784,795,806,811,812,877,878,880,881,883,884,885,886,887,888,908,910,925,928,937,938],"margin":1e-07},"Leg_HindR_Hock":{"sha":"1a85287b894dcbca48700f1392e19360b23191fa5ef92426e0c1a8ab11338a54","indices":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,20,22,23,25,26,27,28,29,30],"margin":1e-07},"Leg_HindR_Paw":{"sha":"f8ec6e56bb15b2317b15ab913292e830c9882935722c3920701ab8aa8b5231f7","indices":[1,5,7,17,19,20,21,24,25,27,32,40,69,71,72,73,80,84,103,104,105,122,123,129,132,133,134,135,136,137,139,141,168,172,185,196,197,208,211,221,225,226,227,239,244,247,248,251,252,253,257,258,259,260,261,282,283,284,287,288,305,307,308,311,319,330,332,334,377,382,384,386,390,392,393,394,396,397,399,400,418,419,420,421,422,423,424,443,447,449,450,496,497,527,528,542,543,545,546,547,548,568,570,577,579,580,582,583,584,585,587,588,589,590,591,597,603,606,607,621,623,624,651,653,654,655,657,665,667,668,679,680,681,682,683,700,723,762,763,766,768,781,783,784,788,789,790,813,830],"margin":1e-07},"Leg_HindL_Hock":{"sha":"f0f8771d5ababc4a76f6b341811cb0bac4d96f174529ef99c90e249abc587e5c","indices":[0,1,2,3,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29],"margin":1e-07},"Leg_HindL_Paw":{"sha":"808dadbccfc861e4f84b0e5a6554043989ad583f1b380ca0eabcc15dd50d3ac5","indices":[1,7,8,9,16,19,22,23,33,35,39,45,53,71,74,75,76,81,86,89,94,95,97,98,109,110,111,112,114,120,127,142,149,150,152,160,161,167,168,170,172,173,174,175,176,177,179,186,188,205,206,208,209,222,228,229,262,263,264,267,277,278,281,283,332,333,334,336,341,372,397,406,412,441,468,469,470,472,474,482,491,510,533,535,536,538,539,540,541,542,545,552,553,554,555,557,559,561,563,564,565,566,567,568,569,571,572,573,574,575,576,581,587,588,589,590,606,617,618,619,620,621,622,623,624,625,655,657,665,669,670,690,716,755,757,759,775,777,779,782,783,784,804,807,811,826],"margin":1e-07},"Tail_05":{"sha":"96d647eeb7f8e697f788b07c5a3a48e8499eebc01f01b112249d39e4cf560055","indices":[0,1,2,3,4,5,6,7,9,10,11,12,13,15,16,19,20,21,22,23,24,25,27,28,30,31,34,35,36,37,38,39,40],"margin":1e-07}}
var art:Node3D
var skeleton:Skeleton3D
var rigid_points:Dictionary={}
var rigid_groups:Array=[]
var mixed_groups:Array=[]
var coarse_groups:Array=[]
var pad_rows:Array=[[],[],[],[]]
var pad_mixed:Array=[[],[],[],[]]
var pad_bone_groups:Array=[[],[],[],[]]
var pure_counts:Array[int]=[0,0,0,0]
var all_rows:Array=[] # Only filled for an independent explicit full audit.
var raw_rows:=0
var witness_status:Array=[]
var last_calc_rows:=0
var last_group_count:=0

func initialize(owner:Node3D,sk:Skeleton3D,retain_all_rows:bool=false)->bool:
	art=owner;skeleton=sk
	return _cache_skin(retain_all_rows)

func _paw_owner(bone:int)->int:
	var current:=bone
	while current>=0:
		var i:=PAW_NAMES.find(String(skeleton.get_bone_name(current)))
		if i>=0:return i
		current=skeleton.get_bone_parent(current)
	return -1

func _cache_skin(retain_all_rows:bool=false)->bool:
	var buckets:Dictionary={}
	var owner_ids:Array[int]=[]
	for b in skeleton.get_bone_count():owner_ids.append(_paw_owner(b))
	for mesh:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		var skin:=mesh.skin
		if mesh.mesh==null or skin==null or mesh.get_node_or_null(mesh.skeleton)!=skeleton:return false
		var ids:Array[int]=[];var binds:Array[Transform3D]=[]
		for k in skin.get_bind_count():
			var bone:=skin.get_bind_bone(k)
			if bone<0:bone=skeleton.find_bone(skin.get_bind_name(k))
			if bone<0 or bone>=skeleton.get_bone_count():return false
			ids.append(bone);binds.append(skin.get_bind_pose(k))
		for surf in mesh.mesh.get_surface_count():
			var a:Array=mesh.mesh.surface_get_arrays(surf)
			var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var joints:PackedInt32Array=a[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			if points.is_empty() or joints.size()!=weights.size() or joints.size()%points.size()!=0:return false
			var stride:int=joints.size()/points.size()
			if stride not in [4,8]:return false
			for i in points.size():
				var p:=points[i];var row:Array=[];var total:=0.
				for k in stride:
					var v:=i*stride+k;var w:=float(weights[v])
					if w==0.:continue
					var bind:=joints[v]
					if not is_finite(w) or w<0. or bind<0 or bind>=ids.size():return false
					total+=w;row.append([ids[bind],binds[bind]*p,w])
				if absf(total-1.)>.0002 or row.is_empty():return false
				raw_rows+=1
				if retain_all_rows:all_rows.append(row)
				var paw_weights:=[0.,0.,0.,0.]
				for e:Array in row:
					var paw_i:int=owner_ids[e[0]]
					if paw_i>=0:paw_weights[paw_i]+=float(e[2])
				var rigid:bool=row.size()==1 and float(row[0][2])==1.
				for paw_i in 4:
					if float(paw_weights[paw_i])<=.50:continue
					pad_rows[paw_i].append(row)
					if not rigid:pad_mixed[paw_i].append(row)
					else:pure_counts[paw_i]+=1
				if rigid:
					var bone:int=row[0][0];var local:Vector3=row[0][1]
					if not rigid_points.has(bone):rigid_points[bone]={}
					rigid_points[bone][local]=true
				else:
					# Same influencing bone set + small bind-space voxel. A
					# conservative affine interval bounds *all* rows in each
					# group, and only impossible candidates are pruned.
					row.sort_custom(func(x:Array,y:Array)->bool:return int(x[0])<int(y[0]))
					var key_ids:Array=[];var weight_bins:Array=[]
					for e in row:
						key_ids.append(int(e[0]))
						# Exact subgroup only: influences and complete rows
						# stay unmodified. Weight buckets tighten affine
						# interval while shared coarse bones still prune.
						weight_bins.append(floori(float(e[2])*4.))
					var voxel:=Vector3i(floori(p.x/.25),floori(p.y/.25),floori(p.z/.25))
					var key:=str(key_ids)+":"+str(voxel)+":"+str(weight_bins)
					if not buckets.has(key):buckets[key]=[key_ids,[],[],[]]
					var bucket:Array=buckets[key];bucket[3].append(row)
					for k in row.size():
						var e:Array=row[k];var q:Vector3=e[1];var w:=float(e[2])
						# Double precision scalar bounds of actual weighted
						# bind-space coordinates, no approximate skin weights.
						var c:Array=[q.x*w,q.y*w,q.z*w,w]
						if bucket[1].size()<=k:bucket[1].append(c.duplicate());bucket[2].append(c.duplicate())
						else:
							for a_i in 4:
								bucket[1][k][a_i]=minf(bucket[1][k][a_i],c[a_i])
								bucket[2][k][a_i]=maxf(bucket[2][k][a_i],c[a_i])
	mixed_groups=buckets.values()
	# First bound whole same-bone groups, then individual .25m tiles.
	# Each coarse interval is the union of its exact tile intervals; the
	# same conservative support proof applies, no additional approximation.
	var coarse:Dictionary={}
	for group:Array in mixed_groups:
		var key:=str(group[0])
		if not coarse.has(key):coarse[key]=[group[0],group[1].duplicate(true),group[2].duplicate(true),[]]
		var parent:Array=coarse[key];parent[3].append(group)
		for k in group[0].size():
			for axis in 4:
				parent[1][k][axis]=minf(parent[1][k][axis],float(group[1][k][axis]))
				parent[2][k][axis]=maxf(parent[2][k][axis],float(group[2][k][axis]))
	coarse_groups=coarse.values()
	for tile:Array in mixed_groups:_pack_bound(tile)
	for parent:Array in coarse_groups:_pack_bound(parent)
	for bone in skeleton.get_bone_count():
		var name:=String(skeleton.get_bone_name(bone))
		var unique:=PackedVector3Array(rigid_points.get(bone,{}).keys())
		var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes([name,unique]))
		var sha:=digest.finish().hex_encode();var w:Dictionary=RIGID_WITNESSES.get(name,{})
		var chosen:=PackedVector3Array();var margin:=0.
		var accepted:bool=not w.is_empty() and sha==w.sha
		if accepted:
			for i:int in w.indices:
				if i<0 or i>=unique.size():accepted=false;break
				chosen.append(unique[i])
			accepted=accepted and not chosen.is_empty()
			if accepted:margin=float(w.margin)
		if not accepted:chosen=unique
		rigid_groups.append([chosen,margin])
		witness_status.append({"bone":name,"sha":sha,"unique":unique.size(),"chosen":chosen.size(),"accepted":accepted})
		var owner:=owner_ids[bone]
		if owner>=0 and not unique.is_empty():pad_bone_groups[owner].append(bone)
	for i in 4:
		if pure_counts[i]<8 or pad_rows[i].size()<8:return false
	return raw_rows>0 and rigid_groups.size()==skeleton.get_bone_count()

func _rigid_min(bone:int,xf:Transform3D)->float:
	var rows:Array=rigid_groups[bone];var points:PackedVector3Array=rows[0]
	var x:=float(xf.basis.x.y);var y:=float(xf.basis.y.y);var z:=float(xf.basis.z.y);var o:=float(xf.origin.y)
	var low:=INF
	for p in points:low=minf(low,x*p.x+y*p.y+z*p.z+o)
	return low-float(rows[1])*sqrt(x*x+y*y+z*z)

func _pack_bound(group:Array)->void:
	var lows:Array[Vector4]=[];var highs:Array[Vector4]=[];var mags:Array[Vector4]=[]
	for k in group[0].size():
		var a:Array=group[1][k];var b:Array=group[2][k]
		var l:=Vector4(a[0],a[1],a[2],a[3]);var h:=Vector4(b[0],b[1],b[2],b[3])
		lows.append(l);highs.append(h)
		mags.append(Vector4(maxf(absf(l.x),absf(h.x)),maxf(absf(l.y),absf(h.y)),maxf(absf(l.z),absf(h.z)),maxf(absf(l.w),absf(h.w))))
	group.append(lows);group.append(highs);group.append(mags)

func _bound(group:Array,pos:Array[Vector4],neg:Array[Vector4],absolute:Array[Vector4])->float:
	# Typed native Vector4 dots compute the interval efficiently. Converting
	# double scalar bounds to engine real_t and up to four multiply-adds
	# introduces rounding; subtract a conservative 1e-5 relative guard
	# (~84 float32 ulps) of summed absolute magnitudes plus 1. This is
	# solely a *pruning* bound; retained actual rows still use the original
	# double-scalar evaluation, so it cannot change their support or pose.
	var low:=0.;var mag:=0.
	for k in group[0].size():
		var b:int=group[0][k]
		low+=pos[b].dot(group[4][k])+neg[b].dot(group[5][k])
		mag+=absolute[b].dot(group[6][k])
	return low-(mag+1.)*1e-5

func _mixed_min(groups:Array,coeff:Array,pos:Array[Vector4],neg:Array[Vector4],absolute:Array[Vector4],initial:float,prune:bool)->float:
	var lo:=initial
	for group:Array in groups:
		if prune and _bound(group,pos,neg,absolute)>=lo:continue
		last_group_count+=1
		for row:Array in group[3]:
			last_calc_rows+=1;var y:=0.
			for e:Array in row:
				var c:Array=coeff[e[0]];var p:Vector3=e[1]
				y+=(c[0]*p.x+c[1]*p.y+c[2]*p.z+c[3])*float(e[2])
			lo=minf(lo,y)
	return lo

func floor_world_y(pose:Array[Transform3D],prune:bool=true,coarse_prune:bool=true)->float:
	# Identical native rigid minimum and actual mixed weighted row sum;
	# only conservative candidate pruning is tighter and typed.
	var lo:=INF;var coeff:Array=[]
	var pos:Array[Vector4]=[];var neg:Array[Vector4]=[];var absolute:Array[Vector4]=[]
	for b in skeleton.get_bone_count():
		var x:Transform3D=pose[b]
		lo=minf(lo,_rigid_min(b,x))
		coeff.append([float(x.basis.x.y),float(x.basis.y.y),float(x.basis.z.y),float(x.origin.y)])
		var c:=Vector4(x.basis.x.y,x.basis.y.y,x.basis.z.y,x.origin.y)
		pos.append(Vector4(maxf(c.x,0.),maxf(c.y,0.),maxf(c.z,0.),maxf(c.w,0.)))
		neg.append(Vector4(minf(c.x,0.),minf(c.y,0.),minf(c.z,0.),minf(c.w,0.)))
		absolute.append(Vector4(absf(c.x),absf(c.y),absf(c.z),absf(c.w)))
	last_calc_rows=0;last_group_count=0
	if not prune or not coarse_prune:return _mixed_min(mixed_groups,coeff,pos,neg,absolute,lo,prune)
	for parent:Array in coarse_groups:
		if _bound(parent,pos,neg,absolute)>=lo:continue
		lo=_mixed_min(parent[3],coeff,pos,neg,absolute,lo,true)
	return lo

func capture_world_pose()->Array[Transform3D]:
	var out:Array[Transform3D]=[]
	var root:=skeleton.global_transform
	for i in skeleton.get_bone_count():out.append(root*skeleton.get_bone_global_pose(i))
	return out

func floor_y(prune:bool=true)->float:
	return floor_world_y(capture_world_pose(),prune,true)
