extends Node3D
## A preview may be hidden without cancelling the committed action.
## Keep visibility for lifecycle/ownership checks and gate only drawing.
## A released spell is the attack itself, never an optional preview.
var _released_spell := false

func bind_preview() -> void:
	Accessibility.boss_marks_changed.connect(_refresh_preview)
	_refresh_preview()

func set_released_spell(live: bool) -> void:
	if live != _released_spell:
		_released_spell = live
		_refresh_preview()

func _refresh_preview() -> void:
	for child in get_children():
		if child is MeshInstance3D:
			child.layers = 1 if _released_spell or Accessibility.boss_marks else 0
