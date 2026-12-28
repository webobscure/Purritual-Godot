extends Node
## Stage D12-B3: the player's view is the rigged cultist (D12-B2/B2.1), in the game.
##
## The asset (bones, clips, lengths, loops, skinned parts, vertex colours); each clip and
## layer drives the bones it should; the scarf trails motion; the damage flash (lit, gone
## when invulnerability ends, this instance's own materials, emission ready before any hit);
## death is final and holds. Then on the shipped level, through the real player: running,
## attacking, hits, carrying, the throw, and death — a lethal hit while the last hit's
## feedback still runs, and death with a cat in the arms — never hide the character for a
## frame, and the player's speed, attack, damage and i-frames are what they were.

const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
const CLIPS := {"idle": 2.0, "walk": 0.667, "run": 0.333, "dash": 0.333, "attack": 0.417, "hit": 0.333,
	"carry": 1.0, "offer": 0.583, "death": 1.25}
const LOOPED := ["idle", "walk", "run", "dash", "carry"]
const BONES := ["root", "foot_L", "foot_R", "hips", "spine", "arm_L", "arm_R", "dagger", "head", "hood_tip",
	"scarf_1", "scarf_2", "scarf_3"]
const PRODUCTION := ["res://scenes/world/ritual_clearing.tscn", "res://scenes/entities/player.tscn",
	"res://scripts/player/player.gd", "res://scripts/presentation/player_view.gd",
	"res://scripts/presentation/cultist_model.gd", "res://scripts/presentation/cultist_lag_modifier.gd"]

var checks := 0
var failures := 0

func check(title: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if not condition:
		failures += 1
	print("  [%s] %s%s" % ["PASS" if condition else "FAIL", title, ("   " + detail) if detail != "" else ""])

func _ready() -> void:
	print("=== PLAYER VIEW (D12-B3) ===")
	RunState.requested_mode = RunState.Mode.RUN
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _real(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _phys(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _rot(sk: Skeleton3D, bone: String) -> Quaternion:
	return sk.get_bone_pose_rotation(sk.find_bone(bone))

func _diff(a: Quaternion, b: Quaternion) -> float:
	return rad_to_deg(a.angle_to(b))

func _run() -> void:
	await _alone()
	await _in_game()
	await _death_while_carrying()
	var leaks := []
	for path in PRODUCTION:
		var text := FileAccess.get_file_as_string(path)
		if text.contains("cultist_proto/") or text.contains("CultistProtoView") or text.contains("CultistAnim"):
			leaks.append(path)
	check("no production file refers to the static prototype", leaks.is_empty(), str(leaks))
	print("checks: %d    failures: %d\nRESULT: %s" % [checks, failures, "ALL PASS" if failures == 0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(), 0 if failures == 0 else 1)

## The view on its own.
func _alone() -> void:
	var v := PlayerView.new()
	add_child(v)
	var other := PlayerView.new()
	add_child(other)
	other.position = Vector3(3, 0, 0)
	await _frames(2)
	var sk := v.skeleton
	var names := []
	for i in sk.get_bone_count(): names.append(sk.get_bone_name(i))
	check("13 bones, named for their roles (the dagger has its own, D12-B3.2)", names.size() == 13 and BONES.all(func(b: String) -> bool: return names.has(b)), str(names))
	var ok_clips := true
	var detail := []
	for c in CLIPS:
		var a := v.anim_player.get_animation(c)
		var good: bool = a != null and absf(a.length - float(CLIPS[c])) < 0.01 \
			and (a.loop_mode == Animation.LOOP_LINEAR) == LOOPED.has(c)
		ok_clips = ok_clips and good
		if not good: detail.append(c)
	check("nine clips with their lengths; the five cycles loop, the four one-shots do not", ok_clips, str(detail))
	# Read the actual imported run track, not constants copied from the build.
	# During the weighted contact segment the foot must counter the normal
	# 6 m/s body without oscillating the stage at the old 6.9 cycles/s.
	var run := v.anim_player.get_animation("run")
	var stride_ok := true
	for side in ["foot_L","foot_R"]:
		var track := run.find_track(NodePath("%s:%s" % [PlayerView.SKEL,side]), Animation.TYPE_POSITION_3D)
		if track < 0:
			stride_ok = false
			continue
		var start := 0.0 if side == "foot_L" else 4.0/24.0
		var first := run.position_track_interpolate(track,start)
		var prev := first
		for i in range(1,7):
			var at := run.position_track_interpolate(track,start+float(i)/48.0)
			var ground_speed := at.distance_to(prev)*48.0*PlayerView.RUN_TIME_SCALE
			stride_ok = stride_ok and absf(ground_speed-6.0)<0.12
			prev=at
		stride_ok = stride_ok and prev.distance_to(first)>.60
	check("both imported stance tracks cancel ordinary body travel without frantic cycling",
		stride_ok and PlayerView.RUN_TIME_SCALE/run.length<4.0)
	var skinned := v._model.find_children("*", "MeshInstance3D", true, false)
	check("8 original skinned body parts", skinned.size() == 8 and skinned.all(func(m: MeshInstance3D) -> bool: return m.skin != null), "%d" % skinned.size())
	check("one rigid staff and two equipped gloves, not a changed skin", v.find_children("*", "MeshInstance3D", true, false).size() == 11 \
		and is_instance_valid(v.ritual_staff) and v.ritual_staff.skin == null and v.ritual_staff.mesh != null)
	var colours := true
	for mi in skinned:
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(s) as StandardMaterial3D
			if mat == null:
				colours = false
			elif mat.vertex_color_use_as_albedo:
				var arr := m.mesh.surface_get_arrays(s)
				colours = colours and arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0
	check("every part has its game material; the fabrics keep the cloth colours", colours)
	check("~13.9 k triangles", v.triangles > 12000 and v.triangles < 15000, "%d" % v.triangles)
	check("the cloth's emission is on (black) before any hit: a flash compiles nothing",
		not v._cloth_mats.is_empty() and v._cloth_mats.all(func(m: StandardMaterial3D) -> bool:
			return m.emission_enabled and is_zero_approx(m.emission_energy_multiplier)))
	check("each view has its own materials", v._cloth_mats.all(func(m: StandardMaterial3D) -> bool: return not other._cloth_mats.has(m))
		and not other._eye_materials.has(v._eye_materials[0]))
	# Idle.
	var head0 := _rot(sk, "head")
	await _real(0.6)
	check("idle moves the head and the breath", _diff(_rot(sk, "head"), head0) > 1.0 or _diff(_rot(sk, "head"), Quaternion.IDENTITY) > 1.0)
	v.set_pose(PlayerView.POSE_MOVE, 1.0, false)
	var zs: Array = []
	var foot := sk.find_bone("foot_L")
	for i in 40:
		await _real(0.02)
		zs.append(sk.get_bone_pose_position(foot).y)
	check("running: the feet step", zs.max() - zs.min() > 0.05, "%.3f" % (zs.max() - zs.min()))
	check("running: locomotion runs faster at full speed", is_equal_approx(float(v.tree.get("parameters/loco_speed/scale")), PlayerView.RUN_TIME_SCALE))
	var arm_l_before := _rot(sk, "arm_L")
	v.trigger_attack()
	await _real(0.12)
	check("attack: the swing plays", v.is_playing("attack"))
	var r := _rot(sk, "arm_R")
	await _real(0.6)
	check("attack: ends by itself", not v.is_playing("attack"))
	check("attack: moved the right arm", _diff(r, _rot(sk, "arm_R")) > 10.0, "%.1f deg" % _diff(r, _rot(sk, "arm_R")))
	v.set_pose(PlayerView.POSE_MOVE, 1.0, true)
	await _real(0.5)
	check("carry: both arms raised (> 60 deg from their run pose)", _diff(_rot(sk, "arm_L"), arm_l_before) > 60.0,
		"%.1f deg" % _diff(_rot(sk, "arm_L"), arm_l_before))
	v.hurt()
	await _real(0.05)
	check("hit: plays, and lights the cloth", v.is_playing("hit") and v.flash_level() > 0.5, "%.2f" % v.flash_level())
	check("…on this view only", other.flash_level() < 0.01)
	await _real(Balance.PLAYER_IFRAMES_MS / 1000.0 + 0.1)
	check("the flash is gone when invulnerability ends", v.flash_level() < 0.01, "%.2f" % v.flash_level())
	v.offer()
	await _real(0.05)
	check("offer: plays", v.is_playing("offer"))
	await _real(0.8)
	# Secondary motion: moving forward lifts the scarf back; it bends; it settles.
	v.set_pose(PlayerView.POSE_MOVE, 1.0, false)
	for i in 40:
		v.position += Vector3(0, 0, -0.1)      # forward is -Z, 6 m/s
		await _real(1.0 / 60.0)
	var lifts: Array = v.lag.lifts()
	check("moving forward: the scarf lifts back, capped below level (0.08 < lift < 0.5 rad)", v.lag.lag().x > 0.08
		and v.lag.lag().x < 0.5, "%.2f" % v.lag.lag().x)
	check("…and bends base to tip: the base lifts, the end hangs back down", float(lifts[0]) > float(lifts[1])
		and float(lifts[1]) > float(lifts[2]), str(lifts))
	await _real(1.5)
	check("standing still: it settles", absf(v.lag.lag().x) < 0.15, "%.2f" % v.lag.lag().x)
	# Death during a flash: the flash ends; the death holds while asked to run.
	v.hurt()
	await _real(0.1)
	v.die()
	await _frames(1)
	check("death ends the damage flash", v.flash_level() < 0.01, "%.2f" % v.flash_level())
	await _real(1.5)
	var held := sk.get_bone_pose_position(0).y
	v.set_pose(PlayerView.POSE_MOVE, 1.0, false)
	await _real(1.5)
	check("death: holds its last pose (no idle, no locomotion) while asked to run", absf(sk.get_bone_pose_position(0).y - held) < 0.005
		and str(v.tree.get("parameters/life/current_state")) == "dead", "%.3f -> %.3f" % [held, sk.get_bone_pose_position(0).y])
	v.trigger_attack()
	v.hurt()
	v.offer()
	await _frames(3)
	check("death: nothing plays after it", not v.is_playing("attack") and not v.is_playing("hit") and not v.is_playing("offer")
		and v.flash_level() < 0.01)
	check("death: the root has sunk", sk.get_bone_pose_position(0).y < -0.2, str(sk.get_bone_pose_position(0)))
	v.queue_free()
	other.queue_free()
	await _frames(2)

func _level() -> Node:
	var main: Node = MAIN.instantiate()
	add_child(main)
	while main.flow.state_name() != "HUNT":
		await get_tree().process_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	for c in get_tree().get_nodes_in_group("cats"):
		c.queue_free()
	await get_tree().process_frame
	return main

func _hold(action: String, on: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = on
	e.strength = 1.0 if on else 0.0
	Input.parse_input_event(e)

func _give_cat(main: Node, p: Node3D) -> Node3D:
	var cat: CharacterBody3D = main.spawner.spawn_one(CatRegistry.get_species(CatRegistry.NORMAL))
	cat.global_position = p.global_position + Vector3(0.5, 0, 0)
	await _phys(2)
	cat.capture()
	cat.attach_to(p.carry_anchor)
	p._carried_cat = cat
	return cat

## Over `ticks` physics ticks: how far the cat's picture is from where the view holds it,
## how far the cat itself is from the anchor, the highest cat bone and where the picture
## sits (in the player's model space), the dagger bone's largest scale, how far each hand
## strays from `ref` (the hands in the still carry pose), and how far each hand is from the
## cat's nearest bone.
func _held_over(p: Node3D, view: PlayerView, cat: Node3D, ticks: int, ref: Array = []) -> Dictionary:
	var r := {"drift": 0.0, "anchor": 0.0, "top": -INF, "front": INF, "low": INF, "dagger": 0.0,
		"stray": 0.0, "touch": 0.0, "hands": []}
	var csk: Skeleton3D = cat.presentation().find_children("*", "Skeleton3D", true, false)[0]
	var sk := view.skeleton
	for i in ticks:
		await get_tree().physics_frame
		await get_tree().process_frame
		r["drift"] = maxf(r["drift"], (cat.presentation().global_position - view.hold_transform().origin).length())
		r["anchor"] = maxf(r["anchor"], (cat.global_position - p.carry_anchor.global_position).length())
		var to_local: Transform3D = p.model_root.global_transform.affine_inverse()
		var at: Vector3 = to_local * cat.presentation().global_position
		r["front"] = minf(r["front"], -at.z)
		r["low"] = minf(r["low"], at.y)
		r["dagger"] = maxf(r["dagger"], sk.get_bone_global_pose(sk.find_bone("dagger")).basis.get_scale().x
			/ sk.get_bone_global_pose(sk.find_bone("arm_R")).basis.get_scale().x)
		var hands := []
		for bone in ["arm_L", "arm_R"]:
			var g: Transform3D = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone))
			hands.append(to_local * (g.origin + g.basis.y.normalized() * PlayerView.ARM_LENGTH))
		# SkeletonModifier3D's final pose is transient; ordinary pose getters
		# expose the animation's pre-modifier bones outside skeleton_updated.
		# Observe the real rendered mitten centres recorded at that callback.
		var fitted := view.cradle.valid and view.cradle.local_wrists.size()==2 and view.cradle.local_surface.size()==2
		if fitted:
			hands = [view.cradle.local_wrists[0],view.cradle.local_wrists[1]]
		r["hands"] = hands
		var near := [INF, INF]
		for b in csk.get_bone_count():
			var q: Vector3 = to_local * (csk.global_transform * csk.get_bone_global_pose(b).origin)
			r["top"] = maxf(r["top"], q.y)
			for h in 2:
				near[h] = minf(near[h], q.distance_to(hands[h]))
		if fitted:
			near = [hands[0].distance_to(view.cradle.local_surface[0]),hands[1].distance_to(view.cradle.local_surface[1])]
		r["touch"] = maxf(r["touch"], maxf(near[0], near[1]))
		if not ref.is_empty():
			for h in 2:
				r["stray"] = maxf(r["stray"], (hands[h] as Vector3).distance_to(ref[h]))
	return r

## Counts physics ticks, and the frames drawn after them, on which the character is hidden.
func _hidden_over(p: Node3D, view: PlayerView, ticks: int) -> int:
	var hidden := 0
	for i in ticks:
		await get_tree().physics_frame
		if not (p.model_root.visible and view.is_visible_in_tree()): hidden += 1
		await get_tree().process_frame
		if not (p.model_root.visible and view.is_visible_in_tree()): hidden += 1
	return hidden

## The real level, the real player.
func _in_game() -> void:
	var main: Node = await _level()
	var p: CharacterBody3D = main.player
	var view: PlayerView = p._view
	check("the player's view is the rigged cultist", view != null and view.skeleton != null and view.tree.active)
	check("…and the procedural one is gone (no Body/Hood pivots)", view.find_child("Body", false, false) == null
		and view.find_child("Hood", false, false) == null)
	var speed0: float = p.move_speed()
	var cooldown0: float = 1000.0 / RunState.value(RunState.ATTACK_SPEED)
	var dmg0: int = p.attack_area.damage
	check("speed, attack cooldown, damage and i-frames are the balance's", is_equal_approx(speed0, Balance.player_speed())
		and dmg0 == roundi(RunState.value(RunState.ATTACK_DAMAGE)) and is_equal_approx(p.health.invulnerable_ms, Balance.PLAYER_IFRAMES_MS),
		"speed %.2f dmg %d iframes %.0f" % [speed0, dmg0, p.health.invulnerable_ms])
	p.health.grant_invulnerability(1e12)
	_hold("move_right", true)
	await _phys(30)
	var moving: bool = view.pose == PlayerView.POSE_MOVE and view.speed01 > 0.5
	var v_run: float = Vector2(p.velocity.x, p.velocity.z).length()
	_hold("move_right", false)
	check("running: the player's run shows as the run", moving)
	check("…at the player's own speed", absf(v_run - speed0) < 0.05, "%.2f m/s" % v_run)
	await _phys(30)
	check("stopping: the view goes back to idle", view.pose == PlayerView.POSE_IDLE)
	p._try_attack(0.0, null)
	await _frames(2)
	check("the player's swing fires the view's attack", view.attacks == 1)
	check("…and the cooldown is the stat's", p._attack_cooldown > 0.0 and p._attack_cooldown <= cooldown0 and p._attack_cooldown > cooldown0 - 100.0, "%.0f of %.0f ms" % [p._attack_cooldown, cooldown0])
	# An ordinary hit: the flash, never a hidden frame, the same i-frames.
	await _phys(40)
	p.health._invuln_left = 0.0
	p.health.apply_damage(1, null)
	check("a hit grants the same i-frames as before (750 ms)", is_equal_approx(p.health._invuln_left, Balance.PLAYER_IFRAMES_MS))
	await _frames(1)
	check("…fires the view's hit and lights it", view.hits == 1 and view.flash_level() > 0.3, "%.2f" % view.flash_level())
	var hidden := await _hidden_over(p, view, 50)
	check("…and the character is visible on every frame of the invulnerability", hidden == 0, "%d hidden" % hidden)
	check("…the i-frames run out on their own", not p.health.is_invulnerable())
	await _real(0.2)
	check("…and so does the flash", view.flash_level() < 0.01)
	# Carrying: the arms, a hit while carrying, the throw, normal again.
	p.health.grant_invulnerability(1e12)
	var cat := await _give_cat(main, p)
	await _phys(20)
	check("carrying: the view carries", view.carrying and float(view.tree.get("parameters/carry_mix/blend_amount")) > 0.9)
	_hold("move_left", true)
	await _phys(20)
	check("…and runs carrying, at the carry speed", view.carrying and view.pose == PlayerView.POSE_MOVE
		and absf(Vector2(p.velocity.x, p.velocity.z).length() - speed0 * p._carry_factor()) < 0.05)
	var carry_cadence := float(view.tree.get("parameters/loco_speed/scale"))
	check("carrying sets cadence from actual movement, not the unladen maximum",
		absf(carry_cadence*PlayerView.RUN_STANCE_SPEED-Vector2(p.velocity.x,p.velocity.z).length()) < .12)
	_hold("move_left", false)
	await _phys(30)
	# D12-B3.1/B3.2: the cat is drawn in the hands, the gameplay cat stays on the anchor; the
	# carry is a two-handed cradle with the dagger folded away.
	var still := await _held_over(p, view, cat, 10)
	var ref: Array = still["hands"]
	check("carrying, standing: the dagger is folded away", still["dagger"] < 0.05, "scale %.3f" % still["dagger"])
	check("…both hands on the cat (final supported skin surface; fallback old bone probe)", still["touch"] < 0.09, "%.3f m" % still["touch"])
	_hold("move_left", true)
	var hold := await _held_over(p, view, cat, 30, ref)
	check("the cat's picture is held in the hands on every frame of the run", view.held() == cat.presentation()
		and hold["drift"] < 0.002, "drift %.4f m" % hold["drift"])
	check("…while the cat itself stays on the carry anchor", hold["anchor"] < 0.0005, "%.4f m" % hold["anchor"])
	# The eyes (0.94-1.0 m) stay clear from the game camera because the cat is held in front
	# and below them (see the D12-B3.2 captures); here: nothing above the hood's brow.
	check("…no higher than the hood's brow (1.10 m), dagger still away", hold["top"] < 1.10 and hold["dagger"] < 0.05,
		"top %.3f m dagger %.3f" % [hold["top"], hold["dagger"]])
	check("…the cradle holds while running (hands within 6 cm of the still pose, both on the cat)", hold["stray"] < 0.06
		and hold["touch"] < 0.09, "stray %.3f touch %.3f" % [hold["stray"], hold["touch"]])
	_hold("move_left", false)
	_hold("move_right", true)
	hold = await _held_over(p, view, cat, 20, ref)
	_hold("move_right", false)
	check("…and through a turn", hold["drift"] < 0.002 and hold["anchor"] < 0.0005 and hold["stray"] < 0.06
		and hold["touch"] < 0.09 and hold["dagger"] < 0.05,
		"drift %.4f anchor %.4f stray %.3f touch %.3f" % [hold["drift"], hold["anchor"], hold["stray"], hold["touch"]])
	await _phys(30)
	p._try_attack(p.model_root.rotation.y, null)
	hold = await _held_over(p, view, cat, 20, ref)
	check("an attack while carrying: a nod of the head, the hands stay in the cradle, the dagger stays away",
		view.attacks == 2 and hold["stray"] < 0.06 and hold["touch"] < 0.09 and hold["dagger"] < 0.05,
		"stray %.3f touch %.3f dagger %.3f" % [hold["stray"], hold["touch"], hold["dagger"]])
	await _phys(40)
	p.health._invuln_left = 0.0
	p.health.apply_damage(1, null)
	await _frames(2)
	check("a hit while carrying: the flinch and flash, the cat still held", view.hits == 2 and p.is_carrying() and view.carrying)
	hold = await _held_over(p, view, cat, 20, ref)
	check("…both hands stay in the cradle through the flinch, the cat up in front", hold["stray"] < 0.06
		and hold["touch"] < 0.09 and hold["front"] > 0.2 and hold["low"] > 0.5 and hold["drift"] < 0.002,
		"stray %.3f touch %.3f front %.3f feet %.3f" % [hold["stray"], hold["touch"], hold["front"], hold["low"]])
	hidden = await _hidden_over(p, view, 20)
	check("…never hidden", hidden == 0, "%d hidden" % hidden)
	p.health.grant_invulnerability(1e12)
	await _phys(40)
	var anchor0: Vector3 = p.carry_anchor.position
	p._throw_cat()
	await _frames(2)
	check("the throw: the offering gesture, the arms let go", view.offers == 1 and view.is_playing("offer") and not view.carrying)
	check("…from the unchanged throw anchor", anchor0.is_equal_approx(Vector3(0, 1.05, -0.45)))
	check("…the picture leaves the hands", view.held() == null)
	await _real(0.3)
	var dagger := view.skeleton.find_bone("dagger")
	check("…and the dagger is back in the hand", view.skeleton.get_bone_global_pose(dagger).basis.get_scale().x
		/ view.skeleton.get_bone_global_pose(view.skeleton.find_bone("arm_R")).basis.get_scale().x > 0.95)
	check("…and is back on the flying cat", cat.presentation().position.length() < 0.001
		and cat.presentation().basis.is_equal_approx(Basis.IDENTITY), str(cat.presentation().position))
	await _real(0.5)
	check("…then back to normal", float(view.tree.get("parameters/carry_mix/blend_amount")) < 0.01 and not view.is_playing("offer"))
	if is_instance_valid(cat): cat.queue_free()
	# The lethal hit, 0.2 s after an ordinary hit, while that hit's feedback is still on.
	p.health._invuln_left = 0.0
	p.health.apply_damage(1, null)
	await _real(0.2)
	var hits_before := view.hits
	check("…(the last hit's flash is still running)", view.flash_level() > 0.0, "%.2f" % view.flash_level())
	p.health._invuln_left = 0.0
	p.health.hp = 1
	var vis_on_hit := [true]
	var watch := func() -> void: vis_on_hit[0] = p.model_root.visible and view.is_visible_in_tree()
	p.died.connect(watch)
	p.health.apply_damage(5, null)
	check("lethal hit: dead, no extra flinch, the flash cut", view.dead and view.hits == hits_before and view.flash_level() < 0.01,
		"hits %d->%d flash %.2f" % [hits_before, view.hits, view.flash_level()])
	check("…visible on the very tick it lands", vis_on_hit[0] and p.model_root.visible)
	hidden = await _hidden_over(p, view, 90)
	check("…and on every frame after it (90 ticks, through where the old blink ran)", hidden == 0, "%d hidden" % hidden)
	check("…the run is lost", main.flow.state_name() == "DEFEAT")
	await _real(1.0)
	var held: float = view.skeleton.get_bone_pose_position(0).y
	_hold("move_up", true)
	await _real(0.8)
	_hold("move_up", false)
	check("the death holds its last pose until the restart (no idle, no run)", absf(view.skeleton.get_bone_pose_position(0).y - held) < 0.005
		and held < -0.2 and str(view.tree.get("parameters/life/current_state")) == "dead" and view.is_visible_in_tree(),
		"root %.3f -> %.3f" % [held, view.skeleton.get_bone_pose_position(0).y])
	main.queue_free()
	await _frames(2)

## Death with a cat in the arms: the cat falls (gameplay, as before), the arms let go, the
## death plays and holds, and nothing hides.
func _death_while_carrying() -> void:
	var main: Node = await _level()
	var p: CharacterBody3D = main.player
	var view: PlayerView = p._view
	var cat := await _give_cat(main, p)
	await _phys(20)
	p.health.hp = 1
	p.health._invuln_left = 0.0
	p.health.apply_damage(1, null)
	check("death while carrying: the cat is dropped, the view dies", not p.is_carrying() and view.dead and view.hits == 0)
	var hidden := await _hidden_over(p, view, 60)
	check("…never hidden", hidden == 0, "%d hidden" % hidden)
	check("…the dropped cat's picture is back on it", view.held() == null and cat.presentation().position.length() < 0.001)
	await _real(1.6)
	var dagger := view.skeleton.find_bone("dagger")
	check("…the arms let go, no folded dagger left behind, and the death holds", float(view.tree.get("parameters/carry_mix/blend_amount")) < 0.01
		and view.skeleton.get_bone_global_pose(dagger).basis.get_scale().x > 0.95
		and view.skeleton.get_bone_pose_position(0).y < -0.2 and str(view.tree.get("parameters/life/current_state")) == "dead")
	main.queue_free()
	await _frames(2)
