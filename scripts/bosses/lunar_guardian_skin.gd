extends RefCounted
## Continuous Russian Blue presentation. The original controller, rigid
## support spheres, paw marker, wave/tell and defeated actor are retained.
## Visible skin reads those legacy driver matrices; independent stance
## modifies only its display transform, never the actor or old model nodes.
const ASSET:="res://assets/models/great_one/lunar/lunar_guardian_continuous.glb"
const NAMES:=["Trunk","Head","Upper0","Upper1","Upper2","Upper3","Lower0","Lower1","Lower2","Lower3","TailRoot","TailTip"]
const EXPECTED_NATIVE_SIGNATURE:="f66b3e87a322c4068152dbcbe86194c310b6e4e6ffe0a33202cb48bc1bad9635"
# Generated from exact native rigid local points; hash mismatch uses all
# points, not a stale fitted subset. Mixed rows are always exact.
const RIGID_WITNESSES:={"Trunk":{"sha":"a6e69b7f9b93102c5e94c73962af887d3f54eeb31466cb3a07e5420dc97cd27a","indices":[93,94,102,106,110,411,420,683,686,818,851,881,905,926,1031,1037,1076,1205,1248,1250,1271,1274,1346,1348,1349,1433,1484,1490,1502,1526,1547,1553,1622,1631,1640,1661,1697,1751,1760,1775,1820,1877,1883,1910,1916,1928,1970,1998,1999,2000,2066,2150,2198,2216,2342,2369,2405,2489,2513,2519,2540,2543,2561,2579,2630,2651,2653,2654,2663,2672,2753,2768,2777,2849,2870,2876,2885,2918,2972,2981,3011,3026,3068,3101,3104,3107,3152,3212,3215,3218,3228,3230,3263,3347,3365,3367,3368,3377,3392,3474,3479,3521,3527,3638,3686,3713,3749,3788,3797,3866,3875,3881,3902,3950,4001,4058,4061,4064,4085,4151,4154,4166,4190,4214,4232,4235,4253,4259,4328,4346,4370,4379,4439,4460,4466,4547,4604,4616,4637,4736,4742,4748,4757,4874,4880,4883,4898,4979,5189,5225,5297,5381,5399,5513,5552,5696,5882,6065,6089,6218,6293,6305,6335,6452,6501,6512,6563,6632,6750,6764,6842,6929,6930,6932,7203,7204,7205,7256,7287,7289,7433,7728,7729,7808,7823,7826,7886,7919,7979,8160,8161,8162,8303,8478,8480,8567,8636,8888,8919,8920,9002,9026,9122,9176,9303,9304,9420,9421,9422,9533,9713,9803,9881,9924,9925,9926,10077,10078,10199,10460,10599,10600,10601,10964,11057,11123,11186,11381,11645,11694,11695,11696,11741,11951,12098,12101,12116,12179,12180,12181,12182,12356,12380],"margin":1e-07},"Head":{"sha":"42c3c241ecdde6d7725d8fa6b5ed3d07e528bd8f1ea2f9851225efbe494621a9","indices":[104,111,113,136,158,178,179,183,224,260,262,268,284,285,335,353,358,366,368,391,394,395,472,556,558,559,561,665,667,676,689,692,716,718,719,720,722,726,729,731,794,816,817,818,819,820,821,892,899,1094,1103,1130,1131,1135,1140,1142,1199,1202,1214,1237,1238,1240,1243,1318,1745,1753,1754,1757,1800,1814,2319,2322,2323,2434,2520,2521,2523,2538,2539,2542,2543,2545,2546,2548,6021,6051,6075,6168,6237,6288,6378,6432,6501,6582,6600,6693,6717,6735,6879,6898,6899,6900,6901,6902,6903,6911,6912,6913,6914,6915,6929,6990,7012,7014,7017],"margin":1e-07},"Upper0":{"sha":"ca1813d5fc4a3d3a5ae68457b309da221a7d63a0a76e74d46b6e8213c82a8168","indices":[7,23,51,77,146,150,156,165,177,189,207,219,246,253,254,255,267,312,324,330,332,333,354,359,369,377,378,387,393,395,435,446,459,462,468,501,522,550,552,555,562,564,573,577,579,600,611,612,618,623,626,645,657,663,669,675,678,702,714,735,738,750,759,764,765,770,771,801,825,834,837,855],"margin":1e-07},"Upper1":{"sha":"3505e8c2d39a13629adc15cf3b99f32b78830d50018581d8ad8486946a6ccbb9","indices":[6,70,73,78,102,139,143,152,158,164,176,197,203,206,209,230,239,249,251,257,269,272,290,301,302,308,320,323,365,377,383,424,425,447,448,449,455,458,471,473,477,479,488,509,512,534,536,545,647,692,698,701,713,749,755,782,785,794,827],"margin":1e-07},"Upper2":{"sha":"eb06d8a1fe6572477315ba29bb56594d18032cc7569b8892da57ac87a984f857","indices":[4,10,12,13,27,29,34,48,50,53,56,57,93,99,100,101,102,105,106,110,113,114,115,120,180,184,187,201,202,217,223,226,229,235,240,241,256,259,264,265,266,267,270,271,277,280,284,289,313,316,322,324],"margin":1e-07},"Upper3":{"sha":"987edec6c32d221a60f701913ea27c034837f46353d34d45293b2a0c705baca1","indices":[4,16,17,25,33,46,49,52,56,68,69,83,146,147,163,168,169,174,179,184,190,217,223,226,229,232,235,238,244,256,259,262,268,271,295,298,307,322,325,326,329,331,334,337],"margin":1e-07},"Lower0":{"sha":"1cdb01df46dcd37cd34c71d2164e1757b490d9ee3179cdaddc1317c6f3d71fed","indices":[4,20,39,50,51,52,55,58,100,120,155,159,162,171,181,184,187,198,199,218,219,221,232,233,241,243,324,325,326,327,328,330,333,343,370,371,372,391,396,397,398,412,413,426,440,441,453,471,502,588,589,591,593,595,596,597,599,600,627,628,629,651,654,655,686,808,809,810,813,814,815,819,820,834,835,839,840,870,878,881,883,884,885,886,887,892,893,894,895,896,900,901,905,907,909,910,922,941,946,964,970,979,980,1067,1068,1069,1089,1131,1133,1135,1136,1193,1211,1212,1218,1221,1222,1223,1224,1235,1243,1254,1257,1272,1276,1297,1317,1326,1327,1328],"margin":1e-07},"Lower1":{"sha":"c18cdf87bb70b9af9c20fd73ca78cae790488d94e49f3ccc8658bdc2e84817fa","indices":[2,12,19,32,36,54,56,58,84,87,95,127,141,142,143,144,147,149,163,164,201,210,214,218,223,224,230,231,233,252,289,291,335,336,337,350,351,352,353,354,356,358,359,368,372,444,445,449,451,453,454,455,474,475,480,481,491,501,502,509,694,695,696,791,811,812,814,821,853,856,867,869,870,875,876,884,886,891,892,894,895,897,898,899,900,902,904,905,920,921,923,926,927,928,943,946,953,954,955,957,958,959,1028,1030,1031,1038,1039,1040,1041,1042,1043,1067,1069,1104,1107,1110,1114,1118,1122,1129,1134,1135,1149,1150,1151,1188,1229,1230,1231,1232,1241,1246,1248,1268,1274,1275,1297,1316,1323,1324,1340,1341],"margin":1e-07},"Lower2":{"sha":"52c2e11e59b79fe7d4f233dafc610ac522145cd4b4bf9f4f909236fe7bae71db","indices":[20,27,34,45,57,58,66,93,102,104,105,122,150,151,153,165,167,183,236,237,246,252,263,294,295,297,300,303,316,317,318,330,336,345,347,348,360,363,365,366,368,372,417,418,419,443,451,534,559,564,565,567,581,582,586,587,589,591,592,593,600,601,602,603,615,616,617,637,638,639,640,641,642,646,649,664,665,666,711,762,763,865,867,876,877,879,880,881,882,887,889,890,916,917,918,943,990,1061,1062,1073,1074,1075,1096,1102,1118,1120,1121,1134,1165,1166],"margin":1e-07},"Lower3":{"sha":"67b310fa24c9e087a3e31dcf360ab7e9562b90be2bbc1a0ecfabb71a57051cdd","indices":[4,15,26,28,29,33,36,58,96,102,115,133,136,169,172,173,190,194,199,242,244,245,254,255,256,258,260,261,262,275,278,302,305,309,310,317,319,355,356,366,370,378,380,381,387,469,471,472,473,476,478,479,481,524,528,542,599,600,607,608,609,610,611,613,615,618,686,687,688,764,765,767,769,770,780,793,796,798,799,801,802,803,804,806,807,808,809,815,821,827,846,876,877,878,879,880,881,884,1058,1059,1060,1074,1075,1076,1097,1102,1104,1118,1120,1121,1137],"margin":1e-07},"TailRoot":{"sha":"58ca80b27b40ce2c99b9685db864d54923aae8e7aef6cb7dbd8c62408df729d6","indices":[48,90,116,134,138,223,241,244,247,250,263,264,265,268,271,280,282,283,289,292,295,304,313,325,328,337,358,376,377,378,397,400,404,405,409,418,424,439,442,454,466,478,502,505,515,516,526,529,542,543,544,564,565,581,582,583,586,592,607,610,631,658,691,700,706,715,725,726,727,730,743,744,745,754,757,760,763,775,779,781,787,811],"margin":1e-07},"TailTip":{"sha":"cbbe0dc4efab36ae3fdedd981a6fd2000c9552e9358f85adbc6fe533856d4dad","indices":[14,28,35,61,107,195,196,210,212,216,251,285,317,326,332,335,338,350,353,359,362,371,392,401,408,409,410,425,431,432,433,434,446,453,454,455,461,464,470,473,494,500,506,518,521,530,533,548,549,550,551,554,555,556,557,560,590,596,602,641,656,663,664,665,679,680,683,689,695,698,702,703,704,719,725,737,746,758,765,766,767,794,848,860,884,887,899,908,911,920,923,926,932,935,938,944,947,950,956,968,971,977,992,998,1013],"margin":1e-07}}
const Motion=preload("lunar_guardian_motion.gd")
var art:Node3D
var skeleton:Skeleton3D
var model:Node3D
var motion:RefCounted
var mapping:Array[int]=[]
var native_bones:Array[int]=[]
var phase_materials:Array[StandardMaterial3D]=[]
var flash_materials:Array[StandardMaterial3D]=[]
var rigid_points:Dictionary={}
var rigid_groups:Array=[]
var mixed_groups:Array=[]
var coarse_groups:Array=[]
var pad_local:Array[Vector3]=[]
var rest_paws:Array[Vector3]=[]
var witness_status:Array=[]
var raw_rows:=0
var signature:=""
var last_visible_floor:=0.
var last_floor_shift:=0.
var settled:=false
var last_calc_rows:=0
var last_group_count:=0

static func native_signature(scene:Node3D,sk:Skeleton3D)->String:
	if sk==null:return ""
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
	# Relative local node and bone rest/initial pose contract is independent
	# of the actor's current world translation, yaw or spawn position.
	if not scene.find_children("*","CollisionObject3D",true,false).is_empty():return ""
	for node:Node3D in scene.find_children("*","Node3D",true,false):
		# Godot adds an empty internal PhysicalBoneSimulator3D with a
		# different generated instance name each time the scene spawns.
		# It is not authored skin or physics and must have no children.
		if node is PhysicalBoneSimulator3D:
			if node.get_child_count(true)!=0:return ""
			continue
		digest.update(var_to_bytes([String(scene.get_path_to(node)),node.transform]))
	for b in sk.get_bone_count():
		digest.update(var_to_bytes([String(sk.get_bone_name(b)),sk.get_bone_parent(b),sk.get_bone_rest(b),sk.get_bone_pose(b)]))
	for mesh:MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null or mesh.skin==null or mesh.get_node_or_null(mesh.skeleton)!=sk:return ""
		var skin:=mesh.skin
		digest.update(var_to_bytes([String(scene.get_path_to(mesh)),mesh.transform,skin.get_bind_count()]))
		for b in skin.get_bind_count():
			digest.update(var_to_bytes([skin.get_bind_bone(b),String(skin.get_bind_name(b)),skin.get_bind_pose(b)]))
		for s in mesh.mesh.get_surface_count():
			var a:Array=mesh.mesh.surface_get_arrays(s)
			if a[Mesh.ARRAY_VERTEX]==null or a[Mesh.ARRAY_BONES]==null or a[Mesh.ARRAY_WEIGHTS]==null:return ""
			var mat:=mesh.get_active_material(s) as StandardMaterial3D
			if mat==null:return ""
			var textures:Array=[]
			for texture in [mat.albedo_texture,mat.normal_texture,mat.roughness_texture,mat.emission_texture]:
				textures.append(String(texture.resource_path) if texture!=null else "")
			digest.update(var_to_bytes([String(mat.resource_name),textures,mat.transparency,mat.shading_mode,mat.cull_mode,mat.albedo_color,mat.roughness,mat.metallic,mat.normal_enabled,mat.emission_enabled,mat.emission,mat.emission_energy_multiplier,mat.vertex_color_use_as_albedo,mat.vertex_color_is_srgb,a[Mesh.ARRAY_VERTEX],a[Mesh.ARRAY_NORMAL],a[Mesh.ARRAY_TANGENT],a[Mesh.ARRAY_COLOR],a[Mesh.ARRAY_TEX_UV],a[Mesh.ARRAY_BONES],a[Mesh.ARRAY_WEIGHTS],a[Mesh.ARRAY_INDEX]]))
	return digest.finish().hex_encode()

func initialize(owner:Node3D)->bool:
	model=owner
	if not ResourceLoader.exists(ASSET):return false
	var packed:=load(ASSET) as PackedScene
	if packed==null:return false
	art=packed.instantiate() as Node3D
	if art==null:return false
	model.add_child(art)
	var rigs:=art.find_children("*","Skeleton3D",true,false)
	if rigs.size()!=1:return _reject()
	skeleton=rigs[0]
	if skeleton.get_bone_count()!=NAMES.size():return _reject()
	mapping.clear();native_bones.clear()
	for name:String in NAMES:
		var b:=skeleton.find_bone(name)
		if b<0:return _reject()
		native_bones.append(b)
	for b in skeleton.get_bone_count():
		var idx:=NAMES.find(String(skeleton.get_bone_name(b)))
		if idx<0:return _reject()
		mapping.append(idx)
		if idx==0:
			if skeleton.get_bone_parent(b)>=0:return _reject()
		elif skeleton.get_bone_parent(b)!=native_bones[0] and skeleton.get_bone_parent(b)>=0:return _reject()
	signature=native_signature(art,skeleton)
	if signature!=EXPECTED_NATIVE_SIGNATURE:return _reject()
	_prepare_materials()
	# Establish one fitted native skin at construction, before presentation.
	# The same resources remain mounted through combat, defeat and release.
	if not _mount_continuous_coat():return _reject()
	if not _cache_skin():return _reject()
	motion=Motion.new()
	if not motion.initialize(model,self):return _reject()
	# Only after every validation and real native setup succeeds, hide the
	# original visible meshes. They remain intact as the original driver
	# nodes/support points; body_points and paw_tip_position still read them.
	for e:Array in model._supports:
		var proxy:MeshInstance3D=e[0]
		proxy.visible=false
	art.name="LunarContinuousNativeSkin"
	update(0.)
	return true

func _reject()->bool:
	if is_instance_valid(art):art.free()
	art=null;skeleton=null;motion=null
	return false

func _prepare_materials()->void:
	var mutable:Dictionary={}
	for mesh:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		mesh.layers=1<<11
		for surface in mesh.mesh.get_surface_count():
			var mat:=mesh.get_active_material(surface) as StandardMaterial3D
			if mat==null:continue
			var name:=String(mat.resource_name)
			var arrays:Array=mesh.mesh.surface_get_arrays(surface)
			var has_colour:bool=arrays[Mesh.ARRAY_COLOR]!=null and not (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
			var effect:=name in ["LunarDenseBlueCoat","LunarShortGuardFibres","LunarNaturalJadeIris"]
			if not has_colour and not effect:continue
			if not mutable.has(mat.get_instance_id()):
				var local:=mat.duplicate() as StandardMaterial3D
				mutable[mat.get_instance_id()]=local
				if name in ["LunarDenseBlueCoat","LunarShortGuardFibres"]:flash_materials.append(local)
				elif name=="LunarNaturalJadeIris":phase_materials.append(local)
			var owned:StandardMaterial3D=mutable[mat.get_instance_id()]
			if has_colour:
				# Actual 4.7.2 glTF importer leaves COLOR_0 disabled on
				# these StandardMaterials. GLTF authored pigment is
				# linear. Apply explicitly on owned materials so the
				# small natural silver fur mark and body pigment show.
				owned.vertex_color_use_as_albedo=true
				owned.vertex_color_is_srgb=false
			mesh.set_surface_override_material(surface,owned)

func set_phase(colour:Color)->void:
	for m in phase_materials:
		m.emission_enabled=true
		# The user chose a natural silver fur mark, not a glowing separate
		# crescent. Only the original calm iris tint follows the phase.
		m.emission=Color("#74b494").lerp(colour,.12)
		m.emission_energy_multiplier=.065

func set_flash(amount:float)->void:
	for m in flash_materials:
		m.emission_enabled=amount>0.
		if amount>0.:
			m.emission=Color("#c0d8e6");m.emission_energy_multiplier=minf(.25,amount*1.2)

func _cache_skin()->bool:
	var buckets:Dictionary={}
	for mesh:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		var skin:=mesh.skin
		if mesh.mesh==null or skin==null or mesh.get_node_or_null(mesh.skeleton)!=skeleton:return false
		var ids:Array[int]=[];var binds:Array[Transform3D]=[]
		for k in skin.get_bind_count():
			var bone:=skin.get_bind_bone(k)
			if bone<0:bone=skeleton.find_bone(skin.get_bind_name(k))
			if bone<0 or bone>=mapping.size():return false
			ids.append(mapping[bone]);binds.append(skin.get_bind_pose(k))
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
				if row.size()==1 and float(row[0][2])==1.:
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
	for bone in NAMES.size():
		var unique:=PackedVector3Array(rigid_points.get(bone,{}).keys())
		var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes([String(NAMES[bone]),unique]))
		var sha:=digest.finish().hex_encode();var w:Dictionary=RIGID_WITNESSES.get(NAMES[bone],{})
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
		witness_status.append({"bone":NAMES[bone],"sha":sha,"unique":unique.size(),"chosen":chosen.size(),"accepted":accepted})
		if bone>=6 and bone<=9:
			if unique.size()<8:return false
			var neutral:=skeleton.get_bone_global_rest(native_bones[bone])
			var y:=INF
			for q in unique:y=minf(y,(neutral*q).y)
			var sum:=Vector3.ZERO;var n:=0
			for q in unique:
				if (neutral*q).y<=y+.12:sum+=q;n+=1
			if n<3:return false
			var center:=sum/float(n);center.y=(neutral.affine_inverse()*Vector3(0.,y+.09,0.)).y
			pad_local.append(center);rest_paws.append(neutral*center)
	return pad_local.size()==4 and not rigid_groups.is_empty()

func _rigid_min(bone:int,xf:Transform3D)->float:
	var rows:Array=rigid_groups[bone];var points:PackedVector3Array=rows[0]
	var x:=float(xf.basis.x.y);var y:=float(xf.basis.y.y);var z:=float(xf.basis.z.y);var o:=float(xf.origin.y)
	var low:=INF
	for p in points:low=minf(low,x*p.x+y*p.y+z*p.z+o)
	return low-float(rows[1])*sqrt(x*x+y*y+z*z)

func pad_y(i:int,xf:Transform3D)->float:return _rigid_min(i+6,xf)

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
	for b in NAMES.size():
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

func apply(pose:Array[Transform3D],shift:float)->void:
	var trunk:=pose[0];trunk.origin.y+=shift
	skeleton.global_transform=trunk
	var relative:=pose[0].affine_inverse()
	for b in skeleton.get_bone_count():
		var local:=relative*pose[mapping[b]]
		var parent:=skeleton.get_bone_parent(b)
		if parent>=0 and mapping[parent]!=0:
			local=(relative*pose[mapping[parent]]).affine_inverse()*local
		skeleton.set_bone_pose_position(b,local.origin)
		skeleton.set_bone_pose_rotation(b,local.basis.orthonormalized().get_rotation_quaternion())
		skeleton.set_bone_pose_scale(b,local.basis.get_scale())
	skeleton.force_update_all_bone_transforms()

# The #104 bank is the same signed native positions, topology, UV, normals,
# and authored pigment; only weights are fitted around genuine limb joints.
# Mount once before the accepted visible model enters any state, NEVER on
# defeat or recovery. The same skin instance/meshes persist through release.
const RELEASE_COAT = preload("res://scripts/bosses/lunar_sternal_meshes.res")
var release_coat_active := false
func _mount_continuous_coat() -> bool:
	if RELEASE_COAT.nodes.size()!=RELEASE_COAT.meshes.size():return false
	for i in RELEASE_COAT.nodes.size():
		var node:=art.get_node_or_null(RELEASE_COAT.nodes[i]) as MeshInstance3D
		var fitted:ArrayMesh=RELEASE_COAT.meshes[i]
		if node==null or fitted==null or node.mesh.get_surface_count()!=fitted.get_surface_count():return false
		var active:Array[Material]=[]
		for surface in node.mesh.get_surface_count():
			var a:Array=node.mesh.surface_get_arrays(surface);var b:Array=fitted.surface_get_arrays(surface)
			for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
				if a[channel]!=b[channel]:return false
			active.append(node.get_active_material(surface))
		node.mesh=fitted
		for surface in active.size():node.set_surface_override_material(surface,active[surface])
	release_coat_active=true
	return true

func update(delta:float)->void:
	if not is_instance_valid(art) or not model.is_visible_in_tree():return
	var state:String=model.current_state()
	if settled and state=="defeat":return
	var pose:Array[Transform3D]=motion.step(state,delta)
	# Always evaluate the actual identical native skin, including fur and
	# mixed rows. The resting posture cannot hide a clipping body behind
	# an artificially grounded paw sample.
	var low:float=floor_world_y(pose)
	if not is_finite(low):return
	var desired:=model.global_position.y+.006*(maxf(.01,model.global_basis.get_scale().abs().y) if model._freed_visual else 1.)
	# Skinned fur/face and coat determine actual contact, including terminal
	# sternal release. The original hidden rig/markers/spheres remain
	# byte/path-identical. No vertical translation of the gameplay actor.
	var delta_y:=desired-low
	if motion.active:delta_y=maxf(0.,delta_y)
	last_floor_shift=delta_y;last_visible_floor=low+delta_y
	apply(pose,delta_y)
	settled=state=="defeat" and model._age>=Motion.RELEASE_REST_S
