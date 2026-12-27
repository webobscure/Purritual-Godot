class_name CatchFeedback
extends Node3D
## How the catch reads. Presentation only: one exact player.catch_candidate(),
## the real committed catch timer and actual outcome signals. The observer never
## chooses another target, changes timing, predicts a failure or decides success.
##
## Three retained depth-tested ground meshes work in Compatibility as well as
## Forward+. A calm four-bracket reticle singles out the cat E would try to take;
## a brighter ring tightens on the committed target; a short outcome ring is
## followed by the truthful, temporary HUD reason on a real miss.

## The player's existing catch outcomes (player.gd CATCH_*), by name.
const Layers := preload("res://scripts/presentation/threat_layers.gd")
const CAUGHT := &"caught"
const NO_TARGET := &"no_target"
const ESCAPED := &"escaped"
const OUT_OF_RANGE := &"out_of_range"
const LOST := &"lost"
const INTERRUPTED := &"interrupted"

const CANDIDATE_RADIUS := 0.58
const CANDIDATE := Color(1.0, 0.90, 0.68, 0.78)
const WINDUP_FROM := 0.62
const WINDUP_TO := 0.30
const WINDUP := Color(1.0, 0.80, 0.48, 0.90)
const MARK_LIFT := 0.075
const MISS_S := 1.10
const FLASH_S := {
	CAUGHT: 0.24, ESCAPED: 0.32, OUT_OF_RANGE: 0.28,
	LOST: 0.18, NO_TARGET: 0.18, INTERRUPTED: 0.18,
}
const FLASH_COLOUR := {
	CAUGHT: Color(1.0, 0.95, 0.78, 1.0),
	ESCAPED: Color(0.56, 0.86, 1.0, 0.9),
	OUT_OF_RANGE: Color(0.78, 0.46, 0.26, 0.8),
	LOST: Color(0.62, 0.60, 0.66, 0.6),
	NO_TARGET: Color(0.62, 0.60, 0.66, 0.6),
	INTERRUPTED: Color(0.62, 0.60, 0.66, 0.6),
}

var player: Node3D
var state: StringName = &"hidden"
var _published_state: StringName = &""
var _candidate: MeshInstance3D
var _windup: MeshInstance3D
var _flash: MeshInstance3D
var _shown_on: Node3D = null
var _windup_target: Node3D = null
var _windup_total := 0.0
var _windup_left := 0.0
var _flash_kind: StringName = &""
var _flash_total := 0.0
var _flash_left := 0.0
var _flash_from := 0.3
var _flash_to := 0.7
var _miss_kind: StringName = &""
var _miss_left := 0.0
var _reset_blocked := false
var _t := 0.0

## The last actual outcome, and how many attempts were shown, for tests.
var last_outcome: StringName = &""
var outcomes_shown := 0

func _ready() -> void:
	top_level = true
	var brackets := _make_ring(true)
	var ring := _make_ring(false)
	_candidate = _mark("Candidate", brackets, CANDIDATE)
	_windup = _mark("Windup", ring, WINDUP)
	_flash = _mark("Outcome", ring, Color.WHITE)
	player.catch_started.connect(_on_started)
	player.catch_resolved.connect(_on_resolved)
	# Also initialize a HUD which outlives/was bound before this player.
	context_changed()

func _exit_tree() -> void:
	# A removed player may leave the HUD in place in a fixture. Do not clear
	# a newer player's already published cue if a replacement is alive.
	if state == &"hidden" or get_tree() == null:
		return
	for other in get_tree().get_nodes_in_group("player"):
		if other != player and is_instance_valid(other) and other.is_inside_tree() and not other.is_queued_for_deletion():
			return
	_set_state(&"hidden")

func _mark(label: String, geometry: Mesh, colour: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = geometry
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.vertex_color_use_as_albedo = true
	ink.vertex_color_is_srgb = true
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ink.albedo_color = colour
	node.material_override = ink
	node.visible = false
	add_child(node)
	return node

static func _place(mark: MeshInstance3D, at: Vector3, radius: float) -> void:
	mark.global_position = Vector3(at.x, MARK_LIFT, at.z)
	mark.scale = Vector3(radius, 1.0, radius)

static func _colour(mark: MeshInstance3D, colour: Color) -> void:
	(mark.material_override as StandardMaterial3D).albedo_color = colour

## The cat the candidate mark is under, or null. For tests.
func indicator_target() -> Node3D:
	return _shown_on if _candidate.visible and is_instance_valid(_shown_on) else null

func is_winding() -> bool:
	return _windup.visible

func is_flashing() -> bool:
	return _flash.visible

func _scene_context() -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and not player.is_queued_for_deletion() \
		and player._level_state == "HUNT" and player.control_enabled and player.health.is_alive()

func _pending() -> bool:
	return is_instance_valid(player) and player._catch_windup > 0.0

## Existing control, phase, pause and carry signals call this synchronously.
## A pause or brief lock hides the display but does not spend/cancel gameplay's
## committed catch. If the same-run attempt is still alive on resume, its cue
## comes back at the true remaining time.
func context_changed() -> void:
	if not _scene_context() or player._manual_aim_paused():
		_hide_all()
		return
	if player.is_carrying():
		_hide_for_carry()
		return
	_sync_intent()

## Same-player reset fixtures retain the original game's committed catch timer.
## Its old presentation must not reappear or publish a stale failure next run.
func reset() -> void:
	_reset_blocked = _pending()
	_windup_target = null
	_windup_total = 0.0
	_windup_left = 0.0
	_hide_all()

func clear() -> void:
	_hide_all()

func _hide_candidate() -> void:
	_candidate.visible = false
	_shown_on = null

func _clear_miss() -> void:
	_miss_kind = &""
	_miss_left = 0.0

func _hide_all() -> void:
	_hide_candidate()
	_windup.visible = false
	_flash.visible = false
	_flash_left = 0.0
	_clear_miss()
	_set_state(&"hidden")

func _hide_for_carry() -> void:
	_hide_candidate()
	_windup.visible = false
	_clear_miss()
	# A successful capture's tiny confirmation still fades at the player's
	# feet, as before. No ready/catching/failure text competes with E THROW.
	if _flash_kind != CAUGHT:
		_flash.visible = false
		_flash_left = 0.0
	_set_state(&"hidden")

func _on_started(target: Node3D, windup_ms: float) -> void:
	_reset_blocked = false
	_windup_target = target
	_windup_total = maxf(windup_ms / 1000.0, 0.0001)
	_windup_left = maxf(0.0, windup_ms / 1000.0)
	_hide_candidate()
	_flash.visible = false
	_flash_left = 0.0
	_clear_miss()
	# The old audio is tied to actual events, not whether the UI is visible.
	AudioManager.play("catch_reach")
	if not _scene_context() or player.is_carrying() or player._manual_aim_paused():
		_hide_all()
	elif windup_ms > 0.0 and _pending():
		_show_windup()
		_set_state(&"catching")
	else:
		# PURRING SNARE can resolve synchronously, with zero windup. Do not
		# invent a catch animation or timer for it.
		_windup.visible = false
		_set_state(&"hidden")

func _on_resolved(target: Node3D, outcome: StringName) -> void:
	var old_run := _reset_blocked
	_reset_blocked = false
	_windup.visible = false
	_windup_target = null
	_windup_left = 0.0
	_windup_total = 0.0
	_hide_candidate()
	_clear_miss()
	last_outcome = outcome
	outcomes_shown += 1
	# Preserve the old timing/rate limiting and number of sound requests.
	if outcome != CAUGHT:
		AudioManager.play("catch_miss")
	if old_run or outcome == INTERRUPTED or not _scene_context() or player._manual_aim_paused() \
			or (player.is_carrying() and outcome != CAUGHT):
		_hide_all()
		return

	var at: Vector3 = player.global_position + (-player.model_root.global_transform.basis.z) * 0.6
	_flash_from = 0.18
	_flash_to = 0.42
	if is_instance_valid(target) and outcome in [CAUGHT, ESCAPED, OUT_OF_RANGE]:
		at = target.global_position if outcome != CAUGHT else player.global_position
		_flash_from = 0.30 if outcome != CAUGHT else 0.4
		_flash_to = 0.80 if outcome == CAUGHT else 0.58
	_flash_kind = outcome
	_flash_total = float(FLASH_S.get(outcome, FLASH_S[LOST]))
	_flash_left = _flash_total
	_place(_flash, at, _flash_from)
	_colour(_flash, FLASH_COLOUR.get(outcome, FLASH_COLOUR[LOST]))
	_flash.visible = true
	if outcome in [NO_TARGET, ESCAPED, OUT_OF_RANGE, LOST]:
		_miss_kind = outcome
		_miss_left = MISS_S
		_set_state(outcome)
	else:
		_set_state(&"hidden")

func _process(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	_t += dt
	if not _scene_context() or player._manual_aim_paused():
		_hide_all()
		return
	_advance_flash(dt)
	if player.is_carrying():
		_hide_for_carry()
		return
	_miss_left = maxf(0.0, _miss_left - dt)
	if _miss_left <= 0.0:
		_clear_miss()
	_sync_intent()

func _sync_intent() -> void:
	if _reset_blocked:
		if _pending():
			_hide_all()
			return
		_reset_blocked = false
	if _pending():
		_hide_candidate()
		_show_windup()
		# Even if a target phases or disappears before the timer resolves,
		# the input is still committed. Only the resolution decides a miss.
		_set_state(&"catching")
		return
	_windup.visible = false
	_windup_target = null
	_windup_left = 0.0
	_windup_total = 0.0
	# This is the one existing exact candidate query. An ethereal nearest
	# available cat blocks E's choice; never select a second solid cat instead.
	var cat: Node3D = player.catch_candidate()
	_shown_on = cat
	_candidate.visible = is_instance_valid(cat)
	if _candidate.visible:
		_place(_candidate, cat.global_position, CANDIDATE_RADIUS)
		_colour(_candidate, Color(CANDIDATE, CANDIDATE.a if Accessibility.reduced else CANDIDATE.a * (0.85 + 0.15 * sin(_t * 4.0))))
	_set_state(_miss_kind if _miss_left > 0.0 else (&"ready" if _candidate.visible else &"hidden"))

func _show_windup() -> void:
	# Presentation observes the actual clock, not a second render-time timer.
	_windup_left = maxf(0.0, player._catch_windup / 1000.0)
	if _windup_total <= 0.0:
		_windup_total = maxf(_windup_left, 0.0001)
	var target = player._catch_target
	_windup_target = target if is_instance_valid(target) else null
	_windup.visible = is_instance_valid(_windup_target)
	if not _windup.visible:
		return
	var u := clampf(1.0 - _windup_left / _windup_total, 0.0, 1.0)
	_place(_windup, _windup_target.global_position, lerpf(WINDUP_FROM, WINDUP_TO, u))
	_colour(_windup, Color(WINDUP, lerpf(0.74, WINDUP.a, u)))

func _advance_flash(delta: float) -> void:
	if not _flash.visible:
		return
	_flash_left -= delta
	if _flash_left <= 0.0:
		_flash.visible = false
		return
	var u := clampf(1.0 - _flash_left / _flash_total, 0.0, 1.0)
	var r := lerpf(_flash_from, _flash_to, sqrt(u))
	_flash.scale = Vector3(r, 1.0, r)
	var colour: Color = FLASH_COLOUR.get(_flash_kind, FLASH_COLOUR[LOST])
	colour.a *= 1.0 - u
	# An escape flickers: it was there, then it was not.
	if not Accessibility.reduced and _flash_kind == ESCAPED and u < 0.7 and int(u * 8.0) % 2 == 1:
		colour.a = 0.0
	_colour(_flash, colour)

func _set_state(next: StringName) -> void:
	state = next
	if next != _published_state:
		_published_state = next
		Events.catch_feedback_changed.emit(next)

static func _make_ring(brackets: bool) -> ArrayMesh:
	# Paired bright outer edge / dark inset, still the same original outer
	# radius and four open brackets. Never a hostile full circle for candidate.
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	var arcs := 4 if brackets else 1
	var steps := 9 if brackets else 48
	var half_arc := deg_to_rad(26.0) if brackets else PI
	var inner := 0.80 if brackets else 0.82
	for i in arcs:
		var centre := float(i) * TAU / arcs
		for j in steps:
			var a := centre + lerpf(-half_arc, half_arc, float(j) / steps)
			var b := centre + lerpf(-half_arc, half_arc, float(j + 1) / steps)
			var p := Vector3(sin(a), 0.0, -cos(a))
			var q := Vector3(sin(b), 0.0, -cos(b))
			for v: Vector3 in [p,q,q*inner,p,q*inner,p*inner]:
				vertices.append(v)
				colours.append(Color.WHITE)
			# Inside original footprint only; adjacent rather than overdraw.
			for v: Vector3 in [p*inner,q*inner,q*.62,p*inner,q*.62,p*.62]:
				vertices.append(v)
				colours.append(Layers.CATCH_INSET)
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return geometry
