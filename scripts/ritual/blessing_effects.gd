class_name BlessingEffects
extends Node3D
## What the Ritual Blessings do in the world when something happens (Stage D1): after an
## offering (SCENT OF THE OFFERED, HEAVY DEVOTION, CONSECRATED GROUND), when a cat is stolen
## (WARDING BELL), and the readable signs of the passive ones (GHOST WHISPERER's ring,
## SALT CIRCLE's circle). The rules themselves sit where they act — the catch, the pit, the
## thief — and ask BlessingRules; this node only answers events and draws.
##
## Every mark is a child of what it marks, so it goes when that does; the node keeps a
## table of them and drops each on its own time or when its reason ends (the cat caught,
## the cat freed), checked on physics ticks. A new run is a new scene, so a new table.

const SCENT_COLOUR := Color(0.62, 0.9, 1.0)       # spectral, never the Golden Cat's gold
const BELL_COLOUR := Color(1.0, 0.42, 0.22)
const WHISPER_SOLID := Color(0.55, 1.0, 0.85)
const WHISPER_ETHEREAL := Color(0.85, 0.85, 1.0)
const BLAST_COLOUR := Color(1.0, 0.7, 0.32)
const HALLOW_COLOUR := Color(0.78, 0.62, 1.0)
const SALT_COLOUR := Color(0.95, 0.95, 0.9)
const WAVES_PER_TYPE := 3
const WAVE_EXPAND_S := 0.45
const WAVE_LIFE_S := 0.55
var _waves:Dictionary={}
var _wave_serial:=0
var wave_started:=0
var wave_merged:=0

## mark id -> {node, target, kind, left}
var _marks: Dictionary = {}
var _rings: Dictionary = {}          # ghost cat instance id -> ring node
var _salt: MeshInstance3D
var _salt_level: int = 0
var _serial: int = 0
## Counted for tests and the bot: how often each blessing did something.
var uses: Dictionary = {}

func _ready() -> void:
	add_to_group("blessing_effects")
	Events.offering_made.connect(_on_offering)
	Events.cat_stolen.connect(_on_stolen)
	Events.level_state_changed.connect(_on_level_state)
	_build_waves()
	RunState.run_started.connect(_clear_waves)

func _count(id: StringName) -> void:
	uses[id] = int(uses.get(id, 0)) + 1

func marks_of(kind: StringName) -> int:
	var n := 0
	for k in _marks:
		if _marks[k]["kind"] == kind and is_instance_valid(_marks[k]["node"]):
			n += 1
	return n

func marked(target: Node) -> Array:
	var out := []
	for k in _marks:
		if _marks[k]["target"] == target and is_instance_valid(_marks[k]["node"]):
			out.append(_marks[k]["kind"])
	return out

# --- after an offering -----------------------------------------------------------------------

func _on_offering(o: Dictionary) -> void:
	var pit := get_tree().get_first_node_in_group("ritual_pit") as Node3D
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if BlessingRules.level(BlessingRegistry.SCENT_OF_THE_OFFERED) >= 1 and player != null:
		_scent(player.global_position)
	if pit == null:
		return
	if o.get("species") == CatRegistry.FAT and BlessingRules.level(BlessingRegistry.HEAVY_DEVOTION) >= 1:
		var r: float = BlessingRules.at(BlessingRules.HEAVY_RADIUS_M, BlessingRegistry.HEAVY_DEVOTION)
		var stun_s: float = BlessingRules.at(BlessingRules.HEAVY_STUN_S, BlessingRegistry.HEAVY_DEVOTION)
		for e in _enemies_within(pit.global_position, r):
			e.shove(pit.global_position, _push_speed(e, pit.global_position, r))
			e.stun(stun_s)
		_count(BlessingRegistry.HEAVY_DEVOTION)
		_wave(pit.global_position, r, BLAST_COLOUR)
	if BlessingRules.level(BlessingRegistry.CONSECRATED_GROUND) >= 1:
		var r2 := BlessingRules.CONSECRATED_RADIUS_M
		var secs: float = BlessingRules.at(BlessingRules.CONSECRATED_SECONDS, BlessingRegistry.CONSECRATED_GROUND)
		for e in _enemies_within(pit.global_position, r2):
			e.shove(pit.global_position, _push_speed(e, pit.global_position, r2))
			e.slow(BlessingRules.CONSECRATED_SLOW, secs)
		_count(BlessingRegistry.CONSECRATED_GROUND)
		_wave(pit.global_position, r2, HALLOW_COLOUR)

func _enemies_within(at: Vector3, r: float) -> Array:
	var out := []
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.is_dead() and Vector2(e.global_position.x - at.x, e.global_position.z - at.z).length() <= r:
			out.append(e)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.serial < b.serial)
	return out

## Enough to carry it out past the edge of `r` (an enemy's knockback decays by 0.86 a tick,
## so it travels about speed x 0.12 m), within reason.
func _push_speed(e: Node3D, centre: Vector3, r: float) -> float:
	var d := Vector2(e.global_position.x - centre.x, e.global_position.z - centre.z).length()
	return clampf((r + 0.8 - d) / 0.12, 4.0, 40.0)

func _scent(from: Vector3) -> void:
	var count: int = BlessingRules.at(BlessingRules.SCENT_COUNT, BlessingRegistry.SCENT_OF_THE_OFFERED)
	var secs: float = BlessingRules.at(BlessingRules.SCENT_SECONDS, BlessingRegistry.SCENT_OF_THE_OFFERED)
	var loose := []
	for c in get_tree().get_nodes_in_group("cats"):
		if is_instance_valid(c) and c.is_available() and c.global_position.distance_to(from) <= BlessingRules.SCENT_RADIUS_M:
			loose.append(c)
	loose.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var da := a.global_position.distance_squared_to(from)
		var db := b.global_position.distance_squared_to(from)
		return da < db if not is_equal_approx(da, db) else a.serial < b.serial)
	for i in mini(count, loose.size()):
		_mark(loose[i], &"scent", secs, SCENT_COLOUR)
	if not loose.is_empty():
		_count(BlessingRegistry.SCENT_OF_THE_OFFERED)

# --- a theft ---------------------------------------------------------------------------------------

func _on_stolen(cat: Node3D, by: Node3D) -> void:
	if BlessingRules.level(BlessingRegistry.WARDING_BELL) < 1:
		return
	_mark(cat, &"bell", INF, BELL_COLOUR)
	_mark(by, &"bell_thief", INF, BELL_COLOUR)
	_count(BlessingRegistry.WARDING_BELL)

# --- the run's end ------------------------------------------------------------------------------

func _on_level_state(s: String) -> void:
	if s in ["RITUAL_COMPLETE", "DEFEAT", "VICTORY"]:
		for k in _marks.keys():
			_unmark(k)

# --- marks -------------------------------------------------------------------------------------------

## A floating diamond over `target` and a ring at its feet, drawn through everything (no
## depth test), for `seconds` of game time or until its reason ends.
func _mark(target: Node3D, kind: StringName, seconds: float, colour: Color) -> void:
	for k in _marks:
		if _marks[k]["target"] == target and _marks[k]["kind"] == kind and is_instance_valid(_marks[k]["node"]):
			_marks[k]["left"] = maxf(_marks[k]["left"], seconds)
			return
	var holder := Node3D.new()
	holder.name = "BlessingMark_%s" % kind
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = colour
	mat.no_depth_test = true
	mat.render_priority = 10
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var gem := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 0.16
	shape.height = 0.42
	shape.radial_segments = 4
	shape.rings = 2
	gem.mesh = shape
	gem.material_override = mat
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gem.position = Vector3(0, 1.45 if kind == &"bell_thief" else 1.05, 0)
	holder.add_child(gem)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.5
	torus.outer_radius = 0.6
	torus.rings = 24
	torus.ring_segments = 4
	ring.mesh = torus
	var ring_mat := mat.duplicate() as StandardMaterial3D
	ring_mat.albedo_color = Color(colour, 0.7)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.06, 0)
	ring.scale = Vector3(1.0, 0.3, 1.0)
	holder.add_child(ring)
	target.add_child(holder)
	_serial += 1
	_marks[_serial] = {"node": holder, "target": target, "kind": kind, "left": seconds, "gem": gem}

func _unmark(k) -> void:
	var m: Dictionary = _marks.get(k, {})
	if not m.is_empty() and is_instance_valid(m["node"]):
		m["node"].queue_free()
	_marks.erase(k)

func _physics_process(delta: float) -> void:
	for k in _marks.keys():
		var m: Dictionary = _marks[k]
		var t = m["target"]
		if not is_instance_valid(t) or not is_instance_valid(m["node"]):
			_marks.erase(k)
			continue
		m["left"] -= delta
		var over: bool = m["left"] <= 0.0
		match m["kind"]:
			&"scent":
				over = over or not t.is_available()
			&"bell":
				over = over or not t.is_stolen()
			&"bell_thief":
				over = over or not t.is_holding()
		if over:
			_unmark(k)
	_tick_whispers()
	_tick_salt()

func _process(delta: float) -> void:
	_tick_waves(delta)
	# The diamonds turn and bob: looks only.
	for k in _marks:
		var gem = _marks[k].get("gem")
		if gem != null and is_instance_valid(gem):
			gem.rotation.y += delta * 2.4

# --- GHOST WHISPERER's ring ------------------------------------------------------------------------

## Under every alarmed phasing cat, a ring that shrinks to its next change of phase: teal
## while solid, pale while ethereal, still while it is held in a grab.
func _tick_whispers() -> void:
	var on := BlessingRules.level(BlessingRegistry.GHOST_WHISPERER) >= 1
	var seen := {}
	if on:
		for c in get_tree().get_nodes_in_group("cats"):
			if not is_instance_valid(c) or not c.is_alarmed():
				continue
			var phase = _phase_of(c)
			if phase == null:
				continue
			var id: int = c.get_instance_id()
			seen[id] = true
			var ring: MeshInstance3D = _rings.get(id)
			if ring == null or not is_instance_valid(ring):
				ring = _whisper_ring(c)
				_rings[id] = ring
			var f := clampf(phase.phase_left() / maxf(phase.phase_span(), 0.01), 0.05, 1.0)
			ring.scale = Vector3(0.35 + 0.65 * f, 1.0, 0.35 + 0.65 * f)
			var mat := ring.material_override as StandardMaterial3D
			mat.albedo_color = Color(WHISPER_ETHEREAL if phase.is_ethereal() else WHISPER_SOLID, 0.85)
	for id in _rings.keys():
		if not seen.has(id):
			var r = _rings[id]
			if is_instance_valid(r):
				r.queue_free()
			_rings.erase(id)

func _phase_of(c: Node) -> Object:
	for a in c.abilities:
		if a.has_method("phase_left"):
			return a
	return null

func _whisper_ring(c: Node3D) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "WhisperRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.72
	torus.rings = 32
	torus.ring_segments = 4
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 9
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.07, 0)
	c.add_child(ring)
	return ring

func whisper_rings() -> int:
	var n := 0
	for id in _rings:
		if is_instance_valid(_rings[id]):
			n += 1
	return n

# --- SALT CIRCLE's circle -----------------------------------------------------------------------------

## A faint ring of salt round the player at the protected radius — what is inside is safe.
func _tick_salt() -> void:
	var level := BlessingRules.level(BlessingRegistry.SALT_CIRCLE)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if level < 1 or player == null:
		if _salt != null and is_instance_valid(_salt):
			_salt.queue_free()
		_salt = null
		_salt_level = 0
		return
	if _salt == null or not is_instance_valid(_salt) or _salt_level != level:
		if _salt != null and is_instance_valid(_salt):
			_salt.queue_free()
		var r: float = BlessingRules.at(BlessingRules.SALT_RADIUS_M, BlessingRegistry.SALT_CIRCLE)
		_salt = MeshInstance3D.new()
		_salt.name = "SaltCircle"
		var torus := TorusMesh.new()
		torus.inner_radius = r - 0.06
		torus.outer_radius = r + 0.06
		torus.rings = 96
		torus.ring_segments = 3
		_salt.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(SALT_COLOUR, 0.13)       # a hint of the edge, not a wall
		_salt.material_override = mat
		_salt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_salt.scale = Vector3(1.0, 0.2, 1.0)
		add_child(_salt)
		_salt_level = level
	_salt.global_position = Vector3(player.global_position.x, 0.05, player.global_position.z)

# --- a ring of light at the pit, for the blasts ------------------------------------------------------

# Retained per-kind rings: gameplay shove/stun/slow and the accepted ledger
# receipt are already performed by the caller. A saturated lane refreshes its
# newest real wave; the heavy and consecrated colours can never evict each
# other. No per-offering mesh, material, tween or timer.
func _build_waves() -> void:
	var geometry:=Resources.torus(0.9,1.0)
	for colour in [BLAST_COLOUR,HALLOW_COLOUR]:
		var slots:Array[Dictionary]=[]
		for i in WAVES_PER_TYPE:
			var ring:=MeshInstance3D.new()
			ring.name="BlessingWave%s%d"%["Heavy" if colour==BLAST_COLOUR else "Hallow",i]
			ring.mesh=geometry
			var mat:=StandardMaterial3D.new()
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color=Color(colour,0.9)
			ring.material_override=mat
			ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.hide()
			add_child(ring)
			slots.append({"node":ring,"mat":mat,"colour":colour,"age":0.0,"radius":0.0,"serial":0})
		_waves[colour]=slots

func _wave(at: Vector3, r: float, colour: Color) -> void:
	var slots:Array=_waves.get(colour,[])
	if slots.is_empty():return
	var chosen:Dictionary={}
	for slot in slots:
		if not (slot.node as MeshInstance3D).visible:
			chosen=slot
			break
	if chosen.is_empty():
		for slot in slots:
			if chosen.is_empty() or int(slot.serial)>int(chosen.serial):chosen=slot
		r=maxf(r,float(chosen.radius))
		wave_merged+=1
	_wave_serial+=1
	wave_started+=1
	chosen.serial=_wave_serial;chosen.age=0.0;chosen.radius=r
	var ring:MeshInstance3D=chosen.node
	ring.global_position=Vector3(at.x,0.1,at.z)
	ring.scale=Vector3(1.0,0.2,1.0)
	(chosen.mat as StandardMaterial3D).albedo_color=Color(colour,0.9)
	ring.show()

func _tick_waves(delta: float) -> void:
	for slots in _waves.values():
		for slot in slots:
			var ring:MeshInstance3D=slot.node
			if not ring.visible:continue
			slot.age=float(slot.age)+delta
			if float(slot.age)>=WAVE_LIFE_S:
				ring.hide()
				continue
			var u:=clampf(float(slot.age)/WAVE_EXPAND_S,0.0,1.0)
			var size:=lerpf(1.0,float(slot.radius),1.0-pow(1.0-u,3.0))
			ring.scale=Vector3(size,0.2,size)
			(slot.mat as StandardMaterial3D).albedo_color=Color(slot.colour,0.9*(1.0-float(slot.age)/WAVE_LIFE_S))

func waves_showing() -> int:
	var n:=0
	for slots in _waves.values():
		for slot in slots:
			if (slot.node as MeshInstance3D).visible:n+=1
	return n

func _clear_waves() -> void:
	for slots in _waves.values():
		for slot in slots:
			(slot.node as MeshInstance3D).hide()
			slot.age=0.0
	_wave_serial=0;wave_started=0;wave_merged=0
