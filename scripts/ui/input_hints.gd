extends RefCounted
## Translate the sentence first. Physical key labels come from InputSetup, never from gettext.
## The optional pad service supplies current device, not a second set of editable bindings.
const KEY_ACTIONS := {
	"interact": &"interact", "pause": &"pause", "dash": &"dash", "attack_key": &"attack",
	"cast_key": &"ritual_cast", "leash": &"spectral_leash", "decoy": &"spectral_decoy",
}
const PAD := {"interact": "A", "pause": "Start", "dash": "B", "attack_key": "RB", "attack_mouse": "RB",
	"cast_key": "LB", "cast_mouse": "LB", "leash": "X", "decoy": "Y", "move": "LS", "move_spaced": "LS"}
const MOUSE_RU := {"LMB": "ЛКМ", "RMB": "ПКМ", "MMB": "СКМ"}

static func _pad() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("GamepadControls") if tree != null else null

static func using_pad() -> bool:
	var pad := _pad()
	return pad != null and bool(pad.get("pad_active"))

static func watch_changes(changed: Callable) -> void:
	InputSetup.bindings_changed.connect(changed)
	var pad := _pad()
	if pad != null: pad.connect(&"device_changed", changed)

## For keyboard/mouse settings rows the active controller must never change this label.
static func mouse_name(action: StringName) -> String:
	var raw := InputSetup.mouse_name(action)
	return String(MOUSE_RU.get(raw, raw)) if Language.current == "ru" else raw

static func _value(token: String, pad: bool) -> String:
	var name := token.to_lower()
	var value := ""
	if pad and PAD.has(name):
		value = PAD[name]
	elif KEY_ACTIONS.has(name):
		value = InputSetup.key_name(KEY_ACTIONS[name])
	elif name in ["attack_mouse", "cast_mouse"]:
		value = mouse_name(&"attack" if name == "attack_mouse" else &"ritual_cast")
	elif name in ["move", "move_spaced"]:
		var keys := PackedStringArray()
		var spaced := name == "move_spaced"
		for action in [&"move_up", &"move_left", &"move_down", &"move_right"]:
			var key := InputSetup.key_name(action)
			keys.append(key)
			if key.length() > 1: spaced = true
		value = (" " if spaced else "").join(keys)
	else:
		return "{" + token + "}"
	return value.to_upper() if token == token.to_upper() else value

static func text(template: String, follow_device: bool = true) -> String:
	var message := String(TranslationServer.translate(template))
	var start := message.find("{")
	if start == -1: return message
	var pad := follow_device and using_pad()
	while start >= 0:
		var end := message.find("}", start + 1)
		if end < 0: break
		var token := message.substr(start + 1, end - start - 1)
		var value := _value(token, pad)
		message = message.left(start) + value + message.substr(end + 1)
		start = message.find("{", start + value.length())
	return message
