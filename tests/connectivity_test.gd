extends Node
## Roadmap 030. Pure actual placement, not layout-only: mount every registered
## WorldBuilder collider in its real registry and search graph paths through
## the actual free-space geometry at player and conservative held-cat radii.
## The separate F5 journeys validate these circles against Godot's physics
## bodies and traverse real routes carrying a cat.
const Graph := preload("res://tests/connectivity_graph.gd")
const PLAYER := preload("res://scenes/entities/player.tscn")
const CAT := preload("res://scenes/entities/cat.tscn")
var checks:=0
var failures:=0
var min_nodes:=999999
var max_nodes:=0
var min_gate_gain:=INF
var coverage:Dictionary = {"forest":0,"swamp":0,"watch":0,"gate":0,"quiet":0}
var min_arena_room:=INF

func check(ok: bool,label: String) -> void:
	checks+=1;failures+=int(not ok)
	print("[%s] %s"%["PASS" if ok else "FAIL",label])

func xyz(p: Vector2)->Vector3:return Vector3(p.x,0,p.y)

func _ready()->void:call_deferred("_run")

## Feature plans expose actual feeders, approaches and paired alternatives.
## Even where one is a subset of a base road, verify its advertised endpoints
## and continuous centreline against the same physical registry.
func _feature_paths(l:WorldLayout)->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	var quiet:Dictionary=l.get("quiet_branch") if "quiet_branch" in l else {}
	for data in [l.forest_shortcut,l.swamp_crossing,l.graveyard_watch,l.ruins_gate,quiet]:
		if data.is_empty():continue
		for field in ["short","long","approach","leave","aisle","path","main","core"]:
			if data.has(field) and data[field] is PackedVector2Array and data[field].size()>1:
				out.append({"points":data[field],"door":field=="short" and data==l.ruins_gate})
	return out

func _lines_clear(l:WorldLayout,radius:float,opened:bool)->bool:
	for walkway in l.walkways():
		var pts:PackedVector2Array=walkway.points
		var gate_path:bool=walkway.get("id",&"")==&"ruins_return"
		for i in pts.size()-1:
			var a:=xyz(pts[i]);var b:=xyz(pts[i+1])
			if not World.is_inside(a,radius) or not World.is_inside(b,radius):return false
			# The one intentional movable door blocks only its own return cut.
			# Both endpoints must still be found by the closed-world search.
			if not opened and gate_path:continue
			if not World.segment_clear(a,b,radius):return false
	for row in _feature_paths(l):
		var pts:PackedVector2Array=row.points
		for i in pts.size()-1:
			var a:=xyz(pts[i]);var b:=xyz(pts[i+1])
			if not World.is_inside(a,radius) or not World.is_inside(b,radius):return false
			if not opened and row.door:continue
			if not World.segment_clear(a,b,radius):
				print("Declared feature feeder/route obstructed ",l.seed," ",pts[i]," → ",pts[i+1])
				return false
	return true

func _connected(l:WorldLayout,radius:float,opened:bool)->bool:
	var g:=Graph.new()
	g.build(l,radius)
	var parents:=g.search()
	min_nodes=mini(min_nodes,g.points.size())
	max_nodes=maxi(max_nodes,g.points.size())
	if g.points.size()<100 or g.visited!=g.points.size():
		print("Disconnected graph seed=%d radius=%.2f open=%s visited=%d/%d"%[l.seed,radius,opened,g.visited,g.points.size()])
		return false
	for road in l.walkways():
		var points:PackedVector2Array=road.points
		for at in [points[0],points[-1]]:
			if g.route(at,parents).is_empty():
				print("Unreached declared route endpoint ",road.get("id",road.get("zone","base")),": ",at)
				return false
	for row in _feature_paths(l):
		var pts:PackedVector2Array=row.points
		for at in [pts[0],pts[-1]]:
			if g.route(at,parents).is_empty():
				print("Unreached declared feature feeder endpoint ",at)
				return false
	for site in l.map_junctions():
		if g.route(site.at,parents).is_empty():
			print("Unreached mapped world site ",site)
			return false
	# Every route option is a real outward journey, including both second
	# chapter alternatives. Their destination is not a disconnected label.
	var pair:=RitualRoutePlan.options(l)
	for choice:Dictionary in pair+RitualRoutePlan.second_options(l,pair):
		var anchor:Vector3=choice.anchor
		if g.route(Vector2(anchor.x,anchor.z),parents).is_empty():return false
	if not l.ruins_gate.is_empty():
		var gate:Dictionary=l.ruins_gate
		if g.route(gate.switch_at,parents).is_empty():return false
	return true

func _door_distance(l:WorldLayout,radius:float)->float:
	var f:Dictionary=l.ruins_gate
	var g:=Graph.new()
	g.build(l,radius)
	var parents:=g.search(f.short[0])
	var p:=g.route(f.short[-1],parents)
	return INF if p.is_empty() else Graph.length(p)

func _run()->void:
	# Read actual authored shapes, not a stale duplicated radius constant.
	var p:=PLAYER.instantiate()
	var c:=CAT.instantiate()
	var player_shape:CapsuleShape3D=p.get_node("Collision").shape
	var cat_shape:CapsuleShape3D=c.get_node("Collision").shape
	var anchor:Vector3=p.get_node("ModelRoot/CarryAnchor").position
	var player_radius:=player_shape.radius
	var carry_radius:=maxf(player_radius,Vector2(anchor.x,anchor.z).length()+cat_shape.radius)
	check(is_equal_approx(player_radius,Balance.player_radius()) and is_equal_approx(cat_shape.radius,Balance.cat_radius()) and carry_radius>=player_radius,
		"actual .tscn player collision %.2fm and conservative carried envelope %.2fm (cat %.2fm, carry offset %.2fm)"%[player_radius,carry_radius,cat_shape.radius,Vector2(anchor.x,anchor.z).length()])
	p.free();c.free()
	var seeds:Array[int]=[42,83,3,6]
	for i in 60:seeds.append(i*1543)
	var seen:={}
	for seed_value in seeds:seen[seed_value]=true
	check(seen.size()==64,"64 distinct seeds, includes four physical expedition seeds")
	for seed_value in seeds:
		var l:=WorldLayout.new(seed_value,true,true)
		var scenery:=WorldBuilder.plan(l)
		World.use_layout(l)
		var arena_clear:=true
		var edge_clear:=true
		for e in scenery:
			if e.zone==&"edge":edge_clear=edge_clear and e.colliders.is_empty()
			for col:Vector3 in e.colliders:
				var room:=Vector2(col.x,col.y).length()-col.z-l.clearing_radius
				min_arena_room=minf(min_arena_room,room)
				arena_clear=arena_clear and room>=carry_radius
				World.add_obstacle(Vector3(col.x,0,col.y),col.z)
		# A final arena's accessible floor remains free of generated solids,
		# including landmarks and feature posts. The centre is the ritual's
		# own art; no procedural decoration may enter the fight footprint.
		for i in 64:
			var edge:=Vector2.from_angle(TAU*i/64)*(l.clearing_radius-carry_radius)
			arena_clear=arena_clear and World.segment_clear(Vector3.ZERO,xyz(edge),carry_radius)
		var gate:Dictionary=l.ruins_gate
		var quiet:Dictionary=l.get("quiet_branch") if "quiet_branch" in l else {}
		# A planner may safely decline an impossible optional variant. Verify
		# its metadata and routes agree; do not make generation universal just
		# to pass a connectivity test.
		var path_ids:={}
		var site_ids:={}
		for road in l.walkways():
			if road.has("id"):path_ids[road.id]=road.points
		for site in l.map_junctions():site_ids[site.get("id",site.zone)]=site.at
		var meta_ok:=true
		for desc in [
			["forest",l.forest_shortcut,[&"windfall_bank"]],
			["swamp",l.swamp_crossing,[&"swamp_dry_bank"]],
			["watch",l.graveyard_watch,[&"graveyard_watch_aisle",&"graveyard_pall_path"]],
			["gate",gate,[&"ruins_return"]],
			["quiet",quiet,[&"quiet_way"]]]:
			var data:Dictionary=desc[1]
			if not data.is_empty():coverage[desc[0]]+=1
			for id in desc[2]:
				meta_ok=meta_ok and path_ids.has(id)==(not data.is_empty())
			if data.is_empty():continue
			var physical:=[]
			match desc[0]:
				"forest","swamp":physical=[data.long]
				"watch":physical=[data.aisle,data.long]
				"gate":physical=[data.short]
				"quiet":physical=[data.path]
			for i in desc[2].size():
				var id=desc[2][i]
				meta_ok=meta_ok and path_ids.has(id) and path_ids[id]==physical[i]
			var sites:Array=data.get("junctions",[])
			if data.has("junction"):sites=[data.junction]
			for site in sites:
				meta_ok=meta_ok and site_ids.has(site.id) and site_ids[site.id].is_equal_approx(site.at)
		# Absent variants cannot have ghost waymarks.
		for desc in [[l.forest_shortcut,[&"windfall_inner",&"windfall_outer"]],
			[l.swamp_crossing,[&"swamp_lower_ford",&"swamp_upper_ford"]],
			[l.graveyard_watch,[&"crypt_watch_inner",&"crypt_watch_outer"]],
			[gate,[&"ruins_gate"]],[quiet,[&"quiet_entry",&"quiet_rejoin"]]]:
			if desc[0].is_empty():
				for id in desc[1]:meta_ok=meta_ok and not site_ids.has(id)
		var closed_ok:bool
		var open_ok:bool
		var door_note:="no postern generated"
		if gate.is_empty():
			closed_ok=_lines_clear(l,carry_radius,false) and _connected(l,player_radius,false) and _connected(l,carry_radius,false)
			open_ok=true
		else:
			var r:float=l.GATE_PLAN.RADIUS
			for at:Vector2 in gate.fixed+gate.moving:World.add_obstacle(xyz(at),r)
			var before:=World.obstacle_count()
			closed_ok=not World.segment_clear(xyz(gate.short[0]),xyz(gate.short[-1]),player_radius) and _lines_clear(l,carry_radius,false) and _connected(l,player_radius,false) and _connected(l,carry_radius,false)
			var closed_distance:=_door_distance(l,carry_radius)
			for at:Vector2 in gate.moving:World.remove_obstacle(xyz(at),r)
			open_ok=World.obstacle_count()==before-gate.moving.size() and _lines_clear(l,carry_radius,true) and _connected(l,player_radius,true) and _connected(l,carry_radius,true)
			var open_distance:=_door_distance(l,carry_radius)
			var gain:=closed_distance-open_distance
			min_gate_gain=minf(min_gate_gain,gain)
			open_ok=open_ok and is_finite(gain) and gain>=3.0
			door_note="closed alternative %.1fm / open %.1fm"%[closed_distance,open_distance]
		check(arena_clear and edge_clear and meta_ok and closed_ok and open_ok,
			"seed %d actual graph reaches every populated path/waymark at both radii, %s, arena clear"%[seed_value,door_note])
	var all_witnessed:=true
	for k in coverage:all_witnessed=all_witnessed and coverage[k]>0
	check(min_gate_gain>=3.0 and min_arena_room>=carry_radius and all_witnessed and coverage.quiet<64,
		"all sampled maps keep final arena free; graph nodes %d–%d; minimum opened saving %.1fm; feature coverage %s"%[min_nodes,max_nodes,min_gate_gain,coverage])
	for seed_value in [42,83,20261009]:
		for mode in [false,true]:
			var l:=WorldLayout.new(seed_value,mode,false)
			var quiet:Dictionary=l.get("quiet_branch") if "quiet_branch" in l else {}
			check(l.world_radius==41.0 and l.walkways().size()==4 and l.forest_shortcut.is_empty() and l.swamp_crossing.is_empty() and l.graveyard_watch.is_empty() and l.ruins_gate.is_empty() and quiet.is_empty(),"legacy 41m comparison/SLICE unchanged")
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),int(failures!=0))
