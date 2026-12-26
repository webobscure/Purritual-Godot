extends Control
## Original engraved chapter seals. A sealed folio never draws a creature silhouette.
var key := ""
const INK := Color("f5d399")
const DUST := Color("a68761")
func line(points: Array, colour := INK, width := 1.8) -> void:
	draw_polyline(PackedVector2Array(points), colour, width, true)
func _draw() -> void:
	var s := minf(size.x, size.y) / 100.0
	if s <= 0.0: return
	draw_set_transform((size - Vector2.ONE * 100.0 * s) * 0.5, 0, Vector2.ONE * s)
	var c := Vector2(50, 50)
	draw_arc(c, 47, 0, TAU, 64, DUST, 1, true)
	draw_arc(c, 42, 0, TAU, 64, Color(DUST, 0.65), 1, true)
	for i in 12:
		var dir := Vector2.from_angle(TAU * i / 12)
		line([c + dir * 43.0, c + dir * 46.0], DUST, 1)
	if key.is_empty():
		line([Vector2(50, 23), Vector2(65, 50), Vector2(50, 77), Vector2(35, 50), Vector2(50, 23)])
		draw_arc(c, 7, 0, TAU, 30, INK, 2, true)
		return
	if key.ends_with("_cat") or key == "great_one":
		var w := 29.0 if key == "fat_cat" else 23.0
		line([c + Vector2(-w, 0), c + Vector2(-w + 1, -22), c + Vector2(-9,-12), c + Vector2(9,-12),
			c + Vector2(w - 1,-22), c + Vector2(w,0), c + Vector2(w - 6,13),
			c + Vector2(0,22), c + Vector2(-w + 6,13), c + Vector2(-w,0)])
		for d in [-1, 1]:
			line([c + Vector2(6*d,0), c + Vector2(15*d,-3)])
			line([c + Vector2(16*d,9), c + Vector2(28*d,6)], DUST, 1)
		if key == "great_one" or key == "golden_cat":
			line([Vector2(39,29),Vector2(36,20),Vector2(46,24),Vector2(50,15),Vector2(54,24),Vector2(64,20),Vector2(61,29)])
			if key == "great_one":
				# Twin outer tusks and the pit's descending rings: not the gold cat's little coronet.
				for d in [-1,1]:
					line([c+Vector2(29*d,-12),c+Vector2(32*d,2),c+Vector2(24*d,19),c+Vector2(26*d,3)], INK, 1.8)
				for i in 3: line([Vector2(40+3*i,76+3*i),Vector2(60-3*i,76+3*i)], DUST, 1)
		elif key == "ghost_cat":
			draw_arc(c, 32, 0.45, 2.67, 25, DUST, 2, true)
		elif key == "black_cat":
			draw_arc(Vector2(50,27), 6, 0.0, 3.9, 20, INK, 2, true)
	elif key == "veiled_oracle":
		# Long upright ears, narrow Sphynx muzzle and the two concentric spell seals.
		line([Vector2(50,74),Vector2(34,60),Vector2(24,22),Vector2(43,39),Vector2(57,39),
			Vector2(76,22),Vector2(66,60),Vector2(50,74)])
		for d in [-1,1]:
			line([c+Vector2(4*d,1),c+Vector2(15*d,-4),c+Vector2(9*d,3)], INK, 1.8)
			line([c+Vector2(22*d,-20),c+Vector2(15*d,-11)], DUST, 1)
		draw_arc(Vector2(50,43), 4, 0, TAU, 22, DUST, 1, true)
		draw_arc(c, 31, 0.63, PI-0.63, 24, INK, 1.5, true)
		draw_arc(c, 36, 0.63, PI-0.63, 24, DUST, 1, true)
	elif key == "briar_regent":
		# Tufted ears over a square muzzle; a jagged Maine Coon ruff echoes the thorn crown.
		for d in [-1, 1]:
			line([c+Vector2(2*d,-16), c+Vector2(12*d,-15), c+Vector2(24*d,-28),
				c+Vector2(22*d,-16), c+Vector2(24*d,-20), c+Vector2(22*d,-3),
				c+Vector2(28*d,4), c+Vector2(22*d,6), c+Vector2(26*d,15),
				c+Vector2(16*d,12), c+Vector2(18*d,24), c+Vector2(7*d,19), c+Vector2(0,30)])
			line([c+Vector2(5*d,0), c+Vector2(15*d,-3), c+Vector2(10*d,2)])
			line([c+Vector2(0,12), c+Vector2(8*d,12), c+Vector2(9*d,7), c+Vector2(5*d,5)], DUST, 1.4)
		line([Vector2(35,33),Vector2(32,23),Vector2(42,27),Vector2(43,18),
			Vector2(50,25),Vector2(57,18),Vector2(58,27),Vector2(68,23),Vector2(65,33)], INK, 1.8)
	elif key == "skeleton_cultist":
		line([Vector2(21,66),Vector2(31,40),Vector2(50,19),Vector2(69,40),Vector2(79,66),Vector2(50,78),Vector2(21,66)])
		draw_arc(c, 16, -PI, 0, 28, INK, 2, true)
		for d in [-1,1]: draw_circle(c + Vector2(7*d,0), 3.0, INK)
		line([Vector2(40,56),Vector2(43,65),Vector2(57,65),Vector2(60,56)])
	elif key == "fast_shadow":
		for i in 3:
			var shift := Vector2(6*i,5*i)
			line([Vector2(19,54)+shift,Vector2(50,27)+shift,Vector2(42,49)+shift,Vector2(68,39)+shift,Vector2(36,68)+shift], INK if i == 0 else DUST, 1.8)
	else:
		var horn := 19.0 if key == "tiny_demon" else 30.0
		line([Vector2(25,48),Vector2(24,horn),Vector2(40,36),Vector2(60,36),Vector2(76,horn),Vector2(75,48),
			Vector2(65,65),Vector2(50,76),Vector2(35,65),Vector2(25,48)])
		for d in [-1,1]: line([c+Vector2(5*d,0),c+Vector2(17*d,-5),c+Vector2(11*d,3)], INK, 2.5)
