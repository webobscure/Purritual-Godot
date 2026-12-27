class_name RuinsSentinelJourneyTree
extends "res://tests/newcomer_journey.gd"
## Staged roster fixture: actual configured F5 world, production spawner, physics,
## player controls, weapons and Health. Disable the director/autoattack to
## isolate one enemy; no fabricated damage or orientation in the duel.
const Guard := preload("res://scripts/enemy/ruins_guard.gd")
var game: Node
var p: Node3D
var en: Node3D
var wounds: Array[int] = []
var notices: Array[int] = []
var contacts: Array[int] = []
var dagger: Array[int] = []
var mitigated: Array[int] = []
var accepted := 0
var deaths := 0
var provenance: Array = []

func _send_mouse(button: MouseButton, at: Vector3) -> void:
	var mouse := root.get_final_transform() * root.get_camera_3d().unproject_position(at)
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = mouse
		e.global_position = mouse
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(1)

func _facing() -> Vector3:
	return -en.model_root.global_transform.basis.z

func _side() -> float:
	var offset := p.global_position - en.global_position
	offset.y = 0.0
	return _facing().dot(offset.normalized())

func _wait_state(s: String, limit := 280) -> bool:
	for i in limit:
		if en.state_name() == s: return true
		await ticks(1)
	return false

func _spawn() -> void:
	wounds.clear()
	notices.clear()
	contacts.clear()
	dagger.clear()
	mitigated.clear()
	accepted = 0
	provenance.clear()
	en = game.enemy_spawner.spawn(load("res://scripts/enemy/enemy_registry.gd").get_enemy(&"ruins_sentinel"),p.global_position+Vector3.FORWARD*2.15)
	en.health.damaged.connect(func(amount: int,_hp: int,_src: Node) -> void: wounds.append(amount))
	en.health.damage_mitigated.connect(func(saved: int) -> void: mitigated.append(saved))
	en.health.wound_accepted.connect(func(id: StringName, kind: StringName, run: int) -> void:
		accepted += 1
		provenance.append([id,kind,run]))

func _mesh_readable() -> bool:
	var shield := en.find_child("BronzeRim",true,false) as MeshInstance3D
	var core := en.find_child("ExposedCore",true,false) as MeshInstance3D
	if not shield or not core: return false
	var arrays := shield.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var front_ok := false
	var back_ok := false
	for i in positions.size():
		if positions[i].z < -.06 and normals[i].z < -.9: front_ok = true
		if positions[i].z > .06 and normals[i].z > .9: back_ok = true
	var camera := root.get_camera_3d()
	var transform := root.get_final_transform()
	var bounds := Rect2(transform*camera.unproject_position(shield.to_global(positions[0])),Vector2.ZERO)
	for pt in positions: bounds = bounds.expand(transform*camera.unproject_position(shield.to_global(pt)))
	print("Shield bounds and facing ",bounds," ", [front_ok,back_ok]," sample ",positions[0], normals[0],positions[3],normals[3])
	return front_ok and back_ok and bounds.size.x > 23 and bounds.size.y > 18 and root.size.x > bounds.end.x and root.size.y > bounds.end.y \
		and (shield.global_position-en.global_position).dot(_facing()) > .3 \
		and (core.global_position-en.global_position).dot(_facing()) < -.3

func _journey() -> void:
	if not expect(_isolated(),"disposable F5 profile only"): return
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language = root.get_node("Language")
	run_state = root.get_node("RunState")
	events = root.get_node("Events")
	root.size = Vector2i(1280,720) if requested_language == "en" else Vector2i(800,600)
	game = await arrival(MAIN)
	await ticks(5)
	var guide: Node = game.get_node("FirstRunGuide")
	if language.current != requested_language:
		if not await click(guide._language): return
	for i in guide.PAGES.size(): await key(KEY_RIGHT)
	if not await hunt(game): return
	p = game.player
	p.auto_attack = false
	game.waves.active = false
	game.enemy_spawner.clear()
	await ticks(3)
	events.enemy_hit_number.connect(func(who: Node3D,amount: int) -> void:
		if who == en: notices.append(amount))
	events.enemy_died.connect(func(who: Node3D,_xp: int) -> void:
		if who == en: deaths += 1)
	p.attack_area.hit_landed.connect(func(who: Node,amount: int) -> void:
		if who == en: dagger.append(amount))
	p.attack_area.hit_contact_landed.connect(func(_at: Vector3,_away: Vector3,amount: int,_run: int) -> void: contacts.append(amount))
	var roster:Script = load("res://scripts/enemy/enemy_registry.gd")
	var registry = roster.get_enemy(&"ruins_sentinel")
	if not expect(registry != null and roster.all().has(registry) and tr(registry.display_name) == ("Страж руин" if requested_language=="ru" else "Ruins Sentinel"),"released definition resolves with localized name"): return
	if not expect(Guard.resolve(12,Vector3.ZERO,Vector3.FORWARD,Vector3.FORWARD.rotated(Vector3.UP,deg_to_rad(60))*2)==5 \
		and Guard.resolve(12,Vector3.ZERO,Vector3.FORWARD,Vector3.FORWARD.rotated(Vector3.UP,deg_to_rad(61))*2)==12 \
		and Guard.resolve(1,Vector3.ZERO,Vector3.FORWARD,Vector3.FORWARD)==1 \
		and Guard.resolve(12,Vector3.ZERO,Vector3.FORWARD,Vector3.INF)==12 \
		and Guard.resolve(12,Vector3.ZERO,Vector3.FORWARD,Vector3.UP)==12,"exact front boundary, flanks, minimum one, undirected hits"): return
	_spawn()
	if not expect(await _wait_state("WINDUP") and _side() > .97 and en.aim_dir().dot(_facing()) > .99,"real enemy turns its shield and commits a visible aimed swing"): return
	if not expect(_mesh_readable(),"actual opaque shield has front/rear normals; slab and exposed core fit F5 camera"): return
	var original_hp: int = en.health.hp
	var front := _facing()
	await _send_mouse(MOUSE_BUTTON_LEFT,en.global_position)
	await ticks(10)
	if not expect(wounds == [5] and notices == [5] and dagger == [5] and contacts == [5] and en.health.hp == original_hp-5 and mitigated == [7] and accepted == 1,"same 12-point dagger accepts 5 front damage; all actual numbers and contact agree"): return
	# Walk from the front to the back during its genuine committed swing.
	# Actors do not collide with the player; a clear side-step around the
	# shoulder keeps the test on ordinary movement rather than teleporting.
	var rear := en.global_position-front*1.35
	if not expect(await walk_to(p,rear,.30,200),"walk physically around the committed shield"): return
	if not expect(_side() < -.85 and front.dot(_facing()) > .98 and en.state_name() in ["WINDUP","RECOVER"],"rear is exposed during the same locked strike, model and rules agree"): return
	for i in 90:
		if p._attack_cooldown <= .0: break
		await ticks(1)
	await _send_mouse(MOUSE_BUTTON_LEFT,en.global_position)
	await ticks(13)
	if not expect(wounds == [5,12] and notices == wounds and dagger == wounds and contacts == wounds and en.health.hp == original_hp-17 and mitigated == [7] and accepted == 2,"identical dagger deals full 12 at exposed back; no new mitigated event"): return
	# The original swing missed as a consequence of real flanking, not by an
	# injected hit result. Recover holds the same front for a second weapon.
	if not expect(en.last_strike == "out_of_arc" and p.health.hp == p.health.max_hp,"sidestep prevents the committed blow"): return
	# Freeze just the behaviour through the production stun API for two casts,
	# so the comparison isolates the source direction and not AI pursuit.
	en.stun(8.0)
	await _send_mouse(MOUSE_BUTTON_RIGHT,en.global_position)
	await ticks(20)
	if not expect(wounds[-1] == 16 and en.health.hp == original_hp-33 and accepted == 3 and p.ritual_cast.last_hit_count == 1,"same real ritual fan deals full damage from rear"): return
	var at_front := en.global_position + front*1.4
	if not expect(await walk_to(p,at_front,.24,180),"walk back to frontal side of the same sentinel"): return
	for i in 220:
		if p.ritual_cast.remaining <= 0.0: break
		await ticks(1)
	await _send_mouse(MOUSE_BUTTON_RIGHT,en.global_position)
	await ticks(20)
	if not expect(wounds[-1] == 6 and en.health.hp == original_hp-39 and accepted == 4 and mitigated == [7,10] and p.ritual_cast.last_hit_count == 1,"same 16-point ritual fan is reduced to 6 at the front"): return
	# Invulnerable/invalid gate must precede the modifier and every presentation
	# signal. Use real collision for the refused swing; the test grants I-frames.
	var old_hp: int = en.health.hp
	en.health.grant_invulnerability(350.0)
	await _send_mouse(MOUSE_BUTTON_LEFT,en.global_position)
	await ticks(11)
	if not expect(en.health.hp == old_hp and accepted == 4 and notices.size() == 4 and dagger.size() == 2 and contacts.size() == 2 and mitigated.size() == 2,"real overlap during I-frames produces no false wound, number, guard or contact"): return
	if not expect(not en.health.apply_damage(0,p) and not en.health.apply_damage(-3,p),"non-positive amounts rejected before mitigation"): return
	await ticks(28)
	# Grant the staged test's normal Spirit Bolt upgrade through its production
	# manager. Launch from the front, then physically dash BEHIND the target
	# while the bolt is in flight: the projectile still hits the shield's side.
	if not expect(await walk_to(p,en.global_position+front*3.35,.17,200),"move to projectile launch distance"): return
	# Native LMB deliberately aims at a target still outside dagger range;
	# keyboard dash follows this current facing, not the held movement key.
	await _send_mouse(MOUSE_BUTTON_LEFT,en.global_position)
	await ticks(13)
	if not expect(accepted==4 and p.ritual_cast_facing().dot(-front)>.99,"out-of-range dagger points the player toward the sentinel without a wound"): return
	if not expect(run_state.upgrades.take(load("res://scripts/progression/upgrade_registry.gd").get_upgrade(&"spirit_bolt")),"actual upgrade creates an armed Spirit Bolt"): return
	var bolt: Node = p.weapons.weapon(&"spirit_bolt")
	for i in 90:
		if bolt.in_flight()>0: break
		await ticks(1)
	if not expect(bolt.in_flight()==1 and _side()>.9,"one real projectile launches from the shield side"): return
	movement(-front)
	await key(KEY_SHIFT)
	_stop_moving()
	for i in 45:
		if bolt.hits>0: break
		await ticks(1)
	print("Bolt result ",[bolt.hits,_side(),wounds,en.global_position,p.global_position,p._dash_dir,p._dash_left])
	if not expect(bolt.hits==1 and _side()<-.75 and wounds[-1]==4 and accepted==5 and mitigated[-1]==6,"real dash moves caster behind; actual front projectile still deals reduced 4"): return
	bolt.set_physics_process(false)
	# Actual projectile origin is an explicit world point, independent of the
	# current attacker position. This direct gate probe complements the real
	# player attack test; the real weapon was exercised above.
	if not expect(en.health.apply_described_damage_amount(10,p,&"probe",&"projectile",run_state.run_number,en.global_position+front*2)==4 \
		and provenance[-1]==[&"probe",&"projectile",run_state.run_number],"front origin overrides the caster currently behind; provenance preserved"): return
	# Lifecycle: damage that is not sourced (e.g. diagnostic/environment) is
	# full. Terminal accepted amount stays the original contract on overkill.
	if not expect(en.health.apply_damage_amount(100,null)==100 and deaths==1 and en.is_dead() and not en.is_in_group("enemies"),"lethal hit emits one death/reward and removes live collision"): return
	if not expect(not en.health.apply_damage(100,p) and deaths==1,"dead health rejects without duplicate reward"): return
	await ticks(60)
	if not expect(not is_instance_valid(en),"death model and shield retire with enemy"): return
	# A fresh sentinel comes up through the same actual spawner. Insert a
	# World-registered solid during the committed swing: no through-wall hit.
	if not expect(await walk_to(p,Vector3(0,0,7.5),.40,250),"return to the open clearing for the cover encounter"): return
	_spawn()
	if not expect(await _wait_state("WINDUP"),"fresh sentinel can commit another real strike"): return
	var wall := (en.global_position+p.global_position)*.5
	var world := root.get_node("World")
	world.add_obstacle(wall,.3)
	var before_player_hp: int = p.health.hp
	if not expect(await _wait_state("RECOVER"),"committed strike releases into recovery"): return
	world.remove_obstacle(wall,.3)
	if not expect(en.last_strike=="obstructed" and p.health.hp==before_player_hp,"solid cover appearing before release blocks the committed strike"): return
	en.pull_into(game.pit.global_position,.25)
	await ticks(30)
	if not expect(not is_instance_valid(en) and deaths==1,"ritual pull retires shield and actor without an extra reward"): return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,requested_language])
	quit(0)
