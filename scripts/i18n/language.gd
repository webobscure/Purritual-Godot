extends Node
## English source messages are gettext IDs. Never translate save, event, or gameplay IDs.
signal changed
const CONFIG_PATH := "user://language.cfg"
const SUPPORTED := ["en", "ru"]
var config_path := CONFIG_PATH
var current := "en"
var last_save_error := OK

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Existing English regression contracts run on Russian-language development machines too.
	if DisplayServer.get_name() == "headless" and "--test-language=en" in OS.get_cmdline_user_args():
		_apply("en")
	else:
		restore()

func preferred(system: String, path := CONFIG_PATH) -> String:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(path) and cfg.load(path) == OK:
		var stored: Variant = cfg.get_value("interface", "language", "")
		if stored in SUPPORTED:
			return stored
	var base := system.to_lower().replace("-", "_").get_slice("_", 0)
	return base if base in SUPPORTED else "en"

func restore() -> void:
	_apply(preferred(OS.get_locale(), config_path))

func choose(language: String) -> Error:
	if language not in SUPPORTED:
		return ERR_INVALID_PARAMETER
	var cfg := ConfigFile.new()
	cfg.set_value("interface", "language", language)
	last_save_error = cfg.save(config_path)
	_apply(language)
	return last_save_error

func _apply(language: String) -> void:
	current = language
	TranslationServer.set_locale(language)
	changed.emit()
