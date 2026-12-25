extends SceneTree
func _init() -> void:
	var img := RitualCursor.image()
	img.save_png(OS.get_cmdline_user_args()[0])
	var big := img.duplicate()
	big.resize(256, 256, Image.INTERPOLATE_NEAREST)
	big.save_png(OS.get_cmdline_user_args()[1])
	quit()
