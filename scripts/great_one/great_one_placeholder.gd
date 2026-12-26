extends BossModel
## Temporary THE GREAT ONE, assembled from primitives.
##
## No longer used by the game: scenes/entities/great_one.tscn now holds GreatOneModel,
## the rigged model from tools/build_great_one.py, behind the same BossModel seam. Kept
## because it is the reference the rigged model's clips were timed against.
##
## Reference is the accepted production artwork (great_one_idle / _hit / _phase / _defeat /
## _paw_windup). Those sheets are NOT imported — they are used only for proportion, palette
## and personality:
##
##   very fluffy, cream with ginger accents, enormous and round, heavy
##   Scottish Fold: ears folded FORWARD and DOWN, never upright
##   large plume tail, amber eyes, small pink-brown nose
##   permanently unimpressed
##
## The whole point of the experiment lives here: ONE model, posed by many animations.
## Six states, one face. Nothing below is duplicated per state.

const BREATH_PERIOD := TAU / (Balance.BOSS_BREATH_RATE_PER_MS * 1000.0)  # ~2.856 s, as in 2D

var _rig: Node3D
var _body: Node3D
var _head: Node3D
var _paw_pivot: Node3D
var _paw_tip: Node3D
var _tail_pivot: Node3D
var _anim: AnimationPlayer
var _aura_lights: Array[OmniLight3D] = []
var _eye_materials: Array[StandardMaterial3D] = []
var _fur_materials: Array[StandardMaterial3D] = []
var _flash_left: float = 0.0
var _breath: float = 0.0
var _idle_t: float = 0.0
var _ear_flick: float = 0.0
var _ears: Array[Node3D] = []
var _jowls: Array[Node3D] = []
var _jowl_rest: Array[float] = []
var _current_state: String = ""

func _ready() -> void:
	_build()
	_build_animations()
	play_state(STATE_IDLE)

func _process(delta: float) -> void:
	# Breath runs underneath every state, matching the 2D build's breathRatePerMs so the
	# idle reads at the same tempo it always has.
	if _current_state == STATE_IDLE:
		_breath += delta
		var b := sin(_breath * TAU / BREATH_PERIOD)
		_body.scale = Vector3(1.0 + b * 0.018, 1.0 - b * 0.022, 1.0 + b * 0.018)
	_secondary(delta)
	if _flash_left > 0.0:
		_flash_left = maxf(0.0, _flash_left - delta * 1000.0)
		var k := _flash_left / Balance.BOSS_HIT_REACTION_MS
		for mat in _fur_materials:
			mat.emission_enabled = true
			mat.emission = Color(1, 1, 1)
			mat.emission_energy_multiplier = k * 0.9 * Accessibility.flash_gain()
		if _flash_left == 0.0:
			for mat in _fur_materials:
				mat.emission_enabled = false

## Secondary motion layered on top of the AnimationPlayer clips.
##
## The clips own the primary pose and the timing contract; this adds the small, continuous
## life that makes a placeholder read as a creature — ear twitches, tail drift, a head that
## tracks the player, jowls that wobble when the body moves. None of it is read by
## gameplay, and none of it changes a clip's length.
func _secondary(delta: float) -> void:
	_idle_t += delta
	match _current_state:
		STATE_IDLE:
			# Slow tail drift and an occasional ear flick — a very large cat, bored.
			_tail_pivot.rotation.y = lerpf(_tail_pivot.rotation.y, sin(_idle_t * 0.5) * 0.30, 2.0 * delta)
			_ear_flick = maxf(0.0, _ear_flick - delta)
			if _ear_flick <= 0.0 and randf() < 0.004:
				_ear_flick = 0.35
			var flick: float = sin(_ear_flick * 18.0) * 0.30 if _ear_flick > 0.0 else 0.0
			for i in range(_ears.size()):
				var side := -1.0 if i == 0 else 1.0
				_ears[i].rotation.z = lerpf(_ears[i].rotation.z, 0.30 * side + flick * side, 8.0 * delta)
			_look_at_player(delta, 1.0)
		STATE_WINDUP:
			# Ears flatten, tail goes rigid and low. The body language of a strike coming.
			for i in range(_ears.size()):
				var s2 := -1.0 if i == 0 else 1.0
				_ears[i].rotation.z = lerpf(_ears[i].rotation.z, 0.62 * s2, 9.0 * delta)
				_ears[i].rotation.x = lerpf(_ears[i].rotation.x, 0.45, 9.0 * delta)
			_tail_pivot.rotation.y = lerpf(_tail_pivot.rotation.y, 0.0, 8.0 * delta)
			_look_at_player(delta, 2.2)
		STATE_RELEASE:
			# Everything whips the other way.
			_tail_pivot.rotation.y = lerpf(_tail_pivot.rotation.y, -0.55, 14.0 * delta)
			for ear in _ears:
				ear.rotation.x = lerpf(ear.rotation.x, 0.55, 14.0 * delta)
		STATE_HIT:
			for ear in _ears:
				ear.rotation.x = lerpf(ear.rotation.x, 0.70, 18.0 * delta)
		STATE_DEFEAT:
			for ear in _ears:
				ear.rotation.x = lerpf(ear.rotation.x, 0.85, 3.0 * delta)
			_tail_pivot.rotation.y = lerpf(_tail_pivot.rotation.y, 0.0, 1.5 * delta)
		_:
			for i in range(_ears.size()):
				var s3 := -1.0 if i == 0 else 1.0
				_ears[i].rotation.z = lerpf(_ears[i].rotation.z, 0.30 * s3, 6.0 * delta)
				_ears[i].rotation.x = lerpf(_ears[i].rotation.x, 0.0, 6.0 * delta)

	# Jowls lag behind the body: the cheapest way to sell mass.
	var body_yaw := _body.rotation.y
	for i in range(_jowls.size()):
		var lag := -body_yaw * 0.35
		_jowls[i].rotation.y = lerpf(_jowls[i].rotation.y, lag, 5.0 * delta)
		_jowls[i].position.y = lerpf(_jowls[i].position.y, _jowl_rest[i] - absf(body_yaw) * 0.08, 5.0 * delta)

## The head tracks the player a little. `weight` scales how intently.
func _look_at_player(delta: float, weight: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or _head == null:
		return
	var to_player := player.global_position - _head.global_position
	var local := global_transform.basis.inverse() * to_player
	var yaw: float = clampf(atan2(-local.x, -local.z) * 0.35 * weight, -0.45, 0.45)
	var pitch: float = clampf(-local.y * 0.04 * weight, -0.12, 0.30)
	_head.rotation.y = lerp_angle(_head.rotation.y, yaw, 3.0 * delta)
	_head.rotation.x = lerpf(_head.rotation.x, pitch, 3.0 * delta)

# --- BossModel contract ---------------------------------------------------------------

func play_state(state: String, duration_ms: float = 0.0) -> void:
	if _anim == null or not _anim.has_animation(state):
		return
	_current_state = state
	var speed := 1.0
	if duration_ms > 0.0:
		var clip := _anim.get_animation(state)
		if clip != null and clip.length > 0.0:
			speed = clip.length / (duration_ms / 1000.0)
	_anim.play(state, -1.0, speed)

func paw_tip_position() -> Vector3:
	return _paw_tip.global_position if _paw_tip != null else global_position

func set_facing(yaw: float, delta: float) -> void:
	rotation.y = lerp_angle(rotation.y, yaw, clampf(6.0 * delta, 0.0, 1.0))

func set_phase_aura(colour: Color) -> void:
	for light in _aura_lights:
		light.light_color = colour
	for mat in _eye_materials:
		# Eyes stay amber; the phase colour only bleeds in. Tinting the cream fur would
		# destroy the likeness, which is exactly the note in the 2D BossTypes comment.
		mat.emission = Palette.GREAT_ONE_EYES.lerp(colour, 0.35)

func flash_hit() -> void:
	_flash_left = Balance.BOSS_HIT_REACTION_MS

# --- construction ---------------------------------------------------------------------

## Fur materials are mutated at runtime by the hit flash, so they must NOT come from the
## shared cache — flashing a shared material would flash every object using that colour.
func _fur(colour: Color) -> StandardMaterial3D:
	var mat := Stylized.unique_material(colour, 0.98)
	_fur_materials.append(mat)
	return mat

func _mesh(node: MeshInstance3D, colour: Color) -> MeshInstance3D:
	node.material_override = _fur(colour)
	return node

func _build() -> void:
	var cream := Palette.GREAT_ONE_BODY
	var ginger := Palette.GREAT_ONE_ACCENT
	var pale := Palette.GREAT_ONE_MUZZLE

	_rig = Node3D.new(); _rig.name = "Rig"; add_child(_rig)
	_body = Node3D.new(); _body.name = "Body"; _rig.add_child(_body)

	# --- body: a sitting cat is a big low sphere plus a chest, not a capsule -----------
	Stylized.place(_body, _mesh(Stylized.sphere(1.85, cream, 20, 28), cream),
		Vector3(0, 1.75, 0.25), Vector3(1.0, 0.92, 1.05))
	# Chest ruff, paler — the 2D art's brightest mass and the thing that reads at distance.
	Stylized.place(_body, _mesh(Stylized.sphere(1.30, pale, 16, 24), pale),
		Vector3(0, 1.55, -1.05), Vector3(1.05, 0.95, 0.75))
	# Haunches.
	for side in [-1.0, 1.0]:
		Stylized.place(_body, _mesh(Stylized.sphere(0.95, cream), cream),
			Vector3(1.15 * side, 0.85, 0.75), Vector3(0.9, 0.85, 1.1))
	# Ginger saddle: the accent colour, kept on the back where it will not fight the face.
	Stylized.place(_body, _mesh(Stylized.sphere(1.55, ginger), ginger),
		Vector3(0, 2.35, 0.55), Vector3(0.92, 0.55, 0.95))

	# --- tail: a plume, on its own pivot ----------------------------------------------
	_tail_pivot = Node3D.new(); _tail_pivot.name = "TailPivot"; _body.add_child(_tail_pivot)
	_tail_pivot.position = Vector3(0.0, 0.95, 1.65)
	for i in range(5):
		var t := float(i) / 4.0
		Stylized.place(_tail_pivot, _mesh(Stylized.sphere(0.55 - t * 0.12, cream.lerp(ginger, t * 0.5)), cream),
			Vector3(0.0, t * 0.55, 0.35 + t * 0.85), Vector3(1.0, 1.0, 1.15))

	# --- resting front legs ------------------------------------------------------------
	for side in [-1.0, 1.0]:
		Stylized.place(_body, _mesh(Stylized.capsule(0.34, 1.25, pale), pale),
			Vector3(0.78 * side, 0.62, -1.35), Vector3.ONE, Vector3(0.12, 0.0, 0.0))
		Stylized.place(_body, _mesh(Stylized.sphere(0.40, pale), pale), Vector3(0.78 * side, 0.22, -1.78))

	# --- striking paw: its own pivot at the shoulder ------------------------------------
	_paw_pivot = Node3D.new(); _paw_pivot.name = "FrontPawPivot"; _body.add_child(_paw_pivot)
	_paw_pivot.position = Vector3(-0.95, 1.95, -0.85)
	Stylized.place(_paw_pivot, _mesh(Stylized.capsule(0.38, 1.70, cream), cream),
		Vector3(0.0, -0.70, -0.25), Vector3.ONE, Vector3(0.22, 0.0, 0.0))
	var paw := _mesh(Stylized.sphere(0.52, pale), pale)
	Stylized.place(_paw_pivot, paw, Vector3(0.0, -1.48, -0.55), Vector3(1.0, 0.85, 1.1))
	# Toe beans, because the joke is that this is an ordinary cat.
	for i in range(4):
		var a := -0.5 + float(i) * 0.33
		Stylized.place(_paw_pivot, _mesh(Stylized.sphere(0.13, Palette.GREAT_ONE_NOSE), Palette.GREAT_ONE_NOSE),
			Vector3(sin(a) * 0.33, -1.62, -0.95 + cos(a) * 0.06))
	_paw_tip = Node3D.new(); _paw_tip.name = "PawTip"; _paw_pivot.add_child(_paw_tip)
	_paw_tip.position = Vector3(0.0, -1.62, -1.05)

	# --- head --------------------------------------------------------------------------
	_head = Node3D.new(); _head.name = "Head"; _body.add_child(_head)
	_head.position = Vector3(0.0, 3.15, -0.85)
	Stylized.place(_head, _mesh(Stylized.sphere(1.15, cream, 18, 26), cream), Vector3.ZERO, Vector3(1.12, 1.0, 1.0))
	# Cheek floof on pivots — the wide, round Scottish Fold face, and the mass that wobbles.
	for side in [-1.0, 1.0]:
		var jowl := Node3D.new()
		_head.add_child(jowl)
		jowl.position = Vector3(0.82 * side, -0.24, 0.05)
		Stylized.place(jowl, _mesh(Stylized.sphere(0.62, cream), cream), Vector3.ZERO)
		_jowls.append(jowl)
		_jowl_rest.append(jowl.position.y)
	# Muzzle and chin, paler.
	Stylized.place(_head, _mesh(Stylized.sphere(0.52, pale), pale), Vector3(0.0, -0.38, -0.78), Vector3(1.25, 0.82, 0.85))
	# Nose.
	Stylized.place(_head, _mesh(Stylized.sphere(0.14, Palette.GREAT_ONE_NOSE), Palette.GREAT_ONE_NOSE),
		Vector3(0.0, -0.20, -1.16), Vector3(1.2, 0.85, 0.8))
	# FOLDED ears on pivots: forward and down, flat to the skull. The single most
	# identifying feature of the character, and the one that flicks and flattens.
	for side in [-1.0, 1.0]:
		var ear := Node3D.new()
		_head.add_child(ear)
		ear.position = Vector3(0.70 * side, 0.72, -0.16)
		ear.rotation = Vector3(0.75, 0.0, 0.30 * side)
		Stylized.place(ear, _mesh(Stylized.sphere(0.34, ginger), ginger), Vector3.ZERO, Vector3(1.0, 0.45, 0.85))
		# Inner ear, a shade warmer.
		Stylized.place(ear, _mesh(Stylized.sphere(0.20, Palette.GREAT_ONE_NOSE), Palette.GREAT_ONE_NOSE),
			Vector3(0, -0.04, -0.14), Vector3(0.9, 0.35, 0.7))
		_ears.append(ear)
	# Brow ridges — where the permanent irritation actually lives.
	for side in [-1.0, 1.0]:
		Stylized.place(_head, _mesh(Stylized.sphere(0.34, ginger), ginger),
			Vector3(0.38 * side, 0.32, -0.88), Vector3(1.3, 0.34, 0.55), Vector3(0.0, 0.0, -0.32 * side))
	# Amber eyes, half-lidded.
	for side in [-1.0, 1.0]:
		var eye := Stylized.sphere(0.20, Palette.GREAT_ONE_EYES, 10, 14)
		var eye_mat := Stylized.unique_emissive(Palette.GREAT_ONE_EYES, 1.5)
		eye.material_override = eye_mat
		_eye_materials.append(eye_mat)
		Stylized.place(_head, eye, Vector3(0.38 * side, 0.06, -0.94), Vector3(1.0, 0.62, 1.0))
		# Upper lid, cream, pushed down over the eye. This is the grumpy read.
		Stylized.place(_head, _mesh(Stylized.sphere(0.24, cream), cream),
			Vector3(0.38 * side, 0.20, -0.92), Vector3(1.05, 0.55, 0.9))

	# Contact shadow. Large and soft — the single strongest cue that this thing has weight.
	var shadow := BlobShadow.create(3.4, 0.72)
	add_child(shadow)
	shadow.position = Vector3(0, 0.08, 0.25)

	# --- aura: two low lights, recoloured per phase -------------------------------------
	for side in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.light_color = Balance.PHASES[0]["aura"]
		light.light_energy = 2.2
		light.omni_range = 7.0
		light.shadow_enabled = false
		_body.add_child(light)
		light.position = Vector3(1.6 * side, 1.4, -0.5)
		_aura_lights.append(light)

# --- animation ------------------------------------------------------------------------

func _track(anim: Animation, path: String) -> int:
	var idx := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(idx, NodePath(path))
	anim.value_track_set_update_mode(idx, Animation.UPDATE_CONTINUOUS)
	anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_CUBIC)
	return idx

## Every clip poses the SAME rig. There is no per-state geometry anywhere in this file —
## that is the property the 2D pipeline could not hold, and the reason for the experiment.
func _build_animations() -> void:
	_anim = AnimationPlayer.new()
	_anim.name = "AnimationPlayer"
	add_child(_anim)
	var lib := AnimationLibrary.new()

	var paw := "Rig/Body/FrontPawPivot:rotation"
	var body := "Rig/Body:rotation"
	var tail := "Rig/Body/TailPivot:rotation"
	var head := "Rig/Body/Head:rotation"

	# idle — breath is applied in _process; this holds the neutral pose and sways the tail.
	var idle := Animation.new()
	idle.length = BREATH_PERIOD
	idle.loop_mode = Animation.LOOP_LINEAR
	var it := _track(idle, tail)
	idle.track_insert_key(it, 0.0, Vector3(0, 0, 0))
	idle.track_insert_key(it, BREATH_PERIOD * 0.5, Vector3(0, 0.22, 0))
	idle.track_insert_key(it, BREATH_PERIOD, Vector3(0, 0, 0))
	var ih := _track(idle, head)
	idle.track_insert_key(ih, 0.0, Vector3(0, 0, 0))
	idle.track_insert_key(ih, BREATH_PERIOD * 0.5, Vector3(0.03, 0.05, 0))
	idle.track_insert_key(ih, BREATH_PERIOD, Vector3(0, 0, 0))
	lib.add_animation(STATE_IDLE, idle)

	# windup — paw lifts and cocks back, body leans away. Length is the phase telegraph;
	# gameplay stretches it via play_state(duration_ms), never by editing this clip.
	var windup := Animation.new()
	windup.length = Balance.PHASES[0]["telegraph_ms"] / 1000.0
	var wp := _track(windup, paw)
	windup.track_insert_key(wp, 0.0, Vector3(0, 0, 0))
	windup.track_insert_key(wp, windup.length * 0.55, Vector3(-1.05, -0.25, -0.35))
	windup.track_insert_key(wp, windup.length, Vector3(-1.35, -0.30, -0.45))
	var wb := _track(windup, body)
	windup.track_insert_key(wb, 0.0, Vector3(0, 0, 0))
	windup.track_insert_key(wb, windup.length * 0.7, Vector3(-0.06, 0.16, 0.05))
	windup.track_insert_key(wb, windup.length, Vector3(-0.08, 0.20, 0.07))
	lib.add_animation(STATE_WINDUP, windup)

	# release — 500 ms, matching the 2D contract (8 frames @ 16 fps). Contact is at t=0,
	# exactly as frame 0 of the sheet was required to be the maximum-extension pose.
	var release := Animation.new()
	release.length = Balance.PAW_RELEASE_MS / 1000.0
	var rp := _track(release, paw)
	release.track_insert_key(rp, 0.0, Vector3(-1.35, -0.30, -0.45))
	release.track_insert_key(rp, 0.10, Vector3(0.95, 0.35, 0.30))   # the strike
	release.track_insert_key(rp, 0.26, Vector3(1.15, 0.45, 0.35))   # overshoot
	release.track_insert_key(rp, release.length, Vector3(0.80, 0.30, 0.22))
	var rb := _track(release, body)
	release.track_insert_key(rb, 0.0, Vector3(-0.08, 0.20, 0.07))
	release.track_insert_key(rb, 0.10, Vector3(0.10, -0.26, -0.08))
	release.track_insert_key(rb, release.length, Vector3(0.05, -0.18, -0.05))
	var rt := _track(release, tail)
	release.track_insert_key(rt, 0.0, Vector3(0, 0, 0))
	release.track_insert_key(rt, 0.12, Vector3(-0.35, -0.45, 0))
	release.track_insert_key(rt, release.length, Vector3(0, -0.2, 0))
	lib.add_animation(STATE_RELEASE, release)

	# recovery — paw retracts, body settles back to neutral.
	var recovery := Animation.new()
	recovery.length = Balance.PAW_RECOVERY_MS / 1000.0
	var cp := _track(recovery, paw)
	recovery.track_insert_key(cp, 0.0, Vector3(0.80, 0.30, 0.22))
	recovery.track_insert_key(cp, recovery.length, Vector3(0, 0, 0))
	var cb := _track(recovery, body)
	recovery.track_insert_key(cb, 0.0, Vector3(0.05, -0.18, -0.05))
	recovery.track_insert_key(cb, recovery.length, Vector3(0, 0, 0))
	var ct := _track(recovery, tail)
	recovery.track_insert_key(ct, 0.0, Vector3(0, -0.2, 0))
	recovery.track_insert_key(ct, recovery.length, Vector3(0, 0, 0))
	lib.add_animation(STATE_RECOVERY, recovery)

	# hit — 140 ms, the same window the 2D hitReactionMs defines.
	var hit := Animation.new()
	hit.length = Balance.BOSS_HIT_REACTION_MS / 1000.0
	var hb := _track(hit, "Rig/Body:scale")
	hit.track_insert_key(hb, 0.0, Vector3(1, 1, 1))
	hit.track_insert_key(hb, hit.length * 0.4, Vector3(1.06, 0.92, 1.06))
	hit.track_insert_key(hb, hit.length, Vector3(1, 1, 1))
	var hh := _track(hit, head)
	hit.track_insert_key(hh, 0.0, Vector3(0, 0, 0))
	hit.track_insert_key(hh, hit.length * 0.4, Vector3(0.14, 0, 0))
	hit.track_insert_key(hh, hit.length, Vector3(0, 0, 0))
	lib.add_animation(STATE_HIT, hit)

	# defeat — 1800 ms collapse, matching defeatCollapseMs.
	var defeat := Animation.new()
	defeat.length = Balance.BOSS_DEFEAT_COLLAPSE_MS / 1000.0
	var db := _track(defeat, body)
	defeat.track_insert_key(db, 0.0, Vector3(0, 0, 0))
	defeat.track_insert_key(db, defeat.length * 0.35, Vector3(-0.18, 0.1, 0.35))
	defeat.track_insert_key(db, defeat.length, Vector3(0.25, 0.15, 1.35))
	var ds := _track(defeat, "Rig/Body:scale")
	defeat.track_insert_key(ds, 0.0, Vector3(1, 1, 1))
	defeat.track_insert_key(ds, defeat.length, Vector3(1.18, 0.62, 1.12))
	var dh := _track(defeat, head)
	defeat.track_insert_key(dh, 0.0, Vector3(0, 0, 0))
	defeat.track_insert_key(dh, defeat.length, Vector3(0.45, 0.2, 0))
	lib.add_animation(STATE_DEFEAT, defeat)

	_anim.add_animation_library("", lib)
