class_name SpectralLeashHud
extends PanelContainer
const Hints := preload("res://scripts/ui/input_hints.gd")
## Contextual secondary tool. Actual charges/recharge/cooldown come exclusively
## from the controller; there is no HUD timer. Only temporary target/refusal
## advice creates a third line, and the Q key remains visible when locked.
var controller: SpectralLeash
var label: Label
var progress: ProgressBar
var detail_label: Label
var _refresh_left := 0.0
var _k := -1.0
var _rows: VBoxContainer
var _last_fit := Vector3(-1, -1, -1)

func _ready() -> void:
	name = "SpectralLeashHUD"
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows)
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HudStyle.label(label, SpectralLeashView.CORE, 17)
	_rows.add_child(label)
	progress = ProgressBar.new()
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.show_percentage = false
	progress.max_value = 1.0
	progress.step = 0.0
	var styles := HudStyle.bar_styles(Color(0.33, 0.41, 0.62), SpectralLeashView.CORE)
	progress.add_theme_stylebox_override("background", styles[0])
	progress.add_theme_stylebox_override("fill", styles[1])
	_rows.add_child(progress)
	detail_label = Label.new()
	detail_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyle.label(detail_label, HudStyle.BONE_DIM, 17)
	detail_label.hide()
	_rows.add_child(detail_label)
	fit_corner(1.0, 18.0)
	visible = false
	Pause.changed.connect(func(on: bool) -> void:
		if on: visible = false)

## HUD owns only the secondary dock position. Keep the width stable as Q's
## short cooldown / target message changes, and size to real content height.
func fit_corner(k: float, bottom: float) -> void:
	if label == null: return
	if not is_equal_approx(k, _k):
		_k = k
		add_theme_stylebox_override("panel", HudStyle.Plate.new(Vector4(9, 5, 9, 6) * k, 6.0 * k, false))
		_rows.add_theme_constant_override("separation", int(3 * k))
		label.add_theme_font_size_override("font_size", int(17 * k))
		detail_label.add_theme_font_size_override("font_size", int(17 * k))
		progress.custom_minimum_size = Vector2(0, 5 * k)
		custom_minimum_size = Vector2(268 * k, 0)
	var minimum := get_combined_minimum_size()
	var fit := Vector3(minimum.x, minimum.y, bottom)
	if _last_fit.is_equal_approx(fit): return
	_last_fit = fit
	offset_right = -18.0
	offset_left = -18.0 - minimum.x
	offset_bottom = -bottom
	offset_top = -bottom - minimum.y

func _process(delta: float) -> void:
	if not is_instance_valid(controller):
		visible = false
		return
	var s := controller.state
	var unlocked := s.unlocked and controller._phase == "HUNT" and not get_tree().paused
	if not unlocked:
		visible = false
		return
	var just_shown := not visible
	visible = true
	_refresh_left -= delta
	if _refresh_left > 0.0 and not just_shown: return
	_refresh_left = 0.1
	var c := controller.target if controller.target != null else controller.selected
	var detail := controller.refusal
	if detail == "" and c != null and is_instance_valid(c):
		detail = controller.target_reason(c)
		if detail == "": detail = tr("Target: -%d") % s.config.cost(c.definition.id)
	if not controller.flights.is_empty(): detail = "Spectral delivery"
	var cooldown_text := tr(" · CD %.1fs") % maxf(s.cooldown, 0.1) if s.cooldown > 0.0 else ""
	label.text = Hints.text("HOLD {leash}  LEASH   %d/%d\nManual %d/%d%s") % [s.charges, s.config.maximum_charges, s.recharge_progress, s.config.recharge_requirement, cooldown_text]
	if detail.begins_with("Need ") and (detail.ends_with(" charge") or detail.ends_with(" charges")):
		var count := detail.get_slice(" ", 1)
		if count.is_valid_int(): detail = tr("Required charges: %d") % int(count)
	detail_label.text = detail
	detail_label.visible = not detail.is_empty()
	if controller.target != null:
		progress.value = 1.0 - controller.windup_left / maxf(controller.windup_total, 0.001)
	elif s.cooldown > 0.0:
		progress.value = 1.0 - s.cooldown / maxf(s.config.cooldown_seconds, 0.001)
	else:
		progress.value = float(s.recharge_progress) / maxi(1, s.config.recharge_requirement)
