extends Label3D
## A single contextual world caption. Keep the actual inspected enemy/cat on screen.
var cat_id := -1

func _ready() -> void:
	name = "RescuePrompt"
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	shaded = false
	modulate = Color("#fff0d7")
	outline_modulate = Color("#211b23")
	outline_size = 6
	font = ThemeDB.fallback_font
	hide()

func dismiss() -> void:
	cat_id = -1
	hide()

func present(cat: Node3D, mark: MeshInstance3D, cam: Camera3D) -> bool:
	if not is_instance_valid(cat.holder) or not cat.holder.has_method("rescue_damage_remaining"): return false
	var damage: int = cat.holder.rescue_damage_remaining()
	if damage <= 0 or cam.is_position_behind(mark.global_position): return false
	var at := mark.global_position
	var screen := get_viewport().get_visible_rect()
	var centre := cam.unproject_position(at)
	if not screen.has_point(centre): return false
	var ppu := centre.distance_to(cam.unproject_position(at + cam.global_basis.y))
	if ppu < .01: return false
	var points := Accessibility.type_px(31)
	var words := tr("Hit thief · %d damage") % damage
	var extent := (font.get_string_size(words, HORIZONTAL_ALIGNMENT_CENTER, -1, points) + Vector2.ONE * outline_size * 2.0) * .5
	if extent.x * 2.0 + 16.0 > screen.size.x: return false
	var lifted := centre - Vector2(0, mark.scale.y * ppu + extent.y + 6.0)
	lifted.x = clampf(lifted.x, screen.position.x + extent.x + 6.0, screen.end.x - extent.x - 6.0)
	# If there's no room near that cat, keep its triangle alone.
	if absf(lifted.x-centre.x) > extent.x*.7 or lifted.y-extent.y < screen.position.y + 6.0: return false
	if font_size != points: font_size = points
	if text != words: text = words
	pixel_size = 1.0 / ppu
	global_position = cam.project_position(lifted, -cam.to_local(at).z)
	cat_id = cat.get_instance_id()
	show()
	return true
