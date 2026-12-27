extends PanelContainer
## Native local file picker; preview is informational until the explicit
## replacement action. No upload, Steam request, path text field or autosave.
signal closed
const Schema := preload("res://scripts/profile_transfer/bundle_schema.gd")
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
const PadMenu := preload("res://scripts/ui/pad_menu.gd")
var heading := Label.new()
var detail := Label.new()
var status := Label.new()
var export_button := Button.new()
var import_button := Button.new()
var back_button := Button.new()
var cancel_button := Button.new()
var confirm_button := Button.new()
var picker := FileDialog.new()
var actions := VBoxContainer.new()
var approval := VBoxContainer.new()
var mode := ""
var _review: Dictionary={}
var _closing:=false

func _ready() -> void:
	name="LocalProfilePage"
	var box:=StyleBoxFlat.new()
	box.bg_color=Color("211a20");box.border_color=Color("947458");box.set_border_width_all(2);box.set_corner_radius_all(10)
	box.content_margin_left=28;box.content_margin_right=28;box.content_margin_top=20;box.content_margin_bottom=20
	add_theme_stylebox_override("panel",box)
	custom_minimum_size.x=1160
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	add_child(column)
	_label(heading,"ProfileTitle",34,Color("eccb8e"),column)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_label(detail,"ProfileDetails",24,Color("f1e7d3"),column)
	_label(status,"ProfileStatus",21,Color("eccb8e"),column)
	column.add_child(actions);actions.add_theme_constant_override("separation",8)
	column.add_child(approval);approval.add_theme_constant_override("separation",8)
	_button(export_button,"ProfileExport","Export local profile…",actions,_choose.bind("export"))
	_button(import_button,"ProfileImport","Import local profile…",actions,_choose.bind("import"))
	_button(back_button,"ProfileBack","RETURN TO SETTINGS",actions,request_back)
	_button(cancel_button,"ProfileCancel","CANCEL",approval,_cancel)
	_button(confirm_button,"ProfileConfirm","Replace included files and close",approval,_confirm)
	picker.name="LocalProfileFile"
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog=DisplayServer.get_name()!="headless"
	picker.file_selected.connect(_selected)
	picker.canceled.connect(_picker_cancel)
	picker.close_requested.connect(_picker_cancel)
	add_child(picker)
	Language.changed.connect(_refresh)
	hide()

func _label(node:Label,id:String,font_size:int,tint:Color,parent:Control) -> void:
	node.name=id;node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size",font_size);node.add_theme_color_override("font_color",tint)
	parent.add_child(node)

func _button(node:Button,id:String,caption:String,parent:Control,callback:Callable) -> void:
	node.name=id;node.text=caption
	node.custom_minimum_size.y=52
	node.add_theme_font_size_override("font_size",24)
	node.pressed.connect(callback)
	parent.add_child(node)

func open() -> void:
	if visible:return
	_closing=false
	show();add_to_group("open_profile_transfer")
	_review={};ProfileTransfer.cancel_preview();_refresh();_boot_notice()
	Accessibility.fit_static_text(self)
	back_button.grab_focus()

func dismiss() -> void:
	if not visible:return
	if has_meta(&"pad_accept_owner"):remove_meta(&"pad_accept_owner")
	mode="";picker.hide();_review={};ProfileTransfer.cancel_preview()
	hide();remove_from_group("open_profile_transfer")

func request_back() -> void:
	if _closing:return
	if not mode.is_empty():_picker_cancel();return
	if not _review.is_empty():_cancel();return
	dismiss();closed.emit()

func picker_open() -> bool:return not mode.is_empty()

func _refresh() -> void:
	heading.text=tr("Local profile")
	actions.visible=_review.is_empty();approval.visible=not _review.is_empty()
	if _review.is_empty():
		detail.text=tr("Copy saved game settings and journal data to a local JSON file. No account or network is used. Importing replaces only the included saved files.")
		return
	var c:Dictionary=_review.counts
	var ids:PackedStringArray=_review.included
	var lines:=PackedStringArray()
	lines.append(tr("%d files included · %d changed · %d omitted (kept)")%[ids.size(),_review.changed.size(),Schema.IDS.size()-ids.size()])
	lines.append(tr("Settings: %d / 4 · Archive files: %d / 3")%[c.settings,c.archive])
	var setting_names:=PackedStringArray()
	for id in Schema.SETTINGS_IDS:
		if id in ids:setting_names.append(tr(Schema.FILES[id].name))
	if not setting_names.is_empty() and setting_names.size()<Schema.SETTINGS_IDS.size():lines.append(" · ".join(setting_names))
	if "archive" in ids:lines.append(tr("Stored archive marks: %d")%c.archive_stamps)
	if "reading" in ids or "regions" in ids:
		var tags:=PackedStringArray()
		if "reading" in ids:tags.append(tr("Read folios: %d")%c.archive_read)
		if "regions" in ids:tags.append(tr("Visited districts: %d")%c.districts)
		lines.append(" · ".join(tags))
	lines.append(tr("Run history: %d results")%c.history if "history" in ids else tr("Run history: kept"))
	lines.append(tr("Trials / cover: %d / 2 · Offline receipts: %d / 2")%[c.extra,c.offline])
	lines.append(tr("Included files will be replaced; omitted files stay unchanged. Previous saved copies are kept for recovery. The current run ends. The game closes and applies the import next launch."))
	detail.text="\n".join(lines)
	confirm_button.disabled=_review.changed.is_empty()

func _boot_notice() -> void:
	match ProfileTransfer.startup_status.get("status",&"none"):
		&"imported":status.text=tr("Imported local profile loaded.")
		&"rolled_back":status.text=tr("Import rolled back; previous profile kept.")
		&"not_applied":status.text=tr("Import was not applied; saved files were kept.")
		&"blocked":status.text=tr("Recovery paused; unsafe files were not overwritten.")
		_:status.text=""
	status.visible=not status.text.is_empty()

func _choose(action:String) -> void:
	if not visible or not mode.is_empty() or not _review.is_empty():return
	mode=action;status.hide()
	picker.clear_filters()
	picker.add_filter("*.json",tr("Local profile JSON"))
	picker.file_mode=FileDialog.FILE_MODE_SAVE_FILE if mode=="export" else FileDialog.FILE_MODE_OPEN_FILE
	picker.title=tr("Export local profile") if mode=="export" else tr("Import local profile")
	var documents:=OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if DirAccess.dir_exists_absolute(documents):picker.current_dir=documents
	picker.current_file="Purritual-profile.json" if mode=="export" else ""
	picker.popup_centered_ratio(0.82)

func _picker_cancel() -> void:
	if mode.is_empty():return
	var previous:=mode
	mode="";picker.hide()
	(export_button if previous=="export" else import_button).grab_focus()

func _selected(path:String) -> void:
	if not visible or mode.is_empty():return
	var action:=mode;mode="";picker.hide()
	var result:Dictionary=ProfileTransfer.export_to(path) if action=="export" else ProfileTransfer.preview_from(path)
	if result.error!=OK:
		_error(result)
		(export_button if action=="export" else import_button).grab_focus()
		return
	if action=="export":
		status.text=tr("Exported %d saved files to the selected local file.")%result.count
		status.show();export_button.grab_focus();return
	_review=result;status.hide();_refresh()
	if _review.changed.is_empty():
		status.text=tr("Included files already match; nothing needs replacing.");status.show()
	cancel_button.grab_focus()

func _error(result:Dictionary) -> void:
	var state:StringName=result.get("state",&"")
	var id:String=result.get("id","")
	var component:=tr(Schema.FILES[id].name) if Schema.FILES.has(id) else ""
	if state==SafeFile.MISSING:status.text=tr("No saved profile files to export, or the selected file is missing.")
	elif state==SafeFile.FUTURE:status.text=tr("Newer profile format; no files were changed.")
	elif result.error in [ERR_UNAVAILABLE,ERR_ALREADY_IN_USE,ERR_BUSY] or state==SafeFile.BLOCKED:
		status.text=tr("A saved or recovery file cannot be safely used. Restore or reload it before retrying. No files were replaced.")
	else:status.text=tr("The selected profile is invalid or could not be saved. No files were replaced.")
	if not component.is_empty():status.text+="\n"+component
	status.show()

func _cancel() -> void:
	if _closing:return
	_review={};ProfileTransfer.cancel_preview();status.hide();_refresh();import_button.grab_focus()

func _confirm() -> void:
	if _closing or not visible or _review.is_empty() or confirm_button.disabled:return
	var result:=ProfileTransfer.stage_import()
	if result!=OK:
		_review={};_refresh();_error({"error":result});import_button.grab_focus();return
	# Explicitly approved; game data is still untouched until next boot.
	_closing=true;confirm_button.disabled=true;cancel_button.disabled=true
	var tree:=get_tree()
	AudioManager.stop_all()
	tree.create_timer(0.10,true,false,true).timeout.connect(func()->void:tree.quit())
