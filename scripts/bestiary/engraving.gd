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
	if key == "mushroom_cat":
		# Side-on cat, rooted fungal shelves, gilled rim marks. Unlike the
		# other feline seals the mantle, not a headwear icon, is the silhouette.
		line([Vector2(18,62),Vector2(21,42),Vector2(24,28),Vector2(32,38),Vector2(39,29),Vector2(40,47),
			Vector2(55,51),Vector2(69,49),Vector2(77,59),Vector2(74,76),Vector2(67,76),Vector2(64,64),
			Vector2(43,65),Vector2(37,76),Vector2(30,76),Vector2(33,62),Vector2(22,67),Vector2(18,62)])
		line([Vector2(74,56),Vector2(82,48),Vector2(85,37),Vector2(79,34)],DUST,1.8)
		line([Vector2(24,48),Vector2(30,47)],INK,2.1)
		line([Vector2(50,51),Vector2(49,39),Vector2(54,38),Vector2(55,51)],DUST,1.7)
		line([Vector2(37,39),Vector2(41,32),Vector2(49,28),Vector2(57,30),Vector2(64,36),Vector2(66,39),Vector2(37,39)],INK,2.3)
		for k in 5:line([Vector2(40+5*k,39),Vector2(47+2*k,42)],DUST,1.0)
		line([Vector2(66,50),Vector2(65,40),Vector2(69,40),Vector2(71,50)],DUST,1.4)
		line([Vector2(60,40),Vector2(63,35),Vector2(68,33),Vector2(74,36),Vector2(77,40),Vector2(60,40)],INK,1.7)
	elif key.ends_with("_cat") or key == "great_one":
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
		elif key == "orange_cat":
			# Three dark tabby marks and short motion strokes, distinct from
			# ordinary calico, the golden coronet and the black crescent.
			line([Vector2(45,34),Vector2(50,41),Vector2(55,34)], INK, 2.1)
			for d in [-1,1]:
				line([c+Vector2(10*d,-13),c+Vector2(7*d,-5)], DUST, 2)
				line([c+Vector2(18*d,2),c+Vector2(12*d,6)], INK, 1.8)
			line([Vector2(18,70),Vector2(30,70)], DUST, 1.6)
			line([Vector2(22,76),Vector2(36,76)], INK, 1.8)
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
	elif key == "bengal_huntress":
		# A low, long Bengal in profile with rounded ears, small muzzle,
		# stretched forepaws, athletic hindquarters and a dark ringed tail.
		# Broken rosettes distinguish the spotted coat from all other gods.
		line([Vector2(12,48),Vector2(18,43),Vector2(20,35),Vector2(23,31),
			Vector2(27,30),Vector2(31,35),Vector2(34,39),Vector2(42,34),
			Vector2(55,34),Vector2(67,37),Vector2(76,45),Vector2(75,53),
			Vector2(69,57),Vector2(77,66),Vector2(84,69),Vector2(84,73),
			Vector2(75,73),Vector2(64,62),Vector2(57,59),Vector2(44,59),
			Vector2(36,64),Vector2(24,73),Vector2(16,73),Vector2(16,69),
			Vector2(28,60),Vector2(30,53),Vector2(21,54),Vector2(15,51),Vector2(12,48)], INK, 2.0)
		line([Vector2(74,44),Vector2(81,40),Vector2(87,35),Vector2(90,37),
			Vector2(90,43),Vector2(87,48),Vector2(82,49)], DUST, 2.2)
		for a in [Vector2(80,40),Vector2(85,37),Vector2(89,41)]:
			line([a+Vector2(-1,1),a+Vector2(1,3)], INK, 1.6)
		line([Vector2(42,59),Vector2(31,69),Vector2(23,77),Vector2(17,77)], DUST, 1.5)
		line([Vector2(20,45),Vector2(25,42),Vector2(29,43)], INK, 1.7)
		draw_circle(Vector2(24,44),1.6,INK)
		line([Vector2(30,45),Vector2(35,51),Vector2(38,53)], DUST, 2.0)
		line([Vector2(30,48),Vector2(34,54)], INK, 1.2)
		for spot: Vector2 in [Vector2(43,43),Vector2(54,41),Vector2(65,46),Vector2(48,52),Vector2(60,54)]:
			draw_arc(spot,3.8,.35,TAU-.75,14,DUST,2.1,true)
			draw_circle(spot+Vector2(-.8,.2),1.05,INK)
		# The low landing seal: the hunter leaps toward a marked footprint.
		draw_arc(Vector2(44,76),17,.18,PI-.18,24,DUST,1.5,true)
		line([Vector2(38,78),Vector2(44,81),Vector2(50,78)],INK,1.5)
	elif key == "lunar_guardian":
		# A narrow wedge face, pointed ears, almond eyes, silver brow moon.
		# Open-ended offset strokes below depict two distinct crescent gaps.
		var silver := Color("c4d7e3")
		var jade := Color("92d7b4")
		line([Vector2(50,72),Vector2(36,60),Vector2(30,46),Vector2(28,24),
			Vector2(40,35),Vector2(50,32),Vector2(60,35),Vector2(72,24),
			Vector2(70,46),Vector2(64,60),Vector2(50,72)], silver, 2.2)
		for d in [-1,1]:
			line([c+Vector2(18*d,-17),c+Vector2(15*d,-9),c+Vector2(20*d,-3)],DUST,1.3)
			line([c+Vector2(4*d,0),c+Vector2(14*d,-3),c+Vector2(11*d,3),c+Vector2(4*d,0)],jade,2.1)
			line([c+Vector2(11*d,12),c+Vector2(24*d,9)],silver,1.1)
			line([c+Vector2(10*d,15),c+Vector2(24*d,16)],DUST,1.0)
		draw_arc(Vector2(51,41),6,-1.7,1.5,23,silver,1.8,true)
		line([Vector2(46,60),Vector2(50,63),Vector2(54,60),Vector2(50,59),Vector2(46,60)],silver,1.6)
		line([Vector2(50,63),Vector2(50,66),Vector2(46,67)],DUST,1.4)
		draw_arc(c,34,.45,2.30,28,silver,1.8,true)
		draw_arc(c,39,.80,2.83,33,DUST,2.2,true)

	elif key == "forest_rootsnarer":
		# Forked timber crown, carved mask and splayed roots; no horns or feline face.
		line([Vector2(38,63),Vector2(34,40),Vector2(42,32),Vector2(57,32),Vector2(66,40),Vector2(62,63),Vector2(50,70),Vector2(38,63)])
		for d in [-1,1]:
			line([c+Vector2(13*d,-12),c+Vector2(18*d,-24),c+Vector2(25*d,-29)])
			line([c+Vector2(18*d,-24),c+Vector2(27*d,-17)], DUST, 1.5)
			line([c+Vector2(8*d,-2),c+Vector2(14*d,-2),c+Vector2(12*d,3)], INK, 2.5)
			line([c+Vector2(12*d,13),c+Vector2(20*d,24),c+Vector2(32*d,25),c+Vector2(25*d,17)], DUST, 1.8)
			line([c+Vector2(5*d,17),c+Vector2(9*d,29)], INK, 2)
		line([Vector2(44,59),Vector2(50,61),Vector2(56,58)], DUST, 1.4)
	elif key == "marsh_lantern":
		# The shroud recedes behind a distinct hanging, barred lamp and marsh ripples.
		line([Vector2(20,65),Vector2(25,41),Vector2(36,24),Vector2(46,27),Vector2(54,41),Vector2(48,60),Vector2(52,74),Vector2(39,70),Vector2(32,77),Vector2(20,65)], DUST, 1.6)
		draw_arc(Vector2(37,42), 9, -PI, PI, 24, INK, 1.5, true)
		for x in [33,41]: draw_circle(Vector2(x,42),1.6,INK)
		line([Vector2(48,42),Vector2(60,36),Vector2(64,39),Vector2(64,45)])
		line([Vector2(59,46),Vector2(64,40),Vector2(69,46),Vector2(75,50),Vector2(73,68),Vector2(55,68),Vector2(53,50),Vector2(59,46)])
		line([Vector2(58,50),Vector2(59,65)], DUST, 1.5)
		line([Vector2(70,50),Vector2(69,65)], DUST, 1.5)
		line([Vector2(64,50),Vector2(61,57),Vector2(64,62),Vector2(67,57),Vector2(64,50)], INK, 1.4)
		line([Vector2(53,74),Vector2(76,74)], DUST, 1.2)
	elif key == "graveyard_bellringer":
		# A small ossuary skull over the broad flared bell. Detached strokes ring outward.
		line([Vector2(34,39),Vector2(33,29),Vector2(42,22),Vector2(55,22),Vector2(64,29),Vector2(62,39),Vector2(56,43),Vector2(42,43),Vector2(34,39)], DUST, 1.7)
		for x in [42,55]: draw_circle(Vector2(x,33),2.6,INK)
		line([Vector2(48,44),Vector2(48,49),Vector2(40,52),Vector2(36,64),Vector2(28,71),Vector2(72,71),Vector2(64,64),Vector2(60,52),Vector2(52,49),Vector2(52,44)], INK, 2.2)
		line([Vector2(29,66),Vector2(71,66)], DUST, 1.5)
		draw_arc(Vector2(50,72), 5, 0, PI, 14, INK, 1.8, true)
		for d in [-1,1]:
			line([c+Vector2(25*d,-6),c+Vector2(29*d,0),c+Vector2(26*d,7)], DUST, 1.5)
	elif key == "ruins_sentinel":
		# Broad squared stone shoulders and a bronze-rimmed angular shield with a studded crest.
		line([Vector2(38,33),Vector2(38,23),Vector2(62,23),Vector2(62,33)], DUST, 2.0)
		for d in [-1,1]:
			line([c+Vector2(16*d,-15),c+Vector2(31*d,-10),c+Vector2(32*d,17)], DUST, 2.0)
			line([c+Vector2(5*d,-20),c+Vector2(10*d,-20)], INK, 2.2)
		line([Vector2(27,39),Vector2(73,39),Vector2(78,52),Vector2(70,66),Vector2(50,80),Vector2(30,66),Vector2(22,52),Vector2(27,39)], INK, 2.3)
		line([Vector2(32,46),Vector2(68,46),Vector2(71,53),Vector2(65,62),Vector2(50,73),Vector2(35,62),Vector2(29,53),Vector2(32,46)], DUST, 1.2)
		line([Vector2(36,60),Vector2(50,50),Vector2(64,60)], INK, 2.6)
		for d in [-1,1]: draw_circle(c+Vector2(15*d,3),1.7,INK)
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
