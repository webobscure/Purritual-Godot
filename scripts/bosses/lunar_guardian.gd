extends CharacterBody3D
## Trial-only Russian Blue boss. The committed profile is independent of model,
## future phases, previous waves, the player moving and eventual health changes.
signal hp_changed(hp: int, max_hp: int)
signal phase_changed(index: int, name: String)
signal state_changed(state_name: String)
signal defeated

const TellScript := preload("res://scripts/bosses/lunar_arc_tell.gd")
const GAP_OFFSET := deg_to_rad(68.0)
const WALK_CLEARANCE := .08
const SWEEP_STEPS := 5
@onready var model_root: Node3D = $ModelRoot
@onready var health: Health = $Health
var body_radius := Balance.LUNAR_GUARDIAN_RADIUS
var phase_index := 0
var _model: BossModel
var _target: Node3D
var _tell: TellScript
var _fight_active := false
var _state := "idle"
var _spawn_run := -1
var _left := 0.0
var _attack_wait := 0.0
var _commit: Dictionary = {}
var _wave_live := false
var _wave_attempted := false
var _wave_age := 0.0
var _previous_player := Vector3.ZERO
var volley_gap_side := 1.
var _prefer_left := true
var _last_band := Vector2.ZERO
# Alternation advances on actual release only; a phase change or an inquiry
# about the next profile cannot mutate the in-flight snapshot. Recovery and
# rest are captured even on cancellation before _commit is cleared.
var _next_narrow := false
var _committed_recovery := float(Balance.LUNAR_GUARDIAN_WAVE.recovery)
var _committed_interval := float(Balance.LUNAR_GUARDIAN_WAVE.interval)
var wave_releases := 0
var wave_attempts := 0
var wave_accepted_hits := 0

func _ready() -> void:
	add_to_group("boss")
	_spawn_run = RunState.run_number
	health.max_hp = Balance.LUNAR_GUARDIAN_HP
	health.hp = health.max_hp
	health.default_impact.connect(AudioManager.play_boss_impact)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	RunState.run_started.connect(_on_run_started)
	for child in model_root.get_children():
		if child is BossModel:
			_model = child
			break
	_tell = TellScript.new()
	_tell.name = "LunarCrescent"
	add_child(_tell)
	if is_instance_valid(_model):_model.set_phase_aura(Balance.LUNAR_GUARDIAN_AURA)
	_play(BossModel.STATE_IDLE)
	phase_changed.emit(0,phase_name())
	state_changed.emit(_state)
	hp_changed.emit(health.hp,health.max_hp)

func weapon_impulse(at: Vector3) -> Vector3:
	var origin: Vector3 = _commit.get("origin", global_position)
	var radial := Vector3(at.x - origin.x, 0., at.z - origin.z)
	var piercing := StringName(_commit.get("kind", &"wide")) == &"narrow"
	return radial.normalized() * (Balance.PIERCING_VOLLEY_PUSH if piercing else Balance.VOLLEY_PUSH)

func boss_id() -> StringName:return &"lunar_guardian"
func boss_marker_height() -> float:return Balance.LUNAR_GUARDIAN_HEIGHT+.48
## Read-only phase clock for presentation. Each committed phase spans one unit.
func attack_progress() -> float:
	if not _wave_live and _state != "recovery": return -1.
	match _state:
		"arc_windup": return 1. - _left / float(_commit.windup)
		"arc_active": return 1. + _wave_age * float(_commit.speed) / (float(_commit.limit) - float(_commit.start))
		"recovery": return 3. - _left / _committed_recovery
	return -1.

func current_state_name() -> String:return _state
func phase_name() -> String:return Balance.LUNAR_GUARDIAN_RHYTHM_NAME if phase_index>0 else "THE LUNAR GUARDIAN"
func preferred_range() -> float:return Balance.LUNAR_GUARDIAN_PREFERRED
func phase_speed() -> float:return Balance.LUNAR_GUARDIAN_SPEED
## Pure next-commit query; never consumes an alternation or any RNG.
func wave_profile() -> Dictionary:
	return (Balance.LUNAR_GUARDIAN_NARROW_WAVE if phase_index>0 and _next_narrow else Balance.LUNAR_GUARDIAN_WAVE).duplicate()

func _wave_aura(kind: StringName) -> Color:
	return Balance.LUNAR_GUARDIAN_NARROW_AURA if kind==&"narrow" else Balance.LUNAR_GUARDIAN_AURA
func committed_wave() -> Dictionary:return _commit.duplicate()
func active_band() -> Vector2:return _last_band
func get_target() -> Node3D:return _target if is_instance_valid(_target) else null

func _play(state: String, seconds: float = 0.0) -> void:
	if is_instance_valid(_model):_model.play_state(state,seconds*1000.)

func _set_state(next: String) -> void:
	if next==_state:return
	_state = next
	state_changed.emit(next)

func set_fight_active(on: bool) -> void:
	if _state=="defeat":return
	_fight_active = on and health.is_alive() and _spawn_run==RunState.run_number
	velocity = Vector3.ZERO
	show_telegraph(false)
	_left = 0.
	var next:=wave_profile()
	_committed_recovery=float(next.recovery)
	_committed_interval=float(next.interval)
	_attack_wait = _committed_interval
	_set_state("idle")
	_play(BossModel.STATE_IDLE)

## Cancellation closes gameplay authority before hiding its presentation.
func show_telegraph(on: bool) -> void:
	if on:return
	_wave_live = false
	_last_band = Vector2.ZERO
	_commit.clear()
	if is_instance_valid(_tell):_tell.hide_tell()

func _on_run_started() -> void:
	if RunState.run_number!=_spawn_run:set_fight_active(false)

func _can_fight() -> bool:
	return _fight_active and health.is_alive() and _spawn_run==RunState.run_number and not get_tree().paused

func _physics_process(delta: float) -> void:
	if not _can_fight():return
	if not is_instance_valid(_target):_target = get_tree().get_first_node_in_group("player") as Node3D
	var target := get_target()
	if target==null or target.is_queued_for_deletion():
		set_fight_active(false)
		return
	var h := target.get_node_or_null("Health") as Health
	if h==null or not h.is_alive():
		set_fight_active(false)
		return
	match _state:
		"idle", "chase":_tick_approach(target,delta)
		"arc_windup":
			if not _wave_live:
				_begin_recovery(_committed_recovery)
				return
			AudioManager.weapon_windup("bow_draw", _left, delta)
			_left = maxf(0.,_left-delta)
			_tell.set_progress(1.-_left/float(_commit.windup))
			if _left<=0.:_release()
		"arc_active":_step_wave(delta)
		"recovery":
			_left=maxf(0.,_left-delta)
			if _left<=0.:
				_attack_wait=_committed_interval
				_set_state("idle")
				_play(BossModel.STATE_IDLE)

func _tick_approach(target: Node3D, delta: float) -> void:
	var flat := target.global_position-global_position
	flat.y=0.
	var distance := flat.length()
	if is_instance_valid(_model) and distance>.001:_model.set_facing(atan2(-flat.x,-flat.z),delta)
	# Readiness is a clock, not a reward for the player standing still.
	# Holding a legal outer melee orbit used to freeze this clock forever
	# while the Guardian kept chasing. Tick ONCE in either approach state;
	# a ready actor within attack reach freezes the usual visible wave.
	_attack_wait=maxf(0.,_attack_wait-delta)
	if _attack_wait<=0. and distance<=Balance.LUNAR_GUARDIAN_COMMIT_AT:
		_begin_wave()
		return
	var chase := distance>Balance.LUNAR_GUARDIAN_CHASE_AT or (_state=="chase" and distance>preferred_range())
	if chase:
		if _state!="chase":
			_set_state("chase")
			_play(BossModel.STATE_CHASE)
		var wish := World.steer(global_position,flat,body_radius,2.8)*phase_speed()
		velocity.x=move_toward(velocity.x,wish.x,14.*delta)
		velocity.z=move_toward(velocity.z,wish.z,14.*delta)
		velocity.y=0.
		move_and_slide()
		return
	if _state=="chase":
		_set_state("idle")
		_play(BossModel.STATE_IDLE)
	velocity=Vector3.ZERO

## Candidate safety is checked against the real walking capsule, real world
## bounds and obstacle field, not just a point or a visual gap. If neither
## lateral direction is reachable in the warning, leave the player's bearing
## open instead. No random stream or retargeting after admission.
func _walkable_gap(target: CharacterBody3D, origin: Vector3, heading: float, windup: float) -> bool:
	var from := target.global_position
	from.y=0.
	var radius := Balance.player_radius()
	var distance := maxf(from.distance_to(origin),body_radius+radius+.14)
	var destination := origin+Vector3(cos(heading),0.,sin(heading))*distance
	var motion := destination-from
	if motion.length()>Balance.player_speed()*maxf(0.,windup-.25)*.85:return false
	for i in range(1,9):
		var point := from.lerp(destination,float(i)/8.)
		if point.distance_to(origin)<body_radius+radius+WALK_CLEARANCE or not World.is_free(point,radius+WALK_CLEARANCE):return false
	var transform := target.global_transform
	transform.origin.y+=.025
	return not target.test_move(transform,motion,null,.002,false)

func _choose_gap(target: CharacterBody3D, origin: Vector3, windup: float, side_offset: float = GAP_OFFSET) -> float:
	var toward := target.global_position-origin
	var heading := atan2(toward.z,toward.x) if Vector2(toward.x,toward.z).length()>.001 else 0.
	var first := side_offset if _prefer_left else -side_offset
	_prefer_left=not _prefer_left
	for offset in [first,-first]:
		var candidate: float=heading+offset
		if _walkable_gap(target,origin,candidate,windup):return candidate
	return heading

func _begin_wave() -> void:
	if not _can_fight() or _state not in ["idle","chase"]:return
	var target := get_target() as CharacterBody3D
	if not is_instance_valid(target) or target.is_queued_for_deletion():return
	velocity=Vector3.ZERO
	_commit=wave_profile()
	_commit.origin=Vector3(global_position.x,0.,global_position.z)
	_commit.heading=_choose_gap(target,_commit.origin,float(_commit.windup),float(_commit.get("gap_offset",GAP_OFFSET)))
	_committed_recovery=float(_commit.recovery)
	_committed_interval=float(_commit.interval)
	_wave_live=true
	_wave_age=0.
	_wave_attempted=false
	_last_band=Vector2.ZERO
	_left=float(_commit.windup)
	_set_state("arc_windup")
	if not _can_fight() or _state!="arc_windup" or not _wave_live:return
	if is_instance_valid(_model):
		if _model.has_method("set_wave_variant"):_model.call("set_wave_variant",StringName(_commit.kind))
		_model.set_phase_aura(_wave_aura(StringName(_commit.kind)))
		var toward := target.global_position-global_position
		# A zero side signals the centred gap fallback to the archer.
		var gap := Vector3(cos(_commit.heading),0.,sin(_commit.heading))
		var side := toward.normalized().cross(gap).y
		volley_gap_side = 0. if absf(side) < .01 else signf(side)
		_model.set_facing(atan2(-toward.x,-toward.z),1.)
	_play(BossModel.STATE_WINDUP,_left)
	_tell.begin(_commit.origin,float(_commit.heading),float(_commit.gap_half),float(_commit.start),float(_commit.limit),
		_wave_aura(StringName(_commit.kind)),float(_commit.thickness),StringName(_commit.kind))
	if _tell.is_visible_in_tree(): AudioManager.play_warning("warn_arc_narrow" if _commit.kind==&"narrow" else "warn_arc_wide",self)

func _release() -> void:
	if not _can_fight() or not _wave_live or _state!="arc_windup" or get_target()==null:return
	_previous_player=_target.global_position
	_set_state("arc_active")
	if not _can_fight() or _state!="arc_active" or not _wave_live:return
	# A disappearing warning cannot release unseen. This also guards
	# synchronous callbacks on the state/feedback signals from consuming a
	# rhythm slot after the actor was cancelled or the run ended.
	if not is_instance_valid(_tell) or not _tell.is_visible_in_tree() or _tell.mode!=_tell.Mode.WINDUP:
		show_telegraph(false)
		return
	var duration := (float(_commit.limit)-float(_commit.start))/float(_commit.speed)
	_play(BossModel.STATE_RELEASE,duration)
	AudioManager.play("bow_loose")
	Events.camera_shake.emit(.25)
	if not _can_fight() or _state!="arc_active" or not _wave_live:return
	if not is_instance_valid(_tell) or not _tell.is_visible_in_tree() or _tell.mode!=_tell.Mode.WINDUP:
		show_telegraph(false)
		return
	# Only the genuinely emitted visible wave advances the next choice.
	# A cancelled warning or accepted phase change cannot rewrite it.
	wave_releases+=1
	if phase_index>0:_next_narrow=StringName(_commit.kind)==&"wide"
	_mark_and_test(float(_commit.start),minf(float(_commit.limit),float(_commit.start)+float(_commit.thickness)))

func _step_wave(delta: float) -> void:
	if not _wave_live:
		_begin_recovery(_committed_recovery)
		return
	var last_back := minf(float(_commit.limit),float(_commit.start)+_wave_age*float(_commit.speed))
	# The last swept strip was visible for one actual physics interval. Once
	# it is gone, there is no further collision attempt, even at its old edge.
	if is_equal_approx(last_back,float(_commit.limit)) or last_back>=float(_commit.limit):
		_begin_recovery(_committed_recovery)
		return
	_wave_age=minf(_wave_age+maxf(delta,0.),(float(_commit.limit)-float(_commit.start))/float(_commit.speed))
	var front := minf(float(_commit.limit),float(_commit.start)+_wave_age*float(_commit.speed)+float(_commit.thickness))
	_mark_and_test(last_back,front)

func _mark_and_test(inner: float, outer: float) -> void:
	if not is_instance_valid(_tell) or not _tell.is_visible_in_tree() or _tell.mode==_tell.Mode.HIDDEN:
		show_telegraph(false)
		return
	_last_band=Vector2(inner,outer)
	_tell.mark_active(inner,outer)
	_try_wave_hit(inner,outer)

func _begin_recovery(duration: float) -> void:
	show_telegraph(false)
	_left=duration
	_set_state("recovery")
	_play(BossModel.STATE_RECOVERY,_left)

## Exact nearest point of a closed annular sector to the player's horizontal
## capsule center. If the center lies in its angular gap, the nearest point
## must lie on either of the two finite radial lips (not the whole circle).
static func circle_overlaps_arc(at: Vector3, radius: float, origin: Vector3, inner: float, outer: float, heading: float, half: float) -> bool:
	if not at.is_finite() or not origin.is_finite() or not is_finite(radius) or not is_finite(inner) or not is_finite(outer) \
			or not is_finite(heading) or not is_finite(half) or radius<0. or inner<0. or outer<=inner or half<=0. or half>=PI:return false
	var q := Vector2(at.x-origin.x,at.z-origin.z)
	var d := q.length()
	var offset := absf(wrapf(q.angle()-heading,-PI,PI))
	if offset>=half:
		return d+radius>=inner and d-radius<=outer
	for side in [-1.,1.]:
		var a: float=heading+half*side
		var lip := Vector2(cos(a),sin(a))
		var nearest := lip*clampf(q.dot(lip),inner,outer)
		if q.distance_squared_to(nearest)<=radius*radius:return true
	return false

func _try_wave_hit(inner: float, outer: float) -> void:
	if not _wave_live or _state!="arc_active" or not _can_fight():return
	var target := get_target()
	if target==null or target.is_queued_for_deletion() or not target.is_in_group("player"):return
	var now := target.global_position
	var previous := _previous_player
	_previous_player=now
	if _wave_attempted:return
	var h := target.get_node_or_null("Health") as Health
	if h==null or not h.is_alive():return
	# Bounded sampling over actual last/current foot center. The visible band
	# is this same tick's swept interval, so no undisplayed radial extension.
	for i in range(SWEEP_STEPS+1):
		var at := previous.lerp(now,float(i)/SWEEP_STEPS)
		if not circle_overlaps_arc(at,Balance.player_radius(),_commit.origin,inner,outer,float(_commit.heading),float(_commit.gap_half)):continue
		_wave_attempted=true
		wave_attempts+=1
		if h.apply_described_damage(Balance.LUNAR_GUARDIAN_DAMAGE,self,&"lunar_guardian",&"lunar_arc",_spawn_run) and RunState.run_number==_spawn_run:wave_accepted_hits+=1
		return

func _on_damaged(amount: int, remaining: int, _source: Node) -> void:
	hp_changed.emit(remaining,health.max_hp)
	Events.damage_number.emit(global_position+Vector3.UP*Balance.LUNAR_GUARDIAN_HEIGHT,amount,Palette.DAMAGE_BOSS)
	Events.camera_shake.emit(.18)
	Events.hit_stop.emit(Balance.HIT_STOP_SMALL_MS)
	# Health.damaged is emitted only after a real accepted hit. Merely
	# querying HP, healing, rejected i-frame hits or a preview cannot open
	# the rhythm. Do not recolour, retarget, shorten or accelerate this wave.
	if remaining>0 and health.is_alive() and _spawn_run==RunState.run_number and _state!="defeat":
		if phase_index==0 and float(remaining)<=float(health.max_hp)*Balance.LUNAR_GUARDIAN_RHYTHM_HP:
			phase_index=1
			_next_narrow=true
			phase_changed.emit(phase_index,phase_name())
		if is_instance_valid(_model):_model.flash_hit()

func _on_died() -> void:
	if _state=="defeat":return
	_fight_active=false
	velocity=Vector3.ZERO
	show_telegraph(false)
	hp_changed.emit(0,health.max_hp)
	_set_state("defeat")
	_play(BossModel.STATE_DEFEAT,Balance.BOSS_DEFEAT_COLLAPSE_MS/1000.)
	AudioManager.play("boss_defeat")
	Events.camera_shake.emit(.9)
	defeated.emit()
