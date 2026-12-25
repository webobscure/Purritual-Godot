extends Node3D
## D15-H: prove the per-instance ritual gesture on the production rig and gameplay.
## The pose-isolation checks step two equal AnimationTrees at exactly the same game
## delta, one with the ritual and one without. Lifecycle checks use the shipped stage,
## actual Health/carry and RitualCast instead of inventing gameplay for an animation.
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const DT := 1.0 / 60.0
const CLIPS := {"idle": 2.0, "walk": 0.667, "run": 0.333, "dash": 0.333, "attack": 0.417, "hit": 0.333,
	"carry": 1.0, "offer": 0.583, "death": 1.25}
const LOOPED := ["idle", "walk", "run", "dash", "carry"]
const BONES := ["root", "foot_L", "foot_R", "hips", "spine", "arm_L", "arm_R", "dagger", "head", "hood_tip",
	"scarf_1", "scarf_2", "scarf_3"]
const EXCLUDED := ["root", "foot_L", "foot_R", "hips", "spine", "arm_R", "dagger"]

var checks := 0
var failures := 0
var main: Node
var p: CharacterBody3D
var view: PlayerView
var swings: Array = []
var hit_amounts: Array[int] = []

func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s%s" % ["PASS" if ok else "FAIL", label, "   " + detail if detail else ""])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	print("=== RITUAL GESTURE ===")
	await _rig_and_filters()
	await _lifecycle()
	await _carry_and_interruptions()
	await _dispose()
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _rot(v: PlayerView, bone: String) -> Quaternion:
	return v.skeleton.get_bone_pose_rotation(v.skeleton.find_bone(bone))

func _angle(a: Quaternion, b: Quaternion) -> float:
	return rad_to_deg(2.0 * acos(clampf(absf(a.normalized().dot(b.normalized())), 0.0, 1.0)))

## Maximum local angle, position and scale errors against the same-time reference
## for all excluded bones. A high left-arm difference is meaningless unless the
## right arm, blade, spine and feet survive the exact same dagger and run layers.
func _pose_diff(a: PlayerView, b: PlayerView, names: Array) -> Vector3:
	var d := Vector3.ZERO
	for bone in names:
		var ai := a.skeleton.find_bone(bone)
		var bi := b.skeleton.find_bone(bone)
		d.x = maxf(d.x, _angle(a.skeleton.get_bone_pose_rotation(ai), b.skeleton.get_bone_pose_rotation(bi)))
		d.y = maxf(d.y, a.skeleton.get_bone_pose_position(ai).distance_to(b.skeleton.get_bone_pose_position(bi)))
		d.z = maxf(d.z, a.skeleton.get_bone_pose_scale(ai).distance_to(b.skeleton.get_bone_pose_scale(bi)))
	return d

func _merge(a: Vector3, b: Vector3) -> Vector3:
	return Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))

func _same(d: Vector3) -> bool:
	return d.x < 0.7 and d.y < 0.003 and d.z < 0.005

func _is_idle(v: PlayerView) -> bool:
	return v.ritual_gesture_phase == v.RitualGesturePhase.IDLE and is_zero_approx(v.ritual_gesture_weight)

func _manual(v: PlayerView) -> void:
	v.set_process(false)
	v.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	v.tree.advance(0.0)

func _step(v: PlayerView, ref: PlayerView, n: int = 1) -> void:
	for i in n:
		# Exactly one real view update and one AnimationTree evaluation each.
		# There are no waits/OS wall-time samples between the two views.
		v._process(DT)
		ref._process(DT)
		v.tree.advance(DT)
		ref.tree.advance(DT)

func _rig_and_filters() -> void:
	var v := PlayerView.new()
	var ref := PlayerView.new()
	add_child(v)
	add_child(ref)
	ref.position = Vector3(3, 0, 0)
	_manual(v)
	_manual(ref)
	var names: Array = []
	for b in v.skeleton.get_bone_count(): names.append(v.skeleton.get_bone_name(b))
	check("production rig still has exactly the original 13 bones", names.size() == 13
		and BONES.all(func(b: String) -> bool: return names.has(b)))
	var meshes := v._model.find_children("*", "MeshInstance3D", true, false)
	check("production rig still has exactly eight original skinned mesh parts", meshes.size() == 8
		and meshes.all(func(m: MeshInstance3D) -> bool: return m.skin != null))
	check("two rigid gloves and one separate staff preserve the original body mesh count", v.find_children("*", "MeshInstance3D", true, false).size() == 11 \
		and is_instance_valid(v.ritual_staff) and v.ritual_staff.skin == null and v.ritual_staff.mesh != null)
	var clips_ok := true
	for clip in CLIPS:
		var a := v.anim_player.get_animation(clip)
		clips_ok = clips_ok and a != null and absf(a.length - float(CLIPS[clip])) < 0.01
		clips_ok = clips_ok and (a.loop_mode == Animation.LOOP_LINEAR) == LOOPED.has(clip)
	check("all nine original clips preserve lengths and loop modes", clips_ok)
	check("ritual animation library and blend tree are per-instance",
		v.tree.tree_root != ref.tree.tree_root and v.anim_player.has_animation_library(&"ritual_gesture")
		and v.anim_player.get_animation_library(&"ritual_gesture") != ref.anim_player.get_animation_library(&"ritual_gesture"))
	v.set_pose(PlayerView.POSE_MOVE, 1.0, false)
	ref.set_pose(PlayerView.POSE_MOVE, 1.0, false)
	_step(v, ref, 36)
	check("same-time uncast views start with identical excluded poses", _same(_pose_diff(v, ref, EXCLUDED + ["arm_L", "head"])))
	var before_right := _rot(ref, "arm_R")
	var foot := ref.skeleton.find_bone("foot_L")
	var before_foot := ref.skeleton.get_bone_pose_position(foot)
	var arm_change := 0.0
	var right_change := 0.0
	var foot_change := 0.0
	var mismatch := Vector3.ZERO
	v.begin_ritual_gesture(Balance.RITUAL_CAST_WINDUP_S)
	v.trigger_attack()
	ref.trigger_attack()
	for i in 12:
		_step(v, ref)
		arm_change = maxf(arm_change, _angle(_rot(v, "arm_L"), _rot(ref, "arm_L")))
		right_change = maxf(right_change, _angle(_rot(ref, "arm_R"), before_right))
		foot_change = maxf(foot_change, ref.skeleton.get_bone_pose_position(foot).distance_to(before_foot))
		mismatch = _merge(mismatch, _pose_diff(v, ref, EXCLUDED))
	check("gather visibly raises the free left arm during a real dagger clip", arm_change >= 40.0,
		"max left-arm difference %.1f deg" % arm_change)
	check("the reference is genuinely moving and swinging, not a frozen comparison",
		right_change > 10.0 and foot_change > 0.015 and v.attacks == 1 and ref.attacks == 1,
		"right %.1f deg, foot %.3f m" % [right_change, foot_change])
	check("gather never modifies the right-arm/feet/spine/hips/root/dagger layers", _same(mismatch), str(mismatch))
	var gathered := _rot(v, "arm_L")
	# Let the visual clock pass its nominal windup several times, with no release signal.
	_step(v, ref, 36)
	check("a long visual clock cannot self-release a gesture", v.ritual_gesture_phase == v.RitualGesturePhase.WINDUP
		and v.ritual_gesture_releases == 0 and v.ritual_gesture_weight > 0.99)
	check("the other rig remains idle; no shared overlay state", _is_idle(ref) and ref.ritual_gestures == 0)
	v.release_ritual_gesture()
	var opening := 0.0
	mismatch = Vector3.ZERO
	for i in 6:
		_step(v, ref)
		opening = maxf(opening, _angle(gathered, _rot(v, "arm_L")))
		mismatch = _merge(mismatch, _pose_diff(v, ref, EXCLUDED))
	check("explicit release opens the left hand into a distinct next pose",
		v.ritual_gesture_phase == v.RitualGesturePhase.RELEASED and v.ritual_gesture_releases == 1 and opening > 12.0,
		"gather-to-release %.1f deg" % opening)
	check("release also leaves protected animation channels alone", _same(mismatch), str(mismatch))
	_step(v, ref, 18)
	check("released gesture expires naturally; original rig pose is restored", _is_idle(v)
		and _same(_pose_diff(v, ref, EXCLUDED + ["arm_L", "head"])))
	# Holding a cat: the ritual raises only the head. First measure it on its own;
	# a simultaneous carried dagger nod legitimately has higher head priority.
	v.set_pose(PlayerView.POSE_MOVE, 0.8, true)
	ref.set_pose(PlayerView.POSE_MOVE, 0.8, true)
	_step(v, ref, 36)
	v.begin_ritual_gesture(Balance.RITUAL_CAST_WINDUP_S)
	var head_change := 0.0
	mismatch = Vector3.ZERO
	for i in 12:
		_step(v, ref)
		head_change = maxf(head_change, _angle(_rot(v, "head"), _rot(ref, "head")))
		mismatch = _merge(mismatch, _pose_diff(v, ref, EXCLUDED + ["arm_L"]))
	check("carrying gesture is head-only, both cradle arms and folded dagger unchanged",
		head_change > 3.0 and _same(mismatch) and v.ritual_gesture_uses_head, "head %.1f deg, errors %s" % [head_change, mismatch])
	v.trigger_attack()
	ref.trigger_attack()
	v.release_ritual_gesture()
	_step(v, ref, 6)
	check("carrying release through a real dagger nod also protects arms, dagger and movement",
		_same(_pose_diff(v, ref, EXCLUDED + ["arm_L"])) and v.is_playing("attack") and ref.is_playing("attack"))
	v.cancel_ritual_gesture()
	v.release_ritual_gesture()
	_step(v, ref, 3)
	check("canceled gesture cannot be resurrected by a late release", _is_idle(v) and v.ritual_gesture_releases == 2)
	v.queue_free()
	ref.queue_free()
	await _frames(1)

func _dispose() -> void:
	Pause.clear_all()
	HitStop.reset()
	for action in ["move_right", "move_up", "move_left", "move_down"]: Input.action_release(action)
	if is_instance_valid(main):
		if is_instance_valid(main.flow.boss): main.flow.boss.queue_free()
		main.enemy_spawner.clear()
		main.queue_free()
		while is_instance_valid(main): await _ticks(1)
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	await _frames(1)

func _start() -> void:
	await _dispose()
	RunState.requested_mode = RunState.Mode.RUN
	RunState.requested_seed = 821
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	for i in 180:
		if main.flow.state_name() == "HUNT": break
		await _ticks(1)
	check("production stage reached HUNT", main.flow.state_name() == "HUNT")
	p = main.player
	p.auto_attack = false
	p.global_position = Vector3(0, 0, 10)
	view = p._view
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	for cat in get_tree().get_nodes_in_group("cats"): cat.queue_free()
	swings.clear()
	hit_amounts.clear()
	p.attack_started.connect(func(y: float, t: Node3D) -> void: swings.append([y, t]))
	await _ticks(2)

func _dummy(offset: Vector3) -> Enemy:
	var e: Enemy = ENEMY.instantiate()
	main.add_child(e)
	e.global_position = p.global_position + offset
	e.state = Enemy.State.CHASE
	e.set_active(true)
	e.set_physics_process(false)
	e.health.max_hp = 100
	e.health.hp = 100
	e.health.damaged.connect(func(amount: int, _left: int, _source: Node) -> void: hit_amounts.append(amount))
	return e

func _ready_again() -> void:
	for i in 300:
		if p.ritual_cast.is_available() and _is_idle(view): break
		await _ticks(1)
	check("cast and gesture ready again", p.ritual_cast.is_available() and _is_idle(view))

func _wait_release() -> void:
	for i in 120:
		if not p.ritual_cast.pending: break
		await _ticks(1)
	# Damage is delivered synchronously at release.
	check("pending cast reached its actual game-time release", not p.ritual_cast.pending)

func _lifecycle() -> void:
	await _start()
	var e := _dummy(Vector3(0, 0, -3.2))
	check("real controller starts the gesture only on acceptance", p.try_ritual_cast(Vector3.FORWARD)
		and p.ritual_cast.pending and view.ritual_gesture_phase == view.RitualGesturePhase.WINDUP
		and view.ritual_gestures == 1 and view.ritual_gesture_releases == 0)
	var cooldown: float = p.ritual_cast.remaining
	check("rejected cooldown leaves the gesture and cooldown untouched", not p.try_ritual_cast(Vector3.RIGHT)
		and view.ritual_gestures == 1 and is_equal_approx(p.ritual_cast.remaining, cooldown))
	# Hold the gameplay windup well past its nominal length. The pose may finish
	# gathering, but neither a release pose nor damage may happen by its own clock.
	p.ritual_cast.windup_left = 0.42
	await _ticks(15)
	check("longer real windup holds gesture without false release or damage", p.ritual_cast.pending
		and view.ritual_gesture_phase == view.RitualGesturePhase.WINDUP and view.ritual_gesture_releases == 0 and e.health.hp == 100)
	var age: float = view.ritual_gesture_age
	var weight: float = view.ritual_gesture_weight
	cooldown = p.ritual_cast.remaining
	var windup: float = p.ritual_cast.windup_left
	Pause.request(&"ritual_gesture_test")
	await _ticks(20)
	check("pause freezes pending spell, cooldown and gesture clocks", is_equal_approx(view.ritual_gesture_age, age)
		and is_equal_approx(view.ritual_gesture_weight, weight) and is_equal_approx(p.ritual_cast.remaining, cooldown)
		and is_equal_approx(p.ritual_cast.windup_left, windup) and e.health.hp == 100)
	Pause.release(&"ritual_gesture_test")
	await _wait_release()
	check("real release emits one gesture and one 16-damage hit", view.ritual_gesture_releases == 1
		and view.ritual_gesture_phase == view.RitualGesturePhase.RELEASED and e.health.hp == 84 and hit_amounts == [16])
	await _ready_again()
	check("real release returns to idle but does not fire again", view.ritual_gesture_releases == 1 and e.health.hp == 84)
	e.global_position = p.global_position + Vector3(0, 0, -1.2)
	p.auto_attack = true
	for i in 12:
		if not swings.is_empty(): break
		await _ticks(1)
	p.auto_attack = false
	check("the real auto dagger still starts toward its foe", swings.size() == 1 and swings[0][1] == e and view.attacks == 1)
	check("actual cast also accepts while the auto dagger's cooldown is live",
		p.try_ritual_cast(Vector3.FORWARD) and p._attack_cooldown > 0.0)
	await _wait_release()
	await _ticks(20)
	check("concurrent auto dagger and cast still do exactly 12+16, one each",
		e.health.hp == 56 and hit_amounts == [16, 12, 16] and view.attacks == 1 and view.ritual_gesture_releases == 2,
		"hp %d hits %s" % [e.health.hp, hit_amounts])
	await _ready_again()
	e.global_position = p.global_position + Vector3(0, 0, -3.0)
	check("another gesture accepts before control lock", p.try_ritual_cast(Vector3.FORWARD))
	p.control_enabled = false
	check("control lock cancels pending spell and gesture immediately", not p.ritual_cast.pending and _is_idle(view))
	await _ticks(24)
	check("control cancellation produces no stale release", view.ritual_gesture_releases == 2 and e.health.hp == 56)
	p.control_enabled = true
	await _ready_again()
	check("another gesture accepts before run reset", p.try_ritual_cast(Vector3.FORWARD))
	RunState.begin_run(RunState.Mode.RUN, 822)
	p.auto_attack = false
	await _ticks(24)
	check("run reset clears pending spell and gesture, no stale damage", not p.ritual_cast.pending and _is_idle(view)
		and p.ritual_cast.is_available() and e.health.hp == 56)
	check("another spell accepts before death", p.try_ritual_cast(Vector3.FORWARD))
	p.health._invuln_left = 0.0
	p.health.apply_damage(p.health.hp)
	await _ticks(24)
	check("death is final: no gesture, pending cast, attack or stale damage", view.dead and _is_idle(view)
		and not p.ritual_cast.pending and not view.is_playing("attack") and e.health.hp == 56
		and not p.try_ritual_cast(Vector3.FORWARD))

func _give_cat() -> Node3D:
	var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.NORMAL))
	cat.global_position = p.global_position + Vector3(0.5, 0, 0)
	await _ticks(2)
	cat.capture()
	cat.attach_to(p.carry_anchor)
	p._carried_cat = cat
	return cat

func _hands() -> Array:
	var result := []
	var local: Transform3D = p.model_root.global_transform.affine_inverse()
	for bone in ["arm_L", "arm_R"]:
		var x: Transform3D = view.skeleton.global_transform * view.skeleton.get_bone_global_pose(view.skeleton.find_bone(bone))
		result.append(local * (x.origin + x.basis.y.normalized() * PlayerView.ARM_LENGTH))
	return result

func _cradle_sample(cat: Node3D, ref: Array) -> Vector4:
	var local: Transform3D = p.model_root.global_transform.affine_inverse()
	var hands := _hands()
	var stray := 0.0
	var touch := 0.0
	var csk: Skeleton3D = cat.presentation().find_children("*", "Skeleton3D", true, false)[0]
	for h in 2:
		stray = maxf(stray, (hands[h] as Vector3).distance_to(ref[h]))
		var near := INF
		for i in csk.get_bone_count():
			var q: Vector3 = local * (csk.global_transform * csk.get_bone_global_pose(i).origin)
			near = minf(near, q.distance_to(hands[h]))
		touch = maxf(touch, near)
	var drift: float = cat.presentation().global_position.distance_to(view.hold_transform().origin)
	var scale: float = view.skeleton.get_bone_global_pose(view.skeleton.find_bone("dagger")).basis.get_scale().x \
		/ view.skeleton.get_bone_global_pose(view.skeleton.find_bone("arm_R")).basis.get_scale().x
	return Vector4(stray, touch, drift, scale)

func _max_hold(a: Vector4, b: Vector4) -> Vector4:
	return Vector4(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z), maxf(a.w, b.w))

func _carry_and_interruptions() -> void:
	await _start()
	var e := _dummy(Vector3(0, 0, -3.0))
	var cat := await _give_cat()
	await _ticks(35)
	await _frames(2)
	var hands := _hands()
	var anchor: Vector3 = p.carry_anchor.position
	check("actual cat is carried in its two-handed cradle", p.is_carrying() and view.carrying
		and view.held() == cat.presentation() and cat.get_parent() == p.carry_anchor)
	check("cast accepts with held cat", p.try_ritual_cast(Vector3.FORWARD) and view.ritual_gestures == 1)
	var hold := Vector4.ZERO
	var drift := 0.0
	for i in 27:
		await _ticks(1)
		await _frames(1)
		hold = _max_hold(hold, _cradle_sample(cat, hands))
		drift = maxf(drift, cat.global_position.distance_to(p.carry_anchor.global_position))
	check("cast and release keep both hands touching cat, its picture and gameplay anchor stable, dagger folded",
		hold.x < 0.06 and hold.y < 0.09 and hold.z < 0.002 and hold.w < 0.05 and drift < 0.0005,
		"stray/touch/picture/scale %s anchor drift %.5f" % [hold, drift])
	check("carried cast still deals 16 once; the cat remains held",
		e.health.hp == 84 and view.ritual_gesture_releases == 1 and p.is_carrying() and cat.get_parent() == p.carry_anchor)
	await _ready_again()
	check("cast accepts before a real throw", p.try_ritual_cast(Vector3.FORWARD))
	p._throw_cat()
	check("offer gesture wins immediately, cat really thrown, spell remains committed", _is_idle(view)
		and not p.is_carrying() and cat.state == cat.State.THROWN and p.carry_anchor.position.is_equal_approx(anchor)
		and p.ritual_cast.pending and view.offers == 1)
	await _wait_release()
	check("ordinary throw does not cancel gameplay spell or resurrect canceled gesture",
		e.health.hp == 68 and view.ritual_gesture_releases == 1 and _is_idle(view) and hit_amounts == [16, 16])
	await _ready_again()
	var hp: int = p.health.hp
	check("another gesture accepts before a nonlethal hit", p.try_ritual_cast(Vector3.FORWARD))
	p.health._invuln_left = 0.0
	p.health.apply_damage(1, null)
	check("real hit cancels only pose, retains spell; flash and damage unchanged", _is_idle(view)
		and p.ritual_cast.pending and p.health.hp == hp - 1 and view.hits == 1 and view.flash_level() > 0.5)
	await _wait_release()
	check("nonlethal hit cannot silently cancel spell or replay its pose", e.health.hp == 52 and view.ritual_gesture_releases == 1
		and _is_idle(view) and hit_amounts == [16, 16, 16])
	await _ready_again()
	p.health._invuln_left = 0.0
	p.health.apply_damage(1, null)
	check("a cast committed under an already requested hit plays no conflicting gesture",
		p.try_ritual_cast(Vector3.FORWARD) and _is_idle(view) and p.ritual_cast.pending)
	await _wait_release()
	check("hit priority suppresses only visible pose, still deals full damage and heals nothing",
		e.health.hp == 36 and p.health.hp == hp - 2 and view.ritual_gesture_releases == 1 and _is_idle(view))
