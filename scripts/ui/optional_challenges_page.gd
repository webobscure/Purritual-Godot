extends Control
## One optional pause page; no second pause owner or HUD clutter.
## Current run is always read-only; the three switches are next-run wishes.
signal closed
const Profile := preload("res://scripts/challenges/optional_challenge_profile.gd")
const BONE:=Color("f1e7d3")
const GOLD:=Color("eccb8e")
const MUTED:=Color("c4b5a8")
const GREEN:=Color("a9d8bd")
const RED:=Color("e9a29a")
var tracker:Node
var panel:=Panel.new()
var title:=Label.new()
var note:=Label.new()
var previous:=Label.new()
var status:=Label.new()
var back:=Button.new()
var rows:Array[Dictionary]=[]

func _ready() -> void:
	name="PersonalTrialsPage"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new();shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color("100d15ed");shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(shade)
	panel.name="PersonalTrialsPanel";panel.add_theme_stylebox_override("panel",_box(Color("211a20"),Color("947458"),2));add_child(panel)
	_label(title,"TrialsTitle",GOLD,true,panel)
	_label(note,"TrialsNote",BONE,false,panel)
	_label(previous,"TrialsPrevious",MUTED,false,panel)
	_label(status,"TrialsStatus",GOLD,false,panel)
	for id in Profile.IDS:
		var plate:=Panel.new();plate.name="Trial_"+id;plate.add_theme_stylebox_override("panel",_box(Color("29222b"),Color("695751"),1));panel.add_child(plate)
		var heading:=Label.new();var desc:=Label.new();var detail:=Label.new();var toggle:=Button.new()
		_label(heading,"Title",GOLD,true,plate);_label(desc,"Description",BONE,false,plate);_label(detail,"Progress",MUTED,false,plate)
		_button(toggle,"NextRun_"+id,plate);toggle.toggle_mode=true;toggle.toggled.connect(_toggle.bind(id))
		rows.append({"id":id,"plate":plate,"heading":heading,"desc":desc,"detail":detail,"toggle":toggle})
	_button(back,"TrialsBack",panel);back.pressed.connect(close)
	get_viewport().size_changed.connect(_layout);Accessibility.text_size_changed.connect(_layout)
	Language.changed.connect(func():
		if visible:_refresh())
	hide()

func open(source:Node) -> void:
	if visible or not is_instance_valid(source) or not source.prepare():return
	tracker=source
	if not tracker.changed.is_connected(_refresh):tracker.changed.connect(_refresh)
	show();add_to_group("open_personal_trials");_refresh();_first_focus()

func close() -> void:
	if not visible:return
	if is_instance_valid(tracker) and tracker.changed.is_connected(_refresh):tracker.changed.disconnect(_refresh)
	if has_meta(&"pad_accept_owner"):remove_meta(&"pad_accept_owner")
	hide();remove_from_group("open_personal_trials");tracker=null;closed.emit()

func _first_focus() -> void:
	for row in rows:
		if not row.toggle.disabled:row.toggle.grab_focus();return
	back.grab_focus()

func _toggle(on:bool,id:String) -> void:
	if visible and is_instance_valid(tracker):tracker.choose_next(id,on)
	_refresh()

func _state_text(state:String) -> String:
	match state:
		"active":return tr("Active")
		"completed":return tr("Completed")
		"failed":return tr("Failed")
		_:return tr("Not selected")

func _refresh() -> void:
	if not visible or not is_instance_valid(tracker):return
	var snap:Dictionary=tracker.snapshot()
	title.text=tr("Personal trials")
	note.text=tr("Optional goals only. Choices apply from the next run; no changes to your character or seed.")
	var last:Dictionary=snap.last
	if last.is_empty():previous.text=tr("No completed trial run yet.")
	else:
		var n:=0
		for state in last.results.values():
			if state=="completed":n+=1
		previous.text=tr("Last trial run: %s · %d/%d completed")%[tr("Victory" if last.outcome=="VICTORY" else "Defeat"),n,last.results.size()]
	status.text=tr("Read-only file · choices kept") if snap.read_only else (tr("Save failed · previous choice kept") if snap.error!=OK else tr("Choose goals for the next run"))
	back.text=tr("RETURN TO PAUSE")
	for row in rows:
		var id:String=row.id
		var state:String=snap.results.get(id,"")
		var current:=tr("This run: %s")%_state_text(state)
		if not state.is_empty():
			match id:
				Profile.NO_DASH:current+=" · "+tr("Dashes: %d")%snap.dashes
				Profile.NO_WOUNDS:current+=" · "+tr("Wounds: %d")%snap.wounds
				Profile.THREE_HANDS:current+=" · "+tr("Hand deliveries: %d/%d")%[mini(snap.hand_deliveries,Profile.HAND_TARGET),Profile.HAND_TARGET]
		if not last.is_empty() and last.results.has(id):current+=" · "+tr("Last: %s")%_state_text(last.results[id])
		row.heading.text=tr(Profile.TITLES[id]);row.desc.text=tr(Profile.DETAILS[id]);row.detail.text=current
		row.detail.add_theme_color_override("font_color",GREEN if state=="completed" else (RED if state=="failed" else MUTED))
		var on:bool=snap.next[id]
		row.toggle.set_pressed_no_signal(on)
		row.toggle.text=tr("Next run: ON" if on else "Next run: OFF")
		row.toggle.disabled=snap.read_only
	var order:Array[Button]=[]
	for row in rows:
		if not row.toggle.disabled:order.append(row.toggle)
	order.append(back)
	for i in order.size():
		var now:=order[i];var following:=order[(i+1)%order.size()].get_path();var preceding:=order[posmod(i-1,order.size())].get_path()
		now.focus_next=following;now.focus_previous=preceding;now.focus_neighbor_bottom=following;now.focus_neighbor_top=preceding
	_layout()

func _input(e:InputEvent) -> void:
	if not is_visible_in_tree():return
	if e is InputEventKey or e is InputEventMouseButton:GamepadControls.note_device(e)
	if e is InputEventKey:
		var code:Key=e.keycode if e.keycode!=0 else e.physical_keycode
		if code in [KEY_TAB,KEY_ENTER,KEY_KP_ENTER,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_SPACE]:return
		if e.pressed and not e.echo and (code==KEY_ESCAPE or e.is_action_pressed("pause")):close()
		get_viewport().set_input_as_handled()
	elif e is InputEventAction:
		if e.action in [&"ui_accept",&"ui_focus_next",&"ui_focus_prev",&"ui_up",&"ui_down",&"ui_left",&"ui_right"]:return
		if e.is_action_pressed("pause"):close()
		get_viewport().set_input_as_handled()

func _label(l:Label,label:String,ink:Color,serif:bool,host:Control) -> void:
	l.name=label;l.mouse_filter=Control.MOUSE_FILTER_IGNORE;l.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;l.add_theme_color_override("font_color",ink)
	if serif:l.add_theme_font_override("font",RitualCard.serif())
	host.add_child(l)
func _button(b:Button,label:String,host:Control) -> void:
	b.name=label;b.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED;b.focus_mode=Control.FOCUS_ALL
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_color_override("font_color",BONE);b.add_theme_color_override("font_hover_color",GOLD);b.add_theme_color_override("font_focus_color",GOLD)
	b.add_theme_stylebox_override("normal",_box(Color("262027"),Color("695751"),1))
	b.add_theme_stylebox_override("pressed",_box(Color("405044"),GREEN,2))
	b.add_theme_stylebox_override("hover",_box(Color("44303a"),GOLD,1))
	var focus:=_box(Color.TRANSPARENT,GOLD,2);focus.draw_center=false;b.add_theme_stylebox_override("focus",focus);host.add_child(b)
func _box(fill:Color,edge:Color,width:int) -> StyleBoxFlat:
	var st:=StyleBoxFlat.new();st.bg_color=fill;st.border_color=edge;st.set_border_width_all(width)
	st.content_margin_left=8;st.content_margin_right=8;st.set_corner_radius_all(7);return st
func _put(c:Control,x:float,y:float,w:float,h:float,k:float) -> void:
	c.position=Vector2(x,y)*k;c.size=Vector2(w,h)*k
func _font(c:Control,px:float,k:float) -> void:
	c.add_theme_font_size_override("font_size",maxi(1,roundi(px*k*(1.18 if Accessibility.large_text else 1.0))))
func _fit(b:Button,w:float) -> void:
	var ft:=b.get_theme_font("font");var fs:=b.get_theme_font_size("font_size")
	while fs>1 and ft.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>w:fs-=1
	b.add_theme_font_size_override("font_size",fs)
func _layout() -> void:
	_arrange();_arrange.call_deferred()
func _arrange() -> void:
	if not visible or not is_inside_tree() or not is_instance_valid(tracker):return
	var k:=1.0/maxf(get_viewport().get_final_transform().get_scale().x,.01)
	var screen:=get_viewport().get_visible_rect().size/k
	var w:=minf(1080.,screen.x-20.);var h:=minf(640.,screen.y-18.)
	var short:=h<530.;var compact:=w<840. or short
	var p:=15. if compact else 25.
	panel.position=(screen-Vector2(w,h))*k*.5;panel.size=Vector2(w,h)*k
	_font(title,28. if short else 36.,k);_font(note,14. if compact else 18.,k);_font(previous,13. if compact else 16.,k);_font(status,13. if compact else 16.,k)
	_put(title,p,8,w-2.*p,37. if short else 49.,k)
	_put(note,p,47. if short else 60.,w-2.*p,30. if short else 38.,k)
	_put(previous,p,77. if short else 100.,w*.51,25.,k)
	status.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_put(status,w*.53,77. if short else 100.,w*.47-p,25.,k)
	var top:=107. if short else 132.;var footer:=h-48.;var gap:=6. if short else 10.
	var rh:=(footer-top-2.*gap)/3.;var rw:=w-2.*p;var switch_w:=minf(200.,maxf(132.,rw*.24));var left:=rw-switch_w-28.
	for i in rows.size():
		var row:=rows[i]
		_put(row.plate,p,top+i*(rh+gap),rw,rh,k)
		_font(row.heading,18. if short else 24.,k);_font(row.desc,14. if compact else 18.,k);_font(row.detail,13. if compact else 16.,k);_font(row.toggle,14. if compact else 18.,k)
		var y:=7.
		_put(row.heading,12,y,left,1,k);var th:=ceilf(row.heading.get_minimum_size().y/k);_put(row.heading,12,y,left,th,k);y+=th+2.
		_put(row.desc,12,y,left,1,k);var dh:=ceilf(row.desc.get_minimum_size().y/k);_put(row.desc,12,y,left,dh,k);y+=dh+3.
		_put(row.detail,12,y,left,1,k);var sh:=ceilf(row.detail.get_minimum_size().y/k);_put(row.detail,12,y,left,sh,k)
		_fit(row.toggle,switch_w*k-19.);_put(row.toggle,rw-switch_w-10.,rh*.5-21.,switch_w,42.,k)
	_font(back,15. if short else 18.,k);_fit(back,220.*k-19.);_put(back,w-p-220.,footer+5.,220.,36.,k)
