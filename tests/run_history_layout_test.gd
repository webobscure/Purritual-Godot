extends Node
## Exhaustive actual page geometry regression, no filesystem writes.
const Profile:=preload("res://scripts/history/run_history_profile.gd")
const Snapshot:=preload("res://scripts/level/run_recap_snapshot.gd")
const Page:=preload("res://scripts/ui/run_history_page.gd")
var checks:=0;var failures:=0
func _ready()->void:_run.call_deferred()
func _run()->void:
	var p:=Profile.new("user://never_written_history_layout_probe.json")
	var bosses:=[&"great_one",&"veiled_oracle",&"briar_regent",&"bengal_huntress",&"lunar_guardian",&"future_valid_id",&""]
	var foes:=[&"graveyard_bellringer",&"forest_rootsnarer",&"marsh_lantern",&"ruins_sentinel",&"veiled_oracle",&"briar_regent",&"bengal_huntress",&"lunar_guardian",&"future_enemy",&""]
	var wounds:=[&"bolt",&"root_snare",&"marsh_island",&"melee",&"ring",&"trample",&"counter_pounce",&"lunar_arc",&"future_attack",&"unattributed"]
	for i in 11:
		var s:=Snapshot.new();s.outcome=&"VICTORY" if i%2==0 else &"DEFEAT";s.elapsed_ms=i*6123;s.district_id=[&"forest",&"swamp",&"graveyard",&"ruins",&"future_district",&""][i%6];s.offerings=i;s.manual_deliveries=i/2;s.boss_id=bosses[i%bosses.size()];s.run_seed=9223372036854775807-i;s.run_mode=RunState.Mode.RUN;s.last_attacker=foes[i%10];s.last_wound=wounds[i%10];s.report_line="PURRITUAL version=source-unversioned seed=%d mode=RUN district=%s phase=%s"%[s.run_seed,s.district_id,s.outcome]
		if not p.append_snapshot(s):push_error("fixture invalid");TestExit.quit(get_tree(),1);return
	var old_language:=Language.current;var old_large:=Accessibility.large_text
	var page:=Page.new();add_child(page);page.open(p)
	for lang in ["en","ru"]:
		Language._apply(lang)
		for large in [false,true]:
			Accessibility.large_text=large;Accessibility.text_size_changed.emit()
			for size in [Vector2i(800,600),Vector2i(850,480),Vector2i(1280,720)]:
				get_window().size=size
				for pg in 2:
					page._page_by(pg-page.page)
					for row in 5:
						page._pick(row)
						for i in 3:await get_tree().process_frame
						checks+=1
						if not _fit(page):failures+=1;print("[FAIL] HISTORY_LAYOUT ",lang," ",large," ",size," page/row ",pg,"/",row)
				print("HISTORY_LAYOUT ",lang," ",large," ",size," all 10 actual UI rows checked")
	Language._apply(old_language);Accessibility.large_text=old_large;Accessibility.text_size_changed.emit()
	print("checks: %d    failures: %d\nRESULT: %s"%[checks,failures,"ALL PASS" if failures==0 else "FAILURES PRESENT"])
	TestExit.quit(get_tree(),0 if failures==0 else 1)
func _fit(page:Node)->bool:
	var bounds:Rect2=page.panel.get_global_rect();var ok:=get_viewport().get_visible_rect().encloses(bounds)
	for c:Control in [page.mast,page.subtitle,page.status,page.index_cap,page.previous,page.next,page.page_count,page.back,page.empty,page.seed,page.title]+page.rows+page.keys+page.values:
		if not c.visible:continue
		if not bounds.grow(.5).encloses(c.get_global_rect()):print("outside ",c.name," ",c.get_global_rect()," panel ",bounds);ok=false
		if c is Label and c.get_minimum_size().y>c.size.y+.5:print("text height ",c.name," ",c.get_minimum_size()," vs ",c.size," ",c.text);ok=false
		if c is Button:
			var f:Font=c.get_theme_font("font");var width:=f.get_string_size(c.text,HORIZONTAL_ALIGNMENT_LEFT,-1,c.get_theme_font_size("font_size")).x
			if width+12.>c.size.x+.5:print("button width ",c.name," ",width," ",c.size.x);ok=false
		if c.get_theme_font_size("font_size")*get_viewport().get_final_transform().get_scale().x<12.5:print("tiny ",c.name);ok=false
	for i in page.keys.size():
		var k:Label=page.keys[i];var v:Label=page.values[i]
		if k.get_global_rect().end.x>v.get_global_rect().position.x+.5:ok=false
		if i+1<page.keys.size() and maxf(k.get_global_rect().end.y,v.get_global_rect().end.y)>page.keys[i+1].get_global_rect().position.y+.5:print("detail overlap ",k.text,"/",v.text);ok=false
	if maxf(page.keys[-1].get_global_rect().end.y,page.values[-1].get_global_rect().end.y)>page.back.get_global_rect().position.y+.5:print("footer overlap");ok=false
	return ok
