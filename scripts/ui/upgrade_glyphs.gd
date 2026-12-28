extends RefCounted
## Original cult inventory engravings. All geometry is in a unit medallion
## (-1..+1); the same filled silhouettes draw on cards and compact loadout.
## Broad masses + deliberately open negative space stay legible in grayscale.
## A primitive is [polygon, ink]; false cuts a hole in the dark medallion.
const GLYPH_SCALE := .94
const ICONS: Array[StringName] = [
	&"blade",&"frenzy",&"feet",&"heart",&"arc",&"hourglass",
	&"paw",&"hand",&"arms",&"magnet",&"sigil",&"bolt",&"pulse",
	&"grave_seal",&"oathfang",&"lunar_sickle",&"pilgrim_censer",&"bell_of_the_vow",
	&"base_dagger",&"base_staff",&"ash_katana"
]

static var _cache: Dictionary = {}

static func _p(coords: Array, ink := true) -> Array:
	var pts := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		pts.append(Vector2(coords[i], coords[i+1]))
	return [pts, ink]

static func _oval(center: Vector2, radii: Vector2, angle := 0.0, ink := true) -> Array:
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU*float(i)/28.0
		pts.append(center+(Vector2.from_angle(a)*radii).rotated(angle))
	return [pts, ink]

static func shapes(id: StringName) -> Array:
	if not _cache.has(id): _cache[id] = _make(id)
	return _cache[id]

static func _make(id: StringName) -> Array:
	match id:
		&"blade": # sword and crossguard: strength
			return [_p([0,-.83, .20,-.41, .18,.18, .53,.18, .53,.36, .12,.36, .12,.67, .27,.76, -.27,.76, -.12,.67, -.12,.36, -.53,.36, -.53,.18, -.18,.18, -.20,-.41])]
		&"frenzy": # three claw streaks, not an arrow or lightning bolt
			return [_p([-.78,.37,-.47,-.51,-.21,-.71,-.40,.43]),_p([-.32,.68,.04,-.52,.30,-.76,.10,.53]),_p([.16,.65,.46,-.20,.72,-.53,.61,.45])]
		&"feet": # a running boot with heel and swept toe
			return [_p([-.27,-.75,.12,-.72,.23,-.20,.56,.05,.80,.13,.80,.40,.22,.52,-.30,.51,-.50,.34,-.32,-.13]),
				_p([-.81,-.24,-.43,-.24,-.48,-.08,-.83,-.08]),_p([-.80,.08,-.48,.08,-.54,.22,-.82,.22])]
		&"heart": # protective heart engraved in a thick shield, open center
			return [_p([-.65,-.63,0,-.80,.65,-.63,.65,.13,.43,.46,0,.80,-.43,.46,-.65,.13]),
				_p([0,-.20,-.20,-.42,-.39,-.32,-.42,-.13,-.29,.10,0,.43,.29,.10,.42,-.13,.39,-.32,.20,-.42],false)]
		&"arc": # wide swing is a broad upper fan; pivot and opening
			return [_p([-.82,-.12,-.76,-.38,-.52,-.62,-.25,-.73,.25,-.73,.52,-.62,.76,-.38,.82,-.12,.42,-.19,.25,-.35,0,-.42,-.25,-.35,-.42,-.19]),
				_p([-.10,-.04,.10,-.04,.18,.57,0,.70,-.18,.57])]
		&"hourglass": # two chambers held by heavy top/bottom bars
			return [_p([-.55,-.77,.55,-.77,.55,-.58,.44,-.58,.34,-.29,.12,0,.34,.29,.44,.58,.55,.58,.55,.77,-.55,.77,-.55,.58,-.44,.58,-.34,.29,-.12,0,-.34,-.29,-.44,-.58,-.55,-.58]),
				_p([-.29,-.47,.29,-.47,0,-.10],false)]
		&"paw":
			return [_oval(Vector2(0,.27),Vector2(.48,.39)),
				_oval(Vector2(-.61,-.14),Vector2(.18,.26),-.35),_oval(Vector2(-.25,-.52),Vector2(.18,.26),-.16),
				_oval(Vector2(.25,-.52),Vector2(.18,.26),.16),_oval(Vector2(.61,-.14),Vector2(.18,.26),.35)]
		&"hand": # a slender, splayed hand at an angle; separate fingers/readable gaps
			return [_oval(Vector2(.06,.17),Vector2(.31,.36),-.28),
				_p([-.23,-.01,-.61,-.43,-.70,-.58,-.56,-.68,-.44,-.58,-.09,-.13]),
				_p([-.08,-.08,-.31,-.68,-.30,-.82,-.12,-.82,.09,-.10]),
				_p([.12,-.08,.04,-.73,.13,-.83,.28,-.77,.30,-.09]),
				_p([.28,-.04,.42,-.57,.55,-.57,.61,-.43,.44,.07]),
				_p([.28,.25,.64,-.02,.77,.07,.71,.24,.31,.43]),
				_p([-.18,.36,.15,.37,.31,.79,.02,.83])]
		&"arms": # balanced cradle and weight, clearly horizontal
			return [_p([-.87,-.16,-.71,-.39,-.40,.07,-.14,.20,.14,.20,.40,.07,.71,-.39,.87,-.16,.63,.36,.33,.62,-.33,.62,-.63,.36]),
				_p([-.28,-.42,0,-.70,.28,-.42,.28,-.03,-.28,-.03])]
		&"magnet": # squared horseshoe open toward separate soul
			return [_p([.24,-.68,-.32,-.68,-.62,-.48,-.75,-.15,-.75,.34,-.53,.61,-.27,.68,.24,.68,.24,.37,-.23,.37,-.43,.19,-.43,-.18,-.23,-.37,.24,-.37]),
				_p([.56,-.27,.82,0,.56,.27,.33,0])]
		&"sigil": # a tilted orbit with its satellite at the outer end
			return [_oval(Vector2(-.07,.04),Vector2(.75,.40),-.66),_oval(Vector2(-.07,.04),Vector2(.53,.19),-.66,false),
				_p([.51,-.80,.72,-.59,.48,-.38,.27,-.60])]
		&"bolt": # single sharp projectile, unlike three claw streaks
			return [_p([.69,-.64,.12,-.58,-.33,-.21,-.02,-.20,-.69,.63,.16,.38,.30,.05,.56,.14])]
		&"pulse": # four spreading radial rays and a free central aperture
			return [_p([-.09,-.86,.09,-.86,.23,-.55,.51,-.51,.55,-.23,.86,-.09,.86,.09,.55,.23,.51,.51,.23,.55,.09,.86,-.09,.86,-.23,.55,-.51,.51,-.55,.23,-.86,.09,-.86,-.09,-.55,-.23,-.51,-.51,-.23,-.55]),
				_oval(Vector2.ZERO,Vector2(.32,.32),0,false)]
		&"grave_seal": # engraved upright stone rather than another circle
			return [_p([-.59,.71,-.59,.47,-.43,.47,-.43,-.35,-.32,-.56,0,-.78,.32,-.56,.43,-.35,.43,.47,.59,.47,.59,.71]),
				_p([0,-.58,.26,-.16,0,.36,-.26,-.16],false),_p([-.37,.52,.37,.52,.37,.62,-.37,.62],false)]
		&"oathfang": # separated two hooked fangs; split downward tips
			return [_p([-.77,-.48,-.50,-.70,-.14,-.52,-.09,-.23,-.30,.12,-.53,.70,-.67,.27,-.43,-.23]),
				_p([.13,-.56,.53,-.68,.78,-.43,.67,-.06,.40,.30,.26,.73,.11,.41,.31,-.23])]
		&"lunar_sickle": # a thick lunar crescent opening toward the right
			return [_p([.53,-.75,.22,-.53,.07,-.27,.06,.02,.17,.28,.40,.47,.70,.53,.44,.72,.12,.80,-.23,.72,-.54,.49,-.72,.14,-.72,-.23,-.55,-.55,-.24,-.76,.12,-.83])]
		&"pilgrim_censer": # hanging ember bowl and curling smoke, low & broad
			return [_p([-.76,.17,.76,.17,.59,.48,.30,.65,-.30,.65,-.59,.48]),
				_p([-.38,.69,.38,.69,.25,.83,-.25,.83]),
				_p([-.29,.01,-.46,-.24,-.22,-.48,-.28,-.70,-.06,-.81,.14,-.53,-.08,-.27,.03,.01]),
				_p([.22,.01,.43,-.13,.22,-.42,.40,-.56,.67,-.32,.58,-.05])]
		&"bell_of_the_vow": # broad bell, flared lip, and hanging clapper
			return [_p([-.18,-.75,.18,-.75,.18,-.58,.39,-.46,.48,-.17,.54,.11,.73,.40,.73,.53,-.73,.53,-.73,.40,-.54,.11,-.48,-.17,-.39,-.46,-.18,-.58]),
				_oval(Vector2(0,.71),Vector2(.19,.13)),_p([-.36,.28,.36,.28,.36,.40,-.36,.40],false)]
		&"ash_katana":
			return [_p([-.57,.66,-.40,.77,-.17,.37,.09,.43,.13,.29,-.06,.20,.14,-.12,.34,-.53,.39,-.85,.21,-.57,-.03,-.20,-.26,.12,-.45,.02,-.52,.15,-.36,.27]),
				_p([-.58,.52,-.65,.45,-.78,.57,-.67,.66])]
		&"base_dagger":
			return [_p([.70,-.71,.54,-.10,.01,.21,.18,.39,.01,.56,-.17,.39,-.52,.73,-.72,.54,-.38,.20,-.55,.02,-.38,-.15,-.20,.02,.34,-.52])]
		&"base_staff":
			return [_p([-.17,-.79,.02,-.86,.32,-.68,.49,-.40,.43,-.12,.18,.07,-.01,-.04,.13,-.28,.13,-.44,-.03,-.56,-.17,-.42,-.04,.75,-.26,.80,-.45,-.49,-.34,-.71])]
		_:
			return [_p([0,-.55,.55,0,0,.55,-.55,0])]

## Raster silhouette from the exact authored shape layers, excluding the common
## decorative frame. Tests sample all masks at real physical icon diameters.
static func contains(id: StringName, p: Vector2) -> bool:
	var filled := false
	for primitive in shapes(id):
		if Geometry2D.is_point_in_polygon(p, primitive[0]): filled = primitive[1]
	return filled
