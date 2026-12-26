extends RefCounted
## Only the visible, topmost menu calls this router. Actual buttons keep Godot's
## native accept/press/release and ButtonGroup behaviour; never invoke callbacks by hand.
enum Command { NONE, LEFT, RIGHT, UP, DOWN, ACCEPT, BACK }

static func is_pad(e: InputEvent) -> bool:
	return e is InputEventJoypadButton or e is InputEventJoypadMotion

static func command(e: InputEvent) -> Command:
	GamepadControls.note_device(e) # a consumed popup event doesn't reach the autoload's _input
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_A: return Command.ACCEPT
			JOY_BUTTON_B, JOY_BUTTON_START: return Command.BACK
			JOY_BUTTON_DPAD_LEFT: return Command.LEFT
			JOY_BUTTON_DPAD_RIGHT: return Command.RIGHT
			JOY_BUTTON_DPAD_UP: return Command.UP
			JOY_BUTTON_DPAD_DOWN: return Command.DOWN
	elif e is InputEventJoypadMotion:
		var sign_d := GamepadControls.menu_axis_edge(e)
		if sign_d == 0: return Command.NONE
		if e.axis == JOY_AXIS_LEFT_X: return Command.LEFT if sign_d < 0 else Command.RIGHT
		return Command.UP if sign_d < 0 else Command.DOWN
	return Command.NONE

## Focus only enabled buttons on this page, not another panel behind it.
## Compare actual rects rather than fragile node paths: hidden pages, fewer
## folios, alternate locales and new settings all retain a usable focus order.
static func route(e: InputEvent, page: Control, back: Callable) -> void:
	var vp := page.get_viewport()
	var cmd := command(e)
	if cmd in [Command.BACK, Command.LEFT, Command.RIGHT, Command.UP, Command.DOWN] and page.has_meta(&"pad_accept_owner"):
		page.remove_meta(&"pad_accept_owner")
	if cmd == Command.BACK:
		vp.set_input_as_handled()
		if back.is_valid(): back.call()
		return
	var current := vp.gui_get_focus_owner()
	if e is InputEventJoypadButton and e.button_index == JOY_BUTTON_A:
		# A physical button is not a GUI action on every platform. Route a
		# complete native ui_accept gesture only after release on the exact
		# same focused control. Moving focus or closing the page while held
		# can neither commit the old button nor leave it visually depressed.
		vp.set_input_as_handled()
		if e.pressed:
			if not _eligible(current, page):
				current = _first(page)
				if current != null: current.grab_focus()
			if current != null: page.set_meta(&"pad_accept_owner", [e.device, current.get_instance_id()])
		elif page.has_meta(&"pad_accept_owner"):
			var owner: Array = page.get_meta(&"pad_accept_owner")
			if owner[0] != e.device: return # a release on another pad is not this gesture
			page.remove_meta(&"pad_accept_owner")
			if _eligible(current, page) and current.get_instance_id() == owner[1]:
				for down: bool in [true, false]:
					if not is_instance_valid(current) or not current.is_inside_tree() or not current.has_focus(): break
					var accept := InputEventAction.new()
					accept.action = &"ui_accept"
					accept.pressed = down
					accept.strength = 1.0 if down else 0.0
					vp.push_input(accept, true)
				vp.set_input_as_handled()
	elif cmd in [Command.LEFT, Command.RIGHT, Command.UP, Command.DOWN]:
		move(page, current, cmd)
	vp.set_input_as_handled() # RB/LB/X/Y, right stick, releases, etc. never reach play.

static func _eligible(node: Control, page: Control) -> bool:
	return node is BaseButton and page.is_ancestor_of(node) and node.is_visible_in_tree() and not node.disabled and node.focus_mode == Control.FOCUS_ALL

static func _first(page: Control) -> Control:
	for node in page.find_children("*", "BaseButton", true, false):
		if _eligible(node, page): return node
	return null

static func move(page: Control, current: Control, dir: Command) -> void:
	if not _eligible(current, page):
		var first := _first(page)
		if first != null: first.grab_focus()
		return
	var horizontal := dir == Command.LEFT or dir == Command.RIGHT
	var sign_d := -1.0 if dir == Command.LEFT or dir == Command.UP else 1.0
	var origin := current.get_global_rect()
	var best: BaseButton
	var best_dist := Vector2(INF, INF)
	var wrap: BaseButton
	var wrap_dist := Vector2(INF, INF)
	for node: BaseButton in page.find_children("*", "BaseButton", true, false):
		if node == current or not _eligible(node, page): continue
		var other := node.get_global_rect()
		var delta := other.get_center() - origin.get_center()
		# In a horizontal strip do not jump diagonally through unrelated controls.
		var same_row := minf(other.end.y, origin.end.y) - maxf(other.position.y, origin.position.y) > 2.0
		if horizontal != same_row: continue
		var travel := (delta.x if horizontal else delta.y) * sign_d
		var side := absf(delta.y if horizontal else delta.x)
		if travel > 1.0:
			var dist := Vector2(travel, side)
			if dist < best_dist:
				best_dist = dist
				best = node
		elif travel < -1.0:
			var dist := Vector2(travel, side)
			if dist < wrap_dist:
				wrap_dist = dist
				wrap = node
	var dst := best if best != null else wrap
	if dst != null: dst.grab_focus()
