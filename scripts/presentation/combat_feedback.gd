class_name CombatFeedback
extends Node3D
## How the fight reads (Stage D5-C). Made by the level's Effects node; only listens and
## draws. Every response starts from what combat already decided:
##
##   AttackHitbox.hit_contact_landed  the paw connected (Health accepted the hit):
##                               warm sparks and a small mark at the near body rim
##   Events.ritual_contact_landed one cold mark for a real cast hit, even in a crowd
##   Events.enemy_hit_number     an enemy really lost health: its hit tone, rate-limited so a
##                               sweep through a crowd sounds once, not once per enemy
##   Events.enemy_died           an enemy really died (once — Enemy guards it): a ring on the
##                               ground in the enemy's own accent, sized by its body, and the
##                               death tone. Position, colour and size are copied at once;
##                               nothing keeps the enemy, which frees itself as before
##   player Health.damaged       the player really lost health (i-frames already refused the
##                               rest): a brief red edge on the screen, sparks thrown away
##                               from the attacker
##
## The weapons' own sparks (the Spirit Bolt's strike, the Sigil's cut) are theirs, drawn
## where they decide a hit. The enemy's own flash and recoil are EnemyView's.

const DEATH_RINGS := 6
const ImpactMarksScript := preload("res://scripts/presentation/impact_marks.gd")
const ArmamentFeedbackScript := preload("res://scripts/presentation/armament_feedback.gd")
## Effects' priorities, by value (Effects.Priority).
const FX_LOW := 0
const FX_MID := 1
const PAW := Color(1.0, 0.64, 0.26)
## Hits of this size or more read as strong (DamageNumbers draws them large and gold).
const STRONG_AT := 20
## The red edge: how strong at most, and how long it lasts.
const EDGE_MAX := 0.55
const EDGE_S := 0.35

var _rings: Array[Dictionary] = []
var _edge: ColorRect
var _edge_left := 0.0
var _edge_strength := 0.0
var _player: Node3D
var impact_marks: ImpactMarksScript
var armament_feedback: ArmamentFeedbackScript

## Counts, for tests and measurements.
var deaths_shown := 0
var player_hits_shown := 0
var paw_sparks := 0

static var _ring_tex: Array[GradientTexture2D] = []
static var _edge_sh: Shader

func _ready() -> void:
	for i in DEATH_RINGS:
		var d := Decal.new()
		d.texture_albedo = _ring_texture(false)
		d.texture_emission = _ring_texture(true)
		d.emission_energy = 1.6
		d.albedo_mix = 1.0
		d.upper_fade = 0.3
		d.lower_fade = 0.3
		d.cull_mask = 1
		d.visible = false
		d.top_level = true
		add_child(d)
		_rings.append({"node": d, "t": 0.0, "dur": 0.3, "r": 1.0, "serial": 0})
	var layer := CanvasLayer.new()
	# Above the 3D view, under the HUD (layer 1), the fade and the modals: the edge never
	# tints the health readout.
	layer.layer = 0
	add_child(layer)
	_edge = ColorRect.new()
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := ShaderMaterial.new()
	sh.shader = _edge_shader()
	_edge.material = sh
	_edge.visible = false
	layer.add_child(_edge)
	impact_marks = ImpactMarksScript.new()
	impact_marks.name = "ImpactMarks"
	add_child(impact_marks)
	armament_feedback = ArmamentFeedbackScript.new()
	armament_feedback.name = "ArmamentFeedback"
	add_child(armament_feedback)
	Accessibility.changed.connect(_sync_edge)
	Events.enemy_hit_number.connect(_on_enemy_hit)
	Events.enemy_died.connect(_on_enemy_died)
	Events.ritual_contact_landed.connect(_on_ritual_contact)

func _process(delta: float) -> void:
	_bind_player()
	for r in _rings:
		var d := r["node"] as Decal
		if not d.visible:
			continue
		r["t"] = float(r["t"]) + delta
		var u := float(r["t"]) / float(r["dur"])
		if u >= 1.0:
			d.visible = false
			continue
		var radius := float(r["r"]) * lerpf(0.5, 1.6, ease(u, 0.4))
		d.size = Vector3(radius * 2.0, 0.5, radius * 2.0)
		d.modulate.a = 0.85 * (1.0 - u)
	if _edge.visible:
		_edge_left -= delta
		if _edge_left <= 0.0:
			_edge.visible = false
		else:
			(_edge.material as ShaderMaterial).set_shader_parameter("strength", _edge_strength * (_edge_left / EDGE_S))

## The player of this clearing, found once it exists; its Health and swing are listened to.
func _bind_player() -> void:
	if is_instance_valid(_player):
		return
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		return
	var h: Health = _player.get_node_or_null("Health")
	if h != null:
		h.damaged.connect(_on_player_damaged)
	var area: AttackHitbox = _player.get_node_or_null("AttackArea")
	if area != null:
		area.hit_contact_landed.connect(_on_paw_contact)

func _effects() -> Node:
	return get_parent()

func _on_paw_contact(at: Vector3, away: Vector3, amount: int, run_number: int) -> void:
	if run_number != RunState.run_number:
		return
	var strong := amount >= STRONG_AT
	_effects().spark(at, PAW, away, 0.8 if strong else 0.45, FX_MID if strong else FX_LOW)
	paw_sparks += 1
	impact_marks.show_dagger(at, strong)

func _on_ritual_contact(at: Vector3, _away: Vector3, run_number: int) -> void:
	if run_number == RunState.run_number:
		impact_marks.show_ritual(at)

func _on_enemy_hit(_enemy: Node3D, amount: int) -> void:
	AudioManager.play("enemy_hit_strong" if amount >= STRONG_AT else "enemy_hit")

func _on_enemy_died(enemy: Node3D, _xp: int) -> void:
	if not is_instance_valid(enemy):
		return
	var at := enemy.global_position
	var colour: Color = Color.MEDIUM_PURPLE
	var radius := 0.5
	var e := enemy as Enemy
	if e != null:
		colour = e.definition.look.get("accent", colour)
		radius = e.definition.body_radius() + 0.35
	var slot: Dictionary = _rings[0]
	for r in _rings:
		if not (r["node"] as Decal).visible:
			slot = r
			break
		if int(r["serial"]) < int(slot["serial"]):
			slot = r
	deaths_shown += 1
	slot["serial"] = deaths_shown
	slot["t"] = 0.0
	slot["dur"] = 0.32
	slot["r"] = radius
	var d := slot["node"] as Decal
	d.modulate = Color(colour.lightened(0.25), 0.85)
	d.global_position = Vector3(at.x, at.y, at.z)
	d.size = Vector3(radius, 0.5, radius)
	d.visible = true
	AudioManager.play("enemy_death")

func _on_player_damaged(amount: int, _remaining: int, source: Node) -> void:
	player_hits_shown += 1
	var hp: Health = _player.get_node_or_null("Health") if is_instance_valid(_player) else null
	var share := clampf(float(amount) / float(maxi(1, hp.max_hp if hp != null else 10)), 0.0, 1.0)
	_edge_strength = lerpf(0.3, EDGE_MAX, sqrt(share))
	_edge_left = EDGE_S
	_edge.visible = not Accessibility.reduced
	(_edge.material as ShaderMaterial).set_shader_parameter("strength", _edge_strength)
	if is_instance_valid(_player):
		var from: Vector3 = Vector3.INF
		if is_instance_valid(source) and source is Node3D:
			from = (source as Node3D).global_position
		_effects().player_hit(_player.global_position + Vector3.UP * 1.0, from)

# Do not leave an old red overlay frozen behind the pause/settings panel.
func _sync_edge() -> void:
	if Accessibility.reduced:
		_edge_left = 0.0
		_edge.hide()

## Visible ring-edge strength now, for tests.
func edge_strength() -> float:
	return float((_edge.material as ShaderMaterial).get_shader_parameter("strength")) if _edge.visible else 0.0

## Death rings showing now, for tests.
func rings_showing() -> int:
	var n := 0
	for r in _rings:
		if (r["node"] as Decal).visible:
			n += 1
	return n

static func _edge_shader() -> Shader:
	if _edge_sh != null:
		return _edge_sh
	var s := Shader.new()
	s.code = """shader_type canvas_item;
// A red edge that fades toward the middle: the centre of the screen is never covered.
uniform float strength = 0.0;
void fragment() {
	vec2 d = abs(UV - 0.5) * 2.0;
	float edge = smoothstep(0.62, 1.05, max(d.x, d.y * 1.05));
	COLOR = vec4(0.62, 0.04, 0.06, edge * strength);
}
"""
	_edge_sh = s
	return s

## A ring: white with the ring's alpha for the albedo (no dark fringe), and the same faded to
## black for the emission (which ignores alpha).
static func _ring_texture(emission: bool) -> GradientTexture2D:
	if _ring_tex.is_empty():
		for premultiplied in [false, true]:
			var g := Gradient.new()
			g.offsets = PackedFloat32Array([0.0, 0.72, 0.86, 0.97, 1.0])
			var c := PackedColorArray()
			for v in [0.0, 0.0, 1.0, 0.0, 0.0]:
				c.append(Color(v, v, v, v) if premultiplied else Color(1, 1, 1, v))
			g.colors = c
			var t := GradientTexture2D.new()
			t.gradient = g
			t.fill = GradientTexture2D.FILL_RADIAL
			t.fill_from = Vector2(0.5, 0.5)
			t.fill_to = Vector2(1.0, 0.5)
			t.width = 128
			t.height = 128
			_ring_tex.append(t)
	return _ring_tex[1 if emission else 0]
