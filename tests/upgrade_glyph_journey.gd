class_name UpgradeGlyphJourneyTree
extends "res://tests/newcomer_journey.gd"
## Real configured F5, ordinary XP modal and physical card choices. For
## exhaustive presentation the legal eligible pool is explicitly narrowed
## to three known real definitions per offer, never replaced with fake cards.
## XP checkpoint accelerates choices; no direct item grants, stat injection,
## actor teleport or synthetic UI content. Actual owned equipment reuses art.
var game:Node
var definitions:Script
var glyphs:Script
var icon_class:Script
var access:Node
var seed:int
var sampled:=0
var min_card:=1000.0
var min_inventory:=1000.0
var cards_seen:Dictionary={}
var inventory_seen:Dictionary={}
var _pool:Callable

func _physical(c:Control)->float:
	var rect:=c.get_global_rect()
	return minf(rect.size.x,rect.size.y)*root.get_final_transform().get_scale().x

func _card_ok(card:Control,d:Resource,owned:int)->bool:
	var icon:Control=card._upgrade_icon
	var physical:=_physical(icon)
	min_card=minf(min_card,physical)
	var rect:Rect2=icon.get_global_rect()
	var box:Control=card.get_node("Box")
	var ratio:float=box.get_combined_minimum_size().y/(card.size.y-box.offset_top+box.offset_bottom)
	var good:bool=card.is_visible_in_tree() and icon.is_visible_in_tree() and icon.icon==d.icon and d.icon in glyphs.ICONS and icon.mouse_filter==Control.MOUSE_FILTER_IGNORE and physical>=15.0 and root.get_visible_rect().grow(1).encloses(rect) and card.get_global_rect().grow(1).encloses(rect) and not rect.intersects(card._title.get_global_rect()) and not rect.intersects(card._top.get_global_rect()) and card._title.text==d.title and card._text.text==d.describe(owned) and card._title.tr(card._title.text)==tr(d.title) and card._text.tr(card._text.text)==tr(d.describe(owned)) and ratio<=1.001 and icon_class.contrast(icon_class.visible_ink(icon.colour),icon_class.DISC)>=4.5
	if not good:print("GLYPH CARD FAILURE ",d.id," px=",physical," size=",root.size," large=",access.large_text," ratio=",ratio," icon=",rect," title=",card._title.get_global_rect())
	cards_seen[d.id]=true
	sampled+=1
	return good

func _inventory_check(menu:Node,section:int,expected:Array)->bool:
	var loadout:Node=menu._loadout
	if not await click(loadout._tabs[section]):return false
	var seen:Array=[]
	var ok:=true
	for page in range(ceili(float(expected.size())/4.0)):
		await ticks(5)
		for i in 4:
			var index:=page*4+i
			var icon:Control=loadout._icons[i]
			var row:Control=loadout._names[i].get_parent()
			if index>=expected.size():
				ok=ok and not row.visible and not icon.is_visible_in_tree()
				continue
			var entry:Array=expected[index]
			var px:=_physical(icon)
			min_inventory=minf(min_inventory,px)
			var r:Rect2=icon.get_global_rect()
			var good:bool=row.visible and icon.is_visible_in_tree() and icon.icon==entry[0] and loadout._names[i].text==entry[1] and loadout._values[i].text==entry[2] and icon.mouse_filter==Control.MOUSE_FILTER_IGNORE and px>=18.0 and root.get_visible_rect().grow(1).encloses(r) and loadout.get_global_rect().grow(1).encloses(r) and not r.intersects(loadout._names[i].get_global_rect()) and not r.intersects(loadout._values[i].get_global_rect()) and loadout._names[i].get_visible_line_count()>=loadout._names[i].get_line_count()
			if not good:print("GLYPH LOADOUT FAILURE ",section,"/",page,"/",i," expected=",entry," icon=",icon.icon," px=",px," name=",loadout._names[i].text," rect=",r)
			ok=ok and good
			seen.append(icon.icon);inventory_seen[icon.icon]=true
		if page+1<ceili(float(expected.size())/4.0):
			if not await click(loadout._next):return false
	return expect(ok and seen.size()==expected.size(),"actual localized owned equipment section %d all %d icons/labels fit and match exact earned IDs"%( [section,expected.size()] ))

func _journey()->void:
	if not expect(_isolated(),"isolated real configured F5"):return
	root.size=Vector2i(850,480);await ticks(4)
	game=await arrival(MAIN)
	if game==null:return
	run_state=root.get_node("RunState");language=root.get_node("Language");access=root.get_node("Accessibility")
	seed=run_state.run_seed;requested_language="ru" if seed==83 else "en"
	definitions=load("res://scripts/progression/upgrade_registry.gd");glyphs=load("res://scripts/ui/upgrade_glyphs.gd");icon_class=load("res://scripts/ui/upgrade_icon.gd")
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language and not await click(guide._language):return
	if not await click(guide._skip) or not await hunt(game):return
	game.waves.active=false;game.enemy_spawner.clear()
	_pool=run_state.upgrades.pool
	var all:Array=definitions.all()
	if not expect(all.size()==18 and run_state.upgrades.owned().is_empty(),"18 legal ordinary definitions, fresh acquired loadout"):return
	for i in all.size():
		var d:Resource=all[i]
		var candidates:Array=[d,all[(i+1)%all.size()],all[(i+7)%all.size()]]
		# Three physical cells, actual seeded offer draw and valid real cursor
		# / native number selection; not a handmade preview-only card.
		if not expect(candidates.all(func(c):return run_state.upgrades.is_eligible(c)),"three real eligible card fixture "+String(d.id)):return
		run_state.upgrades.pool=func()->Array:return candidates
		root.size=Vector2i(850,480) if i<15 else (Vector2i(800,600) if i==15 else Vector2i(1280,720))
		access.choose_large_text(i<16)
		await ticks(3)
		run_state.experience.add_xp(run_state.experience.to_next())
		for j in 150:
			if game.level_up._open:break
			await ticks(1)
		await ticks(30)
		var offers:Array=game.level_up.offers
		var ok:bool=paused and game.level_up._open and offers.size()==3 and offers.has(d)
		if not expect(ok,"actual three-card XP modal has designated eligible choice "+String(d.id)):return
		for j in offers.size():ok=ok and _card_ok(game.level_up._cards[j],offers[j],run_state.upgrades.level_of(offers[j].id))
		if not expect(ok,"three actual card marks and untouched localized text at %s / large=%s"%[root.size,access.large_text]):return
		var pick:int=offers.find(d)
		var keys: Array[Key]=[KEY_1,KEY_2,KEY_3]
		await key(keys[pick])
		run_state.upgrades.pool=_pool
		for j in 40:
			if not paused:break
			await ticks(1)
		if not expect(not paused and run_state.upgrades.level_of(d.id)==1,"actual number key applied "+String(d.id)):return
	if not expect(run_state.upgrades.owned().size()==18 and cards_seen.size()==18 and sampled==54,"all 18 ordinary definitions seen and individually acquired through real cards"):return
	var acquired:Dictionary=run_state.upgrades.owned()
	var states:Dictionary={}
	for tag in [run_state.STREAM_CATS_SPAWN,run_state.STREAM_UPGRADES,run_state.STREAM_BLESSINGS,run_state.STREAM_SACRIFICE_EFFECTS]:states[tag]=run_state.rng(tag).state
	root.size=Vector2i(850,480);access.choose_large_text(true);await ticks(3)
	var xp:int=run_state.experience.total_xp
	await key(KEY_ESCAPE)
	var menu:Node=game.get_node("PauseMenu")
	if not await click(menu._equipment):return
	var loadout:Node=menu._loadout
	var weapons:Array=[ [&"base_dagger",tr("Ritual dagger"),tr("%d damage")%game.player.attack_area.damage],
		[&"base_staff",tr("Ritual staff"),tr("%d damage")%root.get_node("Balance").RITUAL_CAST_DAMAGE] ]
	var upgrades:Array=[]
	for d in all:
		var entry:Array=[d.icon,tr(d.title),tr("Rank %d/%d")%[1,d.max_level]]
		if d.weapon==&"":upgrades.append(entry)
		else:weapons.append(entry)
	if not await _inventory_check(menu,0,weapons) or not await _inventory_check(menu,1,upgrades):return
	if not await click(loadout._tabs[2]):return
	if not expect(loadout._icons.all(func(c):return not c.is_visible_in_tree()) and loadout._empty.visible,"empty blessings tab has no stale inventory icons"):return
	if not await click(loadout._back):return
	# All live streams freeze while the actual pause is open; no call to an
	# offer RNG or item effect is permitted merely for rendering/reading it.
	if not expect(paused and run_state.upgrades.owned()==acquired and run_state.experience.total_xp==xp and run_state.rng(run_state.STREAM_UPGRADES).state==states[run_state.STREAM_UPGRADES] and run_state.rng(run_state.STREAM_BLESSINGS).state==states[run_state.STREAM_BLESSINGS] and inventory_seen.size()==20,"all 20 inventory marks seen; pause navigation draws no offers/grants or XP"):return
	await key(KEY_ESCAPE)
	if not expect(not paused,"same play resumes after inventory"):return
	print("GLYPH F5 seed=",seed," locale=",requested_language," actual cards=",sampled," distinct inventory=",inventory_seen.size()," min card px=",min_card," min row px=",min_inventory)
	print("checks: %d    failures: 0\nRESULT: ALL PASS (%d)"%[checks,seed]);quit()
