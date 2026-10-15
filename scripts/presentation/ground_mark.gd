class_name GroundMark
## A mark on the ground under something: a thin ring or a soft pool of light (Stage D5-A).
##
## A Decal like BlobShadow, for the same reasons: it lies on whatever ground is there, and
## anything standing between it and the camera hides it, so a mark never shows through a
## wall or a tree. Colour, brightness and size are per node; the two textures are shared,
## so any number of marks are two resources.
##
## Purely presentation. Nothing reads it.

static var _ring: GradientTexture2D
static var _pool: GradientTexture2D

## A crisp ring, `radius` metres to its outer edge.
static func ring(radius: float, colour: Color, energy: float = 1.2) -> Decal:
	return _decal(_ring_texture(), radius, colour, energy)

## A soft filled pool, brightest in the middle.
static func pool(radius: float, colour: Color, energy: float = 0.6) -> Decal:
	return _decal(_pool_texture(), radius, colour, energy)

static func _decal(texture: Texture2D, radius: float, colour: Color, energy: float) -> Decal:
	var decal := Decal.new()
	decal.texture_albedo = texture
	decal.texture_emission = texture
	decal.emission_energy = energy
	decal.modulate = colour
	decal.albedo_mix = 1.0
	# Shallow, so it only reaches the ground under the mark.
	decal.size = Vector3(radius * 2.0, 0.8, radius * 2.0)
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.cull_mask = 1
	return decal

static func _ring_texture() -> GradientTexture2D:
	if _ring == null:
		_ring = _radial([0.0, 0.70, 0.80, 0.90, 1.0], [0.0, 0.0, 1.0, 0.0, 0.0])
	return _ring

static func _pool_texture() -> GradientTexture2D:
	if _pool == null:
		_pool = _radial([0.0, 0.45, 1.0], [0.9, 0.5, 0.0])
	return _pool

## A radial gradient of white at the given strengths. The colour fades with the alpha
## (premultiplied): the decal's emission reads the colour alone, so a white but transparent
## edge would still glow as a square.
static func _radial(offsets: Array, strengths: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	var colours := PackedColorArray()
	for k in strengths:
		colours.append(Color(k, k, k, k))
	g.colors = colours
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t
