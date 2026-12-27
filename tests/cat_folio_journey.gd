class_name CatFolioJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real F5 and pause-book controls. The encountered actors are real scene cats
## placed on clear near-player ground in the disposable test; the ordinary
## recorder itself stamps sightings. No synthetic stamps in the live archive.
var game:Node
var menu:Node
var recorder:Node
var book:Control
var archive:RefCounted
var reg:Script
var facts_type:Script
var access:Node
var seed_id:int
var layout_samples:=0
const SEEN:=1

func _journey()->void:
	if not expect(_isolated(),"isolated actual F5 cat folios"):return
	root.size=Vector2i(850,480);await ticks(3)
	game=await arrival(MAIN)
	if game==null:return
	run_state=root.get_node("RunState")
	seed_id=run_state.run_seed
	requested_language="en" if seed_id==42 else "ru"
	language=root.get_node("Language")
	access=root.get_node("Accessibility")
	reg=load("res://scripts/cat/cat_registry.gd")
	facts_type=load("res://scripts/bestiary/cat_folio_facts.gd")
	menu=game.get_node("PauseMenu")
	recorder=game.get_node("BestiaryRecorder")
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not await click(guide._skip):return
	if not await hunt(game):return
	game.waves.active=false
	game.spawner.set_enabled(false)
	game.enemy_spawner.clear()
	for cat in get_nodes_in_group("cats"):cat.queue_free()
	await ticks(3)
	if not expect(recorder.use_test_profile("user://bestiary_test_055.json") and recorder.prepare(),"separate genuine recorder profile; player file untouched"):return
	archive=recorder.profile
	var released:Array=reg.spawnable()
	if not expect(archive.catalog.shelves[0].size()==released.size() and released.size() in [5,7],"actual cat index matches released species (no prototypes)"):return
	if not await _open_book():return
	for i in released.size():
		if not await click(book.rows[i]):return
		if not expect(_sealed(),"unseen cat %d reveals neither name, note, art nor factual fields"%i):return
	if not await _close_book():return
	var p:Node3D=game.player
	p.auto_attack=false
	var world:=root.get_node("World")
	# Fixture positioning for deterministic line of sight; all sightings
	# still go through the game's camera and actual cat scene validation.
	var where:=Vector3.INF
	for v in [Vector3(0,0,9),Vector3(0,0,-9),Vector3(9,0,0),Vector3(-9,0,0),Vector3.ZERO]:
		if world.is_free(v,1.8):
			where=v
			break
	if not expect(where.is_finite(),"real clear ground for controlled encounter"):return
	p.global_position=where;p.velocity=Vector3.ZERO
	await ticks(60)
	for i in released.size():
		var d:Resource=released[i]
		var cat:Node3D=game.spawner.spawn_one(d)
		if not expect(is_instance_valid(cat) and cat.scene_file_path=="res://scenes/entities/cat.tscn","actual cat scene placed for encounter"):return
		cat.global_position=p.global_position+Vector3.RIGHT*.9
		cat.set_physics_process(false)
		var id:String="cat/"+String(d.id)
		for j in 90:
			if archive.bits(id)&SEEN:break
			await ticks(1)
		if not expect(archive.bits(id)==SEEN,"real sighting stamps only encounter of "+String(d.id)):return
		cat.queue_free()
		await ticks(2)
		if i==0:
			if not await _open_book():return
			if not await click(book.rows[0]):return
			if not expect(_matches(d),"actual sighting reveals truthful first cat facts"):return
			if not await click(book.rows[1]):return
			if not expect(_sealed(),"changing to next sealed folio clears hidden old fact contents"):return
			if not await _close_book():return
	# Show a genuine encountered adversary too; it must never inherit a cat.
	var enemyreg:Script=load("res://scripts/enemy/enemy_registry.gd")
	var foe:Node3D=game.enemy_spawner.spawn(enemyreg.get_enemy(&"shadow_creature"),p.global_position+Vector3.RIGHT*1.5)
	foe.set_physics_process(false)
	await ticks(40)
	if not expect(archive.bits("enemy/shadow_creature")==SEEN,"real adversary sighting for cross-shelf leakage check"):return
	foe.queue_free()
	await ticks(2)
	# Nondefault actual run modifiers: data must remain base species values.
	var stat:=root.get_node("RunState")
	stat.stats.add_modifier(&"ritual_energy_gain",&"mult",.5,&"folio_test")
	stat.stats.add_modifier(&"carry_relief",&"flat",.2,&"folio_test")
	var before_stats:Dictionary=stat.stats.snapshot()
	var rng:RandomNumberGenerator=stat.rng(&"sacrifice_effects")
	var rng_before:=rng.state
	var health_before:int=p.health.hp
	var energy_before:int=game.pit.energy
	var seen_before:int=archive.seen_count()
	if not await _open_book():return
	for large in [false,true]:
		access.large_text=large
		access.text_size_changed.emit()
		for dims in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
			root.size=dims;await ticks(5)
			if not await click(book.tabs[0]):return
			for i in released.size():
				if not await click(book.rows[i]):return
				if not expect(_matches(released[i]) and _fit(),"actual %s large=%s @%s %s facts and full notes fit"%[requested_language,large,dims,String(released[i].id)]):return
				layout_samples+=1
			if not await click(book.tabs[1]):return
			if not await click(book.rows[0]):return
			if not expect(not book.cat_handling.visible and not book.cat_gift.visible and book.cat_handling.text=="" and book.cat_gift.text=="","adversary page has no previous cat values"):return
			if not await click(book.tabs[2]):return
			if not await click(book.rows[0]):return
			if not expect(_sealed(),"sealed boss page has no previous cat values"):return
	# Both translation and base values remain correct on a still-open folio.
	if not await click(book.tabs[0]):return
	if not await click(book.rows[0]):return
	language._apply("ru" if requested_language=="en" else "en")
	await ticks(4)
	if not expect(_matches(released[0]) and _fit(),"live language refresh preserves base facts and no clipping"):return
	language._apply(requested_language)
	if not expect(stat.stats.snapshot()==before_stats and rng.state==rng_before and p.health.hp==health_before and game.pit.energy==energy_before and archive.seen_count()==seen_before,"viewing seven/five pages is read-only: no RNG, stats, HP, energy or stamp changes"):return
	if not expect(not archive.milestones().has("FIELD_FIVE_OFFERINGS_V1") and not archive.milestones().has("FIELD_ARCHIVIST_V1"),"sightings and UI do not grant offering/legacy achievements"):return
	if not await _close_book():return
	print("CAT_FOLIO_LAYOUTS ",layout_samples," released ",released.size())
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed_id]);quit(0)

func _open_book()->bool:
	await key(KEY_ESCAPE)
	if not expect(menu.is_open(),"actual pause menu opened"):return false
	if not await click(menu._bestiary):return false
	book=menu._book
	return expect(book.visible and book.profile==archive and root.get_node("Pause").reasons()==[&"player_pause"],"real archive opened with only pause ownership")
func _close_book()->bool:
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	return expect(not paused and not menu.is_open(),"two ESC return to actual gameplay")

func _sealed()->bool:
	return book.title.text=="A sealed folio" and book.tag.text=="Unrecorded" and book.art.key.is_empty() and not book.cat_handling.visible and not book.cat_gift.visible and book.cat_handling.text=="" and book.cat_gift.text==""

func _matches(d:Resource)->bool:
	var data:Dictionary=facts_type.from_species(d)
	var rarity_name:String=["Common","Uncommon","Rare","Epic","Legendary"][d.rarity]
	var tag_line:=tr("%s · RUN base energy: %d (no bonuses)")%[tr(rarity_name),d.ritual_energy]
	var handle_line:=tr("Base speeds vs normal cat: carry walk %d%% · throw %d%%")%[data.carry_walk_percent,data.throw_speed_percent]
	return book.title.text==d.display_name and book.tag.text==tag_line and book.cat_handling.visible and book.cat_gift.visible and book.cat_handling.text==handle_line and book.cat_gift.text==tr("Gift: %s")%data.gift and book.legend.text==d.description and not book.caution.text.is_empty() and not book.stats.text.is_empty()

func _fit()->bool:
	var bounds:Rect2=book.panel.get_global_rect()
	var rect:Rect2=root.get_visible_rect()
	var ok:=rect.encloses(bounds)
	var labels:Array=[book.chapter,book.title,book.tag,book.cat_handling,book.cat_gift,book.legend,book.caution,book.stats]
	for i in labels.size():
		var l:Label=labels[i]
		ok=ok and bounds.grow(.5).encloses(l.get_global_rect()) and l.get_minimum_size().y<=l.size.y+.5
		if i<labels.size()-1:
			var next:Label=labels[i+1]
			ok=ok and l.get_global_rect().end.y<=next.get_global_rect().position.y+.5
		if l in [book.cat_handling,book.cat_gift]:
			ok=ok and l.get_theme_font_size("font_size")*root.get_final_transform().get_scale().x>=13.0
	for ctl:Control in [book.mast,book.collection,book.chapter,book.art,book.back,book.hint]+book.tabs+book.rows:
		if ctl.visible:ok=ok and bounds.grow(.5).encloses(ctl.get_global_rect())
	if not ok:
		for l:Label in labels:
			print("CAT_FOLIO_GEOMETRY_BAD ",l.name," rect ",l.get_global_rect()," min ",l.get_minimum_size()," text ",l.tr(l.text))
	return ok
