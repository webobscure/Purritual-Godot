extends Control
## Stable north-up, fixed scale for this run and page size. Known major geography
## is an atlas; the solid tracks and dots are the pilgrim's personal survey.
const PilgrimJournal := preload("res://scripts/world/pilgrim_map_state.gd")
const BONE := Color("#e6d9bb")
const GOLD := Color("#e9b86c")
const MINT := Color("#a8e7d8")
const SLATE := Color("#18161e")
const ROAD := Color("#a49b88")
const TRACE := Color("#cfc9a9")
const SIGILS := ["I", "II", "III", "IV"]
var state: PilgrimJournal
var marked: StringName

func radius_px() -> float:
	return maxf(0.0, minf(size.x, size.y) * 0.5 - 39.0)

func map_point(world_xz: Vector2) -> Vector2:
	if not is_instance_valid(state) or state.overview_radius() <= 0.0: return size * 0.5
	return size * 0.5 + world_xz * (radius_px() / state.overview_radius())

func north_caption() -> String:
	return tr("North")

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, SLATE)
	draw_rect(r.grow(-1), Color("#796445"), false, 2)
	for corner: Vector2 in [Vector2(1,1), Vector2(-1,1), Vector2(-1,-1), Vector2(1,-1)]:
		var v := Vector2(9 if corner.x > 0 else size.x - 9, 9 if corner.y > 0 else size.y - 9)
		draw_line(v, v + Vector2(corner.x * 17,0), GOLD, 2)
		draw_line(v, v + Vector2(0,corner.y * 17), GOLD, 2)
	if not is_instance_valid(state) or radius_px() < 45.0: return
	var centre := size * 0.5
	var radius := radius_px()
	var k := radius / state.overview_radius()
	draw_circle(centre, radius, Color("#363039"), true, -1.0, true)
	draw_mesh(state.overview_terrain(), null, Transform2D(0.0, Vector2(k,k), 0.0, centre))
	# Fixed border/scale, compass rose north is -Z (not a changing camera heading).
	draw_arc(centre, radius, 0.0, TAU, 120, Color("#9f8458"), 2.5, true)
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(centre + direction * radius, centre + direction * (radius + 7), GOLD, 3, true)
	# Thin, broken-line roads remain legible on each district's muted field
	# even in greyscale. They are never presented as visited.
	for road in state.overview_roads():
		for i in range(1, road.size()):
			var a := map_point(road[i-1])
			var b := map_point(road[i])
			draw_dashed_line(a, b, ROAD, 2.5, 6.0, true, true)
	# Tiny solid dots record any actual excursion into the brush, and do
	# not expose an inferred corridor between disconnected positions.
	for visited in state.surveyed_points():
		draw_circle(map_point(visited), 2.5, TRACE, true, -1.0, true)
	var ink := state.visited_segments()
	if not ink.is_empty():
		for i in ink.size(): ink[i] = map_point(ink[i])
		draw_multiline(ink, Color("#1c181b"), 6, true)
		draw_multiline(ink, BONE, 4, true)
	# Stable numbered district cartouches identify the territory without
	# putting long localized names over the actual road network.
	var north := north_caption()
	var font := ThemeDB.fallback_font
	var px := Accessibility.type_px(23)
	var nw := font.get_string_size(north,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(font, centre+Vector2(-nw*0.5,-radius-10), north, HORIZONTAL_ALIGNMENT_LEFT,-1,px,GOLD)
	var districts := state.overview_districts()
	for i in districts.size():
		var world_at: Vector2 = districts[i]["at"]
		var pos := map_point(world_at)
		# Nudge radially into the district's interior to avoid covering its
		# road junction at the end of the inward approach.
		pos += world_at.normalized() * 22.0
		var max_distance := radius - 19.0
		pos = centre + (pos - centre).limit_length(max_distance)
		district_sigil(self, pos, i, 15.0, districts[i]["tone"])
	var sites := state.discovered_junctions()
	for id: StringName in sites:
		var point: Vector3 = sites[id]
		var pos := map_point(Vector2(point.x, point.z))
		glyph(self, pos, 2, 8.0)
		if id == marked:
			draw_line(pos + Vector2(0,-7), pos + Vector2(0,-32), GOLD, 3, true)
			draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-32),pos+Vector2(17,-32),
					pos+Vector2(12,-26),pos+Vector2(17,-21),pos+Vector2(0,-21)]), GOLD)
	var pit := state.pit_position()
	var walker := state.player_position()
	glyph(self, map_point(Vector2(pit.x,pit.z)), 1, 13)
	glyph(self, map_point(Vector2(walker.x,walker.z)), 0, 8)

static func district_sigil(c: Control, pos: Vector2, index: int, r: float, tone: Color) -> void:
	c.draw_circle(pos, r+1.5, SLATE, true, -1.0, true)
	c.draw_circle(pos, r, tone.lightened(0.08), true, -1.0, true)
	c.draw_arc(pos, r, 0, TAU, 30, GOLD, 1.8, true)
	var font := ThemeDB.fallback_font
	var px := int(r * 1.6)
	var title: String = SIGILS[index]
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	c.draw_string(font, pos+Vector2(-width * 0.5, (font.get_ascent(px)-font.get_descent(px))*0.5), title, HORIZONTAL_ALIGNMENT_LEFT, -1, px, BONE)

## The same shapes on the sheet and in the legend. Also distinguish unvisited
## baseline dashes vs solid walked roads and off-road dots without colour.
static func glyph(c: Control, pos: Vector2, symbol: int, r: float) -> void:
	if symbol == 0:
		c.draw_circle(pos, r+2, SLATE, true, -1.0, true)
		c.draw_circle(pos, r, MINT, true, -1.0, true)
	elif symbol == 1:
		c.draw_colored_polygon(PackedVector2Array([pos+Vector2(-r,-r*0.2),
				pos+Vector2(0,-r),pos+Vector2(r,-r*0.2)]), GOLD)
		c.draw_rect(Rect2(pos+Vector2(-r*0.64,-r*0.2), Vector2(r*1.28,r)), GOLD)
		c.draw_rect(Rect2(pos+Vector2(-r*0.24,r*0.22), Vector2(r*0.48,r*0.62)), SLATE)
		c.draw_line(pos+Vector2(-r,r*0.82), pos+Vector2(r,r*0.82), GOLD, 3, true)
	elif symbol == 2:
		var outline := PackedVector2Array([pos+Vector2(0,-r),pos+Vector2(r,0),pos+Vector2(0,r),pos+Vector2(-r,0),pos+Vector2(0,-r)])
		c.draw_colored_polygon(outline.slice(0,4), SLATE)
		c.draw_polyline(outline, BONE, 3, true)
	elif symbol == 3:
		c.draw_dashed_line(pos+Vector2(-r,0), pos+Vector2(r,0), ROAD, 2.5, 5.0, true, true)
	elif symbol == 4:
		c.draw_line(pos+Vector2(-r,0), pos+Vector2(r,0), BONE, 4.0, true)
	else:
		for x in [-r, 0.0, r]: c.draw_circle(pos+Vector2(x,0), 2.5, TRACE, true, -1.0, true)
