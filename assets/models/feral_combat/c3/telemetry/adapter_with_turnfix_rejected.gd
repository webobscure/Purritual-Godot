extends EnemyView
## Typed EnemyView seam, installed only by the D13-C scene after Enemy._ready().
const POSE = preload("res://scripts/dev/feral_combat_pose.gd")
var actor: Enemy
var pose: Node3D
var corpse := false
var corpse_age := 0.0
var strikes_seen := 0
var attack_sync_error := 0.0
var traces: Array[Dictionary] = []
var probe: Callable
var stats := {"pose_us":0, "calls":0}
var _last_state := ""
var _last_visual := ""
## D13-C2: walk <-> run must be wanted for this long before the gait changes (single-tick
## speed dips from steering/collision flapped the gait and reset paw supports).
const GAIT_HOLD_S := .06
var _gait: StringName = &"idle"
var _gait_pending := 0.0
var attack_turn_fix := false
var _after_attack := 0.0

func _ready() -> void:
	pose = POSE.new()
	# D13-C3 A/B: the review session may pick a variant; the dev scene alone keeps defaults.
	if Engine.has_meta(&"feral_c3_variant"):
		var v: String = Engine.get_meta(&"feral_c3_variant")
		pose.stale_goal_fix = v in ["hitfix", "both"]
		attack_turn_fix = v in ["turnfix", "both"]
	pose.name = "ApprovedB_ExternalMotion"
	pose.position.y = .006
	pose.floor_probe = probe
	add_child(pose)
	strikes_seen = actor.strike_count()

func flash() -> void:
	if corpse or not is_instance_valid(actor) or actor.health.hp <= 0: return
	pose.hit_event()
	traces.append({"event":"damage", "tick":Engine.get_physics_frames(), "frame":Engine.get_process_frames(), "game_state":actor.state_name()})

func calm() -> void:
	pass

func die() -> void:
	if corpse: return
	corpse = true
	pose.begin_death()
	traces.append({"event":"death", "tick":Engine.get_physics_frames(), "frame":Engine.get_process_frames()})
	# Keep only the presentation alive for the 2.2s clip. Original body removal at .42s,
	# collision disable, damage, rewards and terminal gameplay state stay untouched.
	reparent(get_tree().current_scene, true)

func _physics_process(delta: float) -> void:
	if not corpse: return
	corpse_age += delta
	pose.sample_motion(delta, Vector3.ZERO, &"death")
	stats.pose_us += pose.sample_us
	stats.calls += 1
	if corpse_age >= pose.player.get_animation(&"death").length + .3: queue_free()

func update(enemy: Enemy, delta: float) -> void:
	if corpse: return
	var displacement := enemy.get_position_delta() if enemy.active else Vector3.ZERO
	var planar := Vector2(displacement.x, displacement.z).length() / maxf(delta, .000001)
	var wanted: StringName = &"idle" if planar < .025 else (&"walk" if planar < .6 else &"run")
	if wanted in [&"walk", &"run"] and _gait in [&"walk", &"run"] and wanted != _gait:
		_gait_pending += delta
		if _gait_pending < GAIT_HOLD_S: wanted = _gait
		else: _gait_pending = 0.0
	else:
		_gait_pending = 0.0
	_gait = wanted
	var attack_sample := -1.0
	if enemy.state == Enemy.State.WINDUP:
		var progress := enemy.windup_progress()
		# Ash source manifest: anticipation ends .38s, strike reaches .50s.
		attack_sample = .38 * progress/.75 if progress < .75 else lerpf(.38,.50,(progress-.75)/.25)
	elif enemy.state == Enemy.State.RECOVER and enemy.strike_count() > 0:
		var progress := clampf(1.0 - enemy._timer / enemy.definition.recovery_ms, 0, 1)
		attack_sample = lerpf(.50, pose.player.get_animation(&"attack").length, progress)
	if not enemy.active: attack_sample = -1.0
	if enemy.strike_count() != strikes_seen:
		strikes_seen = enemy.strike_count()
		attack_sample = .50
		traces.append({"event":"strike", "tick":Engine.get_physics_frames(), "frame":Engine.get_process_frames(), "outcome":enemy.last_strike, "visual_sample":attack_sample})
	# Body/model_root facing remains gameplay-owned. Only the mesh's local yaw follows
	# measured locomotion; an attack illustrates the direction committed by _begin().
	# D13-C2: facing follows where the creature goes, not where a hit shoves it: the
	# knockback that moved the body this tick is taken out (read-only).
	var intent := displacement
	if enemy.active:
		intent -= enemy._knockback / pow(Enemy.KNOCKBACK_DECAY, delta * 60.0) * delta
	var direction := enemy.aim_dir() if attack_sample >= 0 else intent
	# D13-C3 (A/B, off by default): RECOVER holds the attack's facing while the body may
	# already be moving elsewhere; for 0.35 s after the attack ends the mesh catches up a
	# little faster (16/s instead of 10/s), only while it is more than 30 deg off. aim_dir
	# and every gameplay state are untouched; other turns keep 10/s.
	if attack_sample >= 0: _after_attack = .35
	else: _after_attack = maxf(0.0, _after_attack - delta)
	if direction.length_squared() > .000001 and pose.state != &"hit":
		var yaw := atan2(-direction.x, -direction.z)
		var target := wrapf(yaw - global_rotation.y, -PI, PI)
		var rate := 10.0
		if attack_turn_fix and attack_sample < 0 and _after_attack > 0 and absf(angle_difference(pose.rotation.y, target)) > deg_to_rad(30):
			rate = 16.0
		pose.rotation.y = lerp_angle(pose.rotation.y, target, minf(1,delta*rate))
	pose.sample_motion(delta, displacement, wanted, attack_sample)
	stats.pose_us += pose.sample_us
	stats.calls += 1
	var gs := enemy.state_name()
	if gs != _last_state or String(pose.state) != _last_visual:
		traces.append({"event":"state", "tick":Engine.get_physics_frames(), "frame":Engine.get_process_frames(), "game":gs, "visual":String(pose.state), "speed":planar})
		_last_state = gs
		_last_visual = String(pose.state)
