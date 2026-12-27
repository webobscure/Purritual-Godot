class_name EnemyIntentJourneyTree
extends "res://tests/newcomer_journey.gd"
## Boots configured F5: point-placement and the clock on either side of the
## real seeded breather are fixtures. Never assign enemy intentions, state,
## marker visibility or a carried cat. No GPU/human-playtest claim.
func _points_to(e: Node3D, mark: MeshInstance3D, p: Node3D, away: bool) -> bool:
	var target := p.global_position-e.global_position
	target.y = 0.0
	target = target.normalized()*(-1.0 if away else 1.0)
	return (-mark.global_basis.z.normalized()).dot(target) > .98 and (mark.global_position-e.global_position).dot(target) > .35

func _journey() -> void:
	if not expect(_isolated(),"disposable F5"): return
	requested_language = OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	root.size = Vector2i(850,480)
	await ticks(3)
	var game := await arrival(MAIN)
	if not is_instance_valid(game): return
	await ticks(4)
	var guide := get_first_node_in_group("first_run_guide")
	var lang := root.get_node("Language")
	var access := root.get_node("Accessibility")
	if lang.current != requested_language:
		if not await click(guide._language): return
	await key(KEY_RIGHT)
	await key(KEY_RIGHT)
	for size in [Vector2i(850,480),Vector2i(800,600),Vector2i(1280,720)]:
		root.size=size
		for large in [false,true]:
			access.choose_large_text(large)
			await ticks(4)
			var note: Label = guide._note
			print("LEGEND ",[note.tr(note.text),note.get_visible_line_count(),note.get_line_count(),note.position.y+note.size.y,guide._rule.position.y])
			if not expect(note.tr(note.text).contains("Янтарные уши" if requested_language=="ru" else "Amber ears") and note.get_visible_line_count()>=note.get_line_count() and
					note.position.y+note.size.y<=guide._rule.position.y+.1 and note.position.y>=guide._action.position.y+guide._action.size.y-.1,"translated intention legend fits %s, large=%s" % [size,large]): return
	root.size=Vector2i(850,480)
	access.choose_large_text(false)
	await ticks(4)
	if not await click(guide._skip): return
	if not await hunt(game): return
	var p: Node3D = game.player
	p.auto_attack=false
	p.health.grant_invulnerability(1e8)
	var marks: Node3D = game.get_node("EnemyIntentMarks")
	var waves: Node = game.waves
	var registry: Script = load("res://scripts/enemy/enemy_registry.gd")
	var world:=root.get_node("World")
	# Let a real wave clock cross its peak/breather boundary. Extra ordinary
	# actors guarantee more noses than the four engagement slots; no state writes.
	waves.active=false
	game.enemy_spawner.clear()
	var pack: Array[Node3D]=[]
	for i in 12:
		var a:=TAU*i/12.0
		var point:=p.global_position+Vector3(cos(a),0,sin(a))*(3.25 if i%2==0 else 5.0)
		if world.is_free(point,.65): pack.append(game.enemy_spawner.spawn(registry.get_enemy(&"shadow_creature"),point))
	if not expect(pack.size()>=8,"legal physical pack around actual pilgrim"):return
	var pursuing: Dictionary={}
	for i in 150:
		for e in pack:
			if e.state_name()=="CHASE":pursuing[e.get_instance_id()]=true
		if pursuing.size()>=8:break
		await ticks(1)
	if not expect(pursuing.size()>=8 and marks.shown_count()==0,"ordinary enemy chase has no mark"):return
	var c:Dictionary=waves.cycle(0)
	waves.run_time=c.buildup+c.peak-.10
	waves.active=true
	var actor:Node3D
	var retreat:MeshInstance3D
	for i in 180:
		for e in pack:
			if is_instance_valid(e) and pursuing.has(e.get_instance_id()) and e.state_name()=="RETREAT" and marks.marker_for(e)!=null:
				actor=e
				retreat=marks.marker_for(e)
				break
		if actor!=null:break
		await ticks(1)
	if not expect(actor!=null and waves.phase_name(waves.phase)=="BREATHER" and not actor.engaged,"real wave changed a previously chasing foe into retreat"):return
	if not expect(retreat.is_visible_in_tree() and retreat.get_meta("intent")==&"retreat" and _points_to(actor,retreat,p,true),"paired ground chevrons face away at the turn"):return
	var retreat_mesh:=retreat.mesh
	if not expect(marks.shown_count()<=6 and marks.get_child_count()<=6 and not retreat.material_override.no_depth_test,"bounded world pool, no wall x-ray"):return
	access.choose_reduced(true)
	await ticks(2)
	if not expect(retreat.mesh==retreat_mesh and retreat.is_visible_in_tree(),"essential shape remains in reduced mode"):return
	await key(KEY_ESCAPE)
	var frozen:=retreat.global_transform
	var time:float=waves.run_time
	await ticks(20)
	if not expect(paused and frozen==retreat.global_transform and time==waves.run_time,"actual pause freezes mark and phase"):return
	await key(KEY_ESCAPE)
	waves.run_time=c.end-.10
	for i in 120:
		await ticks(1)
		if actor.engaged and actor.state_name() in ["NOTICE","CHASE"] and marks.marker_for(actor)==null:break
	if not expect(waves.phase_name(waves.phase)=="BUILDUP" and actor.engaged and actor.state_name() in ["NOTICE","CHASE"] and marks.marker_for(actor)==null,"same actor reacquires with no false retreat glyph"):return
	waves.active=false
	game.enemy_spawner.clear()
	game.spawner.set_enabled(false)
	for cat in get_nodes_in_group("cats"):cat.queue_free()
	await ticks(3)
	# Isolate one authentic, tired catch opportunity and a single free-running thief.
	var cats:Script=load("res://scripts/cat/cat_registry.gd")
	var cat:Node3D=game.spawner.spawn_one(cats.get_species(&"normal_cat"))
	cat.global_position=p.global_position+Vector3.RIGHT*.7
	cat.state=cat.State.TIRED
	cat._tired_ms=2000.0
	await ticks(3)
	if not expect(await _pursue_cat(game) and p.can_be_snatched(),"real E catches a cat eligible for theft"):return
	var at:=p.global_position+Vector3.RIGHT*3.2
	if not expect(world.is_free(at,.5),"thief fixture has clear ground"):return
	var demon:Node3D=game.enemy_spawner.spawn(registry.get_enemy(&"tiny_demon"),at)
	var ears:MeshInstance3D
	for i in 120:
		await ticks(1)
		ears=marks.marker_for(demon)
		if ears!=null:break
	if not expect(ears!=null and demon.goal==demon.Goal.CARRIED_CAT and demon.state_name() in ["NOTICE","CHASE"],"actual thief targeting decision produces carrier cue"):return
	if not expect(ears.get_meta("intent")==&"carrier" and ears.mesh!=retreat_mesh and _points_to(demon,ears,p,false),"amber ear silhouette points toward real carried cat, unlike retreat"):return
	await key(KEY_E)
	if not expect(not p.is_carrying() and marks.marker_for(demon)==null,"E throw clears carrier intention without waiting for another decision"):return
	await key(KEY_R)
	await ticks(15)
	game=await arrival(MAIN)
	if not expect(game!=null and game.get_node("EnemyIntentMarks").shown_count()==0,"fresh run has no old mark"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,requested_language])
	quit(0)
