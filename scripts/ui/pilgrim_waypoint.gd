extends HBoxContainer
## One optional pencil flag in this run's map, not a save, quest or world marker.
## The page receives only discoveries; browsing never sets a destination.
var marked_id: StringName = &""
var marker_position := Vector3.ZERO
var _selected: StringName = &""
var _state: Node
var _page: Control
var _choice: Button
var _commit: Button

func bind(state: Node, page: Control) -> void:
	_state = state
	_page = page
	name = "PilgrimWaypoint"
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 10)
	_choice = _control("JourneyChoice")
	_commit = _control("JourneyMark")
	_choice.pressed.connect(_cycle)
	_commit.pressed.connect(_commit_choice)
	_state.connect(&"discovery_changed", _refresh)
	_page.connect(&"page_opened", _on_opened)
	Language.changed.connect(_refresh)
	Accessibility.text_size_changed.connect(_refresh)
	RunState.run_started.connect(clear_mark)
	_refresh()

func _control(node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 20)
	b.custom_minimum_size = Vector2(0, 40)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_child(b)
	return b

func _on_opened() -> void:
	if marked_id != &"":
		_selected = marked_id
	_refresh()

func _cycle() -> void:
	var ids: Array = _state.discovered_junctions().keys()
	if ids.size() <= 1: return
	_selected = ids[(ids.find(_selected) + 1) % ids.size()]
	_refresh()

func _commit_choice() -> void:
	if _selected == &"": return
	if _selected == marked_id:
		clear_mark()
	else:
		set_mark(_selected)

## Reject an unseen/stale ID without changing the existing flag.
func set_mark(id: StringName) -> bool:
	var visited: Dictionary = _state.discovered_junctions()
	if id == &"" or not visited.has(id): return false
	marked_id = id
	marker_position = visited[id]
	_selected = id
	_refresh()
	return true

func clear_mark() -> void:
	marked_id = &""
	marker_position = Vector3.ZERO
	_refresh()

func _refresh() -> void:
	if not is_instance_valid(_state) or not is_instance_valid(_page) or not is_instance_valid(_choice): return
	var visited: Dictionary = _state.discovered_junctions()
	var ids := visited.keys()
	if not visited.has(marked_id):
		marked_id = &""
		marker_position = Vector3.ZERO
	if not visited.has(_selected):
		_selected = &"" if ids.is_empty() else ids[0]
	_page.set_waypoint(marked_id)
	_page.set_waypoint_hint(tr("Empty hands: follow the flag. Carrying a cat: follow the altar.") if marked_id != &"" else "")
	visible = not ids.is_empty()
	if not visible: return
	var label: String = _state.junction_label(_selected)
	_choice.text = label if ids.size() == 1 else "%s  %d/%d  ›" % [label, ids.find(_selected) + 1, ids.size()]
	_choice.tooltip_text = tr("Choose a visited crossroads")
	_choice.disabled = ids.size() <= 1
	_choice.focus_mode = Control.FOCUS_NONE if _choice.disabled else Control.FOCUS_ALL
	# Native keyboard focus needs explicit vertical neighbours: the nearest
	# control above the centred Fold Map button can be the disabled lone choice.
	var back := _page.find_child("MapBack", true, false) as Button
	if back:
		var first := _commit if _choice.disabled else _choice
		back.focus_neighbor_top = back.get_path_to(first)
		back.focus_neighbor_bottom = back.get_path_to(first)
		for button: Button in [_choice, _commit]:
			button.focus_neighbor_top = button.get_path_to(back)
			button.focus_neighbor_bottom = button.get_path_to(back)
		if not _choice.disabled:
			_choice.focus_neighbor_right = _choice.get_path_to(_commit)
			_commit.focus_neighbor_left = _commit.get_path_to(_choice)
	_commit.text = tr("Place flag") if marked_id == &"" else (tr("Remove flag") if _selected == marked_id else tr("Move flag"))
	_commit.tooltip_text = tr("Empty hands: follow the flag. Carrying a cat: follow the altar.")
	Accessibility.fit_static_text(self)
