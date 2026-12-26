class_name RitualHarmonyHud
extends Control
const Hints := preload("res://scripts/ui/input_hints.gd")
## A compact unlocked F tool alongside Q, never on top of the primary altar.
## The five offering slots remain a faithful readout of the current window.
var controller: RitualHarmonyController
var _header := ""
var _legend := ""
var _unit := 1.0
var _detail := ""
var _ready_status := "CHARGING"
var _detail_lines: Array[String] = []
var _laid_detail := ""
var _last_fit := Vector3(-1, -1, -1)
const TEXT_SIZE := 17.0
const HISTORY_SIZE := 15.0
const SHORT := {CatRegistry.NORMAL: "N", CatRegistry.FAT: "FT", CatRegistry.BLACK: "B",
	CatRegistry.GHOST: "GH", CatRegistry.GOLDEN: "AU"}

func _ready() -> void:
	name = "RitualHarmonyHUD"
	_refresh_hints()
	Hints.watch_changes(_refresh_hints)
	Language.changed.connect(_refresh_hints)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	visible = false
	Pause.changed.connect(func(on: bool) -> void:
		if on: visible = false)

## Wrap the actual refusal (including the longest species/hand requirement).
## Compute only when its text or readable scale changes, never truncate it.
func _wrap_detail(k: float) -> void:
	_detail_lines.clear()
	if _detail.is_empty(): return
	var font := RitualCard.serif()
	var fs := int(TEXT_SIZE * k)
	var line := ""
	for word in _detail.split(" ", false):
		var next := word if line.is_empty() else line + " " + word
		if not line.is_empty() and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 248.0 * k:
			_detail_lines.append(line)
			line = word
		else:
			line = next
	if not line.is_empty(): _detail_lines.append(line)

func fit_corner(k: float, bottom: float) -> void:
	if not is_equal_approx(_unit, k) or _laid_detail != _detail:
		_unit = k
		_laid_detail = _detail
		_wrap_detail(k)
	var h := 68.0 + 21.0 * _detail_lines.size()
	var fit := Vector3(268.0 * k, h * k, bottom)
	if _last_fit.is_equal_approx(fit): return
	_last_fit = fit
	custom_minimum_size = Vector2(fit.x, fit.y)
	offset_right = -18.0
	offset_left = -18.0 - fit.x
	offset_bottom = -bottom
	offset_top = -bottom - fit.y

func _process(_delta: float) -> void:
	if not is_instance_valid(controller):
		visible = false
		return
	visible = controller.state.unlocked and not controller.state.closed and controller._phase == "HUNT" and not get_tree().paused
	if not visible: return
	_detail = tr(controller.refusal)
	# Harmony can be charged while the player is too far from the pit, under
	# a control lock or during an active decoy. Charge is not permission.
	_ready_status = "CHARGING"
	if controller.decoy.is_active():
		_ready_status = "ACTIVE"
		if _detail.is_empty():
			_detail = tr("DECOY %.1fs") % maxf(controller.decoy.left, 0.1)
	elif controller.state.ready:
		var reason := controller.gameplay_reason()
		if reason.is_empty():
			_ready_status = "READY"
		else:
			_ready_status = "GO TO PIT" if reason.begins_with("Return within") else "LOCKED"
			if _detail.is_empty():
				_detail = tr(reason)
	queue_redraw()

func _refresh_hints() -> void:
	_header = Hints.text("{decoy}  DECOY")
	_legend = Hints.text("•HAND  ∿{leash}")
	queue_redraw()

func _fit_text(font: Font, value: String, preferred: int, width: float) -> int:
	return maxi(1, mini(preferred, floori(preferred * width / maxf(1, font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, preferred).x))))

func _draw() -> void:
	if not is_instance_valid(controller): return
	var s := controller.state.snapshot()
	var u := _unit
	var font := RitualCard.serif()
	var bone := HudStyle.BONE
	var gold := HudStyle.EMBER_HOT
	draw_style_box(_stone(), Rect2(Vector2.ZERO, size))
	var fs := int(TEXT_SIZE * u)
	var small := int(HISTORY_SIZE * u)
	var ready_text := tr(_ready_status)
	var actionable := _ready_status in ["READY", "ACTIVE"]
	draw_string(font, Vector2(9, 18) * u, _header, HORIZONTAL_ALIGNMENT_LEFT, 140 * u, _fit_text(font, _header, fs, 140 * u), gold if actionable else bone)
	draw_string(font, Vector2(155, 18) * u, ready_text, HORIZONTAL_ALIGNMENT_RIGHT, 104 * u, fs, gold if actionable else HudStyle.BONE_DIM)
	var status := tr("%d/3 TYPES  ·  %d/2 HAND") % [s["species"], mini(2, s["manual"])]
	draw_string(font, Vector2(9, 39) * u, status, HORIZONTAL_ALIGNMENT_LEFT, 250 * u, fs, bone)
	var history: Array = s["window"]
	for i in Balance.HARMONY_WINDOW:
		var rect := Rect2(Vector2(9 + i * 31, 45) * u, Vector2(28, 17) * u)
		draw_rect(rect, HudStyle.TRACK)
		draw_rect(rect, HudStyle.COPPER_DIM, false, 1.0)
		if i >= history.size(): continue
		var o: Dictionary = history[i]
		var text: String = SHORT.get(o["species"], "?")
		draw_string(font, rect.position + Vector2(2, 13) * u, tr(text), HORIZONTAL_ALIGNMENT_LEFT, 25 * u, small, bone)
		# Solid dot = manual; spectral arc = Leash. Explicit legend.
		var at := rect.position + Vector2(25, 16) * u
		if o["manual"]: draw_circle(at, 1.3 * u, gold)
		else: draw_arc(at, 2.0 * u, 0, PI * 1.6, 8, HudStyle.VIOLET, maxf(1, u), true)
	draw_string(font, Vector2(166, 58) * u, _legend, HORIZONTAL_ALIGNMENT_RIGHT, 93 * u, _fit_text(font, _legend, small, 93 * u), HudStyle.BONE_DIM)
	for i in _detail_lines.size():
		draw_string(font, Vector2(9, 81 + i * 21) * u, _detail_lines[i], HORIZONTAL_ALIGNMENT_LEFT, 249 * u, fs, gold)

var _style: HudStyle.Plate
func _stone() -> HudStyle.Plate:
	if _style == null:
		_style = HudStyle.Plate.new(Vector4.ZERO, 6.0, false)
	return _style
