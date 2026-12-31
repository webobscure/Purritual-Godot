class_name PlayerView
extends CultistModel
## Presentation for the cultist (the rigged model since Stage D12-B3).
##
## The player script calls `set_pose()` once per frame with what it is doing, and tells the
## view about its events — trigger_attack(), hurt(), offer(), die(); everything visual
## happens here. No gameplay decision reads a bone, a mesh or an animation clip, and
## nothing here waits for gameplay or changes it.
##
## The model is assets/models/cultist/export/cultist.glb (tools/build_cultist_proto.py
## -- --rig), with CultistModel's materials. Animation is an AnimationTree built here:
##   locomotion   idle -> walk -> run by speed (BlendSpace1D, synced), sped up with speed
##                so the steps keep pace with a 6 m/s player
##   dash         blended over locomotion while dashing
##   carry        arms, spine, head and the dagger (folded away) only, over whatever the
##                legs do
##   ritual       a left-arm seal gesture, gathered until the real magic release, then a
##                short sweep and recovery; head only with a cat, never the dagger arm
##   attack       one-shot, right arm, spine and head only — the legs keep running (the
##                head only while carrying a cat, taking priority over the shared head)
##   hit          one-shot, everything above the feet (not the arms while they carry a cat)
##   offer        one-shot (the throw), arms, spine, head, root
##   death        a state of its own; it plays once and holds its last pose, and nothing
##                plays after it
## Secondary motion — the scarf and the hood's tip trailing the body — is
## CultistLagModifier, after the tree.
##
## Damage feedback (D12-B2.1, replacing the old visibility blink): a hit lights the cloth a
## warm red for a moment, then a soft pulse until the player's invulnerability ends
## (Balance.PLAYER_IFRAMES_MS). The character stays visible throughout. The cloth's
## emission is switched on once, black, when the view is built, so a flash only changes a
## value (turning emission on at the hit would compile a shader variant mid-fight); the
## materials are this instance's own. Death ends the flash.
##
## The cat in the arms (D12-B3.1): presentation only. Gameplay keeps the carried cat on the
## player's CarryAnchor (the throw's origin) and never moves it for looks. The player hands
## the view that cat's visual node (`hold()`), and each frame, once the skeleton's pose is
## final, the view lays it in the hands — so it rises with the carry, bobs with the run and
## never drifts from the hands while running or turning. The carry clip (D12-B3.2) is an
## authored two-handed cradle: the left hand under the cat's chest, the right under its
## hindquarters, a slight hunch over it, the dagger folded into the right fist; the cat sits
## between the two hands. While carrying, a hit's flinch leaves the arms in the cradle and
## an attack is a nod of the head (the attack is gameplay's, unchanged). When the cat leaves
## the arms —
## thrown, knocked loose, dropped on death, consumed — the visual eases back to its own node
## in a few frames instead of jumping from the hands to the anchor.

const POSE_IDLE := "idle"
const POSE_MOVE := "move"
const POSE_DASH := "dash"
const POSE_ATTACK := "attack"
const POSE_CARRY := "carry"

const MODEL := "res://assets/models/cultist/export/cultist.glb"
const RitualStaffScript := preload("res://scripts/presentation/ritual_staff_view.gd")
const WeaponGrip := preload("res://scripts/presentation/cultist_weapon_grip.gd")
const FieldMounts := preload("res://scripts/presentation/field_armament_mounts.gd")
const CradleRig := preload("res://scripts/presentation/cultist_cradle_modifier.gd")
const LOOPS := ["idle", "walk", "run", "dash", "carry"]
const SKEL := "CultistProto_Rig/Skeleton3D"
## Bones by role, for the tree's filters.
const UPPER := ["spine", "head", "hood_tip", "arm_L", "arm_R"]
## The carry layer: the cradle (both arms, the hunch) and the dagger folded into the fist.
const CARRY_BONES := ["spine", "head", "arm_L", "arm_R", "dagger"]
const RIGHT_SWING := ["spine", "head", "arm_R"]
## Original ritual sign, in the spine's local axes (+Z front in this GLB). The left arm
## gathers beside the ribcage, then lowers from the shoulder. Bone +Y points along the arm.
## The real rig has one arm bone, so bend the existing shoulder and keep
## the glove attachment exact instead of inventing an elbow or altering other bones.
const RITUAL_GATHER_DIR := Vector3(-0.63, -0.22, 0.74)
const RITUAL_OPEN_DIR := Vector3(-0.62, -0.60, 0.50)
const RITUAL_GATHER_FRACTION := 0.65
const RITUAL_OPEN_S := 0.045
const RITUAL_HOLD_S := 0.07
const RITUAL_END_S := 0.22
const RITUAL_LIBRARY := &"ritual_gesture"
enum RitualGesturePhase { IDLE, WINDUP, RELEASED }
## The authored run sweeps the stance foot 0.64 m in 3/24 s. At ordinary
## 6 m/s the visual clip needs only 1.172x rather than frantic 2.3x. Sample
## the actual body speed for carry and speed builds: the view is a reader
## only, and the animations cannot move the CharacterBody or change its hits.
const RUN_STANCE_SPEED := 0.64 * 24.0 / 3.0
const RUN_TIME_SCALE := 6.0 / RUN_STANCE_SPEED
## The damage flash: colour, the first strong beat and its strength, then the pulse.
const FLASH := Color(1.0, 0.36, 0.22)
const FLASH_HIT_S := 0.15
const FLASH_HIT_ENERGY := 0.25
const FLASH_PULSE_ENERGY := 0.12
const FLASH_PULSE_HZ := 7.0
## The carried cat's visual, relative to the hands (in the cultist's space: x right, y up,
## -z front; the cat's origin is at its feet), its turn across the arms, and how long it
## takes to return to its own node when let go.
const HOLD_OFFSET := Vector3(0.0, -0.17, -0.02)
const HOLD_YAW := deg_to_rad(-63.0)
const HOLD_RELEASE_S := 0.12
## The arm bones run shoulder to hand (tools/build_cultist_proto.py, SH_* -> HAND_*).
const ARM_LENGTH := 0.2776

var tree: AnimationTree
var anim_player: AnimationPlayer
var skeleton: Skeleton3D
var lag: CultistLagModifier
var cradle: CradleRig
var ritual_staff: RitualStaffScript
var staff_hand: MeshInstance3D
const KatanaModel := preload("res://scripts/presentation/ash_katana_mesh.gd")
var dagger_hand: MeshInstance3D
var _original_grip: ArrayMesh
var _plain_grip: ArrayMesh
var katana_blade: MeshInstance3D
var field_armaments: FieldMounts
var _field_walking := false
var _staff_arm: int = -1
var _staff_spine: int = -1
var _staff_grip_local := Vector3.ZERO
var _staff_carrying := false
var _staff_owner_alive := true
var pose: String = POSE_IDLE
var speed01: float = 0.0
var carrying: bool = false
var dead: bool = false
## Counts, for tests.
var attacks: int = 0
var hits: int = 0
var offers: int = 0
## Observables of presentation only, not the spell's gameplay clock.
var ritual_gestures: int = 0
var ritual_gesture_releases: int = 0
var ritual_gesture_phase := RitualGesturePhase.IDLE
var ritual_gesture_age: float = 0.0
var ritual_gesture_weight: float = 0.0
var ritual_pose_weight: float = 0.0
var ritual_gesture_uses_head: bool = false

var _motion_owner: CharacterBody3D
var _last_pos := Vector3.INF
var _last_yaw := 0.0
var _eye_fade := 1.0
var _flash_t := INF
var _cloth_mats: Array[StandardMaterial3D] = []
var _hit_shot: AnimationNodeOneShot
var _attack_shot: AnimationNodeOneShot
var _ritual_mix: AnimationNodeBlend2
var _ritual_windup_s: float = 0.18
var _ritual_release_weight: float = 0.0
## Tunable for review captures; production uses the constants.
var hold_offset := HOLD_OFFSET
var hold_yaw := HOLD_YAW
var _held: Node3D
var _held_rest := Transform3D.IDENTITY
var _held_last := Transform3D.IDENTITY
var _held_placed := false

func _init() -> void:
	model_path = MODEL

func _ready() -> void:
	super._ready()
	var owner_node := get_parent()
	while owner_node != null and not owner_node is CharacterBody3D:
		owner_node = owner_node.get_parent()
	_motion_owner = owner_node as CharacterBody3D
	anim_player = _model.find_children("*", "AnimationPlayer", true, false)[0]
	skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	for n in LOOPS:
		anim_player.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_build_ritual_poses()
	_build_tree()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(s) as StandardMaterial3D
			if mat != null and mat.vertex_color_use_as_albedo and not _cloth_mats.has(mat):
				mat.emission_enabled = true
				mat.emission = FLASH
				mat.emission_energy_multiplier = 0.0
				_cloth_mats.append(mat)
	Accessibility.changed.connect(func() -> void: _tick_flash(0.0))
	lag = CultistLagModifier.new()
	lag.name = "Lag"
	skeleton.add_child(lag)
	skeleton.skeleton_updated.connect(_place_held)
	_staff_arm = skeleton.find_bone("arm_L")
	_staff_spine = skeleton.find_bone("spine")
	if _staff_arm >= 0:
		# The original left mitten is centred just beyond the arm's endpoint
		# (build_cultist_proto.py, Blender -> native glTF axes). Keep the prop
		# exactly on that rendered hand as the original clips move it.
		var rest := skeleton.get_bone_global_rest(_staff_arm)
		_staff_grip_local = Vector3.UP * ARM_LENGTH + rest.basis.inverse() * Vector3(-0.002, -0.012, 0.010)
	ritual_staff = RitualStaffScript.new()
	add_child(ritual_staff)
	ritual_staff.set_glow_enabled(glow)
	staff_hand = WeaponGrip.left()
	ritual_staff.add_child(staff_hand)
	dagger_hand = WeaponGrip.attach_right(self,skeleton)
	cradle = CradleRig.new()
	cradle.name = "Cradle"
	cradle.holder = self
	skeleton.add_child(cradle)
	skeleton.skeleton_updated.connect(_place_staff)
	_place_staff()

## Exchange only the rigid weapon surface on the animated right hand. The
## original leather glove, corrective wrist, carry visibility and left staff stay intact.
func set_katana_visible(yes: bool) -> void:
	if not is_instance_valid(dagger_hand): return
	if yes and not is_instance_valid(katana_blade):
		_original_grip = dagger_hand.mesh
		_plain_grip = ArrayMesh.new()
		_plain_grip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_original_grip.surface_get_arrays(0))
		_plain_grip.surface_set_material(0,_original_grip.surface_get_material(0))
		katana_blade = MeshInstance3D.new()
		katana_blade.name = "HeldAshKatana"
		katana_blade.mesh = KatanaModel.geometry()
		dagger_hand.add_child(katana_blade)
	if is_instance_valid(katana_blade):
		katana_blade.visible = yes
		dagger_hand.mesh = _plain_grip if yes else _original_grip

## The real run's loadout is bound only after its owning Player has created it.
## Standalone model previews retain the original staff, dagger and 11 meshes.
func bind_field_armaments(loadout: Node) -> void:
	if is_instance_valid(field_armaments):return
	field_armaments=FieldMounts.new()
	field_armaments.name="FieldArmaments"
	add_child(field_armaments)
	field_armaments.bind(loadout)
	# These listeners run after WeaponLoadout's earlier connections. On the
	# same render frame as a picked card/phase change we see actual ownership.
	Events.upgrade_taken.connect(func(id:StringName,_level:int)->void:
		if id==FieldMounts.SICKLE:_follow_lunar_release(loadout)
		_place_staff())
	_follow_lunar_release(loadout)
	Events.level_state_changed.connect(func(_state:String)->void:_place_staff())
	RunState.run_started.connect(func()->void:
		if is_instance_valid(field_armaments):field_armaments.clear_run()
		_field_walking=false
		_place_staff())
	_place_staff()

func _follow_lunar_release(loadout:Node) -> void:
	# Lunar's real release listener is connected when the card is acquired.
	# Observe after it (also following same-player reset/reacquisition) so the
	# body blade disappears at the instant of the actual flight, not a frame later.
	if not is_instance_valid(loadout.weapon(FieldMounts.SICKLE)):return
	var cast:Node=loadout.player.ritual_cast
	if cast.gesture_release.is_connected(_place_staff):cast.gesture_release.disconnect(_place_staff)
	cast.gesture_release.connect(_place_staff)

func sync_field_walk(walking:bool) -> void:
	_field_walking=walking

func refresh_field_context() -> void:
	_place_staff()

func set_pose(new_pose: String, new_speed01: float = 0.0, new_carrying: bool = false) -> void:
	pose = new_pose
	speed01 = clampf(new_speed01, 0.0, 1.0)
	carrying = new_carrying
	_staff_carrying = new_carrying
	_sync_ritual_filter()
	_place_staff()

## These observations are separate from the left-arm gesture. A flinch/throw
## may suppress that pose, but the committed ritual (and the crystal's true
## release) still belongs to RitualCast. No animation decides a hit.
func begin_staff_cast(windup_s: float, committed_aim: Vector3) -> void:
	if is_instance_valid(ritual_staff) and not dead and _staff_owner_alive:
		ritual_staff.begin_cast(windup_s, committed_aim)
		_place_staff()

func release_staff_cast() -> void:
	if is_instance_valid(ritual_staff) and not dead and _staff_owner_alive:
		ritual_staff.release_cast()
		_place_staff()

func cancel_staff_cast() -> void:
	if is_instance_valid(ritual_staff):
		ritual_staff.cancel_cast()
		_place_staff()

## Actual carry transitions arrive before the next animation tick. Dismiss the
## staff before both hands take the cat, and restore/stow as soon as the actual
## cat leaves; the original visual cradle remains untouched.
func sync_staff_context(has_cat: bool, alive: bool) -> void:
	_staff_carrying = has_cat
	_staff_owner_alive = alive
	_place_staff()

## Centre of the original mitten at the cuff. The new palm bridges this wrist
## to the handle; the shaft no longer runs up the sleeve.
func staff_hand_position() -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	if _staff_arm < 0 or not is_instance_valid(skeleton) or not skeleton.is_inside_tree():
		return global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(_staff_arm) * _staff_grip_local

func _place_staff() -> void:
	# A final skeleton_updated can arrive during R/reload after the rig has
	# left the tree but before these object references are freed. World-space
	# attachment requires every participant to still be in the scene tree.
	if not is_inside_tree() or get_parent() == null \
			or not is_instance_valid(ritual_staff) or not ritual_staff.is_inside_tree() \
			or not is_instance_valid(skeleton) or not skeleton.is_inside_tree():
		return
	var in_cradle := _staff_carrying or (is_instance_valid(_held) and get_parent().is_ancestor_of(_held))
	if is_instance_valid(dagger_hand):
		# Let the original two mittens take the cat, without leaving a knife
		# silhouette in it during the transition into the carry clip.
		dagger_hand.visible = not in_cradle and not (is_playing("offer") or int(tree.get("parameters/offer_shot/request")) == AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	if dead or not _staff_owner_alive or in_cradle or _staff_arm < 0 or _staff_spine < 0:
		if is_instance_valid(field_armaments):field_armaments.hide_all()
		ritual_staff.place(Transform3D.IDENTITY, RitualStaffScript.Mode.HIDDEN)
		return
	# GLB faces +Z (the Model child turns PI); its negative X is the free arm.
	var rig_basis := skeleton.global_basis.orthonormalized()
	var outward := (-rig_basis.x * Vector3(1,0,1)).normalized()
	var front := (rig_basis.z * Vector3(1,0,1)).normalized()
	if outward.length_squared() < 0.001 or front.length_squared() < 0.001:
		if is_instance_valid(field_armaments):field_armaments.hide_all()
		return
	var blocked := _ritual_blocked() # hit / throw occupy the arms; don't clip them
	var grip := staff_hand_position()
	var occupied := false
	if is_instance_valid(field_armaments):
		# During easing out of the cradle the original hands remain occupied
		# even after the gameplay cat has left its CarryAnchor. Don't put an
		# auxiliary back in them early; the offer request is also immediate.
		var cradle_blend := float(tree.get("parameters/carry_mix/blend_amount"))>.035
		occupied=field_armaments.refresh(skeleton,grip,outward,front,_field_walking and pose==POSE_MOVE,
			pose==POSE_DASH,ritual_staff.phase!=RitualStaffScript.Phase.IDLE,blocked or cradle_blend)
	var stowed := blocked or occupied
	# The counterbalanced wrist rides the arm's actual forward/back swing.
	# At rest the crown leans out past the shoulder; during a sprint/dash
	# it trails. It no longer translates like an upright flagpole.
	var arm_pose := skeleton.global_transform * skeleton.get_bone_global_pose(_staff_arm)
	var swing := arm_pose.basis.y.normalized().dot(front)
	var tilt := outward * 0.40 + front * (0.20 + swing * 0.82)
	var mode := RitualStaffScript.Mode.HELD
	if stowed:
		# Along the free-arm side of the spine, behind the robe (opposite the
		# scarf). No sweep through either hand on a hit or offering animation.
		var spine_pose := skeleton.global_transform * skeleton.get_bone_global_pose(_staff_spine)
		grip = spine_pose.origin + outward * 0.34 - front * 0.27 + Vector3.UP * 0.04
		tilt = outward * 0.14 - front * 0.12
		mode = RitualStaffScript.Mode.STOWED
	elif ritual_staff.phase != RitualStaffScript.Phase.IDLE:
		# Point the crown toward the ACTUAL accepted ritual aim, but keep the
		# shaft predominantly upright/outside the hood and never swing the rig.
		var aim := ritual_staff.aim if ritual_staff.aim.length_squared() > 0.001 else front
		# A moderated diagonal wrist angle: the existing sleeve and mitten
		# travel with the supported shoulder. Do not force the shaft almost
		# horizontal (the lower ferrule would cross the cuff on a dash).
		# Release follow-through belongs to the existing free-arm clip.
		var cast_tilt := outward * 0.30 + aim * 0.90
		# A forward-diagonal lean compounds the outward tilt and drives the
		# lower ferrule backwards into the flared gold hem. Counterbalance
		# only that direction; a purely lateral cast keeps its full wrist
		# sweep. Smooth before charging so both gather and recovery stay
		# continuous, and retain the actual fixed glove/handle attachment.
		var side := cast_tilt.dot(outward)
		var side_limit := lerpf(1.20, 0.42, smoothstep(0.05, 0.50, cast_tilt.dot(front)))
		var safe_side := clampf(side, 0.42, side_limit)
		if safe_side != side:
			cast_tilt += outward * (safe_side - side)
		tilt = tilt.lerp(cast_tilt, ritual_staff.charge)
	elif pose == POSE_DASH:
		tilt -= front * 0.16
	var up := (Vector3.UP + tilt).normalized()
	var z := (front - up * front.dot(up)).normalized()
	var x := up.cross(z).normalized()
	var frame := Basis(x,up,z)
	if not stowed:
		grip -= frame * WeaponGrip.LEFT_WRIST
	staff_hand.visible = not stowed
	ritual_staff.place(Transform3D(frame,grip), mode)
	if occupied and is_instance_valid(field_armaments):field_armaments.support_staff(skeleton,grip,front)

## Fired by the player when an attack starts; a one-shot swing of the right arm.
func trigger_attack() -> void:
	if dead:
		return
	attacks += 1
	# Carrying, both hands are on the cat and the dagger is put away: the swing is a nod of
	# the head only — the spine would carry the whole cradle with it. The attack itself is
	# gameplay's, unchanged.
	for bone in ["arm_R", "spine"]:
		_attack_shot.set_filter_path(NodePath("%s:%s" % [SKEL, bone]), not carrying)
	_fire("attack")

## Presentation events from the committed spell. The gather can hold longer than its
## authored wind-up; only the real release event opens the gesture, never its age.
func begin_ritual_gesture(windup_s: float) -> void:
	if _ritual_blocked() or not is_finite(windup_s) or windup_s <= 0.0:
		return
	ritual_gestures += 1
	_ritual_windup_s = windup_s
	ritual_gesture_phase = RitualGesturePhase.WINDUP
	ritual_gesture_age = 0.0
	_sync_ritual_filter()
	_set_ritual_weights(0.0, 0.0)

func release_ritual_gesture() -> void:
	if ritual_gesture_phase != RitualGesturePhase.WINDUP:
		return
	if _ritual_blocked():
		cancel_ritual_gesture()
		return
	ritual_gesture_releases += 1
	ritual_gesture_phase = RitualGesturePhase.RELEASED
	ritual_gesture_age = 0.0
	# On a slow drawing frame the gather may not have reached full weight yet.
	# Continue from the visible pose rather than jump when the spell releases.
	_ritual_release_weight = ritual_gesture_weight

func cancel_ritual_gesture() -> void:
	ritual_gesture_phase = RitualGesturePhase.IDLE
	ritual_gesture_age = 0.0
	_ritual_release_weight = 0.0
	_set_ritual_weights(0.0, 0.0)

## Only the display ticks here, on scaled game time. No gameplay reads this state.
func advance_ritual_gesture(delta: float) -> void:
	if ritual_gesture_phase == RitualGesturePhase.IDLE:
		return
	if _ritual_blocked():
		cancel_ritual_gesture()
		return
	if not is_finite(delta) or delta <= 0.0 or get_tree().paused:
		return
	ritual_gesture_age += delta
	_sync_ritual_filter()
	if ritual_gesture_phase == RitualGesturePhase.WINDUP:
		_set_ritual_weights(smoothstep(0.0, _ritual_windup_s * RITUAL_GATHER_FRACTION, ritual_gesture_age), 0.0)
	elif ritual_gesture_age >= RITUAL_END_S:
		cancel_ritual_gesture()
	else:
		var open := smoothstep(0.0, RITUAL_OPEN_S, ritual_gesture_age)
		var fade := 1.0 - smoothstep(RITUAL_HOLD_S, RITUAL_END_S, ritual_gesture_age)
		_set_ritual_weights(lerpf(_ritual_release_weight, 1.0, open) * fade, open)

func _set_ritual_weights(weight: float, pose_mix: float) -> void:
	ritual_gesture_weight = weight
	ritual_pose_weight = pose_mix
	if tree != null:
		tree.set("parameters/ritual_mix/blend_amount", weight)
		tree.set("parameters/ritual_pose/blend_amount", pose_mix)

## Catching a cat during the wind-up switches the mask before the next tree sample.
## The two-handed cradle is never overlaid by the ritual gesture, even for one frame.
func _sync_ritual_filter() -> void:
	if _ritual_mix == null:
		return
	var use_head := carrying or is_instance_valid(_held)
	if ritual_gesture_uses_head == use_head:
		return
	ritual_gesture_uses_head = use_head
	_ritual_mix.set_filter_path(NodePath("%s:arm_L" % SKEL), not use_head)
	_ritual_mix.set_filter_path(NodePath("%s:head" % SKEL), use_head)

func _ritual_blocked() -> bool:
	if dead or tree == null:
		return true
	# A flinch or throw may have requested FIRE earlier this same tick, before
	# AnimationTree has consumed it and reported the active one-shot.
	for shot in ["hit", "offer"]:
		if is_playing(shot) or int(tree.get("parameters/%s_shot/request" % shot)) == AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE:
			return true
	return false

## A hit that did not kill: the flinch and the damage flash.
func hurt() -> void:
	if dead:
		return
	# Cancel just the character gesture. The committed spell belongs to gameplay.
	cancel_ritual_gesture()
	hits += 1
	# Carrying, the flinch leaves the arms alone: the hit clip holds them at rest (hanging),
	# which would drop the cat into the robe for a moment (D12-B3.1).
	for arm in ["arm_L", "arm_R"]:
		_hit_shot.set_filter_path(NodePath("%s:%s" % [SKEL, arm]), not carrying)
	_fire("hit")
	_place_staff()
	_flash_t = 0.0
	_set_flash(FLASH_HIT_ENERGY)          # lit on the hit's own frame, not the next

## The cat thrown from the arms: the offering gesture.
func offer() -> void:
	if dead:
		return
	cancel_ritual_gesture()
	offers += 1
	_fire("offer")
	_place_staff()

## Death: every one-shot is cut, the flash ends, and the death clip plays once and holds.
func die() -> void:
	if dead:
		return
	dead = true
	cancel_staff_cast()
	cancel_ritual_gesture()
	for shot in ["attack", "hit", "offer"]:
		tree.set("parameters/%s_shot/request" % shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	tree.set("parameters/life/transition_request", "dead")
	_flash_t = INF
	_set_flash(0.0)

## The visual node of the cat in the arms, or null when they are empty. Called every frame
## by the player; only the picture moves (see the class comment).
func hold(visual: Node3D) -> void:
	if visual == _held:
		return
	_let_go()
	if visual != null and is_instance_valid(visual):
		# Caught again while still easing back from the last throw: that ease stops here.
		if visual.has_meta(&"hold_release"):
			var easing: Tween = visual.get_meta(&"hold_release")
			if easing != null and easing.is_valid():
				easing.kill()
			visual.remove_meta(&"hold_release")
		_held = visual
		# Its own place under the cat is the origin, at its own scale (a species' size).
		var size := visual.transform.basis.get_scale()
		if visual is CatPresentation:size = visual.look.get("scale",Vector3.ONE)
		_held_rest = Transform3D(Basis.from_scale(size), Vector3.ZERO)
		_held_placed = false
	_sync_ritual_filter()
	_place_staff()

## The cat's visual, if one is held (tests).
func held() -> Node3D:
	return _held

## Where the held cat's visual goes now, in world space: across the forearms at the hands.
func hold_transform() -> Transform3D:
	if is_instance_valid(cradle) and cradle.valid and is_instance_valid(_held):return global_transform*cradle.pose
	var between := Vector3.ZERO
	for bone in ["arm_L", "arm_R"]:
		var arm: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))
		between += (arm.origin + arm.basis.y.normalized() * ARM_LENGTH) * 0.5
	var hands := global_transform.affine_inverse() * between
	var basis := global_basis.orthonormalized() * Basis(Vector3.UP, hold_yaw)
	return Transform3D(basis, global_transform * (hands + hold_offset))

func _place_held() -> void:
	# A final skeleton update can arrive while a scene containing a carried cat
	# is being detached. No world-space hand or cat transform exists then.
	if not is_inside_tree() or not is_instance_valid(skeleton) or not skeleton.is_inside_tree():
		return
	if _held == null:
		return
	# Gone from the arms without a word (dropped on death, knocked loose, consumed): it is
	# no longer under this player.
	if not is_instance_valid(_held) or not _held.is_inside_tree() or not get_parent().is_ancestor_of(_held):
		_let_go()
		return
	var to := hold_transform()
	# Species scale stays along CAT-local axes, not the rotated world axes.
	_held.global_transform = Transform3D(to.basis*Basis.from_scale(_held_rest.basis.get_scale()), to.origin)
	if is_instance_valid(cradle) and _held is CatPresentation:cradle.observe_final(_held)
	_held_last = _held.global_transform
	_held_placed = true

func _let_go() -> void:
	var visual := _held
	_held = null
	if is_instance_valid(cradle):cradle.release()
	if visual == null or not is_instance_valid(visual):
		return
	if not _held_placed or not visual.is_inside_tree():
		visual.transform = _held_rest
		return
	# From where it was in the hands, back to its own node.
	visual.global_transform = _held_last
	var tween := visual.create_tween()
	tween.tween_property(visual, "transform", _held_rest, HOLD_RELEASE_S) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	visual.set_meta(&"hold_release", tween)

func is_playing(shot: String) -> bool:
	return bool(tree.get("parameters/%s_shot/active" % shot))

## The damage flash's strength now, 0..1 (tests).
func flash_level() -> float:
	return _cloth_mats[0].emission_energy_multiplier / FLASH_HIT_ENERGY if not _cloth_mats.is_empty() else 0.0

# --- each frame ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	super._process(delta)
	var moving := pose == POSE_MOVE
	var blend := speed01 if moving else 0.0
	var cadence := lerpf(1.0, RUN_TIME_SCALE, blend)
	if moving and is_instance_valid(_motion_owner):
		var planar := Vector2(_motion_owner.velocity.x, _motion_owner.velocity.z).length()
		# speed01 is relative to the *unladen* speed. At 4–5 m/s with a
		# cat this is still a full stride; slow the same gait instead of
		# ghosting the short walk and long run clips together.
		blend = maxf(blend, smoothstep(1.0, 3.05, planar))
		var sprint := clampf(planar / RUN_STANCE_SPEED, 0.46, 1.95)
		cadence = lerpf(cadence, sprint, smoothstep(0.65, 1.0, blend))
	tree.set("parameters/loco/blend_position", blend)
	tree.set("parameters/loco_speed/scale", cadence)
	_approach("parameters/dash_mix/blend_amount", 1.0 if pose == POSE_DASH else 0.0, 14.0, delta)
	_approach("parameters/carry_mix/blend_amount", 1.0 if carrying else 0.0, 10.0, delta)
	advance_ritual_gesture(delta)
	if is_instance_valid(ritual_staff):
		ritual_staff.advance_cast(delta)
	_place_staff()
	_feed_lag(delta)
	_tick_flash(delta)
	if dead:
		_eye_fade = maxf(0.0, _eye_fade - delta * 0.8)
		for m in _eye_materials:
			m.emission_energy_multiplier = EYE_ENERGY * _eye_fade

func _apply_glow() -> void:
	super._apply_glow()
	if is_instance_valid(ritual_staff):
		ritual_staff.set_glow_enabled(glow)

func _feed_lag(delta: float) -> void:
	var here := global_position
	var yaw := global_rotation.y
	if _last_pos != Vector3.INF and delta > 0.0:
		var v := (here - _last_pos) / delta
		# Skeleton space: the model is turned to face -Z, its skeleton's +Z is the front.
		lag.body_velocity = skeleton.global_basis.inverse() * v
		lag.turn_rate = wrapf(yaw - _last_yaw, -PI, PI) / delta
	_last_pos = here
	_last_yaw = yaw

func _tick_flash(delta: float) -> void:
	if _flash_t == INF:
		return
	_flash_t += delta
	var window := Balance.PLAYER_IFRAMES_MS / 1000.0
	var e := 0.0
	if _flash_t < FLASH_HIT_S:
		e = FLASH_HIT_ENERGY * (1.0 - _flash_t / FLASH_HIT_S * 0.5)      # a warm hit, easing
	elif _flash_t < window:
		var fade := 1.0 - (_flash_t - FLASH_HIT_S) / (window - FLASH_HIT_S)
		e = FLASH_PULSE_ENERGY * fade
		if not Accessibility.reduced:
			e *= 0.5 + 0.5 * cos((_flash_t - FLASH_HIT_S) * TAU * FLASH_PULSE_HZ)
	else:
		_flash_t = INF
	_set_flash(e)

func _set_flash(energy: float) -> void:
	for m in _cloth_mats:
		m.emission_energy_multiplier = energy * Accessibility.flash_gain()

func _approach(param: String, target: float, rate: float, delta: float) -> void:
	var v: float = tree.get(param)
	tree.set(param, move_toward(v, target, rate * delta))

func _fire(shot: String) -> void:
	tree.set("parameters/%s_shot/request" % shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

# --- the tree ------------------------------------------------------------------------------

## Two held poses, made once for this view's AnimationPlayer (the original GLB library
## and its authored animations are not modified). The blend graph, not the clip length,
## decides when they appear and how long they last.
func _build_ritual_poses() -> void:
	var arm := skeleton.find_bone("arm_L")
	var head := skeleton.find_bone("head")
	var arm_rest := skeleton.get_bone_rest(arm).basis.orthonormalized().get_rotation_quaternion()
	var head_rest := skeleton.get_bone_rest(head).basis.orthonormalized().get_rotation_quaternion()
	var arm_gather := _ritual_arm_rotation(arm_rest, RITUAL_GATHER_DIR)
	var arm_open := _ritual_arm_rotation(arm_rest, RITUAL_OPEN_DIR)
	# A wary lift and nod when both hands are occupied. No spine change means the
	# hands, the attached cat and folded dagger keep the ordinary carry pose.
	var head_gather := Quaternion(Vector3.BACK, deg_to_rad(6.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(-18.0)) * head_rest
	var head_open := Quaternion(Vector3.RIGHT, deg_to_rad(8.0)) * head_rest
	var library := AnimationLibrary.new()
	library.add_animation(&"gather", _ritual_pose_clip(arm_gather, head_gather))
	library.add_animation(&"open", _ritual_pose_clip(arm_open, head_open))
	anim_player.add_animation_library(RITUAL_LIBRARY, library)

func _ritual_arm_rotation(rest: Quaternion, toward: Vector3) -> Quaternion:
	return (Quaternion((rest * Vector3.UP).normalized(), toward.normalized()) * rest).normalized()

func _ritual_pose_clip(arm: Quaternion, head: Quaternion) -> Animation:
	var clip := Animation.new()
	clip.length = 1.0
	clip.loop_mode = Animation.LOOP_LINEAR
	for item in [["arm_L", arm], ["head", head]]:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("%s:%s" % [SKEL, item[0]]))
		clip.rotation_track_insert_key(track, 0.0, item[1])
		clip.rotation_track_insert_key(track, clip.length, item[1])
	return clip

func _anim(clip: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = clip
	return a

func _filtered(node: AnimationNode, bones: Array) -> void:
	node.filter_enabled = true
	for b in bones:
		node.set_filter_path(NodePath("%s:%s" % [SKEL, b]), true)

func _shot(fade_in: float, fade_out: float, bones: Array) -> AnimationNodeOneShot:
	var s := AnimationNodeOneShot.new()
	s.fadein_time = fade_in
	s.fadeout_time = fade_out
	if not bones.is_empty():
		_filtered(s, bones)
	return s

func _build_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.sync = true
	loco.add_blend_point(_anim("idle"), 0.0, -1, &"idle")
	loco.add_blend_point(_anim("walk"), 0.35, -1, &"walk")
	loco.add_blend_point(_anim("run"), 1.0, -1, &"run")
	bt.add_node("loco", loco)
	bt.add_node("loco_speed", AnimationNodeTimeScale.new())
	bt.add_node("dash", _anim("dash"))
	bt.add_node("dash_mix", AnimationNodeBlend2.new())
	bt.add_node("carry", _anim("carry"))
	var carry_mix := AnimationNodeBlend2.new()
	_filtered(carry_mix, CARRY_BONES)
	bt.add_node("carry_mix", carry_mix)
	bt.add_node("attack", _anim("attack"))
	_attack_shot = _shot(0.04, 0.12, RIGHT_SWING)
	bt.add_node("attack_shot", _attack_shot)
	bt.add_node("ritual_gather", _anim("ritual_gesture/gather"))
	bt.add_node("ritual_open", _anim("ritual_gesture/open"))
	bt.add_node("ritual_pose", AnimationNodeBlend2.new())
	_ritual_mix = AnimationNodeBlend2.new()
	_filtered(_ritual_mix, ["arm_L"])
	_sync_ritual_filter()
	bt.add_node("ritual_mix", _ritual_mix)
	bt.add_node("hit", _anim("hit"))
	_hit_shot = _shot(0.03, 0.10, ["root", "hips"] + UPPER)
	bt.add_node("hit_shot", _hit_shot)
	bt.add_node("offer", _anim("offer"))
	bt.add_node("offer_shot", _shot(0.05, 0.12, ["root"] + UPPER))
	var death := _anim("death")
	death.play_mode = AnimationNodeAnimation.PLAY_MODE_FORWARD
	bt.add_node("death", death)
	var life := AnimationNodeTransition.new()
	life.xfade_time = 0.12
	life.add_input("alive")
	life.add_input("dead")
	bt.add_node("life", life)
	bt.connect_node("loco_speed", 0, "loco")
	bt.connect_node("dash_mix", 0, "loco_speed")
	bt.connect_node("dash_mix", 1, "dash")
	bt.connect_node("carry_mix", 0, "dash_mix")
	bt.connect_node("carry_mix", 1, "carry")
	bt.connect_node("ritual_pose", 0, "ritual_gather")
	bt.connect_node("ritual_pose", 1, "ritual_open")
	bt.connect_node("ritual_mix", 0, "carry_mix")
	bt.connect_node("ritual_mix", 1, "ritual_pose")
	# Preserve the dagger's normal head nod when both attacks overlap in a cradle.
	# Outside carry, the ritual sign occupies only arm_L, not the dagger's bones.
	bt.connect_node("attack_shot", 0, "ritual_mix")
	bt.connect_node("attack_shot", 1, "attack")
	bt.connect_node("hit_shot", 0, "attack_shot")
	bt.connect_node("hit_shot", 1, "hit")
	bt.connect_node("offer_shot", 0, "hit_shot")
	bt.connect_node("offer_shot", 1, "offer")
	bt.connect_node("life", 0, "offer_shot")
	bt.connect_node("life", 1, "death")
	bt.connect_node("output", 0, "life")
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	_model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.anim_player = tree.get_path_to(anim_player)
	tree.tree_root = bt
	tree.active = true
	tree.set("parameters/loco_speed/scale", 1.0)
	tree.set("parameters/dash_mix/blend_amount", 0.0)
	tree.set("parameters/carry_mix/blend_amount", 0.0)
	_set_ritual_weights(0.0, 0.0)
	tree.set("parameters/life/transition_request", "alive")
