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
	var marks := Accessibility.boss_marks
	var quiet := Accessibility.reduced
	Accessibility.boss_marks = false
	for entry in Roster.CATALOG:
		_attack(entry,false)
		_attack(entry,true)
	Accessibility.boss_marks = marks
	Accessibility.reduced = quiet
	print("checks: ",checks,"    failures: ",failures)
	print("RESULT: ALL PASS" if failures==0 else "RESULT: FAILURES PRESENT")
	TestExit.quit(get_tree(),int(failures>0))

func _attack(entry: Dictionary, quiet: bool) -> void:
	Accessibility.reduced = quiet
	var player = preload("res://scenes/entities/player.tscn").instantiate()
	add_child(player)
	player.health.grant_invulnerability(9999.)
	player.position = Vector3(3.72,0.,0.)
	var boss = load(entry.scene).instantiate()
	add_child(boss)
	boss.set_fight_active(true)
	boss._target = player
	var shell: Shell = boss.get_node("ModelRoot/MonsterShell")
	var label: String = entry.id + (" reduced " if quiet else " ")
	match entry.id:
		Roster.GREAT_ONE: boss._enter("paw_swipe")
		Roster.ORACLE:
			boss._next_annulus = quiet
			boss._begin_pulse()
		Roster.REGENT: boss._begin_charge()
		Roster.BENGAL: boss._begin_jump(player)
		Roster.LUNAR:
			if quiet:
				boss.phase_index = 1
				boss._next_narrow = true
			boss._begin_wave()
	var hidden := true
	var shown := false
	var finite := true
	var aligned := true
	var airborne := false
	var landing := false
	var interrupted := false
	for i in 200:
		boss._physics_process(1./60.)
		shell._process(1./60.)
		var t: float = boss.attack_progress()
		var fx := shell._fx
		if not fx or not fx.visible: continue
		hidden = hidden and t >= 1.
		shown = shown or fx.is_visible_in_tree()
		finite = finite and fx.mesh.get_surface_count()==1 and fx.get_aabb().is_finite()
		match entry.id:
			Roster.GREAT_ONE:
				var p := fx.get_aabb().get_center()+fx.global_position
				aligned = aligned and absf(p.x-Balance.boss_preferred_range()) < .85 and absf(p.z)<.85
			Roster.ORACLE:
				var inner := Balance.ORACLE_INNER_RADIUS if quiet else 0.
				var outer := Balance.ORACLE_OUTER_RADIUS if quiet else Balance.ORACLE_INNER_RADIUS
				for v: Vector3 in fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					var radius := Vector2(v.x,v.z).length()
					aligned = aligned and radius>=inner and radius<=outer
			Roster.REGENT:
				var tip := shell._weapons[0].global_transform*Shell.Relic.SPEAR_TIP
				aligned = aligned and fx.get_aabb().grow(.001).has_point(tip-fx.global_position)
			Roster.BENGAL:
				airborne = airborne or (t<2. and fx._paths[0].size()>1 and fx._paths[1].size()>1)
				landing = landing or t>=2.
			Roster.LUNAR:
				var wave: Dictionary = boss.committed_wave()
				var band: Vector2 = boss.active_band()
				aligned = aligned and (wave.kind==&"narrow")==quiet
				for v: Vector3 in fx.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					var radius := Vector2(v.x,v.z).length()
					aligned = aligned and absf(angle_difference(atan2(v.z,v.x),wave.heading))>=wave.gap_half \
						and radius>=band.x-.002 and radius<=band.y+.002
		if quiet and t >= 1.8:
			interrupted = true
			break
	check(hidden and shown and finite,label+"one finite batch after release, hidden previews")
	check(aligned and (entry.id!=Roster.BENGAL or (airborne and (quiet or landing))),label+"traces follow the actual attack")
	check(shell._fx and shell._fx._ink.get_shader_parameter("rune")==shell._fit.ember,label+"weapon rune tint")
	check(shell._fx and shell._fx._ink.get_shader_parameter("gain")==Accessibility.flash_gain(),label+"flash gain")
	check(player.health.hp==player.health.max_hp,label+"no additional damage")
	if quiet:
		check(interrupted,label+"interrupt while visible")
	else:
		check(shell._fx and not shell._fx.visible,label+"natural expiry")
	boss.set_fight_active(false)
	shell._process(.01)
	check(shell._fx and not shell._fx.visible and not shell._fx.mesh.get_surface_count(),label+"cancel clears geometry")
	boss.free()
	player.free()
