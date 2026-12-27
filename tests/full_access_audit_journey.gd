class_name FullAccessAuditJourneyTree
extends "res://tests/normal_ritual_journey.gd"
## 097: real F5, native live menu navigation, three desktop layouts in both
## locales, actual large text and reduced motion. A legal single-enemy placement
## isolates an authentic pursuit cue, then a lethal Health fixture opens recap.
## No GPU readback, no natural run/defeat claim, no actual player profile.
var access:Node
var menu:Node
var defects:Array[String]=[]
var observed:Dictionary={}
var layouts:=0
const SIZES:=[Vector2i(850,480),Vector2i(800,600),Vector2i(1280,720)]

func _remember(label:String,value:String)->void:
	if not observed.has(label):observed[label]=[]
	if not observed[label].has(value):observed[label].append(value)
func _defect(page:String,c:Node,why:String)->void:
	var line:="%s %s %s: %s"%[requested_language,page,c.name,why]
	if not defects.has(line):defects.append(line);print("ACCESS DEFECT ",line)
func _text(c:Control)->String:
	var s:=String(c.get("text"))
	return s if c.auto_translate_mode==Node.AUTO_TRANSLATE_MODE_DISABLED else String(c.tr(s))
func _audit(page:Node,label:String)->void:
	for size in SIZES:
		root.size=size;await ticks(5)
		var count:=0
		var frame:=root.get_visible_rect().grow(1)
		for c:Control in page.find_children("*","Control",true,false):
			if not c.is_visible_in_tree() or not (c is Label or c is Button or c is LineEdit or c is RichTextLabel):continue
			var rect:=c.get_global_rect()
			if rect.size.x<=0 or rect.size.y<=0:continue
			count+=1
			var clipped_scroll:=false;var ancestor:=c.get_parent()
			while ancestor!=null and ancestor!=page:
				if ancestor is ScrollContainer:
					clipped_scroll=true;break
				ancestor=ancestor.get_parent()
			if not clipped_scroll and not frame.encloses(rect):_defect(label,c,"outside %s: %s"%[size,rect])
			if c is Label:
				if c.get_visible_line_count()<c.get_line_count():_defect(label,c,"clipped lines %s: %d/%d (%s)"%[size,c.get_visible_line_count(),c.get_line_count(),_text(c)])
				_remember(label,_text(c))
			elif c is Button:
				_remember(label,_text(c))
				var font:Font=c.get_theme_font("font")
				var width:=font.get_string_size(_text(c),HORIZONTAL_ALIGNMENT_LEFT,-1,c.get_theme_font_size("font_size")).x
				if not c.clip_text and width+4.0>c.size.x+.5:_defect(label,c,"button text %.1f > %.1f (%s)"%[width,c.size.x,_text(c)])
			elif c is LineEdit:_remember(label,c.text)
			elif c is RichTextLabel:_remember(label,c.get_parsed_text())
		if label.begins_with("grimoire "):
			var guide:=get_first_node_in_group("first_run_guide")
			for group in [[guide._chapter,guide._language,guide._skip],[guide._previous,guide._cover_button,guide._counter,guide._next]]:
				for i in group.size():
					var item:Control=group[i]
					if not item.visible:continue
					for j in range(i+1,group.size()):
						var other:Control=group[j]
						if other.visible and item.get_global_rect().intersects(other.get_global_rect()):_defect(label,item,"overlaps "+String(other.name)+" at "+str(size))
		layouts+=1;print("ACCESS LAYOUT ",requested_language," ",label," ",size," controls=",count)
		if count==0:_defect(label,page,"no visible text/controls")
	root.size=SIZES[0];await ticks(5)

func _page(button:BaseButton,panel:Node,label:String)->bool:
	if not await click(button):return false
	await ticks(6)
	if not expect(panel.is_visible_in_tree() and paused,"actual "+label+" opened inside original pause"):return false
	await _audit(panel,label)
	await key(KEY_ESCAPE)
	return expect(not panel.is_visible_in_tree() and menu._menu.visible and button.has_focus() and paused,"Escape returns from "+label+" to native invoking control")

func _subpage(button:BaseButton,panel:Node,label:String)->bool:
	if not await click(button):return false
	await ticks(6)
	if not expect(panel.is_visible_in_tree() and paused,"actual settings subpage "+label):return false
	await _audit(panel,label)
	await key(KEY_ESCAPE)
	return expect(not panel.is_visible_in_tree() and menu._settings_page.visible and button.has_focus() and paused,"safe Back from "+label)

func _settings()->bool:
	if not await click(menu._settings):return false
	if not await click(menu._large_text):return false
	if not await click(menu._motion):return false
	if not expect(access.large_text and access.reduced and paused,"actual large-text + reduced-effects switches active"):return false
	await _audit(menu._settings_page,"settings")
	if not await _subpage(menu._sound,menu._sound_page,"audio"):return false
	if not await _subpage(menu._controls,menu._bindings,"controls"):return false
	if not await _subpage(menu._graphics_button,menu._graphics_page,"graphics"):return false
	if not await _subpage(menu._profile_button,menu._profile_page,"local profile"):return false
	await key(KEY_ESCAPE)
	return expect(menu._menu.visible and paused,"settings back returns main pause")

func _grimoire()->bool:
	if not await click(menu._guide):return false
	var guide:=get_first_node_in_group("first_run_guide")
	for i in guide.PAGES.size():
		if not expect(guide.is_open() and guide.page_index==i,"actual grimoire page %d"%(i+1)):return false
		await _audit(guide._book,"grimoire %d"%(i+1))
		await key(KEY_RIGHT)
	return expect(not guide.is_open() and paused and menu.is_open(),"guide returns to original pause")

func _mark()->bool:
	# Presentation-only legal-point fixture. The real AI must choose the
	# carried-cat goal and the actual mark controller must create the cue.
	var point:=Vector3.ZERO;var found:=false
	for i in 12:
		var a:=TAU*i/12.0
		var v:Vector3=p.global_position+Vector3(cos(a),0,sin(a))*3.2
		if w.is_free(v,.5) and w.segment_clear(p.global_position,v,.5):point=v;found=true;break
	if not expect(found,"legal unobstructed single threat fixture"):return false
	var reg:Script=load("res://scripts/enemy/enemy_registry.gd")
	var demon:Node3D=game.enemy_spawner.spawn(reg.get_enemy(&"tiny_demon"),point)
	var marks:Node=game.get_node("EnemyIntentMarks")
	var ears:MeshInstance3D
	for i in 120:
		await ticks(1)
		ears=marks.marker_for(demon)
		if ears!=null:break
	if not expect(ears!=null and ears.is_visible_in_tree() and ears.get_meta("intent")==&"carrier" and not ears.material_override.no_depth_test and access.reduced,"real carried-cat AI amber shape present in reduced mode, no X-ray"):return false
	await key(KEY_ESCAPE)
	var frozen:=ears.global_transform
	await ticks(6)
	if not expect(paused and ears.global_transform==frozen,"real pause freezes actual threat mark"):return false
	await key(KEY_ESCAPE)
	game.enemy_spawner.clear();await ticks(3)
	return true

func _journey()->void:
	if not expect(_isolated(),"disposable ordinary F5 access audit"):return
	root.size=SIZES[0];await ticks(3)
	requested_language=OS.get_environment("PURRITUAL_JOURNEY_LANGUAGE")
	language=root.get_node("Language");run_state=root.get_node("RunState");events=root.get_node("Events");w=root.get_node("World");access=root.get_node("Accessibility")
	game=await arrival(MAIN)
	if game==null:return
	p=game.player;menu=game.get_node("PauseMenu")
	var recorder:=game.get_node("BestiaryRecorder")
	var history:=game.get_node("RunHistoryRecorder")
	var trials:=game.get_node("ChallengeTracker")
	if not expect(recorder.use_test_profile("user://bestiary_test_access097.json") and history.use_test_profile("user://run_history_test_access097.json") and trials.use_test_profile("user://personal_trials_test_access097.json"),"isolated sidecars for actual archive/history/trials"):return
	await ticks(4)
	var guide:=get_first_node_in_group("first_run_guide")
	if language.current!=requested_language:
		if not await click(guide._language):return
	if not expect(language.current==requested_language,"native language button selected "+requested_language):return
	events.cat_spawned.connect(_birth)
	events.cat_captured.connect(func(c:Node3D):caught.append(c.get_instance_id()))
	events.cat_thrown.connect(func(c:Node3D):thrown.append(c.get_instance_id()))
	events.cat_sacrificed.connect(func(c:Node3D,_amount:int):accepted.append(c.get_instance_id()))
	events.offering_made.connect(func(r:Dictionary):receipts.append(r.duplicate(true)))
	if not await click(guide._skip) or not await hunt(game):return
	# Access audit is not a fairness/balance test. Isolate enemy pressure after
	# authentic HUNT; cats remain the actual ordinary timer actors.
	game.waves.active=false;game.enemy_spawner.clear()
	await key(KEY_ESCAPE)
	if not await _settings():return
	await _audit(menu._menu,"pause")
	if not await _grimoire():return
	if not await _page(menu._equipment,menu._loadout,"equipment"):return
	if not await _page(menu._map_button,menu._map_page,"pilgrim map"):return
	if not await _page(menu._bestiary,menu._book,"bestiary"):return
	if not await _page(menu._trials_button,menu._trials,"personal trials"):return
	if not await _page(menu._history_button,menu._history,"last offerings empty"):return
	if not await _page(menu._run_history_button,menu._run_history,"run history empty"):return
	if not await _page(menu._practice,menu._practice_page,"practice confirmation"):return
	await key(KEY_ESCAPE)
	var hud:=get_first_node_in_group("hud")
	var dashes:int=p.accepted_dash_sequence()
	await key(KEY_SHIFT);await ticks(2)
	if not expect(p.accepted_dash_sequence()==dashes+1 and hud.hp_label.is_visible_in_tree() and access.large_text and access.reduced,"actual dash, large HP, reduced effects"):return
	await key(KEY_C);await ticks(18)
	if not expect(p.ritual_cast.remaining>0 and hud._cast_bar.value<1.0 and hud._cast_status.is_visible_in_tree() and hud._cast_name.is_visible_in_tree(),"actual cast cooldown still visible under reduced effects"):return
	await _audit(hud,"live HUD cast")
	# The generated actual seal signs are localized; their dedicated route
	# geometry regression tests projected camera positions, not GPU readback.
	var route:=get_first_node_in_group("ordinary_omen_route")
	if not expect(is_instance_valid(route) and route._gates.size()==2,"real generated omen pair"):return
	for gate in route._gates:
		var label:Label3D=gate.label
		_remember("actual omen signs",label.text)
		if not expect(not label.text.is_empty() and label.is_visible_in_tree(),"real omen sign text "+label.text):return
	if not expect(await _hunt_normal(),"actual ordinary Normal capture with large/reduced"):return
	var serial:int=target.serial
	if not expect(await _mark() and p.is_carrying() and p._carried_cat==target,"same carried Normal survives real mark audit"):return
	if not expect(await _return_to_pit(),"physically return actual carried Normal"):return
	await key(KEY_E)
	for i in 180:
		if receipts.size()>0:break
		await ticks(1)
	if not expect(receipts.size()==1 and receipts[0].id==serial and receipts[0].manual and receipts[0].source==&"manual_throw" and receipts[0].after==3,"actual localized session manual cat receipt"):return
	await key(KEY_ESCAPE)
	if not await _page(menu._history_button,menu._history,"last offerings populated"):return
	if not await _page(menu._bestiary,menu._book,"bestiary populated"):return
	await key(KEY_ESCAPE)
	# Actual accepted terminal Health path; explicit fixture, not human defeat.
	for i in 200:
		if not p.health.is_invulnerable():break
		await ticks(1)
	var reg:Script=load("res://scripts/enemy/enemy_registry.gd")
	var at:Vector3=p.global_position+Vector3.RIGHT*2.0
	if not w.is_free(at,.5):at=p.global_position+Vector3.LEFT*2.0
	var enemy:Node3D=game.enemy_spawner.spawn(reg.get_enemy(&"shadow_creature"),at)
	if not expect(is_instance_valid(enemy) and p.health.apply_described_damage(p.health.hp,enemy,&"shadow_creature",&"melee",run_state.run_number),"real accepted Health terminal fixture"):return
	await ticks(12);await key(KEY_TAB)
	var recap:=game.get_node("RunRecap")
	if not expect(game.flow.state_name()=="DEFEAT" and recap._card.visible,"actual terminal recap opens via Tab"):return
	await _audit(recap._card,"terminal recap")
	await key(KEY_ESCAPE)
	await key(KEY_R);await ticks(12)
	game=await arrival(MAIN)
	if game==null or not await hunt(game):return
	menu=game.get_node("PauseMenu");history=game.get_node("RunHistoryRecorder")
	if not expect(history.use_test_profile("user://run_history_test_access097.json"),"new actual run restores disposable recorded history"):return
	await key(KEY_ESCAPE)
	if not await _page(menu._run_history_button,menu._run_history,"run history populated"):return
	if not await click(menu._practice):return
	if not await click(menu.find_child("PracticeStart",true,false)):return
	var yard:=await arrival(YARD)
	if not expect(yard!=null and access.large_text and access.reduced and language.current==requested_language,"actual practice scene retains language and accessibility"):return
	await ticks(8)
	var training:=yard.get_node("TrainingHUD")
	await _audit(training,"practice HUD start")
	await key(KEY_E);await ticks(42)
	if not expect(yard.get_node("Player").is_carrying() and training._stage==&"carry","real practice E capture shows localized carrying instruction"):return
	await _audit(training,"practice HUD carrying")
	await key(KEY_ESCAPE)
	if not expect(training._shade.visible and paused,"actual practice pause opens"):return
	await _audit(training._choices,"practice pause")
	if not await click(training._pick):return
	await ticks(6)
	if not expect(training._encounters.visible,"actual rehearsal selector opens without unlocking sealed bosses"):return
	await _audit(training._encounters,"practice rehearsal selector")
	await key(KEY_ESCAPE);await key(KEY_ESCAPE)
	if not expect(not training._shade.visible and not paused,"practice back resumes without nested pause"):return
	# Inspect actual user-facing strings, not source key names. Native names and
	# stable machine/physical key identifiers are not missing translations.
	var latin:=RegEx.new();latin.compile("[A-Za-z]{3,}")
	var cyrillic:=RegEx.new();cyrillic.compile("[А-Яа-яЁё]")
	var template:=RegEx.new();template.compile("\\{[^}]+\\}|%[sdif]")
	for page in observed:
		for value:String in observed[page]:
			if template.search(value)!=null:_defect(page,training,"unresolved text template: "+value)
			if requested_language=="ru" and latin.search(value)!=null and cyrillic.search(value)==null and value!="English":_defect(page,training,"unexpected raw English text: "+value)
	print("ACCESS INVENTORY ",JSON.stringify(observed))
	print("ACCESS AUDIT ",requested_language," layouts=",layouts," defects=",defects.size())
	if not expect(defects.is_empty(),"no clipped controls/labels across observed pages"):return
	print("RESULT: ALL PASS (%s), checks=%d layouts=%d"%[requested_language,checks,layouts]);quit(0)
