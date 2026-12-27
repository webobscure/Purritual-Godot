class_name CatRescueJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 hunt. Only setup positions, a tired fat cat, 6-point dagger and
## one rejected overlap are fixtures. The thief's claim, theft, flight,
## all attacks, recapture and offering use actual game rules/input.
var game: Node
var p: CharacterBody3D
var thief: Node3D
var cat: Node3D
var original_id: int
var recovered: Array = []
var kills: Array = []
var wounds: Array = []
var caught: Array = []

func _dagger(at: Vector3) -> void:
	var mouse := root.get_final_transform() * root.get_camera_3d().unproject_position(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = mouse
		e.global_position = mouse
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await ticks(1)

func _strike_while_chasing() -> bool:
	for i in 250:
		var offset := thief.global_position-p.global_position
		offset.y = 0
		if not thief.is_holding(): break
		movement(offset if offset.length()>.70 else Vector3.ZERO)
		if offset.length()<1.12 and p._attack_cooldown<=0 and not p.is_swinging():
			await _dagger(thief.global_position)
			# Stay behind the running actor until the real window closes.
			for j in 17:
				if not thief.is_holding(): break
				offset = thief.global_position-p.global_position
				movement(offset if offset.length()>.70 else Vector3.ZERO)
				await ticks(1)
			_stop_moving()
			return true
		await ticks(1)
	_stop_moving()
	return false

func _land_while_chasing() -> bool:
	var before:=wounds.size()
	for attempt in 5:
		if not await _strike_while_chasing(): break
		if wounds.size()>before: return true
	print("no accepted cursor contact ",[wounds,thief.state_name(),thief._hold_s,thief.health.hp,p.global_position,thief.global_position])
	return false

## Additional scene fixture: two *actual* demon AI grabs simultaneously. Hold
## their motion using the ordinary stun only AFTER they've stolen the cats.
## Wounded thief HP is set to six to exercise a lethal interruption below
## the normal 12-point cumulative requirement, not to manufacture a rescue.
func _two_thieves() -> bool:
	var w:=root.get_node("World")
	if not expect(await walk_to(p,Vector3(0,0,-8.8),.25,500),"return to unprotected ground for pair of real thieves"):return false
	var cat_def:Resource=load("res://scripts/cat/cat_registry.gd").get_species(&"fat_cat")
	var demon:Resource=load("res://scripts/enemy/enemy_registry.gd").get_enemy(&"tiny_demon")
	var foes:Array[Node3D]=[]
	for side:float in [-1,1]:
		var at:=p.global_position+Vector3.RIGHT*side*2.35
		var c:Node3D=game.spawner._spawn_at(at,cat_def)
		c.state=c.State.TIRED;c._tired_ms=2200
		foes.append(game.enemy_spawner.spawn(demon,at+Vector3.RIGHT*side*.45))
	for i in 300:
		for e in foes:
			if e.is_holding() and not e.is_stunned():e.stun(8.0)
		if foes.all(func(e):return e.is_holding()):break
		await ticks(1)
	await ticks(2)
	var threats:=get_first_node_in_group("cat_threats")
	if not expect(threats.stolen_count()==2 and threats.mark_count()==2 and foes.all(func(e):return e.is_holding()),"two distinct real steals and both urgent triangles present"):return false
	thief=foes[0]
	var other:=foes[1]
	if other.held_cat().global_position.distance_squared_to(p.global_position)<thief.held_cat().global_position.distance_squared_to(p.global_position):
		thief=foes[1];other=foes[0]
	cat=thief.held_cat()
	if not expect(threats._prompt.cat_id==cat.get_instance_id() and threats.find_children("RescuePrompt","Label3D",false,false).size()==1,"only the nearest actual stolen cat gets a caption, even with two thieves"):return false
	var cleanup_cat:Node3D=other.held_cat()
	other.set_active(false)
	if not expect(not cleanup_cat.is_stolen() and not cleanup_cat.is_rescue_protected() and threats._prompt.cat_id==cat.get_instance_id(),"unrelated cleanup releases only its own cat and does not award rescue protection"):return false
	game.enemy_spawner.remove(other)
	var snare:Resource=load("res://scripts/ritual/blessing_registry.gd").get_blessing(&"purring_snare")
	if not expect(run_state.blessings.take(snare) and run_state.blessings.take(snare),"actual rank-2 Purring Snare extends the normal tired time"):return false
	var hp_before:int=p.health.max_hp
	var energy_before:int=game.pit.energy
	var receipt_before:=receipts.size()
	var free_before:=recovered.size()
	var dead_before:=kills.size()
	var xp_field:=get_first_node_in_group("xp_field")
	var xp_before:int=xp_field.dropped
	thief.health.hp=6
	await ticks(2)
	if not expect(thief.rescue_damage_remaining()==6 and threats._prompt.text.contains("6"),"a wound below the nominal threshold shows actual lethal damage needed"):return false
	var origin:=thief.global_position
	var forward:Vector3=-thief.model_root.global_transform.basis.z
	var blocked:=w.contain(origin+Vector3(forward.x,0,forward.z)*.6,1.0) as Vector3
	var post:=StaticBody3D.new();post.collision_layer=1;post.collision_mask=0
	var col:=CollisionShape3D.new();var cylinder:=CylinderShape3D.new()
	cylinder.radius=.15;cylinder.height=.7;col.shape=cylinder;col.position.y=.35;post.add_child(col)
	var mesh:=MeshInstance3D.new();var wood:=CylinderMesh.new()
	wood.top_radius=.15;wood.bottom_radius=.15;wood.height=.7;mesh.mesh=wood;mesh.position.y=.35;post.add_child(mesh)
	game.add_child(post);post.global_position=blocked;w.add_obstacle(blocked,.15)
	var id:=cat.get_instance_id();var serial:int=cat.serial;var by_id:=thief.get_instance_id();var by_serial:int=thief.serial
	if not expect(not w.is_free(blocked,.35) and w.is_free(origin,.35),"visible physical post covers preferred release spot, real holder's centre still clear"):return false
	if not expect(await _strike_while_chasing() and thief.is_dead() and not cat.is_stolen() and cat.get_instance_id()==id and cat.serial==serial and cat.can_be_caught() and cat.is_rescue_protected() and w.is_free(cat.global_position,.35),"real lethal cursor hit frees the same catchable cat on safe ground, never inside the post"):return false
	if not expect(recovered.size()==free_before+1 and recovered[-1]==[id,by_id,serial] and kills.size()==dead_before+1 and kills[-1]==[by_serial,demon.xp_value] and xp_field.dropped==xp_before+demon.xp_value and game.pit.energy==energy_before and p.health.max_hp==hp_before and receipts.size()==receipt_before,"1 genuine kill pays its normal XP exactly once; a second rescue still isn't an offering"):return false
	w.remove_obstacle(blocked,.15);post.queue_free()
	await ticks(129)
	if not expect(cat.is_rescue_protected() and cat.can_be_caught() and not threats.may_steal(cat,demon.steal_max_rarity),"loaded original 2.8s blessing protects beyond the normal 1.9s and allows player catch"):return false
	await ticks(58)
	return expect(not cat.is_rescue_protected() and cat.can_be_caught() and threats.may_steal(cat,demon.steal_max_rarity),"grace expires at the existing tired interval, not permanent theft immunity")

func _journey() -> void:
	if not expect(_isolated(), "disposable ordinary F5 scene"): return
	root.size = Vector2i(850, 480)
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language"); events=root.get_node("Events"); run_state=root.get_node("RunState")
	game=await arrival(MAIN)
	await ticks(5)
	var guide: Node=game.get_node("FirstRunGuide")
	if language.current != requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(game): return
	p=game.player
	p.auto_attack=false; game.waves.active=false; game.enemy_spawner.clear(); game.spawner.set_enabled(false)
	for c in get_nodes_in_group("cats"): c.queue_free()
	await ticks(3)
	events.cat_freed.connect(func(c: Node3D, by: Node3D):recovered.append([c.get_instance_id(),by.get_instance_id(),c.serial]))
	events.enemy_died.connect(func(e: Node3D, xp: int):kills.append([e.serial,xp]))
	events.offering_made.connect(func(o: Dictionary):receipts.append(o.duplicate(true)))
	# Bring the pilgrim outside the pit's theft-safe ring on ordinary inputs.
	if not expect(await walk_to(p,Vector3(0,0,-8),.22,420),"physically walked out of altar protection"): return
	var at:=p.global_position+Vector3.RIGHT*1.35
	var cat_def:Resource=load("res://scripts/cat/cat_registry.gd").get_species(&"fat_cat")
	var thief_def:Resource=load("res://scripts/enemy/enemy_registry.gd").get_enemy(&"tiny_demon")
	cat=game.spawner._spawn_at(at,cat_def)
	original_id=cat.get_instance_id()
	var serial:int=cat.serial
	cat.state=cat.State.TIRED; cat._tired_ms=1900
	thief=game.enemy_spawner.spawn(thief_def,at+Vector3.RIGHT*.48)
	thief.health.damaged.connect(func(amount:int,_remaining:int,_source:Node): wounds.append(amount))
	for i in 320:
		if thief.held_cat()==cat: break
		await ticks(1)
	await ticks(2)
	var threats:=get_first_node_in_group("cat_threats")
	if not expect(thief.held_cat()==cat and thief.is_holding() and cat.is_stolen() and cat.holder==thief and threats.stolen_count()==1,"real AI chose a cat, completed a grab and ran off with that exact Fat Cat"):return
	var prompt:Label3D=threats._prompt
	var count_after_theft:=get_nodes_in_group("cats").size()
	var start_hp:int=p.health.max_hp
	var xp:int=run_state.experience.total_xp
	var energy:int=game.pit.energy
	var holding_pos:=thief.global_position
	var expected_words:="Ударь вора · 12 урона" if requested_language=="ru" else "Hit thief · 12 damage"
	if not expect(threats.mark_count()==1 and is_instance_valid(prompt) and prompt.cat_id==original_id and prompt.is_visible_in_tree() and prompt.text==expected_words and thief.rescue_damage_remaining()==12,"one world caption on a true theft shows exact localized damage remaining"):return
	for large in [false,true]:
		root.get_node("Accessibility").choose_large_text(large)
		await ticks(2)
		var font_size:=prompt.font_size
		var vp:=root.get_visible_rect()
		var centre:=root.get_camera_3d().unproject_position(prompt.global_position)
		var logical:=prompt.font.get_string_size(prompt.text,HORIZONTAL_ALIGNMENT_CENTER,-1,font_size)+Vector2.ONE*prompt.outline_size*2
		var r:=Rect2(centre-logical*.5,logical)
		var size_px:Vector2=(root.get_final_transform()*r).size
		if not expect(prompt.is_visible_in_tree() and vp.encloses(r) and size_px.y>16 and root.size==Vector2i(850,480),"caption fits at 850×480, large=%s physical=%s"%[large,size_px]): return
	await key(KEY_ESCAPE)
	var frozen:=thief.global_position
	# Use the blank margin, not a clickable pause-menu control.
	for pressed in [true,false]:
		var click_event:=InputEventMouseButton.new()
		click_event.button_index=MOUSE_BUTTON_LEFT;click_event.position=Vector2(3,3);click_event.global_position=click_event.position
		click_event.pressed=pressed;Input.parse_input_event(click_event);Input.flush_buffered_events();await ticks(1)
	await ticks(30)
	if not expect(paused and thief.global_position.is_equal_approx(frozen) and thief.rescue_damage_remaining()==12 and recovered.is_empty(),"pause freezes the escape and rejects attack input"):return
	await key(KEY_ESCAPE)
	if not expect(not paused,"ESC resumed hunt without activating a pause control"):return
	run_state.stats.set_base(run_state.ATTACK_DAMAGE,6.0)
	if not expect(p.attack_area.damage==6 and not thief.health.apply_damage(0,p),"actual 6-damage dagger fixture; a zero hit is rejected"):return
	# Wait until contact before granting the brief rejected-hit fixture.
	for i in 200:
		var delta:=thief.global_position-p.global_position
		if delta.length()<=.99:break
		movement(delta);await ticks(1)
	print("pre-hit ",[paused, p.global_position, thief.global_position, thief.state_name(), thief._hold_s, p._attack_cooldown])
	thief.health.grant_invulnerability(600.0)
	var did_strike: bool = await _strike_while_chasing()
	print("blocked probe ",[did_strike,wounds,thief.state_name(),thief.rescue_damage_remaining(),thief._hold_s,p.global_position,thief.global_position])
	if not expect(did_strike and wounds.is_empty() and thief.rescue_damage_remaining()==12,"real cursor strike during i-frames does not advance rescue"):return
	var got_first:=await _land_while_chasing()
	await ticks(2)
	print("first accepted ",[got_first,wounds,thief.state_name(),thief.rescue_damage_remaining(),prompt.text])
	if not expect(got_first and wounds==[6] and thief.rescue_damage_remaining()==6 and prompt.text.contains("6") and recovered.is_empty(),"first accepted cursor strike reduces visible threshold, not ownership"):return
	if not expect(await _land_while_chasing() and wounds==[6,6] and not thief.is_dead() and not thief.is_holding() and recovered==[[original_id,thief.get_instance_id(),serial]],"second accepted cursor strike interrupts without killing and releases same cat exactly once"):return
	if not expect(not prompt.visible and cat.is_tired() and cat.can_be_caught() and cat.is_rescue_protected() and not threats.may_steal(cat,thief.definition.steal_max_rarity) and not cat.steal_by(thief,thief._carry_anchor),"direct and AI re-theft rejected during genuine tired rescue window; E still allowed"):return
	if not expect(get_nodes_in_group("cats").size()==count_after_theft and game.pit.energy==energy and run_state.experience.total_xp==xp and kills.is_empty() and receipts.is_empty() and p.health.max_hp==start_hp and holding_pos.distance_to(thief.global_position)>.2,"real fleeing thief; rescue neither duplicates cat nor grants offering, XP, or Fat Cat benefit"):return
	game.enemy_spawner.remove(thief)
	if not expect(await _pursue_cat(game) and p._carried_cat==cat and cat.get_instance_id()==original_id and cat.definition==cat_def and cat.serial==serial,"E recaptures original rescued Fat Cat with unchanged rarity/serial"):return
	if not expect(await walk_to(p,Vector3(0,0,-9),.18,600) and await walk_to(p,Vector3(0,0,-4.55),.18,500),"physical loaded return and align ordinary throw"):return
	await key(KEY_E);await ticks(100)
	if not expect(receipts.size()==1 and receipts[0].id==serial and receipts[0].source==&"manual_throw" and receipts[0].species==&"fat_cat" and game.pit.energy==energy+6 and p.health.max_hp==start_hp+1 and run_state.ledger.offerings==1,"only the subsequent real ballistic offering pays original six energy and +1 maximum HP"):return
	if not await _two_thieves():return
	await key(KEY_R); await arrival(MAIN);await ticks(12)
	var fresh:=get_first_node_in_group("cat_threats")
	if not expect(fresh!=null and fresh.stolen_count()==0 and fresh.mark_count()==0 and (not is_instance_valid(fresh._prompt) or not fresh._prompt.visible) and run_state.ledger.offerings==0,"restart has no stale thief, reward, warning or rescue prompt"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)"%[checks,requested_language]);quit(0)
