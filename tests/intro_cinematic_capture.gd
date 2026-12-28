extends Node
## Preview tooling only; not included in exports. For motion capture run this scene
## with --write-movie filename.avi --fixed-fps 24; optional -- --film-locale=ru.
## For actual-renderer stills use -- --film-stills=/absolute/output/directory.
const Film := preload("res://scenes/presentation/intro_cinematic.tscn")
func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--film-stills="): out = arg.trim_prefix("--film-stills=")
		if arg in ["--film-locale=en","--film-locale=ru"]: TranslationServer.set_locale(arg.trim_prefix("--film-locale="))
	var film = Film.instantiate()
	add_child(film)
	film.start(false)
	print("FILM viewport=",get_viewport().get_texture().get_size()," picture=",film.cinema.size)
	if out.is_empty():
		film.finished.connect(func(_skip: bool): get_tree().quit(0))
		return
	film.set_process(false)
	var status := DirAccess.make_dir_recursive_absolute(out)
	if status != OK:
		get_tree().quit(1)
		return
	var index := 0
	for t: float in [.62,1.90,4.14,6.85,9.78,12.28,15.92]:
		film.elapsed = t
		film._present()
		for i in 3:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		if frame == null or frame.save_png(out.path_join("plate-%02d.png"%index)) != OK:
			get_tree().quit(1)
			return
		index += 1
	print("CAPTURED ",index," native opening-film frames")
	get_tree().quit(0)
