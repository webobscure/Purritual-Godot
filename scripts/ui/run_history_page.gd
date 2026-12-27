extends Control
## A read-only folio of completed runs. It is an insert within the existing
## PauseMenu pause reason, never another pause owner or a replay/write action.
signal closed
const Profile := preload("res://scripts/history/run_history_profile.gd")
const Text := preload("res://scripts/ui/run_recap_text.gd")
const PER_PAGE := 5
const CAPTIONS := ["Active time","Last seal district","Cats offered","Delivered by hand","Boss encountered","Last hit"]
const BONE := Color("f1e7d3")
const GOLD := Color("eccb8e")
const MUTED := Color("c4b5a8")
var profile: Profile
var _shown: Array[Dictionary] = []
var page := 0
var selected := 0
var panel := Panel.new()
var mast := Label.new()
var subtitle := Label.new()
var status := Label.new()
var index_cap := Label.new()
var rows: Array[Button] = []
var previous := Button.new()
var next := Button.new()
var page_count := Label.new()
var title := Label.new()
var seed := Label.new()
var keys: Array[Label] = []
var values: Array[Label] = []
var empty := Label.new()
var rule := ColorRect.new()
var back := Button.new()

func _ready() -> void:
	name="RunHistoryPage"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new();shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color("100d15ed");shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(shade)
	panel.name="HistoryPanel";panel.add_theme_stylebox_override("panel",_box(Color("211a20"),Color("947458"),2));add_child(panel)
	_label(mast,"RunHistoryTitle",GOLD,true)
	_label(subtitle,"RunHistorySubtitle",MUTED)
	_label(status,"RunHistoryStatus",GOLD);status.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_label(index_cap,"RunHistoryIndex",GOLD)
	_label(title,"SelectedOutcome",BONE,true);_label(seed,"SelectedSeed",MUTED)
	for i in CAPTIONS.size():
		var k:=Label.new();var v:=Label.new();_label(k,"Key%d"%i,MUTED);_label(v,"Value%d"%i,BONE)
		keys.append(k);values.append(v)
	_label(empty,"EmptyHistory",BONE,true)
	rule.color=Color("6a554c");rule.mouse_filter=Control.MOUSE_FILTER_IGNORE;panel.add_child(rule)
	for i in PER_PAGE:
		var row:=Button.new();_button(row,"RunRow%d"%i);row.alignment=HORIZONTAL_ALIGNMENT_LEFT
		row.pressed.connect(_pick.bind(i));rows.append(row)
	_button(previous,"HistoryPrevious");previous.pressed.connect(_page_by.bind(-1))
	_button(next,"HistoryNext");next.pressed.connect(_page_by.bind(1))
	_label(page_count,"HistoryPageCount",MUTED);page_count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_button(back,"RunHistoryBack");back.pressed.connect(close)
	get_viewport().size_changed.connect(_layout)
	Accessibility.text_size_changed.connect(_layout)
	Language.changed.connect(func() -> void:
		if visible and profile!=null:_refresh())
	hide()

func open(source: Profile) -> void:
	if visible:return
	profile=source;_shown=profile.rows();page=0;selected=0
	show();add_to_group("open_run_history");_refresh()
	if not _shown.is_empty():rows[0].grab_focus()
	else:back.grab_focus()

func close() -> void:
	if not visible:return
	if has_meta(&"pad_accept_owner"):remove_meta(&"pad_accept_owner")
	hide();remove_from_group("open_run_history");closed.emit()

func displayed_records() -> Array[Dictionary]:return _shown.duplicate(true)
func selected_record() -> Dictionary:
	return _shown[selected].duplicate(true) if selected>=0 and selected<_shown.size() else {}
func _pages() -> int:return maxi(1,ceili(float(_shown.size())/PER_PAGE))

func _page_by(offset: int) -> void:
	var target:=clampi(page+offset,0,_pages()-1)
	if page==target:return
	page=target;selected=page*PER_PAGE;_refresh();rows[0].grab_focus()

func _pick(index: int) -> void:
	var n:=page*PER_PAGE+index
	if n>=0 and n<_shown.size():selected=n;_refresh()

func _refresh() -> void:
	mast.text=tr("Run history")
	subtitle.text=tr("Completed ordinary runs · newest first")
	status.text=tr("%d / %d completed runs")%[_shown.size(),Profile.LIMIT]
	if profile.read_only:status.text=tr("Read-only history · original file kept")
	elif profile.last_error!=OK:status.text=tr("History is available in memory only.")
	index_cap.text=tr("RECENT RUNS")
	previous.text=tr("Previous");next.text=tr("Next");back.text=tr("RETURN TO PAUSE")
	previous.disabled=page<=0;next.disabled=page>=_pages()-1
	page_count.text="%d / %d"%[page+1,_pages()]
	for i in PER_PAGE:
		var n:=page*PER_PAGE+i;var row:=rows[i]
		row.visible=n<_shown.size()
		if not row.visible:row.text="";continue
		var item:=_shown[n];var won:bool=item.outcome=="VICTORY"
		row.text="%s #%d · %s · %s"%["›" if n==selected else " ",item.ordinal,tr("Victory" if won else "Defeat"),Text.elapsed(item.elapsed_ms)]
		_highlight(row,n==selected)
	var entry:=selected_record();var found:=not entry.is_empty()
	title.visible=found;seed.visible=found;empty.visible=not found
	for i in keys.size():keys[i].visible=found;values[i].visible=found;keys[i].text="";values[i].text=""
	title.text="";seed.text=""
	if found:
		title.text=tr("Ritual fulfilled" if entry.outcome=="VICTORY" else "Ritual broken")
		seed.text=tr("Run #%d · Seed %s")%[entry.ordinal,entry.run_seed]
		var result_values: Array[String] = [Text.elapsed(entry.elapsed_ms),Text.district_name(StringName(entry.district_id),"Unknown district"),str(entry.offerings),str(entry.manual_deliveries),Text.boss_name(StringName(entry.boss_id),"Not summoned" if entry.boss_id.is_empty() else "Unknown boss"),Text.wound_text(StringName(entry.last_attacker),StringName(entry.last_wound))]
		for i in CAPTIONS.size():keys[i].text=tr(CAPTIONS[i]);values[i].text=result_values[i]
	empty.text=tr("No readable run history yet." if profile.read_only else "Your completed runs will appear here. Abandoned and trial runs are not saved.")
	var order:Array[Button]=[]
	for row in rows:
		if row.visible:order.append(row)
	if not previous.disabled:order.append(previous)
	if not next.disabled:order.append(next)
	order.append(back)
	for i in order.size():
		var button:=order[i];var following:=order[(i+1)%order.size()].get_path();var preceding:=order[posmod(i-1,order.size())].get_path()
		button.focus_next=following;button.focus_previous=preceding
		button.focus_neighbor_bottom=following;button.focus_neighbor_top=preceding
	_layout()

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():return
	if e is InputEventKey or e is InputEventMouseButton:GamepadControls.note_device(e)
	if e is InputEventKey:
		var code: Key=e.keycode if e.keycode!=0 else e.physical_keycode
		if code in [KEY_TAB,KEY_ENTER,KEY_KP_ENTER,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:return
		if e.pressed and not e.echo:
			if code==KEY_ESCAPE or e.is_action_pressed("pause"):close()
			elif code==KEY_PAGEUP:_page_by(-1)
			elif code==KEY_PAGEDOWN:_page_by(1)
		get_viewport().set_input_as_handled()
	elif e is InputEventAction:
		if e.action in [&"ui_accept",&"ui_focus_next",&"ui_focus_prev",&"ui_up",&"ui_down",&"ui_left",&"ui_right"]:return
		if e.is_action_pressed("pause"):close()
		get_viewport().set_input_as_handled()

func _label(l: Label,label: String,ink: Color,serif:=false) -> void:
	l.name=label;l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color",ink)
	if serif:l.add_theme_font_override("font",RitualCard.serif())
	panel.add_child(l)

func _button(b: Button,label: String) -> void:
	b.name=label;b.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND;b.focus_mode=Control.FOCUS_ALL
	b.add_theme_color_override("font_color",BONE);b.add_theme_color_override("font_hover_color",GOLD);b.add_theme_color_override("font_focus_color",GOLD)
	for st in ["hover","pressed"]:b.add_theme_stylebox_override(st,_box(Color("44303a"),GOLD,1))
	var focus:=_box(Color.TRANSPARENT,GOLD,2);focus.draw_center=false;b.add_theme_stylebox_override("focus",focus)
	_highlight(b,false);panel.add_child(b)

func _box(fill: Color,edge: Color,width: int) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new();style.bg_color=fill;style.border_color=edge;style.set_border_width_all(width)
	style.content_margin_left=8;style.content_margin_right=8;return style

func _highlight(b: Button,on: bool) -> void:
	b.add_theme_stylebox_override("normal",_box(Color("44303a") if on else Color("262027"),GOLD if on else Color("695751"),2 if on else 1))

func _put(c: Control,x: float,y: float,w: float,h: float,k: float) -> void:
	c.position=Vector2(x,y)*k;c.size=Vector2(w,h)*k

func _layout() -> void:
	_arrange();_arrange.call_deferred()

func _font(c: Control,px: float,k: float) -> void:
	c.add_theme_font_size_override("font_size",maxi(1,roundi(px*k*(1.18 if Accessibility.large_text else 1.0))))

func _fit_button(b: Button,available: float) -> void:
	var font:=b.get_theme_font("font");var fs:=b.get_theme_font_size("font_size")
	while fs>1 and font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>available:fs-=1
	b.add_theme_font_size_override("font_size",fs)

func _arrange() -> void:
	if not visible or not is_inside_tree() or profile==null:return
	var k:=1.0/maxf(get_viewport().get_final_transform().get_scale().x,.01)
	var screen:=get_viewport().get_visible_rect().size/k
	var w:=minf(1080.,screen.x-20.);var h:=minf(630.,screen.y-18.)
	var short:=h<530.;var compact:=w<840. or short
	var p:=18. if compact else 30.
	panel.position=(screen-Vector2(w,h))*k*.5;panel.size=Vector2(w,h)*k
	var left:=floorf((w-2.*p)*.34);var xright:=left+p+27.;var rw:=w-xright-p
	var middle:=86. if short else 114.;var footer:=h-55.
	_font(mast,29. if short else 37.,k);_font(subtitle,14. if compact else 17.,k);_font(status,13. if compact else 15.,k)
	_font(index_cap,13. if compact else 16.,k);_font(title,24. if short else 32.,k);_font(seed,14. if compact else 17.,k)
	_font(empty,18. if compact else 23.,k);_font(page_count,13. if compact else 15.,k)
	for b in rows+[previous,next,back]:_font(b,14. if compact else 17.,k)
	for key in keys:_font(key,14. if compact else 17.,k)
	for value in values:_font(value,15. if compact else 18.,k)
	_put(mast,p,9,w-2.*p,40,k)
	_put(subtitle,p,50,w*.52,32,k)
	_put(status,w*.53,49,w*.47-p,32,k)
	_put(index_cap,p,middle,left,28.,k)
	var row_start:=middle+34.;var row_gap:=6.;var row_h:=minf(55.,(footer-row_start-14.-row_gap*4.)/PER_PAGE)
	for i in rows.size():
		_fit_button(rows[i],left*k-18.)
		_put(rows[i],p,row_start+i*(row_h+row_gap),left,row_h,k)
	_put(rule,xright-13.,middle,1.,footer-middle-7.,k)
	# Use actual shaped title/seed heights on the shortest windows, not
	# fixed spare lines. The long localized wound/seed still keeps its
	# readable font and its own line; the footer never steals that space.
	_put(title,xright,middle,rw,1.,k)
	var title_h:=maxf(32.,ceilf(title.get_minimum_size().y/k)) if short else 39.
	_put(title,xright,middle,rw,title_h,k)
	var seed_y:=middle+title_h+3.
	_put(seed,xright,seed_y,rw,1.,k)
	var seed_h:=maxf(22.,ceilf(seed.get_minimum_size().y/k)) if short else 35.
	_put(seed,xright,seed_y,rw,seed_h,k)
	var y:=seed_y+seed_h+4.;var key_width:=floorf(rw*.42);var value_width:=rw-key_width-8.
	for i in keys.size():
		_put(keys[i],xright,y,key_width,1.,k);_put(values[i],xright+key_width+8.,y,value_width,1.,k)
		var row_height:=maxf(21.,ceilf(maxf(keys[i].get_minimum_size().y,values[i].get_minimum_size().y)/k))
		_put(keys[i],xright,y,key_width,row_height,k);_put(values[i],xright+key_width+8.,y,value_width,row_height,k)
		y+=row_height+(2. if short else 7.)
	_put(empty,xright,middle+40.,rw,footer-middle-55.,k)
	var turn_width:=(left-46.)*.5
	_fit_button(previous,turn_width*k-18.);_fit_button(next,turn_width*k-18.)
	_put(previous,p,footer+2.,turn_width,43.,k);_put(page_count,p+turn_width,footer+12.,46.,26.,k)
	_put(next,p+turn_width+46.,footer+2.,turn_width,43.,k)
	var back_width:=210. if Accessibility.large_text else 185.
	_fit_button(back,back_width*k-18.);_put(back,w-p-back_width,footer+2.,back_width,43.,k)
