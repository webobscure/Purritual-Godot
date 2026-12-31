extends Node3D
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const Shell := preload("res://scripts/presentation/monsters/monster_shell.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[PASS] " if ok else "[FAIL] ", label)

func _ready() -> void:
	var saved_marks := Accessibility.boss_marks
	for entry in Roster.CATALOG:
		var boss: CharacterBody3D = load(entry.scene).instantiate()
		add_child(boss)
		boss.set_physics_process(false)
		var shell: Shell = boss.get_node("ModelRoot/MonsterShell")
		var model := shell._model
		var label: String = entry.id + " "
		check(shell.is_visible_in_tree() and shell.get_child_count()==19 and shell._sides.size()==2
			and shell._skull.position.y>3.4 and shell._sides[0].foot.position.y<.31, label+"upright with two grounded feet")
		check(shell.find_children("*","CollisionObject3D",true,false).is_empty() and not shell._cat_layers.is_empty()
			and shell._cat_layers.keys().all(func(m):return m.layers==0),label+"one visible body and no extra colliders")
		_check_gear(boss,shell,label)
		_check_motion(boss,shell,label)
		_check_impact(boss,label)
		var start := shell._sides[0].hand.position
		model.play_state(BossModel.STATE_WINDUP,800.)
		for i in 20: shell._process(1./60.)
		var wind := shell._sides[0].hand.position
		if entry.id == Roster.LUNAR: check(shell._arrow.visible,label+"arrow nocked during windup")
		model.play_state(BossModel.STATE_RELEASE,500.)
		for i in 15: shell._process(1./60.)
		check(start.distance_to(wind)>.3 and wind.distance_to(shell._sides[0].hand.position)>.35
			and boss.health.hp==boss.health.max_hp,label+"distinct windup and release without damage")
		model.rotation.y += .9
		shell._process(.016)
		var displaced := shell._swing.length()
		for i in 40: shell._process(.05)
		check((Accessibility.reduced or displaced>.01) and shell._swing.length()<.001,label+"bounded turn response settles")
		model.play_state(BossModel.STATE_CHASE)
		var left := false
		var right := false
		var supported := true
		for i in 60:
			boss.position.z -= .04
			shell._process(1./60.)
			var a := shell._sides[0].foot.position.y
			var b := shell._sides[1].foot.position.y
			left = left or a>.49
			right = right or b>.49
			supported = supported and minf(a,b)<.31
		check(left and right and supported,label+"alternating feet keep ground contact")
		boss.health.apply_damage(1)
		shell._process(1./60.)
		check(shell._hit>0. and (Accessibility.reduced or shell._swing.y>0.),label+"hit drives the shell")
		var coat := shell._cat_layers.keys()
		model.play_state(BossModel.STATE_DEFEAT)
		shell._process(1.7)
		check(is_zero_approx(shell._material.get_shader_parameter("sight")),label+"eyes go dark before the shell breaks")
		shell.direct_release()
		shell.separate(0.,false)
		var kneel := shell._skull.position
		shell.separate(.5,false)
		check(kneel.y<2.2 and shell._skull.position.y>kneel.y and shell.visible,label+"kneel and break apart")
		shell.separate(1.,true)
		check(not shell.visible and not shell.is_processing() and coat.all(func(m):return m.layers==GreatOneModel.FUR_LAYER),
			label+"skip restores only native cat")
		boss.free()
	Accessibility.boss_marks = saved_marks
	Accessibility.boss_marks_changed.emit()
	print("checks: ",checks,"    failures: ",failures)
	print("RESULT: ALL PASS" if failures==0 else "RESULT: FAILURES PRESENT")
	TestExit.quit(get_tree(),0 if failures==0 else 1)

func _check_gear(boss, shell: Shell, label: String) -> void:
	var id: StringName = boss.boss_id()
	var texture: Texture2D = shell._material.get_shader_parameter("ornament")
	var mapped := texture.resource_path.ends_with("/%s.png" % id)
	for m: MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
		var arrays := m.mesh.surface_get_arrays(0)
		mapped = mapped and arrays[Mesh.ARRAY_TEX_UV] != null and arrays[Mesh.ARRAY_TEX_UV].size() == arrays[Mesh.ARRAY_VERTEX].size()
	check(mapped, label+"all shell and weapon surfaces have UVs and the matching engraving")
	check(shell._weapons.size() == (2 if id == Roster.BENGAL else 1)
		and shell._weapons[0].get_parent() == shell._sides[0].hand
		and shell._weapons[0].material_override == shell._material, label+"held weapon shares the rune and erosion material")
	var ink: Node3D
	match id:
		Roster.GREAT_ONE:
			boss.show_telegraph(true)
			ink = boss.telegraph
		Roster.ORACLE:
			ink = boss._tell
			ink.begin(Vector3.ZERO,false,Color.WHITE)
		Roster.REGENT:
			ink = boss._tell
			ink.begin(Vector3.ZERO,Vector3.FORWARD*5.,Vector3.FORWARD,Color.WHITE)
		Roster.BENGAL:
			ink = boss._tell
			ink.begin(Vector3.ZERO,2.,Color.WHITE)
		Roster.LUNAR:
			ink = boss._tell
			ink.begin(Vector3.ZERO,0.,.4,2.,8.,Color.WHITE)
	var surfaces := ink.find_children("*","MeshInstance3D",true,false)
	if ink is MeshInstance3D: surfaces.append(ink)
	for on in [true,false]:
		Accessibility.boss_marks = on
		Accessibility.boss_marks_changed.emit()
		check(ink.is_visible_in_tree() and not surfaces.is_empty()
			and surfaces.all(func(m):return (m.layers != 0) == on), label+"preview drawable %s without cancellation" % on)
	match id:
		Roster.ORACLE:
			ink.mark_active()
			check(surfaces.all(func(m):return m.layers != 0),label+"released spell remains visible")
		Roster.LUNAR:
			ink.mark_active(2.,2.8)
			check(surfaces[0].layers!=0,label+"released volley remains visible")
		Roster.BENGAL:
			check(ink.owns_commit(Vector3.ZERO,2.),label+"hidden preview keeps the landing")
	boss.show_telegraph(false)

func _check_impact(boss, label: String) -> void:
	var player = preload("res://scenes/entities/player.tscn").instantiate()
	add_child(player)
	player.position = Vector3(0,0,-4)
	var expected: Vector3
	match boss.boss_id():
		Roster.GREAT_ONE: expected = Vector3.FORWARD*Balance.HAMMER_PUSH
		Roster.ORACLE:
			check(boss.weapon_impulse(player.position).z < 0.,label+"inner blast repels")
			boss._committed_annulus = true
			expected = Vector3.BACK*Balance.SCEPTRE_PULL
		Roster.REGENT:
			boss._charge_dir = Vector3.RIGHT
			expected = Vector3.RIGHT*Balance.LANCE_PUSH
		Roster.BENGAL:
			check(boss.weapon_impulse(player.position).x>0.,label+"primary cut goes right")
			boss._jump_kind = boss.COUNTER_WOUND
			expected = Vector3.LEFT*Balance.KATANA_PUSH
		Roster.LUNAR:
			check(is_equal_approx(boss.weapon_impulse(player.position).length(),Balance.VOLLEY_PUSH),label+"broad volley")
			boss._commit = {"kind":&"narrow"}
			expected = Vector3.FORWARD*Balance.PIERCING_VOLLEY_PUSH
	var accepted: bool = player.health.apply_damage(1,boss)
	check(accepted and player._knockback.is_equal_approx(expected),label+"weapon impulse on accepted hit")
	player._knockback = Vector3.ZERO
	check(not player.health.apply_damage(1,boss) and player._knockback.is_zero_approx(),label+"no impulse through i-frames")
	player.free()

func _sample(boss, shell: Shell, t: float, index := 0) -> Transform3D:
	shell._motion.sample(boss.boss_id(),boss,t,false)
	shell._brace = shell._motion.stance
	shell._strike = shell._motion.strike
	shell._pose(0.)
	return shell._sides[index].hand.transform * shell._weapons[index].transform

func _check_motion(boss, shell: Shell, label: String) -> void:
	var rest := _sample(boss,shell,0.)
	var hold := _sample(boss,shell,.63)
	var blow := _sample(boss,shell,1.)
	var returned := _sample(boss,shell,3.)
	check(rest.is_equal_approx(returned) and is_zero_approx(shell._motion.charge),
		label+"fully lowers weapon and extinguishes charge")
	var stable := true
	var planted := true
	for i in 121:
		var pose := _sample(boss,shell,i/40.)
		if i<34:
			planted = planted and minf(shell._sides[0].foot.position.y,shell._sides[1].foot.position.y)<.31
		stable = stable and pose.is_finite() and is_equal_approx(pose.basis.determinant(),1.)
	check(planted,label+"one foot supports the windup")
	check(stable,label+"orthogonal weapon frame through the swing")
	match boss.boss_id():
		Roster.GREAT_ONE:
			check((hold*Vector3(0,1.89,0)).y > 5. and absf((blow*Vector3(0,1.89,0)).x)<.05,
				label+"hammer rises and lands on the lane centre")
			var low := INF
			for v: Vector3 in shell._weapons[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				low = minf(low,(blow*v).y)
			check(absf(low)<.035,label+"hammer meets the ground on the first damaging tick")
			boss._enter("paw_swipe")
			boss._current.physics_update(boss.phase_value("telegraph_ms")*.001+.001)
			shell._process(1./144.)
			var live := shell._sides[0].hand.transform * shell._weapons[0].transform
			check(is_equal_approx(boss.attack_progress(),1.) and live.is_equal_approx(blow),
				label+"committed clock reaches contact without render lag")
			boss._enter("idle")
		Roster.ORACLE:
			check(absf((blow*Vector3(0,-1.7,0)).y)<.01,label+"disc plants the sceptre")
			boss.last_pulse_kind = &"outer"
			var wide := _sample(boss,shell,.66)
			var closed := _sample(boss,shell,1.)
			check(wide.origin.x < -2.7 and closed.origin.x > -.8,label+"ring gathers from outside in")
			boss.last_pulse_kind = &""
		Roster.REGENT:
			for grip in [hold,blow]:
				check(absf((grip*Vector3(0,3.48,0)).x)<.04,label+"lance tip aligned with charge")
		Roster.BENGAL:
			var high := _sample(boss,shell,1.5)
			var low := _sample(boss,shell,2.)
			check(high.origin.y>3. and low.origin.y<1.2 and low.basis.y.y<0.,
				label+"blades descend at landing, not liftoff")
			var leading := _sample(boss,shell,2.,1)
			check(leading.origin.y<low.origin.y and is_equal_approx(leading.origin.y,1.03),
				label+"leading blade finishes on contact, second blade follows")
			var twist := shell._motion.twist
			boss._jump_kind = boss.COUNTER_WOUND
			_sample(boss,shell,2.)
			check(is_equal_approx(twist,-shell._motion.twist),label+"counter reverses the cut")
			boss._jump_kind = boss.WOUND
		Roster.LUNAR:
			for side: float in [-1.,0.,1.]:
				boss.volley_gap_side = side
				_sample(boss,shell,.9)
				var aim := -shell._arrow.global_basis.z.normalized()
				var gap := Vector3.FORWARD.rotated(Vector3.UP,side*deg_to_rad(60.))
				check(aim.angle_to(gap)>deg_to_rad(43.),label+"arrow clears the safe opening %s" % side)
			check(shell._arrow.visible and shell._arrow.position.z>1.95,label+"full draw held until release")
			_sample(boss,shell,1.)
			check(not shell._arrow.visible and is_equal_approx(shell._strings[0].position.z,.6),
				label+"arrow and string release with the wave")
	_sample(boss,shell,0.)
