class_name RitualRoutes
extends Node3D
## D16-A, opt-in trial: a deliberate physical choice between two ordinary cat
## hunts. Holds and marks are presentation/selection only. CatSpawner owns the
## one reserved normal slot; Cat and RitualPit own capture, delivery and rewards.
## No action key, damage, movement, bonus, level-up, audio or scoring is changed.

const Glyph := preload("res://scripts/presentation/wayfinding_glyphs.gd")
const PLAN := preload("res://scripts/world/ritual_route_plan.gd")
const ROUTE_FEATURES := preload("res://scripts/world/route_features.gd")
const DISTRICT_SIGNS := preload("res://scripts/world/district_waymarks.gd")
const HOLD_S := 0.65
const HOLD_RADIUS := 1.05
const STOP_SPEED := 0.75
const READ_RADIUS := 6.5
const DISTANT_READ := 18.0
const PIPS := 12
const TICKET := 1
const HEARTH_INK := Color("d6a85c")
const WHISPER_INK := Color("d9e8dc")
const MUTED_INK := Color("695b48")
const FONT_SIZE := 32
const PIXEL_SIZE := 0.012

const AVAILABLE := &"available"
const RESERVED := &"reserved"
const TRACKING := &"tracking"
const FULFILLED := &"fulfilled"
const LOST := &"lost"
const CLOSED := &"closed"

var layout: WorldLayout
var options: Array[Dictionary] = []
var selection := -1
## Boss context records the player's last commitment, not which gates are lit.
var chapter := 1
var _chosen_context: Dictionary = {}
var _must_leave_gate := -1
var route_state: StringName = AVAILABLE
var hold_index := -1
var hold_left := 0.0
var chosen_target_serial := -1
var target_spawn_at := Vector3.INF
var target_cat: Node3D

var _pit: Node
var _spawner: Node
var _player: CharacterBody3D
var _leash: Node
var _phase := "INTRO"
var _run := -1
var _gates: Array[Dictionary] = []
var _trail: Array[MeshInstance3D] = []
var _trail_ink: StandardMaterial3D
var _target_mark: Label3D

func _ready() -> void:
	_run = RunState.run_number
	options = PLAN.options(layout)
	if options.size() != 2 or RunState.is_slice():
		route_state = CLOSED
		hide()
		set_physics_process(false)
		return
	if layout.expanded_run: add_to_group("ordinary_omen_route")
	_pit = get_parent().get_parent().get_node_or_null("RitualPit")
	_spawner = get_parent().get_parent().get_node_or_null("CatSpawner")
	if _spawner == null:
		route_state = CLOSED
		hide()
		set_physics_process(false)
		return
	_spawner.omen_spawned.connect(_on_omen_spawned)
	for option in options:
		_gates.append(_build_gate(option))
	_build_trail()
	_target_mark = _make_label(26, 0.011)
	_target_mark.name = "ChosenCatMark"
	_target_mark.text = tr("OMEN")
	_target_mark.top_level = true
	add_child(_target_mark)
	_target_mark.hide()
	# Keep the translated name alongside the seal, never on top of it.
	_target_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_target_mark.offset = Vector2(43, 0)
	var badge := Glyph.sign_node(Glyph.SEAL, .34)
	badge.name = "OmenSeal"
	_target_mark.add_child(badge)
	Language.changed.connect(_language_changed)
	Events.level_state_changed.connect(_on_phase)
	Events.offering_made.connect(_on_offering)
	Events.player_died.connect(_close)
	RunState.run_started.connect(_close)
	hide()
	set_physics_process(false)

func _language_changed() -> void:
	_target_mark.text = tr("OMEN")
	for i in _gates.size():
		var label: Label3D = _gates[i]["label"]
		label.text = _offer_text(options[i], false)
	if is_instance_valid(_player) and _phase == "HUNT":
		_update_labels()

func _on_phase(state: String) -> void:
	_phase = state
	if state == "HUNT" and route_state != CLOSED and RunState.run_number == _run:
		show()
		set_physics_process(true)
	else:
		if state != "INTRO":
			_close()

func _exit_tree() -> void:
	if is_instance_valid(_spawner):
		_spawner.cancel_omen(_ticket())

func _close() -> void:
	if is_instance_valid(_spawner):
		_spawner.cancel_omen(_ticket())
	route_state = CLOSED
	target_cat = null
	hold_index = -1
	hold_left = 0.0
	hide()
	if is_instance_valid(_target_mark):
		_target_mark.hide()
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	if _phase != "HUNT" or RunState.run_number != _run or get_tree().paused:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if _player == null:
		return
	if route_state == AVAILABLE:
		_update_hold(delta)
	elif route_state == TRACKING:
		if not is_instance_valid(target_cat) or target_cat.is_queued_for_deletion():
			# Losing this ordinary cat does not award anything or create a reroll.
			route_state = LOST
			target_cat = null
			_target_mark.hide()
			_hide_trail()
		else:
			_target_mark.global_position = target_cat.global_position + Vector3.UP * 1.0
			_target_mark.visible = target_cat.is_available()
	_update_labels()

func _can_hold() -> bool:
	if _player == null or not _player.health.is_alive() or not _player.control_enabled \
			or _player.is_carrying() or float(_player.get("_catch_windup")) > 0.0 or float(_player.get("_dash_left")) > 0.0:
		return false
	# Spectral binding is another real, timed capture attempt. It keeps its
	# existing movement freedom, but cannot accidentally fill a route seal.
	if not is_instance_valid(_leash):
		_leash = get_tree().get_first_node_in_group("spectral_leash")
	if is_instance_valid(_leash) and float(_leash.get("windup_left")) > 0.0:
		return false
	# Require released movement as well as standing still; running into a thing
	# must never count as a deliberate route choice. Auto-attack remains free.
	return Vector2(_player.velocity.x, _player.velocity.z).length() <= STOP_SPEED \
		and Input.get_vector("move_left", "move_right", "move_up", "move_down").length_squared() < 0.01 \
		and GamepadControls.movement() == Vector2.ZERO

func _update_hold(delta: float) -> void:
	# A remotely carried cat could arrive while the player stands on a gate
	# that has just appeared underfoot. Require stepping off before opting in.
	if _must_leave_gate >= 0:
		if _distance_to(options[_must_leave_gate]["gate"]) <= HOLD_RADIUS:
			_reset_hold()
			return
		_must_leave_gate = -1
	var index := -1
	if _can_hold():
		for i in options.size():
			if _distance_to(options[i]["gate"]) <= HOLD_RADIUS:
				index = i
				break
	if index < 0:
		_reset_hold()
		return
	if hold_index != index:
		_reset_hold()
		hold_index = index
	hold_left = minf(HOLD_S, hold_left + maxf(delta, 0.0))
	var pips: MultiMesh = _gates[index]["pips"]
	pips.visible_instance_count = clampi(floori(hold_left / HOLD_S * PIPS), 0, PIPS)
	if hold_left >= HOLD_S:
		_commit(index)

func _reset_hold() -> void:
	if hold_index >= 0:
		var pips: MultiMesh = _gates[hold_index]["pips"]
		pips.visible_instance_count = 0
	hold_left = 0.0
	hold_index = -1

func _commit(index: int) -> void:
	if route_state != AVAILABLE or selection >= 0:
		return
	var offer := options[index]
	if not _spawner.reserve_omen(CatRegistry.get_species(offer["species"]), offer["zone"], offer["candidates"], _ticket()):
		# The choice wasn't accepted. Require another complete deliberate hold.
		_reset_hold()
		return
	selection = index
	_chosen_context = {"id": offer["id"], "zone": offer["zone"]}
	route_state = RESERVED
	_reset_hold()
	for i in _gates.size():
		var mat: StandardMaterial3D = _gates[i]["material"]
		var pips: MultiMesh = _gates[i]["pips"]
		if i == selection:
			var glyph: MeshInstance3D = _gates[i]["glyph"]
			glyph.mesh = Glyph.mesh_for(Glyph.SEAL, false)
			glyph.material_override = null
			mat.emission_energy_multiplier = 1.05
			pips.visible_instance_count = PIPS
		else:
			mat.albedo_color = MUTED_INK
			mat.emission = MUTED_INK
			mat.emission_energy_multiplier = 0.1
	_show_trail(offer)
	_target_mark.modulate = _colour(offer["id"])

func _on_omen_spawned(cat: Node3D, ticket: int) -> void:
	if ticket != _ticket() or route_state != RESERVED or _phase != "HUNT" or RunState.run_number != _run:
		return
	target_cat = cat
	chosen_target_serial = int(cat.get("serial"))
	target_spawn_at = cat.global_position
	route_state = TRACKING
	_target_mark.global_position = cat.global_position + Vector3.UP * 1.0
	_target_mark.show()

func _on_offering(offering: Dictionary) -> void:
	# A replayed public signal, historical ledger ID, debug energy change or
	# wrong scene/run must never unlock another reservation.
	var id := int(offering.get("id", -1))
	if _phase != "HUNT" or RunState.run_number != _run or offering.get("run", -1) != _run \
			or not is_instance_valid(_pit) or not _pit.is_scoring_offering() or not RunState.ledger.has_offering(id):
		return
	if route_state == TRACKING and id == chosen_target_serial:
		route_state = FULFILLED
		target_cat = null
		_target_mark.hide()
		_hide_trail()
	# This is an observation of the original committed receipt. Never update
	# the pit, HUD toast, ledger, spawner clock or perks here. A final offering
	# already closed the ledger; no second fork should flash before the boss.
	var ledger := RunState.ledger
	if layout.expanded_run and chapter == 1 and route_state == FULFILLED and not ledger.closed \
			and not ledger.thresholds.is_empty() and ledger.crossed.has(ledger.thresholds[0]):
		_open_second_fork()

## One normal cap slot remains open while the real seal offers an optional
## route. This also covers a player loitering before selecting a distant
## destination, and the actual second fork (an offering frees its slot).
func wants_population_slot() -> bool:
	return layout.expanded_run and _phase=="HUNT" and _run==RunState.run_number \
		and route_state in [AVAILABLE,RESERVED]

func last_chosen_omen() -> Dictionary:
	return _chosen_context.duplicate()

func _ticket() -> int:
	return TICKET + chapter - 1

func _open_second_fork() -> void:
	var next := PLAN.second_options(layout, options)
	if next.size() != 2:
		return
	chapter = 2
	options = next
	selection = -1
	chosen_target_serial = -1
	target_spawn_at = Vector3.INF
	route_state = AVAILABLE
	for i in options.size():
		var gate: Node3D = _gates[i]["root"]
		var label: Label3D = _gates[i]["label"]
		var ink: StandardMaterial3D = _gates[i]["material"]
		var pips: MultiMesh = _gates[i]["pips"]
		var glyph: MeshInstance3D = _gates[i]["glyph"]
		glyph.mesh = _gates[i]["original_glyph"]
		glyph.material_override = ink
		gate.position = options[i]["gate"]
		if is_instance_valid(_player) and _distance_to(gate.position) <= HOLD_RADIUS:
			_must_leave_gate = i
		gate.rotation.y = atan2(-gate.position.x, -gate.position.z)
		var colour := _colour(options[i]["id"])
		ink.albedo_color = colour
		ink.emission = colour
		ink.emission_energy_multiplier = 0.65
		pips.visible_instance_count = 0
		label.modulate = colour.lightened(0.18)
		label.text = _offer_text(options[i], false)
	if is_instance_valid(_player):
		_update_labels()

func _distance_to(at: Vector3) -> float:
	return Vector2(at.x - _player.global_position.x, at.z - _player.global_position.z).length()

func _colour(id: StringName) -> Color:
	return HEARTH_INK if id == PLAN.HEARTH else WHISPER_INK

## Only an available second preview can compare with the fulfilled first
## commitment. Never treat a highlighted or partially-held seal as chosen.
func _offer_text(option: Dictionary, near: bool) -> String:
	if layout.expanded_run and near and chapter == 2 and route_state == AVAILABLE and \
			_chosen_context.has("zone"):
		return _second_offer_text(option)
	var name := tr(String(option["id"]).to_upper())
	if chapter == 2:
		name = tr("SECOND FORK · %s") % name
	var cat := tr(CatRegistry.get_species(option["species"]).display_name).to_upper()
	if not near:
		return name + "\n" + cat
	var trail := "NEAR" if option["id"] == PLAN.HEARTH else "FAR"
	var destination := tr(trail)
	if layout.expanded_run:
		destination += " · " + tr(DISTRICT_SIGNS.SHORT[option["zone"]])
	var distance := roundi(float(option.get("trail_metres",0))) if layout.expanded_run else roundi((option["anchor"] as Vector3).length())
	var advice := tr(option["tradeoff"])
	var feature := ROUTE_FEATURES.feature_key(layout, option["zone"])
	if not feature.is_empty():
		advice += "\n" + tr(feature)
	return tr("%s · %s\n%s ~%d M  ·  %d BASE ENERGY\n%s\n%s") % [name, cat, destination, distance,
		option["base_energy"], advice, tr("STAND STILL TO CHOOSE")]

func _second_offer_text(option: Dictionary) -> String:
	var previous: StringName = _chosen_context["zone"]
	var destination: StringName = option["zone"]
	var title := tr("SECOND FORK · %s") % tr(String(option["id"]).to_upper())
	var family := tr("NEAR" if option["id"] == PLAN.HEARTH else "FAR")
	var from_zone := tr(DISTRICT_SIGNS.SHORT[previous])
	var to_zone := tr(DISTRICT_SIGNS.SHORT[destination])
	var old_risk := tr(DISTRICT_SIGNS.RISK[previous])
	var new_risk := tr(DISTRICT_SIGNS.RISK[destination])
	var cat := tr(CatRegistry.get_species(option["species"]).display_name).to_upper()
	var lines := PackedStringArray([
		title,
		tr("PREVIOUS: %s → %s") % [from_zone, to_zone],
		"%s → %s" % [old_risk, new_risk],
		tr("%s ~%d M  ·  %d BASE ENERGY") % [family, roundi(float(option["trail_metres"])), option["base_energy"]],
		cat + " · " + tr(option["tradeoff"]),
	])
	var feature := ROUTE_FEATURES.feature_key(layout,destination)
	if not feature.is_empty():
		lines.append(tr(feature).to_upper())
	lines.append(tr("STAND STILL TO CHOOSE"))
	return "\n".join(lines)

func _update_labels() -> void:
	for i in _gates.size():
		var label: Label3D = _gates[i]["label"]
		var distance := _distance_to(options[i]["gate"])
		label.visible = distance <= DISTANT_READ
		if not label.visible:
			continue
		var text := ""
		if selection < 0:
			text = _offer_text(options[i], distance <= READ_RADIUS)
			if i == _must_leave_gate:
				text = text.replace(tr("STAND STILL TO CHOOSE"), tr("STEP OFF, THEN RETURN"))
			elif i == hold_index and hold_left > 0.0:
				text = _offer_text(options[i], true).replace(tr("STAND STILL TO CHOOSE"), tr("HOLD… %d%%") % mini(99, roundi(hold_left / HOLD_S * 100.0)))
		elif i != selection:
			text = "UNLIT OMEN"
			label.modulate = MUTED_INK.lightened(0.25)
		else:
			match route_state:
				RESERVED: text = "OMEN CHOSEN\nFOLLOW THE TRAIL\nNEXT AVAILABLE CAT"
				TRACKING: text = tr("OMEN CHOSEN\nFOLLOW THE TRAIL\n%s") % tr(CatRegistry.get_species(options[i]["species"]).display_name).to_upper()
				FULFILLED:
					if layout.expanded_run and chapter == 1 and not RunState.ledger.thresholds.is_empty():
						text = tr("OMEN FULFILLED\nNEXT FORK: %d ALTAR ENERGY") % RunState.ledger.thresholds[0]
					else:
						text = "OMEN FULFILLED"
				LOST: text = "OMEN LOST"
		if label.text != text:
			label.text = text
	# Keep the original trial labels byte-for-byte unchanged. Only ordinary RUN
	# can have these longer optional terrain previews and accessible type.
	if layout.expanded_run:
		_fit_route_signs()

## Larger text raises the actual world billboard rather than letting extra
## rows cover the engraved seal. A local projection clamp keeps long translated
## lines in view when reading the seal from either side. It never changes
## distance/holds/choice, only presentation of the actual nearby physical label.
func _fit_route_signs() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var bounds := get_viewport().get_visible_rect().grow(-10.0)
	var rects: Array[Rect2] = []
	for i in _gates.size():
		var label: Label3D = _gates[i]["label"]
		label.position = Vector3(0,1.35,0)
		var nearby := _distance_to(options[i]["gate"]) <= READ_RADIUS
		label.font_size = Accessibility.type_px(FONT_SIZE) if nearby else FONT_SIZE
		if not label.visible or cam.is_position_behind(label.global_position):
			rects.append(Rect2())
			continue
		var gate := _gates[i]
		var cache_key := "%s:%s" % [label.font_size,label.text]
		if gate.get("measured_text","") != cache_key:
			var measure := label.font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size)
			gate["measured_text"] = cache_key
			gate["extent"] = (measure+Vector2.ONE*(2*label.outline_size))*label.pixel_size*.5
		var extent: Vector2 = gate["extent"]
		if nearby:
			var anchor: Vector3 = (_gates[i]["root"] as Node3D).global_position + Vector3.UP*1.8
			label.global_position = anchor + cam.global_basis.y*extent.y
			var rect := _sign_rect(cam,label.global_position,extent)
			# Preserve world depth and the label's relationship to its seal;
			# shift only enough to avoid clipping at the edge of the view.
			var player_space := _ward_rect(cam,_player.global_position,1.9,.60)
			var gate_space := _ward_rect(cam,(_gates[i]["root"] as Node3D).global_position,.38,1.25)
			var shift := _local_label_shift(rect,bounds,[player_space,gate_space])
			var centre := cam.unproject_position(label.global_position)
			var depth := -cam.to_local(label.global_position).z
			label.global_position = cam.project_position(centre+shift,depth)
		rects.append(_sign_rect(cam,label.global_position,extent))
	# A behind-the-player compact sign must not obscure the detailed near
	# preview. The other choice remains on its real seal and becomes readable
	# again the moment the view or distance separates the labels.
	if rects.size()==2 and rects[0].has_area() and rects[1].has_area() and rects[0].intersects(rects[1]):
		var a := _distance_to(options[0]["gate"])
		var b := _distance_to(options[1]["gate"])
		if minf(a,b)<=READ_RADIUS:
			(_gates[1 if a<=b else 0]["label"] as Label3D).hide()

## Nearest feasible placement at the same camera depth. Candidate edges
## are derived only from screen bounds and the two real projected bodies.
## This preserves the familiar above-seal position whenever it fits.
static func _local_label_shift(rect: Rect2, bounds: Rect2, occupied: Array[Rect2]) -> Vector2:
	if rect.size.x>bounds.size.x or rect.size.y>bounds.size.y: return Vector2.ZERO
	var low := bounds.position
	var high := bounds.end-rect.size
	var original := rect.position.clamp(low,high)
	var initial := Rect2(original,rect.size)
	if not occupied[0].intersects(initial) and not occupied[1].intersects(initial):
		return original-rect.position
	var xs := PackedFloat32Array([original.x])
	var ys := PackedFloat32Array([original.y])
	for area in occupied:
		xs.append(clampf(area.position.x-rect.size.x-1,low.x,high.x))
		xs.append(clampf(area.end.x+1,low.x,high.x))
		ys.append(clampf(area.position.y-rect.size.y-1,low.y,high.y))
		ys.append(clampf(area.end.y+1,low.y,high.y))
	var best := original
	var cost := INF
	for x in xs:
		for y in ys:
			var at := Vector2(x,y)
			var candidate := Rect2(at,rect.size)
			if occupied[0].intersects(candidate) or occupied[1].intersects(candidate): continue
			var distance := at.distance_squared_to(rect.position)
			if distance<cost:
				best=at
				cost=distance
	return best-rect.position

static func _ward_rect(cam: Camera3D, at: Vector3, height: float, width: float) -> Rect2:
	var upper := cam.unproject_position(at+Vector3.UP*height-cam.global_basis.x*width)
	var lower := cam.unproject_position(at+cam.global_basis.x*width)
	return Rect2(upper,lower-upper).abs().grow(12.0)

static func _sign_rect(cam: Camera3D, centre: Vector3, extent: Vector2) -> Rect2:
	var upper := cam.unproject_position(centre-cam.global_basis.x*extent.x+cam.global_basis.y*extent.y)
	var lower := cam.unproject_position(centre+cam.global_basis.x*extent.x-cam.global_basis.y*extent.y)
	return Rect2(upper,lower-upper).abs()

# --- Fixed, original world presentation --------------------------------------------------

func _build_gate(option: Dictionary) -> Dictionary:
	var gate := Node3D.new()
	gate.name = String(option["id"]).capitalize() + "Omen"
	gate.position = option["gate"]
	var heading := gate.position.normalized()
	gate.rotation.y = atan2(-heading.x, -heading.z)
	add_child(gate)
	# Low matte stone; symbolic ornament only, deliberately no collision or light.
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Palette.STONE.darkened(0.22)
	dark.roughness = 0.95
	var stone := CylinderMesh.new()
	stone.top_radius = 1.13
	stone.bottom_radius = 1.23
	stone.height = 0.16
	stone.radial_segments = 8
	_place_mesh(gate, stone, dark, Vector3(0, 0.08, 0))
	var top := CylinderMesh.new()
	top.top_radius = 0.98
	top.bottom_radius = 1.05
	top.height = 0.07
	top.radial_segments = 8
	var cap := StandardMaterial3D.new()
	cap.albedo_color = Palette.STONE_LIGHT.darkened(0.08)
	cap.roughness = 0.88
	_place_mesh(gate, top, cap, Vector3(0, 0.175, 0))
	var colour := _colour(option["id"])
	var ink := _ink(colour, 0.65)
	var glyph := _place_mesh(gate, _gate_glyph(option["id"]), ink, Vector3(0, 0.218, 0))
	var pips := MultiMesh.new()
	pips.transform_format = MultiMesh.TRANSFORM_3D
	var pip_mesh := BoxMesh.new()
	pip_mesh.size = Vector3(0.19, 0.04, 0.08)
	pips.mesh = pip_mesh
	pips.instance_count = PIPS
	for i in PIPS:
		var a := TAU * float(i) / PIPS - PI * 0.5
		var at := Vector3(cos(a) * 1.26, 0.065, sin(a) * 1.26)
		pips.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a - PI * 0.5), at))
	pips.visible_instance_count = 0
	var pip_view := MultiMeshInstance3D.new()
	pip_view.name = "HoldTicks"
	pip_view.multimesh = pips
	pip_view.material_override = _ink(colour.lightened(0.2), 1.0)
	pip_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(pip_view)
	var label := _make_label(FONT_SIZE, PIXEL_SIZE)
	label.name = "RouteSign"
	label.modulate = colour.lightened(0.18)
	label.text = _offer_text(option, false)
	label.position = Vector3(0.0, 1.35, 0.0)
	gate.add_child(label)
	return {"root": gate, "label": label, "material": ink, "pips": pips,
		"glyph": glyph, "original_glyph": glyph.mesh}

static func _make_label(font_size: int, pixel_size: float) -> Label3D:
	var label := Label3D.new()
	label.font = RitualCard.serif()
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.outline_size = 7
	label.outline_modulate = Color(0.04, 0.035, 0.055)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	return label

static func _ink(colour: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	return mat

static func _place_mesh(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	n.position = at
	return n

static func _gate_glyph(id: StringName) -> ArrayMesh:
	var strokes: Array[PackedVector2Array] = []
	# Four breathing gaps in an engraved rim; one blunt familiar cat silhouette.
	for quadrant in 4:
		var arc := PackedVector2Array()
		for i in 12:
			var a := float(quadrant) * TAU / 4.0 + 0.10 + float(i) / 11.0 * (TAU / 4.0 - 0.20)
			arc.append(Vector2(cos(a), sin(a)) * 0.88)
		strokes.append(arc)
	strokes.append(PackedVector2Array([Vector2(-0.57, 0.08), Vector2(-0.55, -0.55), Vector2(-0.22, -0.30),
		Vector2(0.22, -0.30), Vector2(0.55, -0.55), Vector2(0.57, 0.08), Vector2(0.42, 0.38),
		Vector2(0.0, 0.52), Vector2(-0.42, 0.38), Vector2(-0.57, 0.08)]))
	if id == PLAN.HEARTH:
		strokes.append(PackedVector2Array([Vector2(-0.40, 0.05), Vector2(-0.27, 0.11), Vector2(-0.14, 0.05)]))
		strokes.append(PackedVector2Array([Vector2(0.14, 0.05), Vector2(0.27, 0.11), Vector2(0.40, 0.05)]))
	else:
		strokes.append(PackedVector2Array([Vector2(-0.40, 0.11), Vector2(0, -0.08), Vector2(0.40, 0.11),
			Vector2(0, 0.28), Vector2(-0.40, 0.11)]))
		strokes.append(PackedVector2Array([Vector2(0, -0.08), Vector2(0, 0.28)]))
	# The little head's ears and outward arrow point to the trail, not the pit.
	strokes.append(PackedVector2Array([Vector2(-0.21, -1.16), Vector2(0, -1.39), Vector2(0.21, -1.16)]))
	return _ribbon_mesh(strokes, 0.055)

static func _ribbon_mesh(strokes: Array[PackedVector2Array], width: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for stroke in strokes:
		for i in stroke.size() - 1:
			var a := stroke[i]
			var b := stroke[i + 1]
			var delta := b - a
			if delta.length_squared() <= 0.000001:
				continue
			var side := Vector2(-delta.y, delta.x).normalized() * width * 0.5
			var first := vertices.size()
			for p in [a - side, a + side, b + side, b - side]:
				vertices.append(Vector3(p.x, 0.0, p.y))
			indices.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

func _build_trail() -> void:
	var strokes: Array[PackedVector2Array] = [PackedVector2Array([Vector2(-0.25, 0.15), Vector2(0, -0.18), Vector2(0.25, 0.15)])]
	var arrow := _ribbon_mesh(strokes, 0.09)
	_trail_ink = _ink(HEARTH_INK, 0.4)
	var capacity := 4
	if layout.expanded_run:
		for road in layout.paths:
			var pts: PackedVector2Array=road.points
			var needed := 0
			for j in pts.size()-1: needed+=maxi(1,ceili(pts[j].distance_to(pts[j+1])/4.5))
			capacity=maxi(capacity,needed)
	for i in capacity:
		var mark := _place_mesh(self, arrow, _trail_ink, Vector3.ZERO)
		mark.name = "TrailMark%d" % i
		mark.hide()
		_trail.append(mark)

func _show_trail(option: Dictionary) -> void:
	var colour := _colour(option["id"])
	_trail_ink.albedo_color = colour
	_trail_ink.emission = colour
	var path: PackedVector2Array = option["path"]
	if layout.expanded_run:
		_hide_trail()
		var used := 0
		for seg in path.size()-1:
			var length := path[seg].distance_to(path[seg+1])
			var count := maxi(1,ceili(length/4.5))
			var direction := (path[seg+1]-path[seg]).normalized()
			for step in count:
				if used>=_trail.size(): return
				var at := path[seg].lerp(path[seg+1],(step+.5)/count)
				_trail[used].position = Vector3(at.x,.09,at.y)
				_trail[used].rotation.y = atan2(-direction.x,-direction.y)
				_trail[used].show()
				used+=1
		return
	for i in _trail.size():
		var seg := 0 if i < 2 else 1
		var t := 0.28 if i % 2 == 0 else 0.74
		var at := path[seg].lerp(path[seg + 1], t)
		var direction := (path[seg + 1] - path[seg]).normalized()
		_trail[i].position = Vector3(at.x, 0.09, at.y)
		_trail[i].rotation.y = atan2(-direction.x, -direction.y)
		_trail[i].show()

func _hide_trail() -> void:
	for mark in _trail:
		mark.hide()
