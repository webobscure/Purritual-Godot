extends Node
## Viewport-only stills; NEVER captures the desktop or microphone. Disposable preference.
## Starts the shipped main as current_scene so its normal first-run gate is exercised.
## Usage: Godot --path . --scene res://tests/first_run_guide_capture.tscn -- --out=/tmp/guide
const MAIN := preload("res://scenes/world/ritual_clearing.tscn")
var out := "/tmp/purritual-guide-preview"
var main: Node
var guide: FirstRunGuide
var path: String

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	_start.call_deferred()

func _start() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	path = out.path_join("capture-preference.cfg")
	DirAccess.remove_absolute(path)
	# The driver survives alongside the real main scene, not above its pause inheritance.
	var root := get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	main = MAIN.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	guide = main.get_node("FirstRunGuide")
	guide.config_path = path
	await _frames(4)
	print("CAPTURE normal-main auto-open: %s; state: %s; paused: %s" % [guide.is_open(), main.flow.state_name(), get_tree().paused])
	if not guide.is_open():
		push_error("Normal GUI main did not auto-open the grimoire")
		TestExit.quit(get_tree(), 1)
		return
	for dimensions in [Vector2i(800, 600), Vector2i(1280, 720)]:
		get_window().size = dimensions
		await _frames(12)
		for page in FirstRunGuide.PAGES.size():
			guide.page_index = page
			guide._show_page()
			await _frames(4)
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			var file := out.path_join("%dx%d-page-%d.png" % [dimensions.x, dimensions.y, page + 1])
			var error := image.save_png(file)
			print("CAPTURE %s: %s / image %s" % [file, error_string(error), image.get_size()])
	guide.finish()
	print("CAPTURE persisted: %s" % guide.has_seen_guide())
	while main.flow.state_name() != "HUNT": await get_tree().physics_frame
	main.waves.active = false
	main.spawner.set_enabled(false)
	main.enemy_spawner.clear()
	var menu: PauseMenu = main.get_node("PauseMenu")
	menu.open()
	await _frames(8)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("1280x720-pause-menu.png"))
	menu._guide.pressed.emit()
	await _frames(4)
	guide.finish()
	print("CAPTURE replay returns to paused menu: %s" % (menu.is_open() and get_tree().paused))
	menu.resume()
	main.queue_free()
	await _frames(2)
	main = MAIN.instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	guide = main.get_node("FirstRunGuide")
	guide.config_path = path
	await _frames(4)
	print("CAPTURE subsequent main skips seen guide: %s" % (guide.has_seen_guide() and not guide.is_open()))
	DirAccess.remove_absolute(path)
	await _contact_sheet()
	TestExit.quit(get_tree(), 0)

func _frames(count: int) -> void:
	for i in count: await get_tree().process_frame

## A contact sheet rendered by Godot from the unmodified viewport PNGs. No desktop
## capture, image generation, or post-processing of any game's contents.
func _contact_sheet() -> void:
	get_window().size = Vector2i(1440, 1360)
	await _frames(4)
	var k := 1.0 / get_viewport().get_final_transform().get_scale().x
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var root := Control.new()
	root.scale = Vector2.ONE * k
	root.size = Vector2(1440, 1360)
	layer.add_child(root)
	var background := ColorRect.new()
	background.color = Color("100d16")
	background.size = root.size
	root.add_child(background)
	var title := Label.new()
	title.text = "PURRITUAL  /  THE FIRST-RUN GRIMOIRE"
	title.position = Vector2(28, 22)
	title.add_theme_font_override("font", RitualCard.serif())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", RitualCard.GOLD_BRIGHT)
	root.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Five in-game pages • English UI • Once on first launch • Replay from HOW TO PLAY"
	subtitle.position = Vector2(28, 60)
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", RitualCard.INK_SOFT)
	root.add_child(subtitle)
	for page in FirstRunGuide.PAGES.size():
		var image := Image.load_from_file(out.path_join("1280x720-page-%d.png" % [page + 1]))
		var picture := TextureRect.new()
		picture.texture = ImageTexture.create_from_image(image)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.position = Vector2(24 + (page % 2) * 708, 108 + (page / 2) * 410)
		picture.size = Vector2(684, 385)
		root.add_child(picture)
	var note := Label.new()
	note.text = "READ. SKIP. RETURN.\n\nThe run waits while the guide is open.\nArrow keys or buttons turn the pages.\nEsc closes it; Tab / Enter work too.\n\nOriginal game mechanics and balance\nare unchanged."
	note.position = Vector2(772, 987)
	note.size = Vector2(600, 280)
	note.add_theme_font_override("font", RitualCard.serif())
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", RitualCard.INK)
	root.add_child(note)
	await _frames(4)
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(out.path_join("purritual-grimoire-contact-sheet.png"))
	print("CAPTURE contact sheet: ", error_string(error))
