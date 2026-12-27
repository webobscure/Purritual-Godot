extends Node3D
## A small, reusable engraving wreath for two accepted species gifts. It is not
## an award, particle burst or player buff. Only RitualPit calls the receipt
## hand-off after its ledger accepts; neither public offering signals nor echo
## labels drive this layer. One current wreath, three depth-tested mesh marks.
const ORANGE := &"orange_cat"
const MUSHROOM := &"mushroom_cat"
const SPEED := &"speed_surge"
const SPORE := &"spore_mend"
const LIFE := 1.04
const COUNT := 3
const COPPER := Color("f6ae66")
const MINT := Color("a1dec4")
const INK := Color("302723")
const INK_MINT := Color("20332f")

var pit: Node3D
var _run := -1
var _last_sequence := 0
var _allow := false
var _age := 0.0
var _receipt: Dictionary = {}
var _marks: Array[MeshInstance3D] = []
var _speed_mesh: ArrayMesh
var _spore_mesh: ArrayMesh
var _mat: StandardMaterial3D

## Scene-local counts for tests; all geometry is allocated once.
var started := 0

func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true
	_speed_mesh = _engraving(true)
	_spore_mesh = _engraving(false)
	for i in COUNT:
		var mark := MeshInstance3D.new()
		mark.name = "GiftMark%d" % i
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.material_override = _mat
		add_child(mark)
		_marks.append(mark)
	_reset()
	RunState.run_started.connect(_reset)
	Events.level_state_changed.connect(_phase)
	Accessibility.changed.connect(_sync)

## Internal synchronous witness, not an Events subscriber. Consume the monotonic
## ledger sequence for EVERY accepted receipt, including ordinary offerings,
## so a later normal donation cannot be mistaken for an earlier special one.
func accept_receipt(run_id: int, id: int, species: StringName, effect: StringName,
		source: StringName, sequence: int) -> void:
	if not _allow or run_id != _run or run_id != RunState.run_number or not pit.is_scoring_offering() \
			or RunState.ledger == null or RunState.ledger.offerings != sequence \
			or sequence <= _last_sequence or not RunState.ledger.has_offering(id) \
			or source not in [&"manual_throw", &"spectral_leash"]:
		return
	_last_sequence = sequence
	_clear()
	var speed := species == ORANGE and effect == SPEED
	var spore := species == MUSHROOM and effect == SPORE
	if not speed and not spore:
		return
	# All scalar values were captured from the accepted transaction, not from
	# the soon-to-be-freed cat or a mutable array of presentation labels. The
	# snapshot is read-only. Even a +0 HP Spore Mend is a real species gift.
	_receipt = {"run": run_id, "id": id, "species": species, "effect": effect,
		"source": source, "sequence": sequence}
	_receipt.make_read_only()
	_age = 0.0
	started += 1
	for mark in _marks:
		mark.mesh = _speed_mesh if speed else _spore_mesh
	show()
	set_process(true)
	_sync()

func active_receipt() -> Dictionary:
	return _receipt

func _reset() -> void:
	_run = RunState.run_number
	_last_sequence = 0
	started = 0
	_clear()

func _phase(state: String) -> void:
	_allow = state == "HUNT"
	# Let a completing cat have its brief response during the original beat.
	# Boss summon and all terminal states take priority and clear immediately.
	if state not in ["HUNT", "RITUAL_COMPLETE"]:
		_clear()

func _clear() -> void:
	_receipt = {}
	_age = 0.0
	hide()
	set_process(false)

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_age += delta
	if _age >= LIFE:
		_clear()
		return
	_sync()

func _sync() -> void:
	if _receipt.is_empty():
		return
	var quiet := Accessibility.reduced
	var speed: bool = _receipt.effect == SPEED
	var u := clampf(_age / LIFE, 0.0, 1.0)
	var opening := smoothstep(0.0, 0.30, u)
	var fading := 1.0 - smoothstep(0.60, 1.0, u)
	# Stay just outside the rim stones, below characters' silhouettes. Copper
	# strides visibly outward; the fungus gently unfolds in place. Reduced
	# effects hold both shapes still and dim them, never flashing them away.
	var radius: float = pit.pit_radius + (1.42 if quiet else (1.24 + 0.56 * u if speed else 1.42))
	var lift := 0.24 if quiet else (0.24 + 0.14 * opening if speed else 0.24)
	var breadth := 1.0 if quiet or speed else lerpf(0.80, 1.08, opening)
	_mat.albedo_color = Color(1, 1, 1, fading * (0.72 if quiet else 0.94))
	for i in COUNT:
		var a := TAU * float(i) / COUNT + PI / 6.0
		var mark := _marks[i]
		mark.position = Vector3(sin(a) * radius, lift, cos(a) * radius)
		mark.rotation.y = a
		mark.scale = Vector3(breadth, 1.0, breadth)

## Original flat metal-inlay shapes. Both meshes use an ink keyline so the
## glyph remains distinct against the pit's existing bright energy rings.
## Coordinates are in local tangential/radial metres, radial outward is +z.
func _engraving(speed: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if speed:
		for z in [-0.38, 0.04]:
			_polygon(surface, PackedVector2Array([
				Vector2(-0.49, z), Vector2(0, z + 0.32), Vector2(0.49, z),
				Vector2(0.49, z + 0.16), Vector2(0, z + 0.50), Vector2(-0.49, z + 0.16)
			]), COPPER, INK)
	else:
		# Rounded faceted cap, flared stem, and two diamond spores. Not a
		# health cross: this signifies the mushroom gift even when HP is full.
		_polygon(surface, PackedVector2Array([
			Vector2(-0.47, 0.02), Vector2(-0.42, 0.22), Vector2(-0.27, 0.40),
			Vector2(0, 0.47), Vector2(0.27, 0.40), Vector2(0.42, 0.22),
			Vector2(0.47, 0.02), Vector2(0.29, -0.07), Vector2(-0.29, -0.07)
		]), MINT, INK_MINT)
		_polygon(surface, PackedVector2Array([
			Vector2(-0.12, -0.13), Vector2(0.12, -0.13), Vector2(0.21, -0.48),
			Vector2(-0.21, -0.48)
		]), MINT, INK_MINT)
		for x in [-0.44, 0.44]:
			_polygon(surface, PackedVector2Array([
				Vector2(x, -0.18), Vector2(x + 0.105, -0.30),
				Vector2(x, -0.45), Vector2(x - 0.105, -0.30)
			]), MINT.lightened(0.10), INK_MINT)
	return surface.commit()

func _polygon(surface: SurfaceTool, points: PackedVector2Array, colour: Color, ink: Color) -> void:
	var center := Vector2.ZERO
	for point in points:
		center += point
	center /= points.size()
	var border := PackedVector2Array()
	for point in points:
		border.append(point + (point - center).normalized() * 0.045)
	_fill(surface, border, ink, 0.0)
	_fill(surface, points, colour, 0.009)

func _fill(surface: SurfaceTool, points: PackedVector2Array, colour: Color, y: float) -> void:
	for index in Geometry2D.triangulate_polygon(points):
		var at := points[index]
		surface.set_color(colour)
		surface.add_vertex(Vector3(at.x, y, at.y))
