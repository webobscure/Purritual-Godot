extends Control
## North is -Z (up on the sheet); the game camera faces that same way.
# Resolve locally: Project Manager Run can reuse a pre-update class cache.
const PilgrimJournal := preload("res://scripts/world/pilgrim_map_state.gd")
const BONE := Color("#e6d9bb")
const GOLD := Color("#e9b86c")
const MINT := Color("#a8e7d8")
const SLATE := Color("#18161e")
var state: PilgrimJournal
var marked: StringName

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, SLATE)
	draw_rect(r.grow(-1), Color("#796445"), false, 2)
	# Binder corners, not hints of hidden routes or objectives.
	for corner: Vector2 in [Vector2(1,1), Vector2(-1,1), Vector2(-1,-1), Vector2(1,-1)]:
		var v := Vector2(9 if corner.x > 0 else size.x - 9, 9 if corner.y > 0 else size.y - 9)
		draw_line(v, v + Vector2(corner.x * 17,0), GOLD, 2)
		draw_line(v, v + Vector2(0,corner.y * 17), GOLD, 2)
	if not is_instance_valid(state) or size.x < 90.0 or size.y < 90.0: return
	var pit := state.pit_position()
	var walker := state.player_position()
	var origin := Vector2(pit.x, pit.z)
	var here := Vector2(walker.x, walker.z)
	var ink := state.visited_segments()
	var sites := state.discovered_junctions()
	# Fit *known* positions, not world bounds. The opening view is intimate, not
	# four empty marked quadrants hinting at the route generator's output.
	var extent := Rect2(origin - Vector2(10,10), Vector2(20,20)).expand(here)
	for p in ink: extent = extent.expand(p)
	for p: Vector3 in sites.values(): extent = extent.expand(Vector2(p.x, p.z))
	var k := minf((size.x - 84.0) / extent.size.x, (size.y - 84.0) / extent.size.y)
	var centre := size * 0.5 - extent.get_center() * k
	if not ink.is_empty():
		for i in ink.size(): ink[i] = centre + ink[i] * k
		draw_multiline(ink, BONE, 4, true)
	for id: StringName in sites:
		var point: Vector3 = sites[id]
		var pos := centre + Vector2(point.x, point.z) * k
		glyph(self, pos, 2, 9.0)
		if id == marked:
			draw_line(pos + Vector2(0,-7), pos + Vector2(0,-32), GOLD, 3, true)
			# The compass uses the same asymmetric swallowtail, never the altar shape.
			draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-32),pos+Vector2(17,-32),
					pos+Vector2(12,-26),pos+Vector2(17,-21),pos+Vector2(0,-21)]), GOLD)
	glyph(self, centre + origin * k, 1, 13)
	glyph(self, centre + here * k, 0, 7)

## Same shapes on the sheet and in the legend. Player dot smaller than pit
## silhouette so both remain legible when the traveller stands on the altar.
static func glyph(c: Control, pos: Vector2, symbol: int, r: float) -> void:
	if symbol == 0:
		c.draw_circle(pos, r+2, SLATE, true, -1.0, true)
		c.draw_circle(pos, r, MINT, true, -1.0, true)
	elif symbol == 1:
		# Gabled shrine, columns and plinth echo the existing HUD altar.
		c.draw_colored_polygon(PackedVector2Array([pos+Vector2(-r,-r*0.2),
				pos+Vector2(0,-r),pos+Vector2(r,-r*0.2)]), GOLD)
		c.draw_rect(Rect2(pos+Vector2(-r*0.64,-r*0.2), Vector2(r*1.28,r)), GOLD)
		c.draw_rect(Rect2(pos+Vector2(-r*0.24,r*0.22), Vector2(r*0.48,r*0.62)), SLATE)
		c.draw_line(pos+Vector2(-r,r*0.82), pos+Vector2(r,r*0.82), GOLD, 3, true)
	else:
		var outline := PackedVector2Array([pos+Vector2(0,-r),pos+Vector2(r,0),pos+Vector2(0,r),pos+Vector2(-r,0),pos+Vector2(0,-r)])
		c.draw_colored_polygon(outline.slice(0,4), SLATE)
		c.draw_polyline(outline, BONE, 3, true)
