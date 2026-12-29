class_name StaticDecorBatchJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real configured F5 Arena batches. Independently rebuild original authoring
## functions off-tree from the same deterministic clearing stream, without
## _ready/compaction or adding a second gameplay arena. Compare every exact
## represented mesh/material/local transform/flags, not just draw counts.
## Headless verifies CPU submissions/culling bounds, not GPU draw calls.
var Batch:Script
var seed:int
var total_before:=0
var total_after:=0
var submitted:=0
var batch_objects:=0
var max_batch:=0

func _same(a:Dictionary,b:Dictionary)->bool:
	return a.mesh==b.mesh and a.material==b.material and a.transform==b.transform and a.shadow==b.shadow and a.layers==b.layers and a.gi==b.gi and a.micro==b.micro and a.keep==b.keep

func _equal_records(before:Array,after:Array)->bool:
	if before.size()!=after.size():return false
	var left:=after.duplicate()
	for a in before:
		var found:=-1
		for i in left.size():
			if _same(a,left[i]):found=i;break
		if found<0:
			print("BATCH MISSING exact record ",a.transform," mesh=",a.mesh," material=",a.material)
			return false
		left.remove_at(found)
	return left.is_empty()

func _floor(records:Array,at:Vector3)->float:
	var top:=0.0
	for r in records:
		if not r.mesh is CylinderMesh:continue
		var c: CylinderMesh=r.mesh
		if absf(c.top_radius-c.bottom_radius)>.00001:continue
		var origin:Vector3=r.transform.origin
		if Vector2(origin.x-at.x,origin.z-at.z).length() < c.top_radius+.10:
			top=maxf(top,origin.y+c.height*.5)
	return top

## Check actual cap geometry after batching, independently of the layer allocator.
## Circumcircles conservatively include every possible polygon overlap.
func _ground_layers(records:Array) -> bool:
	var caps:Array[Vector4]=[]
	var inner:=0
	var rim:=0
	var valid:=true
	for record in records:
		var mesh:=record.mesh as CylinderMesh
		if mesh==null:continue
		if is_equal_approx(mesh.height,0.06):
			inner+=1
		elif is_equal_approx(mesh.height,0.05):
			rim+=1
		else:continue
		var p:Vector3=record.transform.origin
		var top:=p.y+mesh.height*0.5
		valid=valid and top>=0.0049 and top<=0.02901
		caps.append(Vector4(p.x,p.z,mesh.top_radius,top))
	var overlaps:=0
	var conflicts:=0
	var min_gap:=INF
	for i in caps.size():
		var a:=caps[i]
		for j in range(i):
			var b:=caps[j]
			if Vector2(a.x-b.x,a.y-b.y).length_squared()>=pow(a.z+b.z,2):continue
			overlaps+=1
			var gap:=absf(a.w-b.w)
			min_gap=minf(min_gap,gap)
			if gap<0.0008:conflicts+=1
	print("CAPS count=",caps.size()," overlaps=",overlaps," conflicts=",conflicts," min_gap_m=",min_gap)
	return expect(inner==30 and rim==64 and overlaps>=64 and valid and conflicts==0,
		"94 decorative cap footprints retained, intersecting caps depth-separated within the floor/path-stone/telegraph envelope")

func _check_root(actual:Node3D,before:Node3D)->bool:
	var want:Array=Batch.records(before,false)
	var got:Array=Batch.records(actual,false)
	var singles:int=actual.find_children("*","MeshInstance3D",true,false).size()
	var batches:Array=actual.find_children("*","MultiMeshInstance3D",true,false)
	var count:=0
	var ok:=_equal_records(want,got)
	for node:MultiMeshInstance3D in batches:
		if not node.has_meta(Batch.TRANSFORMS):ok=false;continue
		var entries:Array=node.get_meta(Batch.TRANSFORMS)
		var box:=AABB()
		var chunk:=Vector2i.ZERO
		for i in entries.size():
			var t:Transform3D=entries[i]
			var in_chunk:=Vector2i(floori(t.origin.x/Batch.CHUNK),floori(t.origin.z/Batch.CHUNK))
			if i==0:chunk=in_chunk
			ok=ok and in_chunk==chunk
			var ab:AABB=t*node.multimesh.mesh.get_aabb()
			box=ab if i==0 else box.merge(ab)
		ok=ok and entries.size()>1 and entries.size()==node.multimesh.instance_count and node.multimesh.custom_aabb.is_equal_approx(box) and node.transform==Transform3D.IDENTITY
		count+=entries.size()
		max_batch=maxi(max_batch,entries.size())
	total_before+=want.size();total_after+=singles+batches.size()
	submitted+=count;batch_objects+=batches.size()
	print("BATCH ROOT ",actual.name," before primitives=",want.size()," after render nodes=",singles+batches.size()," batches=",batches.size()," represented=",got.size()," grouped instances=",count," exact=",ok)
	return expect(ok and singles+count==want.size(),"exact original records and bounded actual batch culling geometry for "+String(actual.name))

func _journey()->void:
	if not expect(_isolated(),"actual isolated F5 static decor"):return
	Batch=load("res://scripts/presentation/static_decor_batch.gd")
	root.size=Vector2i(850,480);await ticks(4)
	var game:=await arrival(MAIN)
	if game==null:return
	run_state=root.get_node("RunState");language=root.get_node("Language");seed=run_state.run_seed
	requested_language="en" if seed==42 else "ru"
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false;game.enemy_spawner.clear()
	var w:=root.get_node("World")
	var arena:Node3D=game.get_node("Arena")
	var collision_count:int=w.obstacle_count()
	var streams:Dictionary={}
	for tag in [run_state.STREAM_CATS_SPAWN,run_state.STREAM_UPGRADES,run_state.STREAM_BLESSINGS,run_state.STREAM_SACRIFICE_EFFECTS]:streams[tag]=run_state.rng(tag).state
	var original:Node3D=arena.get_script().new()
	original.arena_radius=arena.arena_radius
	original._rng=w.layout.rng_for("clearing")
	original._build_ground()
	original._no_shadows(original.get_node("Ground"))
	original._build_trees()
	original._build_stones_and_ruins()
	original._build_small_props()
	if not expect(original._rng.state==arena._rng.state and w.obstacle_count()==collision_count and streams.keys().all(func(k):return streams[k]==run_state.rng(k).state),"same clearing RNG checksum, exact world obstacle count and untouched live run streams during independent reconstruction"):return
	for name in ["Ground","Trees","Props"]:
		if not _check_root(arena.get_node(name),original.get_node(name)):return
	if not expect(total_before-total_after>=48 and submitted>=64 and batch_objects>=4,"real repeated static primitives grouped; actual render node reduction at least 48; no deleted scenery"):return
	var old_ground:Array=Batch.records(original.get_node("Ground"),false)
	var new_ground:Array=Batch.records(arena.get_node("Ground"))
	if not _ground_layers(new_ground):return
	# Old visual support code sees identical cylinders, radii, heights;
	# preserve the actual real Feral observer rather than merely the counts.
	var reg:Script=load("res://scripts/enemy/enemy_registry.gd")
	var at:=Vector3.INF
	for v in [Vector3(7,0,1),Vector3(-7,0,1),Vector3(1,0,7),Vector3(1,0,-7)]:
		if w.is_free(v,.8):at=v;break
	if not expect(at.is_finite(),"known actual clear location for real Feral support witness"):return
	var e:Node3D=game.enemy_spawner.spawn(reg.get_enemy(&"shadow_creature"),at)
	await ticks(3)
	var view:Node=e._view
	var floor_ok:=true
	var raised:=0
	for i in 64:
		var a:=TAU*i/64.0
		var spot:=Vector3(cos(a)*(arena.arena_radius-1.1),0,sin(a)*(arena.arena_radius-1.1))
		var expected:=_floor(old_ground,spot)
		var actual:=_floor(new_ground,spot)
		var observed:float=view._support_floor_at(spot)
		floor_ok=floor_ok and is_equal_approx(expected,actual) and is_equal_approx(expected,observed)
		if expected>.02:raised+=1
	if not expect(floor_ok and raised==64,"all 64 real boundary floor patches retain identical actual Feral support function and visible geometry"):return
	# Existing debug view property toggle scopes same parent, including batch
	# objects, never hides the boundary floor. Test existing display seam.
	var view_modes:=root.get_node("ViewModes")
	view_modes.props=false;view_modes.props_changed.emit(false);await ticks(3)
	var props_ok:bool=not arena.get_node("Props").is_visible_in_tree() and not arena.get_node("Trees").is_visible_in_tree() and arena.get_node("Ground").is_visible_in_tree()
	for n in arena.get_node("Ground").find_children("*","MultiMeshInstance3D",true,false):props_ok=props_ok and n.is_visible_in_tree()
	for n in arena.get_node("Props").find_children("*","MultiMeshInstance3D",true,false):props_ok=props_ok and not n.is_visible_in_tree()
	view_modes.props=true;view_modes.props_changed.emit(true);await ticks(3)
	if not expect(props_ok and arena.get_node("Props").is_visible_in_tree() and arena.get_node("Trees").is_visible_in_tree() and w.obstacle_count()==collision_count,"existing prop visibility reversible, floor/boundary never hidden, physical obstacle count unchanged"):return
	original.free()
	print("BATCH F5 seed=",seed," locale=",requested_language," original=",total_before," render_nodes=",total_after," saved=",total_before-total_after," batch_objects=",batch_objects," represented_instances=",submitted," max_chunk=",max_batch)
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit()
