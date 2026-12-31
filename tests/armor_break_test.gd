extends Node3D
const Roster := preload("res://scripts/bosses/boss_roster.gd")
const Shell := preload("res://scripts/presentation/monsters/monster_shell.gd")
var checks := 0
var failures := 0
var _paths: Array[Vector3] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[PASS] " if ok else "[FAIL] ", label)

func _ready() -> void:
	var saved := Accessibility.reduced
	for entry in Roster.CATALOG:
		Accessibility.reduced = false
		_open(entry)
		Accessibility.reduced = true
		_quiet(entry)
	Accessibility.reduced = saved
	print("checks: ",checks,"    failures: ",failures)
	print("RESULT: ALL PASS" if failures==0 else "RESULT: FAILURES PRESENT")
	TestExit.quit(get_tree(),int(failures>0))

func _open(entry: Dictionary) -> void:
	var label: String = entry.id+" "
	var boss: Node3D = load(entry.scene).instantiate()
	add_child(boss)
	boss.rotation.y = .74
	var shell: Shell = boss.get_node("ModelRoot/MonsterShell")
	var coat := shell._cat_layers.keys()
	shell.direct_release()
	shell._model.play_state(BossModel.STATE_WINDUP,800.)
	shell._process(.57)
	var raised := shell._weapons[0].position
	var grip := shell._sides[0].hand.position
	shell._model.play_state(BossModel.STATE_DEFEAT)
	shell._process(1./60.)
	check(shell._sides[0].hand.position.distance_to(grip)<.08 and shell._weapons[0].position==raised,label+"defeat carries through the last grip")
	shell._process(1.95)
	var weapon := shell._weapons[0]
	var held := weapon.global_transform
	shell.separate(0.,false)
	var shards := shell._breakup
	check(weapon.get_parent()==shell and held.is_equal_approx(weapon.global_transform),label+"weapon leaves grip without jumping")
	var cut: Vector3 = shell._skull.material_override.get_shader_parameter("cut")
	var other: MeshInstance3D = shell.get_node("SkullShard")
	check(cut.x!=0. and other.material_override.get_shader_parameter("cut")==-cut and
		other.transform==shell._skull.transform and other.mesh==shell._skull.mesh,label+"matching halves of original mask")
	var finite := true
	var faded := true
	var concealed := true
	var emerged := true
	var partial := false
	var last := {}
	for i in 100:
		var t := i*.01
		shell.separate(t,false)
		if t < Shell.SHOW_CAT:
			concealed = concealed and coat.all(func(m):return m.layers==0)
		else:
			emerged = emerged and coat.all(func(m):return m.layers==GreatOneModel.FUR_LAYER)
		for p in shards._plates:
			var power: float = p.ink.get_shader_parameter("rune_power")
			finite = finite and p.node.transform.is_finite() and p.node.position.y>=0.
			faded = faded and power<=last.get(p.node,1.) and (t<.68 or is_zero_approx(power))
			partial = partial or (power>.05 and power<.95)
			last[p.node] = power
		if i==46:
			var offset := shell._skull.position-other.position
			check(offset.length()>.65 and _paths.all(func(path):return path.distance_to(offset)>.08),label+"distinct open silhouette")
			_paths.append(offset)
			var pose := shell._skull.transform
			shell.separate(t,false)
			check(pose.is_equal_approx(shell._skull.transform),label+"repeated sample has no drift")
	check(finite and not shards._glints.visible,label+"finite tracks and fading fragments")
	check(faded and partial,label+"all runes dim monotonically to black")
	check(concealed and emerged and not shell._cat_layers.size(),label+"one concealed cat revealed during breakup")
	shell.separate(1.,false)
	check(not shell.visible and not shell.is_processing(),label+"release finished")
	boss.free()

func _quiet(entry: Dictionary) -> void:
	var boss: Node3D = load(entry.scene).instantiate()
	add_child(boss)
	var shell: Shell = boss.get_node("ModelRoot/MonsterShell")
	var coat := shell._cat_layers.keys()
	shell.direct_release()
	shell.separate(0.,true)
	check(shell.visible and not shell._breakup and coat.all(func(m):return m.layers==0),entry.id+" quiet kneel without debris")
	shell.separate(1.,true)
	check(not shell.visible and not shell._breakup and coat.all(func(m):return m.layers==GreatOneModel.FUR_LAYER),entry.id+" instant skip to cat")
	boss.free()
