extends "res://tests/armaments_test.gd"
## 043: real ordinary stage, opt-in XP choice, actual mouse input, AttackHitbox
## overlap and Health signals. Fixture enemies don't navigate or attack.
const VOW := &"bell_of_the_vow"
var bell: Node

func _run() -> void:
	print("=== BELL OF THE VOW (043) ===")
	get_window().size = Vector2i(1280,720)
	await _start(RunState.Mode.SLICE)
	var d := UpgradeRegistry.get_upgrade(VOW)
	check("five functional ranks registered in ordinary deck", d != null and d.run_only and d.max_level == 5 and UpgradeRegistry.all().has(d) and UpgradeRegistry.all().size() == 18)
	check("SLICE rejects RUN-only rank and has no Bell", not RunState.upgrades.take(d) and p.weapons.weapon(VOW)==null)
	await _start()
	check("ordinary RUN offers all eighteen", RunState.upgrades.eligible().size()==18 and RunState.upgrades.eligible().has(d))
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	check("EN rule states first hit and miss cost", tr(d.title)=="BELL OF THE VOW" and "first hit" in tr(d.describe(0)) and "miss spends" in tr(d.describe(0)))
	TranslationServer.set_locale("ru")
	check("RU rule and title are real translations", tr(d.title)=="КОЛОКОЛ ОБЕТА" and "промах тратит заряд" in tr(d.describe(0)))
	TranslationServer.set_locale(previous_locale)
	RunState.upgrades.pool=func() -> Array:return [d]
	await _choose_card(VOW)
	bell=p.weapons.weapon(VOW)
	if bell==null:
		check("bell functionality installed",false)
		_finish()
		return
	_quiet()
	check("first rank installed and next rank eligible", RunState.upgrades.level_of(VOW)==1 and RunState.upgrades.is_eligible(d) and p.attack_area.dagger_bonus_provider==bell and bell.stats()=={"quiet_s":1.4,"bonus":10})
	await _timing()
	await _combat()
	await _miss_block_and_auto()
	await _terminal()
	await _dispose()
	_finish()

func _finish() -> void:
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)

func _wait_ready() -> void:
	for i in 200:
		if bell.ready_to_ring(): break
		await _ticks(1)

func _timing() -> void:
	for i in 200:
		if bell.quiet_s>=1.0:break
		await _ticks(1)
	check("hollow marker while charging; no false ready", not bell.ready_to_ring() and not bell.marker_is_ready() and bell._marker.visible)
	var before:float=bell.quiet_s
	Pause.request(&"bell_test")
	await _tap_mouse(MOUSE_BUTTON_LEFT,p.global_position+Vector3.FORWARD)
	await _ticks(150)
	check("real pause freezes partial charge and rejects mouse swing", is_equal_approx(before,bell.quiet_s) and swings.is_empty() and not bell.marker_is_ready())
	Pause.release(&"bell_test")
	for i in 200:
		if bell.quiet_s + 0.000001 >= Balance.VOW_BELL_QUIET_S - 1.0/60.0:break
		await _ticks(1)
	check("one tick below threshold still not ready", not bell.ready_to_ring() and not bell.marker_is_ready() and bell.quiet_s>=1.36, str(bell.quiet_s))
	await _ticks(1)
	check("actual threshold fills marker on same tick", bell.ready_to_ring() and bell.marker_is_ready() and is_equal_approx(bell.quiet_s,1.4),str(bell.quiet_s))
	var ready_mesh:Mesh=bell._marker.mesh
	var marker:MeshInstance3D=bell._marker
	var cam:=get_viewport().get_camera_3d()
	var box:=ready_mesh.get_aabb()
	var projected:=Rect2(cam.unproject_position(marker.to_global(box.position)),Vector2.ZERO)
	for i in 8:projected=projected.expand(cam.unproject_position(marker.to_global(box.get_endpoint(i))))
	check("ready silhouette is a visible bounded world mesh, not a writing-only timer", not marker.material_override.no_depth_test and projected.size.x>15 and projected.size.y>8 and get_viewport().get_visible_rect().encloses(projected),str(projected.size))
	var reduced:=Accessibility.reduced
	Accessibility.reduced=true
	Accessibility.changed.emit()
	await _ticks(2)
	check("reduced motion keeps the same ready silhouette", bell.marker_is_ready() and marker.mesh==ready_mesh)
	Accessibility.reduced=reduced
	Accessibility.changed.emit()
	Pause.request(&"bell_test")
	await _ticks(100)
	check("already-ready marker stays steady during paused choice", bell.marker_is_ready() and bell.ready_to_ring())
	Pause.release(&"bell_test")

func _combat() -> void:
	var a:=_dummy(Vector3(-.6,0,-1.05))
	var b:=_dummy(Vector3(.6,0,-1.05))
	var c:=_cat_at(p.global_position+Vector3(0,0,-1.4))
	var contact_amounts:Array[int]=[]
	p.attack_area.hit_contact_landed.connect(func(_at:Vector3,_away:Vector3,amount:int,_run:int)->void:contact_amounts.append(amount))
	await _ticks(3)
	await _tap_mouse(MOUSE_BUTTON_LEFT,p.global_position+Vector3.FORWARD*2)
	check("accepted physical click spends charge immediately, one prepared window", swings.size()==1 and bell.committed_ready_swings==1 and bell.window_prepared() and not bell.marker_is_ready())
	await _ticks(35)
	var hp_delta:int=200-a.health.hp-b.health.hp
	check("two real enemies receive exactly one 22 and one 12: bonus not area-wide", hp_delta==34 and [a.health.hp,b.health.hp].has(78) and [a.health.hp,b.health.hp].has(88) and damage_log.size()==2 and bell.bonus_hits==1,str(damage_log))
	check("same feedback contact signal carries actual amounts (not a synthetic bonus hit)", contact_amounts.size()==2 and contact_amounts.has(12) and contact_amounts.has(22) and p.attack_area.damage==12)
	check("overlapping cat remains available, player unchanged",c.is_available() and not p.is_carrying() and p.health.hp==p.health.max_hp)
	await _ready_dagger()
	await _tap_mouse(MOUSE_BUTTON_LEFT,p.global_position+Vector3.FORWARD)
	await _ticks(35)
	check("early next ordinary swing only deals base: no stale ready window", 200-a.health.hp-b.health.hp==58 and bell.bonus_hits==1 and bell.committed_ready_swings==1)
	# Modifier is target-owned: both base and bonus go through the same mitigation.
	a.queue_free();b.queue_free();c.queue_free()
	await _ticks(3)
	await _wait_ready()
	var shielded:=_dummy(Vector3(0,0,-1.05))
	shielded.health.damage_modifier=func(amount:int,_origin:Vector3)->int:return amount/2
	var saved:Array[int]=[]
	shielded.health.damage_mitigated.connect(func(n:int)->void:saved.append(n))
	await _ticks(2)
	await _tap_mouse(MOUSE_BUTTON_LEFT,shielded.global_position)
	await _ticks(35)
	check("target mitigation receives one 22 request and actual feedback is 11", shielded.health.hp==89 and _hits(shielded,11)==1 and saved==[11] and bell.bonus_hits==2 and contact_amounts[-1]==11,str(saved))
	shielded.queue_free()
	await _ticks(3)

func _miss_block_and_auto() -> void:
	await _wait_ready()
	var n:int=bell.committed_ready_swings
	var hits:int=bell.bonus_hits
	await _tap_mouse(MOUSE_BUTTON_LEFT,p.global_position+Vector3.BACK*2)
	await _ready_dagger()
	check("empty committed click spends ready interval; no invented damage", bell.committed_ready_swings==n+1 and bell.bonus_hits==hits and not bell.ready_to_ring() and not bell.window_prepared())
	var target:=_dummy(Vector3(0,0,-1.1))
	await _ticks(2)
	await _tap_mouse(MOUSE_BUTTON_LEFT,target.global_position)
	await _ticks(32)
	check("base hit after miss earns no bonus until new full interval", target.health.hp==88 and bell.bonus_hits==hits)
	await _wait_ready()
	# First overlapping actor really rejects Health; a late valid body enters
	# within the same active window from the empty side of the arena.
	target.health.grant_invulnerability(99999.0)
	var other:=_dummy(Vector3(0,0,3.8))
	await _tap_mouse(MOUSE_BUTTON_LEFT,target.global_position)
	for i in 18:
		if p.attack_area.is_open() and p.attack_area._already_hit.has(target.get_instance_id()):break
		await _ticks(1)
	check("blocked real overlap does not consume accepted-hit bonus", p.attack_area.is_open() and p.attack_area._already_hit.has(target.get_instance_id()) and target.health.hp==88 and bell.window_prepared())
	other.global_position=p.global_position+Vector3(.4,0,-1.05)
	await _ticks(30)
	check("second body entering same actual window gets one bonus, blocked body gets none", other.health.hp==78 and target.health.hp==88 and bell.bonus_hits==hits+1,str([target.health.hp,other.health.hp]))
	target.queue_free()
	await _ticks(2)
	await _wait_ready()
	other.health.max_hp=100
	other.health.hp=100
	# Rapid real mouse clicks after first charged one can create only normal
	# swings on the original cooldown. Rejected/queued clicks aren't a new clock.
	n=bell.committed_ready_swings
	hits=bell.bonus_hits
	var swings_before:=swings.size()
	var hp0:int=other.health.hp
	for i in 95:
		if i%2==0:await _tap_mouse(MOUSE_BUTTON_LEFT,other.global_position)
		await _ticks(1)
	await _ticks(20)
	var count:=swings.size()-swings_before
	check("mouse spam yields one charged swing then only base swings", count>=3 and count<=7 and bell.committed_ready_swings==n+1 and bell.bonus_hits==hits+1 and hp0-other.health.hp==count*12+10,str([count,hp0-other.health.hp,bell.bonus_hits]))
	other.queue_free()
	await _ticks(2+30)
	await _wait_ready()
	var auto:=_dummy(Vector3(0,0,-1.1))
	await _ticks(2)
	hits=bell.bonus_hits
	n=bell.committed_ready_swings
	p.auto_attack=true
	await _ticks(200)
	p.auto_attack=false
	check("existing automatic dagger shares same interval (one ready then uncharged cadence)", bell.committed_ready_swings==n+1 and bell.bonus_hits==hits+1 and auto.health.hp<60,str([auto.health.hp,bell.bonus_hits]))
	auto.queue_free()
	await _ticks(3)
	await _wait_ready()

func _terminal() -> void:
	check("HUNT has charged readiness before phase boundary", bell.ready_to_ring() and bell.marker_is_ready())
	main.flow.debug_force_summon()
	await _ticks(2)
	check("real ritual transition clears marker and quiet clock immediately", main.flow.state_name() != "HUNT" and bell.quiet_s==0.0 and not bell._marker.visible and not bell.window_prepared())
	for i in 950:
		if main.flow.state_name()=="BOSS_FIGHT":break
		await _ticks(1)
	var boss:Node3D=main.flow.boss
	check("real boss fight starts with fresh interval", is_instance_valid(boss) and bell.quiet_s<0.08 and not bell.marker_is_ready(),str(bell.quiet_s))
	if not is_instance_valid(boss):return
	boss.set_physics_process(false)
	var radius:float=(boss.get_node("Collision").shape as CylinderShape3D).radius
	_place_player(boss.global_position+Vector3.BACK*(radius+1.0),Vector3.FORWARD)
	await _ticks(2)
	await _wait_ready()
	var hp:int=boss.health.hp
	var n:int=bell.bonus_hits
	var boss_signals:Array[int]=[]
	boss.health.damaged.connect(func(amount:int,_left:int,_source:Node)->void:boss_signals.append(amount))
	await _tap_mouse(MOUSE_BUTTON_LEFT,boss.global_position)
	await _ticks(35)
	check("real boss accepts single 22 damage, no synthetic second wound", hp-boss.health.hp==22 and boss_signals==[22] and bell.bonus_hits==n+1,str([hp-boss.health.hp,boss_signals]))
	await _wait_ready()
	p.health._invuln_left=0.0
	p.health.apply_damage(p.health.hp)
	await _ticks(2)
	check("real death clears prepared state and marker immediately", main.flow.state_name()=="DEFEAT" and not bell._marker.visible and bell.quiet_s==0.0 and not bell.window_prepared())
	await _start()
	check("fresh run has no Bell rank, provider or copied charge", RunState.upgrades.level_of(VOW)==0 and p.weapons.weapon(VOW)==null and p.attack_area.dagger_bonus_provider==null)
