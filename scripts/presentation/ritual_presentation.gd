class_name RitualPresentation
extends Node3D
## How the ritual reads (Stage D5-B). A child of the RitualPit that only listens and looks:
## it never awards energy, counts an offering, crosses a threshold or summons anything. Every
## effect starts from an event the gameplay code already raises after it has decided:
##
##   Events.cat_sacrificed   an offering the pit accepted (after its duplicate guard, its
##                           energy and the ledger) — never a miss, a refusal or a repeat
##   Events.blessing_taken   a Blessing chosen; shown once the blessing screen's pause ends
##   RitualHarmony.ready     read each frame; its rise is the Harmony milestone
##   Events.ritual_complete  the final offering is in; the sigils align
##   Events.boss_summon_started  the summon itself; the energy collapses into the pit
##
## Two layers:
##   sigils   two rings of glyphs on the ground around the pit, following a smoothed copy of
##            the pit's own fraction(): dormant and faint at rest, plainer from a quarter,
##            a second counter-turning ring from half, a heartbeat from three quarters,
##            still and aligned once the ritual is complete
##   effects  a fixed pool of three slots (ground ring, light pillar, motes, light), shared
##            by every kind of moment and parameterised by it. A new moment takes a free slot,
##            or the slot of a lower-or-equal priority moment (the oldest); otherwise it is
##            dropped. Priorities follow the stage's hierarchy: summon and completion 5,
##            Blessing 4, Harmony 3, a high-value offering 2, an ordinary one 1.
##
## An offering's look comes from the species' own data: its colour from its look's glow (the
## ritual's warm light when it has none), its breadth from its look's scale, its weight from
## the energy it actually gave against the ritual's target — a restrained square root, so a
## Golden reads larger than a Normal without being eight times anything.

const GiftResponse := preload("res://scripts/presentation/altar_gift_response.gd")
const SLOTS := 3
const BLESSING_PRIORITY := 4
const HARMONY_PRIORITY := 3
const RITUAL_PRIORITY := 5
## An offering of this share of the target or more weighs 1.
const FULL_WEIGHT_SHARE := 0.16
const HIGH_VALUE_WEIGHT := 0.7
## The most motes one moment can use (the Blessing's 28).
const MOTES := 28

var pit: Node3D

var _sigil: Decal
var _sigil_outer: Decal
var _shown: float = 0.0
var _t: float = 0.0
var _aligned: bool = false
var _collapsed: bool = false
var _collapse: float = 0.0
var _next_serial: int = 0
var _emphasis: float = 0.0
var _slots: Array[Dictionary] = []
var _gift_response: GiftResponse
var _pending_blessing: bool = false
var _harmony_was_ready: bool = false
var _harmony_seen: bool = false

## Counts, for tests and measurements.
var started: Dictionary = {}
var dropped: int = 0

static var _sigil_textures: Array[ImageTexture] = []
static var _thin_rings: Array[GradientTexture2D] = []

func _ready() -> void:
	var r: float = pit.pit_radius
	_sigil = _ground(_sigil_tex(), r + 0.95, Palette.RITUAL_RUNE)
	_sigil_outer = _ground(_sigil_tex(), r + 4.35, Palette.RITUAL_WARM)
	# A new run builds a new clearing, pit and presentation: nothing here carries over.
	for i in SLOTS:
		_slots.append(_make_slot(i))
	_gift_response = GiftResponse.new()
	_gift_response.name = "AltarGiftResponse"
	_gift_response.pit = pit
	add_child(_gift_response)
	Events.cat_sacrificed.connect(_on_sacrificed)
	Events.blessing_taken.connect(func(_id: StringName, _lv: int) -> void: _pending_blessing = true)
	Events.ritual_complete.connect(_on_complete)
	Events.boss_summon_started.connect(_on_summon)
	Accessibility.changed.connect(_sync_active_moments)

func _sync_active_moments() -> void:
	for slot in _slots:
		if slot["busy"]:
			_update_slot(slot, 0.0)
			# Old particles may already be frozen at their former brightness.
			if Accessibility.reduced: (slot["motes"] as GPUParticles3D).hide()

## Only the pit's post-ledger accepted transaction calls this. Keep legacy
## event-driven ring/pillar choreography, sound and HUD completely unchanged.
func accept_gift_receipt(run_id: int, id: int, species: StringName, effect: StringName,
		source: StringName, sequence: int) -> void:
	_gift_response.accept_receipt(run_id, id, species, effect, source, sequence)

# --- moments ------------------------------------------------------------------------------

## The pit accepted `cat`; `energy` is what it actually gave. A snapshot is taken now — the
## cat is queued for deletion as the pit finishes, and nothing here keeps it.
func _on_sacrificed(cat: Node3D, energy: int) -> void:
	var at := pit.global_position
	var colour := Palette.RITUAL_CHARGED
	var breadth := 1.0
	if is_instance_valid(cat):
		at = cat.global_position
		var d: CatDefinition = cat.get("definition")
		if d != null:
			colour = d.look.get("glow", colour)
			breadth = (d.look.get("scale", Vector3.ONE) as Vector3).x
	# A dark accent (the Black Cat's violet) is lifted enough to show on dark ground.
	if colour.get_luminance() < 0.35:
		colour = colour.lerp(Color.WHITE, 0.3)
	var w := offering_weight(energy)
	_start(&"offering", 2 if w >= HIGH_VALUE_WEIGHT else 1, {
		"at": at, "colour": colour, "breadth": breadth, "weight": w,
		"duration": 0.55 + 0.35 * w, "ring_to": pit.pit_radius * (1.5 + 1.5 * w) * breadth,
		"pillar": 1.6 + 3.0 * w, "motes": int(round(8.0 + 16.0 * w)), "light": 5.0 + 9.0 * w})

## The weight an offering's energy gives its effect, 0.35..1 for the game's species.
func offering_weight(energy: int) -> float:
	var full := maxf(1.0, float(pit.target_energy) * FULL_WEIGHT_SHARE)
	return clampf(sqrt(float(energy) / full), 0.2, 1.0)

func _blessing() -> void:
	_emphasis = 1.0
	_start(&"blessing", BLESSING_PRIORITY, {
		"at": pit.global_position, "colour": Palette.MAGIC_VIOLET, "breadth": 1.0, "weight": 1.0,
		"duration": 1.3, "ring_to": pit.pit_radius * 3.6, "pillar": 6.5, "motes": 28, "light": 16.0,
		"rings": 2})
	AudioManager.play("blessing_cue")

func _harmony() -> void:
	_start(&"harmony", HARMONY_PRIORITY, {
		"at": pit.global_position, "colour": SpectralDecoy.BONE, "breadth": 1.0, "weight": 0.6,
		"duration": 0.9, "ring_to": pit.pit_radius * 2.0, "pillar": 0.0, "motes": 0, "light": 3.0,
		"rings": 2, "from": pit.pit_radius * 1.3})
	AudioManager.play("harmony_ready")

func _on_complete() -> void:
	_aligned = true
	_start(&"complete", RITUAL_PRIORITY, {
		"at": pit.global_position, "colour": Palette.RITUAL_CHARGED, "breadth": 1.0, "weight": 1.0,
		"duration": 1.0, "from": pit.pit_radius * 4.5, "ring_to": pit.pit_radius * 0.6, "pillar": 0.0,
		"motes": 0, "light": 12.0})

func _on_summon() -> void:
	_collapsed = true
	_collapse = 1.0
	_start(&"summon", RITUAL_PRIORITY, {
		"at": pit.global_position, "colour": Palette.MAGIC_VIOLET, "breadth": 1.0, "weight": 1.0,
		"duration": 1.2, "from": pit.pit_radius * 0.5, "ring_to": pit.pit_radius * 6.5, "pillar": 8.0,
		"motes": 0, "light": 20.0})

# --- the pool -----------------------------------------------------------------------------

func _start(kind: StringName, priority: int, p: Dictionary) -> void:
	var slot := _take(priority)
	if slot.is_empty():
		dropped += 1
		return
	slot["kind"] = kind
	slot["priority"] = priority
	slot["t"] = 0.0
	_next_serial += 1
	slot["serial"] = _next_serial
	slot["p"] = p
	started[kind] = int(started.get(kind, 0)) + 1
	var at: Vector3 = p["at"]
	var root: Node3D = slot["root"]
	root.visible = true
	root.global_position = Vector3(pit.global_position.x, 0.0, pit.global_position.z)
	var colour: Color = p["colour"]
	# Ordinary offerings now read from the true post-ledger inlay response on the altar.
	# Keep pool receipts/priorities/parameters; no wide ring, column, flash or extra motes.
	var engraved:=kind==&"offering"
	(slot["ring"] as Decal).visible=not engraved
	(slot["ring"] as Decal).modulate = Color(colour, 0.0)
	(slot["pillar_mat"] as StandardMaterial3D).albedo_color = Color(colour.r, colour.g, colour.b, 0.0)
	(slot["pillar_mat"] as StandardMaterial3D).emission = colour
	(slot["pillar"] as MeshInstance3D).visible = not engraved and float(p["pillar"]) > 0.0
	var light := slot["light"] as OmniLight3D
	light.light_color = colour
	light.light_energy = 0.0
	light.global_position = at + Vector3(0, 0.8, 0)
	var motes := slot["motes"] as GPUParticles3D
	motes.visible = not engraved and int(p["motes"]) > 0
	if engraved:motes.emitting=false
	if not engraved and int(p["motes"]) > 0:
		# The buffer is sized once (MOTES); each moment uses its share of it.
		motes.amount_ratio = clampf(float(p["motes"]) / float(MOTES), 0.0, 1.0) * (0.30 if Accessibility.reduced else 1.0)
		motes.global_position = at
		var mm := slot["motes_mat"] as StandardMaterial3D
		mm.albedo_color = colour.lightened(0.3)
		mm.emission = colour.lightened(0.3)
		(motes.process_material as ParticleProcessMaterial).gravity = Vector3(0, -7.0, 0) if kind != &"blessing" else Vector3(0, 5.0, 0)
		motes.restart()
		motes.emitting = true

func _take(priority: int) -> Dictionary:
	var victim: Dictionary = {}
	for s in _slots:
		if not s["busy"]:
			s["busy"] = true
			return s
		if int(s["priority"]) > priority:
			continue
		if victim.is_empty() or int(s["priority"]) < int(victim["priority"]) \
				or (int(s["priority"]) == int(victim["priority"]) and int(s["serial"]) < int(victim["serial"])):
			victim = s
	return victim

func _free(s: Dictionary) -> void:
	s["busy"] = false
	s["kind"] = &""
	s["priority"] = 0
	(s["root"] as Node3D).visible = false
	(s["motes"] as GPUParticles3D).emitting = false

## What is showing: [kind, priority] per busy slot. For tests.
func active_effects() -> Array:
	var out := []
	for s in _slots:
		if s["busy"]:
			out.append([s["kind"], s["priority"]])
	return out

## The params of the newest effect of `kind`, or {}. For tests.
func last_params(kind: StringName) -> Dictionary:
	var best: Dictionary = {}
	for s in _slots:
		if s["busy"] and s["kind"] == kind and (best.is_empty() or int(s["serial"]) > int(best["serial"])):
			best = s
	return best.get("p", {})

# --- every frame --------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if _pending_blessing and not get_tree().paused:
		_pending_blessing = false
		_blessing()
	_watch_harmony()
	_update_sigils(delta)
	for s in _slots:
		if s["busy"]:
			_update_slot(s, delta)

func _watch_harmony() -> void:
	var ledger: RitualLedger = RunState.ledger
	var charged: bool = ledger != null and ledger.harmony != null and ledger.harmony.ready
	if _harmony_seen and charged and not _harmony_was_ready:
		_harmony()
	_harmony_was_ready = charged
	_harmony_seen = true

## The pit's own progress, eased so a burst of offerings — or a Golden — reads as a rise,
## not a jump.
func _update_sigils(delta: float) -> void:
	var target_f: float = pit.fraction()
	_shown = move_toward(_shown, target_f, delta * (0.9 if target_f > _shown else 2.0))
	_emphasis = maxf(0.0, _emphasis - delta * 0.8)
	var f := _shown
	var beat := 0.0
	if f > 0.75 and not _aligned and not Accessibility.reduced:
		beat = smoothstep(0.75, 0.99, f) * (0.5 + 0.5 * sin(_t * TAU * 1.2))
	var breathe := .5 if Accessibility.reduced else 0.5 + 0.5 * sin(_t * 1.1)
	var inner_a := 0.10 + 0.06 * breathe + smoothstep(0.25, 0.5, f) * 0.22 + 0.18 * beat
	var outer_a := smoothstep(0.5, 0.75, f) * (0.10 + 0.05 * breathe) + 0.08 * beat
	var energy := 0.5 + f * 1.4 + beat * 1.2 + _emphasis * 1.5
	if _aligned:
		inner_a = 0.55
		outer_a = 0.25
		energy = 3.2
	# After the summon the energy has gone into the god: the sigils fade out and stay out.
	if _collapsed:
		_collapse = maxf(0.0, _collapse - delta * 0.9)
		inner_a *= _collapse
		outer_a *= _collapse
	var spin := 0.0 if _aligned or Accessibility.reduced else 0.05 + f * 0.25
	_sigil.rotation.y = wrapf(_sigil.rotation.y + delta * spin, 0.0, TAU) if not _aligned \
		else lerp_angle(_sigil.rotation.y, 0.0, minf(1.0, delta * 3.0))
	_sigil_outer.rotation.y = wrapf(_sigil_outer.rotation.y - delta * spin * 0.6, 0.0, TAU) if not _aligned \
		else lerp_angle(_sigil_outer.rotation.y, 0.0, minf(1.0, delta * 3.0))
	_sigil.modulate.a = inner_a * (.62 if not _aligned else 1.)
	_sigil.emission_energy = energy
	_sigil_outer.modulate.a = outer_a * (.62 if not _aligned else 1.)
	_sigil_outer.emission_energy = energy * 0.5
	_sigil_outer.visible = outer_a > 0.005
	_sigil.visible = inner_a > 0.005

## The ritual's visual band from the eased fraction: 0 dormant, 1 a quarter, 2 half,
## 3 three quarters, 4 complete. Visual only; nothing reads it but tests.
func band() -> int:
	if _aligned: return 4
	return clampi(int(floor(_shown * 4.0)), 0, 3)

func shown_fraction() -> float:
	return _shown

func is_outer_sigil_shown() -> bool:
	return _sigil_outer.visible and _sigil_outer.modulate.a > 0.01

func _update_slot(s: Dictionary, delta: float) -> void:
	var p: Dictionary = s["p"]
	s["t"] = float(s["t"]) + delta
	var dur: float = p["duration"]
	var u: float = clampf(float(s["t"]) / dur, 0.0, 1.0)
	if u >= 1.0:
		_free(s)
		return
	if s["kind"]==&"offering":return
	# Anticipation: a brief hold before the response, then out and away.
	var a := smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.45, 1.0, u)) * Accessibility.flash_gain()
	var from: float = p.get("from", pit.pit_radius * 0.55)
	var to: float = p["ring_to"]
	var ring_u := ease(clampf((u - 0.08) / 0.92, 0.0, 1.0), 0.4)
	if int(p.get("rings", 1)) > 1 and not Accessibility.reduced:
		ring_u = fmod(ring_u * 2.0, 1.0)
	var r := lerpf(from, to, ring_u)
	var ring := s["ring"] as Decal
	ring.size = Vector3(r * 2.0, 0.6, r * 2.0)
	ring.emission_energy = 2.2 * Accessibility.flash_gain()
	ring.modulate.a = a * (0.55 + 0.35 * float(p["weight"]))
	var colour: Color = p["colour"]
	var pillar := s["pillar"] as MeshInstance3D
	if pillar.visible:
		var h: float = p["pillar"]
		var width: float = 0.22 + 0.18 * float(p["breadth"]) * float(p["weight"])
		pillar.scale = Vector3(width, h * (0.3 + 0.7 * ease(u, 0.3)), width)
		pillar.position.y = pillar.scale.y * 0.5 - 0.6
		(s["pillar_mat"] as StandardMaterial3D).albedo_color = Color(colour.r, colour.g, colour.b, 0.24 * a)
	(s["light"] as OmniLight3D).light_energy = float(p["light"]) * a
	(s["light"] as OmniLight3D).omni_range = 5.0 + 4.0 * float(p["weight"])

# --- construction -------------------------------------------------------------------------

func _make_slot(i: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "RitualEffect%d" % i
	root.visible = false
	add_child(root)
	root.top_level = true
	# A thin ring, so a wide wave stays a line rather than a band.
	var ring := Decal.new()
	ring.texture_albedo = _thin_ring_tex(false)
	ring.texture_emission = _thin_ring_tex(true)
	ring.emission_energy = 2.2
	ring.albedo_mix = 1.0
	ring.size = Vector3(2.0, 0.6, 2.0)
	ring.upper_fade = 0.3
	ring.lower_fade = 0.3
	ring.cull_mask = 1
	root.add_child(ring)
	var pillar := MeshInstance3D.new()
	pillar.mesh = Resources.cylinder(1.0, 1.0, 1.0, 16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 1.5
	pillar.material_override = mat
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pillar)
	var light := OmniLight3D.new()
	light.light_energy = 0.0
	light.shadow_enabled = false
	root.add_child(light)
	var motes := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.6
	pm.radial_accel_min = -6.0
	pm.radial_accel_max = -3.0
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	motes.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.04
	mesh.height = 0.08
	mesh.radial_segments = 5
	mesh.rings = 3
	motes.draw_pass_1 = mesh
	# Its own material: each moment colours its motes.
	var mm := StandardMaterial3D.new()
	mm.emission_enabled = true
	mm.emission_energy_multiplier = 3.0
	motes.material_override = mm
	motes.one_shot = true
	motes.explosiveness = 0.85
	motes.lifetime = 0.7
	motes.amount = MOTES
	motes.emitting = false
	motes.local_coords = false
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(motes)
	return {"root": root, "ring": ring, "pillar": pillar, "pillar_mat": mat, "light": light, "motes": motes, "motes_mat": mm,
		"busy": false, "kind": &"", "priority": 0, "t": 0.0, "serial": 0, "p": {}}

func _ground(textures: Array, radius: float, colour: Color) -> Decal:
	var d := Decal.new()
	d.texture_albedo = textures[0]
	d.texture_emission = textures[1]
	d.modulate = Color(colour.r, colour.g, colour.b, 0.0)
	d.emission_energy = 0.6
	d.albedo_mix = 1.0
	d.size = Vector3(radius * 2.0, 0.6, radius * 2.0)
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	d.cull_mask = 1
	add_child(d)
	return d

## A thin line at the outer edge. Two versions: white with the line's alpha, for the albedo
## (no dark fringe), and the same faded to black, for the emission (which ignores alpha, so a
## white transparent edge would glow).
static func _thin_ring_tex(emission: bool) -> GradientTexture2D:
	if _thin_rings.is_empty():
		for premultiplied in [false, true]:
			var g := Gradient.new()
			g.offsets = PackedFloat32Array([0.0, 0.88, 0.94, 0.985, 1.0])
			var c := PackedColorArray()
			for v in [0.0, 0.0, 1.0, 0.0, 0.0]:
				c.append(Color(v, v, v, v) if premultiplied else Color(1, 1, 1, v))
			g.colors = c
			var t := GradientTexture2D.new()
			t.gradient = g
			t.fill = GradientTexture2D.FILL_RADIAL
			t.fill_from = Vector2(0.5, 0.5)
			t.fill_to = Vector2(1.0, 0.5)
			t.width = 256
			t.height = 256
			_thin_rings.append(t)
	return _thin_rings[1 if emission else 0]

## A ring of glyphs: two thin circles and, between them, alternating long and short marks
## with a dot between each pair. Drawn once per process and shared; only the band where the
## glyphs are is computed. Returned as [albedo (white, alpha), emission (faded to black)].
static func _sigil_tex() -> Array:
	if not _sigil_textures.is_empty():
		return _sigil_textures
	var n := 256
	var marks := 24
	var alpha := PackedByteArray()
	alpha.resize(n * n)
	for y in n:
		var py := (float(y) + 0.5) / n * 2.0 - 1.0
		for x in n:
			var px := (float(x) + 0.5) / n * 2.0 - 1.0
			var r := sqrt(px * px + py * py)
			if r < 0.78 or r > 0.98:
				continue
			var v := maxf(1.0 - absf(r - 0.95) / 0.012, 1.0 - absf(r - 0.80) / 0.008)
			var turns := fposmod(atan2(py, px) / TAU * marks, float(marks))
			var k := int(turns)
			var a := turns - float(k)
			var top := 0.92 if k % 2 == 0 else 0.87
			if r > 0.82 and r < top and absf(a - 0.5) < 0.06:
				v = 1.0
			# A dot between each pair of marks.
			if k % 2 == 1 and r > 0.855 and r < 0.885 and (a < 0.05 or a > 0.95):
				v = maxf(v, 0.8)
			alpha[y * n + x] = int(clampf(v, 0.0, 1.0) * 255.0)
	var albedo := PackedByteArray()
	var glow := PackedByteArray()
	albedo.resize(n * n * 4)
	glow.resize(n * n * 4)
	for i in n * n:
		var v := alpha[i]
		albedo[i * 4] = 255
		albedo[i * 4 + 1] = 255
		albedo[i * 4 + 2] = 255
		albedo[i * 4 + 3] = v
		glow[i * 4] = v
		glow[i * 4 + 1] = v
		glow[i * 4 + 2] = v
		glow[i * 4 + 3] = v
	for data in [albedo, glow]:
		var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)
		img.generate_mipmaps()
		_sigil_textures.append(ImageTexture.create_from_image(img))
	return _sigil_textures
