class_name PolishWorldRoutesJourneyTree
extends "res://tests/connectivity_journey.gd"
## Seeded F5: two disjoint circuits, all four local districts on each seed.
## Actual E catch and throw and continuous movement; isolated waves, one
## existing cat placed at pickup only. Frustum checks do not prove visible pixels.

func _spoke(zone: StringName) -> PackedVector2Array:
	for road in l.paths:
		if road.zone == zone: return road.points
	return PackedVector2Array()

func _at_sign(zone: StringName) -> bool:
	await ticks(6)
	var owner: Node3D = game.get_node("World/DistrictWaymarks")
	var sign: Label3D = owner.get_node("Crossroad_%s" % zone)
	var camera := root.get_camera_3d()
	var active := 0
	for label: Label3D in owner.labels:
		if label.is_visible_in_tree(): active += 1
	var land: String = game.get_node("World").LANDMARKS[zone]
	var lm_at := Vector2(l.zone(zone).centre)
	var lm_in_frustum := camera.is_position_in_frustum(Vector3(lm_at.x,1,lm_at.y))
	if not expect(active==1 and sign.is_visible_in_tree() and camera.is_position_in_frustum(sign.global_position) and journal.discovered_junctions().has(zone),"local world sign and journal only after physically reaching "+String(zone)): return false
	var access := root.get_node("Accessibility")
	var ordinary := sign.font_size
	access.choose_large_text(true)
	await ticks(2)
	var large := sign.font_size
	var text := sign.text
	var size := sign.font.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_CENTER,-1,large)
	var half := (size+Vector2.ONE*(2*sign.outline_size))*sign.pixel_size*.5
	var center := sign.global_position+camera.global_basis.y*half.y if sign.vertical_alignment==VERTICAL_ALIGNMENT_BOTTOM else sign.global_position
	var tl := camera.unproject_position(center-camera.global_basis.x*half.x+camera.global_basis.y*half.y)
	var br := camera.unproject_position(center+camera.global_basis.x*half.x-camera.global_basis.y*half.y)
	var box := Rect2(tl,br-tl).abs()
	print("WAYMARK ",zone," / ",land," in camera: ",lm_in_frustum,"; font ",ordinary," -> ",large,"; projected sign ",box," / ",root.get_visible_rect(),"; ",text.replace("\n"," | "))
	var head := camera.unproject_position(p.global_position+Vector3.UP*1.35)
	if not expect(ordinary==owner.LABEL_FONT and large==access.type_px(ordinary) and root.get_visible_rect().encloses(box) and not box.grow(6.0).has_point(head),"large text enlarges the reachable sign without clipping or covering the cultist at the junction: "+String(zone)): return false
	access.choose_large_text(false)
	await ticks(2)
	return expect(sign.font_size==ordinary and sign.text==text,"reset restores same local sign and wording")

## The terrain pilot may change scenery, never the walkable contact plane.
## Inspect actual generated surface triangles, including triangles straddling
## the boundary, rather than relying on a declared clearance radius.
func _terrain_contract() -> bool:
	var w:Node=game.get_node("World")
	var floor_mesh:MeshInstance3D=w.get_node("Ground")
	var data:=floor_mesh.mesh.surface_get_arrays(0)
	var pos:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var index:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	var tallest:=-INF
	var flat:=true
	for i in range(0,index.size(),3):
		var inside:=false
		var deviation:=0.
		for k in 3:
			var q:=pos[index[i+k]]
			tallest=maxf(tallest,q.y)
			inside=inside or Vector2(q.x,q.z).length()<=l.world_radius
			deviation=maxf(deviation,absf(q.y+.015))
		if deviation>.00001:
			if not inside:
				# A wall can cut a triangle edge even when every vertex lies
				# outside the circle. Check that edge, not its centroid.
				for k in 3:
					var v0:=pos[index[i+k]];var v1:=pos[index[i+(k+1)%3]]
					var near:=Geometry2D.get_closest_point_to_segment(Vector2.ZERO,Vector2(v0.x,v0.z),Vector2(v1.x,v1.z))
					if near.length()<=l.world_radius:inside=true
			if inside:flat=false
	if not expect(flat and tallest>1.0,"planar playable floor and genuine banks outside the world wall"):return false
	var mat:=floor_mesh.material_override as ShaderMaterial
	if not expect(mat!=null and mat.get_shader_parameter("grain")!=null,"opaque district soil material resolves its texture"):return false
	return true

func _journey() -> void:
	if not expect(_isolated(),"isolated seeded F5 only"): return
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	root.size=Vector2i(850,480) if requested_language=="ru" else Vector2i(1280,720)
	run_state=root.get_node("RunState");language=root.get_node("Language")
	await ticks(3)
	game=await arrival(MAIN)
	if not is_instance_valid(game): return
	p=game.player;l=game.get_node("World").layout;journal=game.get_node("PilgrimMapState")
	if not _terrain_contract():return
	var guide:=game.get_node("FirstRunGuide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game): return
	game.waves.set_physics_process(false)
	for enemy in get_nodes_in_group("enemies"): enemy.queue_free()
	await ticks(4)
	root.get_node("Events").offering_made.connect(func(receipt:Dictionary):offered.append(receipt.duplicate(true)))
	if not await _carry_fixture(): return
	var original: int=carry.serial
	var seen: Array[StringName]=[]
	for index in [0,2]:
		var edge: Dictionary=l.links[index]
		var out:=_spoke(edge.from);var back:=_rev(_spoke(edge.to))
		if not await _hub_to(out[0],true): return
		if not await _walk_actual(out,true,"outbound spoke "+String(edge.from)): return
		if not await _at_sign(edge.from): return
		if not await _walk_actual(edge.points,true,"outer connector "+String(edge.from)+" -> "+String(edge.to)): return
		if not await _at_sign(edge.to): return
		seen.append(edge.from);seen.append(edge.to)
		if not await _walk_actual(back,true,"return spoke "+String(edge.to)): return
		var inward:=Vector2(p.global_position.x,p.global_position.z).normalized() * (6.5 * float(carry.definition.throw_multiplier))
		if not await _walk_actual(PackedVector2Array([inward]),true,"return to physical offering range"): return
		if not expect(p.is_carrying() and carry.serial==original and game.pit.energy==0,"same cat physically back at altar without early credit"): return
	if not expect(seen.size()==4 and journal.discovered_junctions().has_all(seen),"both circuits hit every distinct district"): return
	await ticks(8);await key(KEY_E)
	for i in 180:
		if not offered.is_empty():break
		await ticks(1)
	if not expect(offered.size()==1 and int(offered[0].id)==original and offered[0].source==&"manual_throw" and not p.is_carrying() and game.pit.energy>0,"same cat enters actual pit and earns one receipt"): return
	print("ALL ROUTES %d: %s, %.1f m, %.1f active seconds, %d checks" % [l.seed,seen,distance,float(frames)/60,checks])
	print("RESULT: ALL PASS (%d)" % l.seed);quit(0)
