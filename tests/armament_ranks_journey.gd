class_name ArmamentRanksJourneyTree
extends "res://tests/lunar_sickle_journey.gd"
## Actual ordinary F5 run; 15 physical XP card choices. EN measures all ranks
## on ordinary hostile Health, RU on a genuine active boss Health. Fixtures
## narrow the legal card pool and set actor poses; the weapons are never invoked
## directly. Their actual input/physics/Health/clock values are measured.
const CENSER := &"pilgrim_censer"
const BELL := &"bell_of_the_vow"
const EXPECT_SICKLE := [[8,6,7.0],[10,7,7.0],[10,7,8.0],[12,9,8.0],[14,10,9.0]]
const EXPECT_CENSER := [[7,4,1.4,.85],[9,5,1.4,.85],[9,5,1.8,.85],[9,5,1.8,1.0],[12,7,1.8,1.0]]
const EXPECT_BELL := [[10,1.4],[13,1.4],[13,1.2],[16,1.2],[20,1.1]]
const NOTES := {
	SICKLE: ["Ritual throws a returning crescent: 8 per pass (boss 6)","Damage per pass 8 → 10 (boss 6 → 7)","Outbound reach 7 → 8 m","Damage per pass 10 → 12 (boss 7 → 9)","Damage 12 → 14 (boss 9 → 10), reach 8 → 9 m"],
	CENSER: ["Walk 1 m to leave an ember for 1.4 s: 7 damage (boss 4)","Ember damage 7 → 9 (boss 4 → 5)","Ember life 1.4 → 1.8 s","Ember radius 0.85 → 1.00 m","Ember damage 9 → 12 (boss 5 → 7)"],
	BELL: ["Dagger after 1.4 s without swinging: +10 to first hit; a miss spends it","First-hit bonus +10 → +13","Quiet window 1.4 → 1.2 s","First-hit bonus +13 → +16","Bonus +16 → +20; quiet 1.2 → 1.1 s"],
}
var definitions: Script
var boss: Node3D
var in_boss := false
var censer: Node
var bell: Node
var _boss_log: Array[int] = []
var _pool: Callable

func _lane() -> bool:
	for z in [8.0, -8.0, 10.0, -10.0, 12.0, -12.0, 6.0, -6.0]:
		for x in [0.0, 5.0, -5.0, 8.0, -8.0, 12.0,-12.0]:
			var a := Vector3(x,0,z)
			for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				if a.length() < 5.0: continue
				var b: Vector3 = a + d * 13.0
				if w.is_inside(b, 1.0) and w.is_free(a,.8) and w.segment_clear(a,b,.8) and w.distance_to_edge(a)>1 and w.segment_clear(a,a+d*9.3,.8):
					origin=a;aim=d;return true
	return false

func _place() -> void:
	_stop_moving()
	p.global_position=origin;p.velocity=Vector3.ZERO;p._knockback=Vector3.ZERO
	await ticks(8)

func _take_rank(id: StringName, rank: int) -> bool:
	var d: Resource = definitions.get_upgrade(id)
	if not expect(run_state.upgrades.is_eligible(d) and run_state.upgrades.level_of(id)==rank-1,"ordinary eligible card %s rank %d" % [id,rank]):return false
	root.size = [Vector2i(850,480),Vector2i(800,600),Vector2i(1280,720)][(rank-1)%3]
	root.get_node("Accessibility").choose_large_text(rank==3 or rank==5)
	await ticks(3)
	# Only narrow the pool; the definition itself is in the real ordinary deck.
	run_state.upgrades.pool=func() -> Array:return [d]
	run_state.experience.add_xp(run_state.experience.to_next())
	for i in 180:
		if game.level_up._open:break
		await ticks(1)
	var card: Node=game.level_up._cards[0]
	if not expect(paused and game.level_up._open and game.level_up.offers.size()==1 and game.level_up.offers[0]==d and card.is_visible_in_tree() and card._text.text==NOTES[id][rank-1] and card._text.text==d.describe(rank-1),"actual XP modal contains measured numerical effect %s/%d" % [id,rank]):return false
	await ticks(10)
	var translated: String=card._text.tr(card._text.text)
	var box: Control=card.get_node("Box")
	var ratio: float = box.get_combined_minimum_size().y/(card.size.y-box.offset_top+box.offset_bottom)
	if not expect((translated!=card._text.text if requested_language=="ru" else translated==card._text.text) and (card._title.tr(card._title.text)!=card._title.text if requested_language=="ru" else true) and ratio<=1.001 and root.get_visible_rect().grow(1).encloses(card.get_global_rect()),"localized card fits %s large=%s %s [%s]" % [root.size,root.get_node("Accessibility").large_text, id,translated]):return false
	await key(KEY_1)
	run_state.upgrades.pool=_pool
	var weapon:Node=p.weapons.weapon(id)
	return expect(not paused and is_instance_valid(weapon) and weapon.level==rank and run_state.upgrades.level_of(id)==rank,"physical 1 chooses exactly rank %d on %s" % [rank,id])

func _foe(at: Vector3) -> Node3D:
	if in_boss:
		boss.global_position=at;_boss_log.clear();return boss
	return _enemy(at)

func _damage(target:Node3D) -> Array:
	return _boss_log.duplicate() if in_boss else _log(target)

func _dispose_foe(target:Node3D) -> void:
	if not in_boss:game.enemy_spawner.remove(target)
	else:boss.global_position=origin-aim*12.0
	await ticks(5)

func _measure_sickle(rank:int) -> bool:
	await _settle();await _place()
	var row:Array=EXPECT_SICKLE[rank-1]
	var target:=_foe(origin+aim*(float(row[2])-1.0 if not in_boss else float(row[2])+1.6))
	await ticks(6)
	if not expect(await _launch(),"rank %d real manual ritual launch" % rank):return false
	var furthest:=0.0
	var n:int=sickle.accepted_hits
	for i in 180:
		if not sickle.active:break
		furthest=maxf(furthest,sickle.at.distance_to(origin));await ticks(1)
	var expected:int=row[1] if in_boss else row[0]
	var actual:=_damage(target)
	if not expect(actual==[expected,expected] and sickle.accepted_hits==n+2 and absf(furthest-float(row[2]))<.20,"rank %d actual two %d-damage passes and %.1fm reach: %s / %.3f" % [rank,expected,row[2],actual,furthest]):return false
	await _dispose_foe(target)
	return true

func _ember() -> Dictionary:
	await _place()
	var serial:int=censer.deployments
	movement(aim)
	for i in 65:
		if censer.deployments>serial:break
		await ticks(1)
	_stop_moving()
	for mark in censer.marks:
		if mark.active:return mark
	return {}

func _measure_censer(rank:int) -> bool:
	var row:Array=EXPECT_CENSER[rank-1]
	if in_boss:boss.global_position=origin-aim*12.0
	await ticks(125)
	var mark:=await _ember()
	if not expect(not mark.is_empty() and absf(mark.at.distance_to(origin)-1.0)<.035 and absf(mark.node.global_transform.basis.x.length()-float(row[3]))<.005 and is_equal_approx(float(mark.life_max),float(row[2])),"rank %d actual 1m walk stamps %.2fm footprint for %.1fs" % [rank,row[3],row[2]]):return false
	var n:=0
	var expected_ticks:=float(mark.life)*60.0
	while mark.active and n<150:
		n+=1;await ticks(1)
	if not expect(not mark.active and absf(float(n)-expected_ticks)<=2.0,"rank %d actual stationary expiry after %d ticks, no free refresh" % [rank,n]):return false
	mark=await _ember()
	if not expect(not mark.is_empty(),"rank %d second real voluntary metre" % rank):return false
	var body_radius:float=3.0 if in_boss else .44
	if in_boss:body_radius=boss.get_node("Collision").shape.radius
	var side:=Vector3(-aim.z,0,aim.x)
	var target:=_foe(mark.at+side*(float(row[3])+body_radius-.12))
	var before:int=censer.hits
	await ticks(4)
	var expected:int=row[1] if in_boss else row[0]
	var actual:=_damage(target)
	if not expect(actual==[expected] and not mark.active and censer.hits==before+1,"rank %d edge contact at current real footprint accepts exactly %d: %s" % [rank,expected,actual]):return false
	await _dispose_foe(target)
	return true

func _wait_dagger() -> void:
	for i in 150:
		if p._attack_cooldown<=0 and not p.is_swinging():break
		await ticks(1)

func _measure_bell(rank:int) -> bool:
	var row:Array=EXPECT_BELL[rank-1]
	await _place();await ticks(125)
	if in_boss:boss.global_position=origin-aim*12.0
	await _wait_dagger()
	# An actual deliberate miss spends the ready swing; charge from its real reset.
	await _tap(origin+aim*2.0,MOUSE_BUTTON_LEFT)
	var quiet_start:float=bell.quiet_s
	var n:=0
	while not bell.ready_to_ring() and n<150:
		n+=1;await ticks(1)
	if not expect(bell.ready_to_ring() and bell.marker_is_ready() and absf(float(n)+quiet_start*60.0-float(row[1])*60.0)<=2.0,"rank %d true visible readiness after %.1f seconds (%d ticks)" % [rank,row[1],n]):return false
	var body_radius:float=boss.get_node("Collision").shape.radius if in_boss else .44
	var target:=_foe(origin+aim*(body_radius+1.0))
	await ticks(5)
	var before:int=bell.bonus_hits
	await _tap(target.global_position,MOUSE_BUTTON_LEFT)
	await ticks(35)
	var expected:=12+int(row[0]);var actual:=_damage(target)
	if not expect(actual==[expected] and bell.bonus_hits==before+1,"rank %d actual dagger 12 + %d = %d: %s" % [rank,row[0],expected,actual]):return false
	await _dispose_foe(target)
	return true

# Actual upgrade modal interrupts an already committed blade, placed ember,
# and prepared dagger. It must not retroactively grant the new rank to them.
func _before_second_rank(id: StringName) -> Dictionary:
	match id:
		SICKLE:
			await _settle(); await _place()
			if not await _launch(): return {}
			return {"flight": sickle._flight, "data": sickle._flight_stats.duplicate()}
		CENSER:
			await ticks(125)
			var mark := await _ember()
			if mark.is_empty(): return {}
			return {"serial": mark.serial, "mark": mark, "rank_data": [mark.damage,mark.boss_damage,mark.life_max,mark.radius]}
		BELL:
			await _place(); await ticks(125); await _wait_dagger()
			var prepared: int = bell.committed_ready_swings
			await _tap(origin+aim*2.0,MOUSE_BUTTON_LEFT)
			if bell.committed_ready_swings != prepared+1: return {}
			return {"swing": bell._swing,"bonus": bell._swing_bonus}
	return {}

func _after_second_rank(id: StringName, old: Dictionary) -> bool:
	match id:
		SICKLE:
			if not expect(sickle.active and sickle._flight==old.flight and sickle._flight_stats==old.data and sickle.stats().damage==10,"midflight rank two retains the same rank-one blade and immutable damage/reach"):return false
			var target := _foe(origin+aim*(6.0 if not in_boss else 8.6))
			for i in 180:
				if not sickle.active:break
				await ticks(1)
			var expected:=6 if in_boss else 8
			if not expect(_damage(target)==[expected,expected],"already launched blade still pays the original rank-one damage each pass"):return false
			await _dispose_foe(target)
		CENSER:
			var mark: Dictionary=old.mark
			if not expect(mark.active and mark.serial==old.serial and [mark.damage,mark.boss_damage,mark.life_max,mark.radius]==old.rank_data and censer.stats().damage==9,"mid-ember rank two leaves existing world glyph footprint/lifetime/damage unchanged"):return false
			var radius:float=boss.get_node("Collision").shape.radius if in_boss else .44
			var side:=Vector3(-aim.z,0,aim.x)
			var target:=_foe(mark.at+side*(float(mark.radius)+radius-.12))
			await ticks(4)
			var expected:=4 if in_boss else 7
			if not expect(_damage(target)==[expected] and not mark.active,"existing ember still pays original rank-one damage"):return false
			await _dispose_foe(target)
		BELL:
			if not expect(bell._swing==old.swing and bell._swing_bonus==old.bonus and old.bonus==10 and bell.stats().bonus==13,"already committed dagger keeps prepared rank-one bonus when next card is taken"):return false
	return true

func _journey() -> void:
	if not expect(_isolated(),"real ordinary F5 profile and rank journey"):return
	root.size=Vector2i(850,480);requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language");run_state=root.get_node("RunState");w=root.get_node("World")
	game=await arrival(MAIN);await ticks(5)
	var guide:Node=game.get_node("FirstRunGuide")
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	p=game.player;p.auto_attack=false;p.health.grant_invulnerability(1e9)
	game.waves.active=false;game.spawner.set_enabled(false);await _reset_actors()
	definitions=load("res://scripts/progression/upgrade_registry.gd");_pool=run_state.upgrades.pool
	if not expect(definitions.all().size()==18 and run_state.upgrades.eligible().size()==18 and [SICKLE,CENSER,BELL].all(func(id):return run_state.upgrades.eligible().has(definitions.get_upgrade(id)) and definitions.get_upgrade(id).max_level==5),"ordinary default pool contains all 18 ready cards, three five-rank arms"):return
	in_boss=requested_language=="ru"
	if in_boss:
		game.flow.debug_force_summon()
		for i in 650:
			if game.flow.state_name()=="BOSS_FIGHT":break
			await ticks(1)
		boss=game.flow.boss
		if not expect(game.flow.state_name()=="BOSS_FIGHT" and is_instance_valid(boss),"real active boss Health path for all Russian rank measurements"):return
		boss.set_physics_process(false)
		boss.health.damaged.connect(func(amount:int,_left:int,source:Node):
			if source==p:_boss_log.append(amount))
		await ticks(150)
	if not expect(_lane(),"long real open lane for reach and actual metre stamps"):return
	if in_boss:boss.global_position=origin-aim*12.0
	await _place()
	for id in [SICKLE,CENSER,BELL]:
		for rank in range(1,6):
			var old: Dictionary = {}
			if rank==2:
				old=await _before_second_rank(id)
				if not expect(not old.is_empty(),"actual rank-one commitment before taking %s rank two" % id):return
			if not await _take_rank(id,rank):return
			if rank==2 and not await _after_second_rank(id,old):return
			match id:
				SICKLE:
					sickle=p.weapons.weapon(id)
					if not await _measure_sickle(rank):return
				CENSER:
					censer=p.weapons.weapon(id)
					if not await _measure_censer(rank):return
				BELL:
					bell=p.weapons.weapon(id)
					if not await _measure_bell(rank):return
		var d:Resource=definitions.get_upgrade(id)
		if not expect(not run_state.upgrades.is_eligible(d) and not run_state.upgrades.eligible().has(d) and not run_state.upgrades.take(d) and run_state.upgrades.level_of(id)==5,"rank five %s removed from ordinary pool and sixth take rejected" % id):return
	if not expect(run_state.upgrades.eligible().size()==15 and run_state.upgrades.owned().size()==3 and p.attack_area.damage==12,"all three maxed; fifteen original choices remain, dagger baseline unchanged"):return
	await key(KEY_R);await ticks(100);game=await arrival(MAIN)
	if not expect(run_state.upgrades.owned().is_empty() and [SICKLE,CENSER,BELL].all(func(id):return game.player.weapons.weapon(id)==null),"ordinary R reset clears all five-rank ownership and effects"):return
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%s)" % [checks,requested_language]);quit()
