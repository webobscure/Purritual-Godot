class_name WayfindingShapesJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real configured F5, production camera, choices and spawn clock. A single
## Tiny Demon is placed near the chosen cat as a late-wave fixture; its AI must
## actually claim the cat before we can observe the warning. No text and no
## hue is used in the mask comparisons. These are geometry tests, not screenshots.
const Glyph := preload("res://scripts/presentation/wayfinding_glyphs.gd")


func _journey() -> void:
	if not expect(_isolated(), "isolated F5 profile"): return
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	root.size = Vector2i(1280,720) if requested_language == "ru" else Vector2i(800,600)
	await ticks(3)
	var main := await arrival(MAIN)
	if not is_instance_valid(main): return
	var guide: Node = get_first_node_in_group("first_run_guide")
	var lang := root.get_node("Language")
	if not expect(guide.is_open(), "real first-run book shown"): return
	if lang.current != requested_language:
		if not await click(guide._language): return
	if not await click(guide._skip): return
	if not await hunt(main): return
	var routes: Node = main.get_node("World/ForkedOmens")
	var compass: Control = main.get_node("HUD/PitCompass")
	var altar: Node2D = compass.get_node("AltarPin")
	if not expect(not compass.visible and routes.selection == -1 and not routes._target_mark.is_visible_in_tree(), "no home/target marker or preselected route at the altar"): return
	var p: Node3D = main.player
	# Walk and release, rather than calling _commit or assigning selection.
	var chosen := 0
	var g: Dictionary = routes._gates[chosen]
	var unlit: Dictionary = routes._gates[1-chosen]
	var previous: Mesh = g.glyph.mesh
	var other: Mesh = unlit.glyph.mesh
	var option: Dictionary = routes.options[chosen]
	if not expect(await walk_to(p, option.gate, .5), "walked to the actual seal"): return
	await ticks(45)
	if not expect(routes.selection == chosen and g.glyph.mesh != previous and unlit.glyph.mesh == other and
			g.glyph.mesh == Glyph.mesh_for(Glyph.SEAL, false), "only the committed tablet receives the split-tail seal"): return
	var gate: MeshInstance3D = g.glyph
	var gate_rect := _mesh_rect(gate, false)
	if not expect(gate_rect.size.x >= 18 and gate_rect.size.y >= 12 and Rect2(Vector2.ZERO, Vector2(root.size)).encloses(gate_rect), "physical chosen seal bounds %s px" % gate_rect.size): return
	var path: PackedVector2Array = option.path
	var mid := Vector3(path[1].x, 0, path[1].y)
	if not expect(await walk_to(p, mid, 1.2), "walked down the chosen trail"): return
	var cat: Node3D
	for i in 450:
		if is_instance_valid(routes.target_cat) and routes._target_mark.is_visible_in_tree():
			cat = routes.target_cat
			break
		await ticks(1)
	if not expect(is_instance_valid(cat), "ordinary clock spawned and marked the chosen quarry"): return
	var badge: MeshInstance3D = routes._target_mark.get_node("OmenSeal")
	if not expect(badge.mesh == Glyph.mesh_for(Glyph.SEAL, true) and badge.is_visible_in_tree() and lang.current == requested_language, "no font required: the marked cat carries its tablet's pictogram in " + requested_language): return
	# Approach the actual cat rather than showing the compass or setting a threat mark.
	for i in 600:
		var diff := cat.global_position - p.global_position
		if diff.length() < 7 and p.global_position.length() > 18:
			break
		movement(diff)
		await ticks(1)
	_stop_moving()
	await ticks(18)
	if not expect(cat.global_position.distance_to(p.global_position) < 14 and compass.strength() > .8 and altar.is_visible_in_tree(), "upright altar pin fades in out in the field"): return
	var cam := root.get_camera_3d()
	var actual := (cam.unproject_position(main.pit.global_position) - cam.unproject_position(p.global_position)).normalized()
	if not expect(compass._dir.dot(actual) > .995 and absf(altar.global_rotation) < .001, "shrine remains upright while nib points to the projected pit"): return
	var demon: Node3D = load("res://scenes/entities/enemy.tscn").instantiate()
	var registry: Script = load("res://scripts/enemy/enemy_registry.gd")
	demon.definition = registry.get_enemy(&"tiny_demon")
	main.add_child(demon)
	demon.global_position = cat.global_position + Vector3.RIGHT * 2.45
	var threats := get_first_node_in_group("cat_threats")
	var warning: MeshInstance3D
	for i in 300:
		threats = get_first_node_in_group("cat_threats")
		if is_instance_valid(threats) and threats._marks.has(cat.get_instance_id()) and threats.claimant_of(cat) == demon:
			warning = threats._marks[cat.get_instance_id()]
			break
		await ticks(1)
	if not expect(is_instance_valid(warning) and warning.is_visible_in_tree() and warning.mesh in [Glyph.mesh_for(Glyph.THREAT, true), Glyph.mesh_for(Glyph.THREAT, true, true)],
			"Tiny Demon's actual near/grab claim displays a two-tone, font-free threat triangle"): return
	var warn_rect := _mesh_rect(warning, true)
	var seal_rect := _mesh_rect(badge, true)
	var label_rect := _label_rect(routes._target_mark)
	var shape: Polygon2D = altar.get_child(0)
	var pts := PackedVector2Array()
	for point in shape.polygon:
		pts.append(root.get_final_transform() * (shape.global_transform * point))
	var home_rect := _rect(pts)
	print("Projected ", root.size, " px: threat ", warn_rect, " seal ", seal_rect, " localized label ", label_rect, " home ", home_rect)
	var screen := Rect2(Vector2.ZERO, Vector2(root.size))
	if not expect(badge.is_visible_in_tree() and not warn_rect.intersects(seal_rect) and screen.encloses(warn_rect) and screen.encloses(seal_rect)
			and warn_rect.size.x >= 15 and seal_rect.size.x >= 12 and home_rect.size.x >= 14 and screen.encloses(home_rect), "two signs on one cat do not cover one another; all three retained shapes fit"): return
	if not expect(label_rect.has_area() and not label_rect.intersects(warn_rect) and not label_rect.intersects(seal_rect),
			"the real localized font bounds stay clear of both signs"): return
	var mask_threat := _mesh_mask(warning.mesh, false)
	var mask_seal := _mesh_mask(badge.mesh, false)
	var mask_ground := _mesh_mask(gate.mesh, true)
	var home_poly: PackedVector2Array = shape.polygon.duplicate()
	for i in home_poly.size():
		home_poly[i] /= compass.SIZE
	var mask_home := _mask([home_poly])
	var tw := _overlap(mask_threat, mask_home)
	var ts := _overlap(mask_threat, mask_seal)
	var hs := _overlap(mask_home, mask_seal)
	print("Uniform one-bit silhouette intersection/union: ", [tw, ts, hs])
	if not expect(mask_ground == mask_seal and not mask_seal.is_empty(), "actual flat and billboard versions stamp identical silhouettes"): return
	if not expect(maxf(tw,maxf(ts,hs)) < .80 and mini(mask_home.size(),mini(mask_threat.size(),mask_seal.size())) > 110, "all silhouettes stay distinct at 24×24 after erasing all colours, shading and text"): return
	var col: PackedColorArray = warning.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	if not expect(col[0].get_luminance() < .18 and Array(col).any(func(c: Color): return c.get_luminance() > .75)
			and shape.color.get_luminance() < .18 and (altar.get_child(1) as Polygon2D).color.get_luminance() > .75, "dark rims and light inlays give marks two luminances over grass or light stone"): return
	# Remove the actual threat, not its glyph; the tracking mark remains.
	demon.queue_free()
	await ticks(3)
	if not expect(not threats._marks.has(cat.get_instance_id()) and badge.is_visible_in_tree(), "threat removal removes only the warning, not the chosen-cat seal"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks, requested_language])
	quit(0)

func _rect(pts: PackedVector2Array) -> Rect2:
	var result := Rect2(pts[0], Vector2.ZERO)
	for p in pts: result = result.expand(p)
	return result

func _label_rect(label: Label3D) -> Rect2:
	var cam := root.get_camera_3d()
	# get_aabb() is a bounding sphere expanded in all axes for billboard
	# culling, not a rectangle of drawn text. Use the engine's actual quad.
	var quad := label.generate_triangle_mesh()
	var pts := PackedVector2Array()
	var faces := quad.get_faces()
	var pad := label.pixel_size * label.outline_size
	for v in faces:
		for dx: float in [-pad, pad]:
			for dy: float in [-pad, pad]:
				var at := label.global_position + cam.global_basis.x*(v.x+dx) + cam.global_basis.y*(v.y+dy)
				pts.append(root.get_final_transform() * cam.unproject_position(at))
	return _rect(pts)

func _mesh_rect(node: MeshInstance3D, upright: bool) -> Rect2:
	var cam := root.get_camera_3d()
	var pts := PackedVector2Array()
	var vs: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in vs:
		var at := node.global_transform * v
		if upright:
			at = node.global_position + cam.global_basis.x*v.x*node.scale.x + cam.global_basis.y*v.y*node.scale.y + cam.global_basis.z*v.z*node.scale.z
		pts.append(root.get_final_transform() * cam.unproject_position(at))
	return _rect(pts)

func _mesh_mask(mesh: Mesh, flat: bool) -> Dictionary:
	var tris: Array = []
	var vs: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in range(0,vs.size(),3):
		var face := PackedVector2Array()
		for j in 3:
			var v := vs[i+j]
			face.append(Vector2(v.x,v.z if flat else -v.y))
		tris.append(face)
	return _mask(tris)

func _mask(polys: Array) -> Dictionary:
	var out := {}
	for y in 24:
		for x in 24:
			var xy := Vector2(x+.5,y+.5)/12 - Vector2.ONE
			for poly: PackedVector2Array in polys:
				if Geometry2D.is_point_in_polygon(xy,poly):
					out[y*24+x] = true
					break
	return out

func _overlap(a: Dictionary, b: Dictionary) -> float:
	var intersection := 0
	for v in a:
		if b.has(v):
			intersection += 1
	return float(intersection)/maxi(1,a.size()+b.size()-intersection)
