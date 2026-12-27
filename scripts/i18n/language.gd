extends Node
## English source messages are gettext IDs. Never translate save, event, or gameplay IDs.
signal changed
const CONFIG_PATH := "user://language.cfg"
const MAX_BYTES := 16384
const SafeFile := preload("res://scripts/core/safe_profile_file.gd")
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

func _decode(text: String) -> Dictionary:
	var parsed:=SafeFile.decode_config(text,1)
	if parsed.state!=SafeFile.VALID:return parsed
	var cfg:ConfigFile=parsed.data
	if not cfg.has_section_key("interface","language"):return {"state":SafeFile.CORRUPT}
	var stored:Variant=cfg.get_value("interface","language")
	if not stored is String:return {"state":SafeFile.CORRUPT}
	# An unknown language may be from a newer edition; don't replace it.
	if not stored in SUPPORTED:return {"state":SafeFile.BLOCKED}
	return parsed

func _preferred(system: String, config: Variant) -> String:
	if config is ConfigFile:
		var stored: Variant = config.get_value("interface", "language", "")
		if stored in SUPPORTED:return stored
	var base := system.to_lower().replace("-", "_").get_slice("_", 0)
	return base if base in SUPPORTED else "en"

## Query without changing disk (used by the locale-choice tests).
func preferred(system: String, path := CONFIG_PATH) -> String:
	return _preferred(system,SafeFile.load_file(path,MAX_BYTES,_decode,false).data)

func restore() -> void:
	var loaded := SafeFile.load_file(config_path,MAX_BYTES,_decode)
	_apply(_preferred(OS.get_locale(),loaded.data))

func choose(language: String) -> Error:
	if language not in SUPPORTED:return ERR_INVALID_PARAMETER
	var loaded := SafeFile.load_file(config_path,MAX_BYTES,_decode)
	if loaded.read_only:
		last_save_error=ERR_UNAVAILABLE
	else:
		# Retain arbitrary supported/legacy sections; migrate the metadata
		# only on an explicit setting write, not just seeing the old file.
		var cfg:ConfigFile=loaded.data if loaded.data is ConfigFile else ConfigFile.new()
		cfg.set_value("profile","version",1)
		cfg.set_value("interface","language",language)
		last_save_error=SafeFile.commit(config_path,cfg.encode_to_text(),MAX_BYTES,_decode,loaded.sha).error
	_apply(language)
	return last_save_error

func _apply(language: String) -> void:
	current = language
	TranslationServer.set_locale(language)
	changed.emit()
