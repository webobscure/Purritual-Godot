class_name SpectralLeashHud
extends PanelContainer
## A small ritual tool readout under XP. UI never spends or advances game time.
var controller: SpectralLeash
var label: Label
var progress: ProgressBar
var _refresh_left := 0.0

func _ready() -> void:
	name = "SpectralLeashHUD"
	position = Vector2(24, 106)
	custom_minimum_size = Vector2(220, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.025, 0.07, 0.85)
	style.border_color = SpectralLeashView.COLOUR * 0.6
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	add_theme_stylebox_override("panel", style)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", SpectralLeashView.CORE)
	rows.add_child(label)
	progress = ProgressBar.new()
	progress.custom_minimum_size = Vector2(200, 5)
	progress.show_percentage = false
	progress.max_value = 1.0
	rows.add_child(progress)
	visible = false
	Pause.changed.connect(func(on: bool) -> void:
		if on: visible = false)

func _process(delta: float) -> void:
	if controller == null or not is_instance_valid(controller):
		visible = false
		return
	var s := controller.state
	# The project stretches a 1600px canvas. Keep this compact tool readable in an 800px
	# window too, without changing the existing HUD or gameplay viewport/spawn rules.
	var pixel_scale := float(get_window().size.x) / maxf(1.0, get_viewport().get_visible_rect().size.x)
	scale = Vector2.ONE * maxf(1.0, 1.0 / pixel_scale)
	visible = s.unlocked and controller._phase == "HUNT" and not get_tree().paused
	if not visible: return
	_refresh_left -= delta
	if _refresh_left > 0.0: return
	_refresh_left = 0.1
	var c := controller.target if controller.target != null else controller.selected
	var detail := controller.refusal
	if detail == "" and c != null and is_instance_valid(c):
		detail = controller.target_reason(c)
		if detail == "": detail = "Target: -%d" % s.config.cost(c.definition.id)
	if not controller.flights.is_empty(): detail = "Spectral delivery"
	var cooldown_text := " · CD %.1fs" % s.cooldown if s.cooldown > 0.0 else ""
	label.text = "∞  Q  SPECTRAL LEASH  %d/%d\nManual %d/%d%s\n%s" % [s.charges, s.config.maximum_charges, s.recharge_progress, s.config.recharge_requirement, cooldown_text, detail if detail != "" else "Hold Q to bind a tired cat"]
	if controller.target != null:
		progress.value = 1.0 - controller.windup_left / maxf(controller.windup_total, 0.001)
	elif s.cooldown > 0.0:
		progress.value = 1.0 - s.cooldown / maxf(s.config.cooldown_seconds, 0.001)
	else:
		progress.value = float(s.recharge_progress) / maxi(1, s.config.recharge_requirement)
