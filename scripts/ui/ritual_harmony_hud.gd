class_name RitualHarmonyHud
extends Control
## A small row next to energy, separate from the four blessing sockets. UI reads only.
var controller: RitualHarmonyController
var _unit := 1.0
const SHORT := {CatRegistry.NORMAL: "N", CatRegistry.FAT: "FAT", CatRegistry.BLACK: "B",
	CatRegistry.GHOST: "GH", CatRegistry.GOLDEN: "AU"}

func _ready() -> void:
	name = "RitualHarmonyHUD"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	visible = false
	Pause.changed.connect(func(on: bool) -> void:
		if on: visible = false)

func _process(_delta: float) -> void:
	if not is_instance_valid(controller):
		visible = false
		return
	visible = controller.state.unlocked and not controller.state.closed and controller._phase == "HUNT" and not get_tree().paused
	if not visible: return
	var pixel_scale := float(get_window().size.x) / maxf(1.0, get_viewport().get_visible_rect().size.x)
	_unit = maxf(1.0, 1.0 / pixel_scale)
	custom_minimum_size = Vector2(220, 40) * _unit
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(controller): return
	var s := controller.state.snapshot()
	var u := _unit
	var font := ThemeDB.fallback_font
	var bone := SpectralDecoy.BONE
	draw_style_box(_stone(), Rect2(Vector2.ZERO, size))
	var history: Array = s["window"]
	for i in Balance.HARMONY_WINDOW:
		var rect := Rect2(Vector2(7 + i * 22, 5) * u, Vector2(20, 18) * u)
		draw_rect(rect, Color(0.12, 0.10, 0.085))
		draw_rect(rect, SpectralDecoy.BRONZE, false, u)
		if i >= history.size(): continue
		var o: Dictionary = history[i]
		var text: String = SHORT.get(o["species"], "?")
		draw_string(font, rect.position + Vector2(2, 13) * u, text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(10 * u), bone)
		# Solid dot = hands; spectral arc = Leash. The legend also spells this out.
		var at := rect.position + Vector2(16, 14) * u
		if o["manual"]: draw_circle(at, 1.4 * u, bone)
		else: draw_arc(at, 2.0 * u, 0, PI * 1.6, 8, bone, u)
	var status := "%d/3 · M%d/2" % [s["species"], mini(2, s["manual"])]
	var status_at := Vector2(119, 19)
	if s["ready"]:
		draw_circle(Vector2(127, 14) * u, 9 * u, Color(bone, 0.15))
		draw_arc(Vector2(127, 14) * u, 9 * u, 0, TAU, 24, bone, u)
		draw_string(font, Vector2(123, 19) * u, "F", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(12 * u), bone)
		status = "READY"
		status_at = Vector2(140, 19)
	draw_string(font, status_at * u, status, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(12 * u), bone)
	var detail := controller.refusal
	if detail == "":
		detail = "RITUAL HARMONY · hand • / leash ∿"
		if s["ready"] and not controller.decoy.is_active(): detail = "HARMONY · %d types · %d hand · F" % [s["species"], s["manual"]]
		if controller.decoy.is_active(): detail = "RITUAL HARMONY · DECOY %.1fs" % controller.decoy.left
	draw_string(font, Vector2(7, 34) * u, detail, HORIZONTAL_ALIGNMENT_LEFT, 206 * u, roundi(10 * u), bone)

var _style: StyleBoxFlat
func _stone() -> StyleBoxFlat:
	if _style == null:
		_style = StyleBoxFlat.new()
		_style.bg_color = Color(0.035, 0.03, 0.025, 0.92)
		_style.border_color = SpectralDecoy.BRONZE
		_style.set_border_width_all(1)
		_style.set_corner_radius_all(3)
	return _style
