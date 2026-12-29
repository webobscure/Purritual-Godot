class_name CampaignEchoJourneyTree
extends "res://tests/boss_matrix_journey.gd"
## Real boss fights driven entirely by the existing mouse/keyboard pilot.
## A single disposable journal stays on disk between independent launches.
## No script writes flags or applies damage to the bosses. The inherited
## fixture selects legal attack ranks and skips hunt duration, not boss HP.
const JOURNAL := "user://bestiary_test_echo_journey.json"
var _journal: Node
var _already_freed := false
var _before := 0
var _results := 0
var _milestones: PackedStringArray
var _requested_skip := false

func _observe_before_fight() -> bool:
	_journal=main.get_node("BestiaryRecorder")
	if not expect(_isolated() and not development and _journal.use_test_profile(JOURNAL) and _journal.prepare(),"real ordinary run observes isolated journal"):return false
	main.flow.run_finished.connect(_finished)
	_milestones=_journal.profile.durable_milestones()
	_before=int(_journal.profile.v2_progress().defeated)
	_already_freed=_journal.profile.guardian_freed("boss/"+String(expected_id))
	return expect(_before==int(_arg("--campaign-before")) and _already_freed==(_arg("--campaign-kind")=="repeat"),"unchanged durable campaign facts before the fight")

func _finished(_result) -> void:
	_results+=1
	if _already_freed or _before==2:
		call_deferred("_skip_reveal")

func _skip_reveal() -> void:
	for _i in 60:
		var film:Node=main.get_node_or_null("UnbindingEpilogue")
		if is_instance_valid(film) and film.boss_id==expected_id and not film.done:
			_requested_skip=true
			await key(KEY_ESCAPE)
			return
		await ticks(1)

func _observe_after_fight() -> bool:
	var recap:Node=main.get_node("RunRecap")
	for i in 1000:
		if recap.visible and recap._open!=null and recap._open.is_visible_in_tree(): break
		await ticks(1)
	if not expect(terminal=="VICTORY" and _results==1 and main.flow.terminal_snapshot().boss_id==expected_id and _journal.profile.guardian_freed("boss/"+String(expected_id)),"one real victory, same rescued breed as the journal"):return false
	if not expect(_requested_skip==(_already_freed or _before==2),"real Escape skip and untouched natural endings both covered"):return false
	if _already_freed and not expect(_journal.profile.durable_milestones()==_milestones,"repeat grants no duplicate or new offline milestone"):return false
	var count:=_before + (0 if _already_freed else 1)
	if not expect(int(_journal.profile.v2_progress().defeated)==count,"first win adds exactly one unique rescue, repeat adds none"):return false
	await key(KEY_TAB)
	if not expect(recap._card.is_visible_in_tree(),"Tab opens the actual run recap after the ending"):return false
	for locale in ["en","ru"]:
		if language.current!=locale:
			if not await click(recap._language):return false
		var title:String=recap._title.text
		var expected:String
		if _already_freed:
			if count==5: expected=("Echo hunt · %d/%d" if locale=="en" else "Охота на эхо · %d/%d")%[count,5]
			else: expected=("Already freed · %d/%d" if locale=="en" else "Уже спасён · %d/%d")%[count,5]
		elif count==5: expected=("Dawn returns · %d/%d" if locale=="en" else "Рассвет вернулся · %d/%d")%[count,5]
		else: expected=("Guardians freed · %d/%d" if locale=="en" else "Свободно хранителей: %d/%d")%[count,5]
		if not expect(title==expected,"%s recap: got '%s', expected '%s'"%[locale,title,expected]):return false
	await key(KEY_TAB)
	var old_run:int=run_state.run_number
	await key(KEY_R); await ticks(8)
	var fresh:=await arrival(MAIN)
	if fresh==null or not await hunt(fresh):return false
	var journal:Node=fresh.get_node("BestiaryRecorder")
	var page:="boss/"+String(expected_id)
	if not expect(run_state.run_number!=old_run and journal.use_test_profile(JOURNAL) and journal.prepare() and journal.profile.guardian_freed(page),"new ordinary hunt reopens the durable breed, not transient data"):return false
	await key(KEY_ESCAPE)
	var menu:Node=fresh.get_node("PauseMenu")
	if not await click(menu._bestiary): return false
	var book:Node=menu._book
	var row:int=journal.profile.catalog.shelves[2].find(page)
	if not expect(row>=0 and book.visible and book.profile==journal.profile,"opened the actual saved Bestiary"):return false
	if not await click(book.tabs[2]) or not await click(book.rows[row]):return false
	if not expect(book.legend.text==book.FREED_NOTES[page] and book.art.key==String(expected_id),"freed breed and its entry are visible in next run"):return false
	print("CAMPAIGN_RECAP seed=%s boss=%s before=%d after=%d repeat=%s results=%d" % [seed,expected_id,_before,count,_already_freed,_results])
	return true
