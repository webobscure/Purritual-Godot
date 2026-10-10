extends CatAbility
## Ghost Cat: drifts between solid and ethereal. Ethereal, it passes through trees, graves
## and walls, cannot be held, and is barely there to look at; solid, it is an ordinary
## (if slippery) cat. A catch has to finish while it is solid — the wind-up is long — so
## the player waits for the moment rather than chasing.
##
## Calm, it stays solid; once it has noticed the player it alternates. Built on the 2D
## Ghost Cat's Translucent trait (it phases where a Black Cat blinks), made a rhythm the
## player can read instead of a teleport.

var _ethereal: bool = false
var _left: float = 0.0
var _blend: float = 1.0      # 1 = solid, 0 = ethereal, eased for the look

func setup() -> void:
	_left = _rand(params.get("solid_time", Vector2(1.7, 2.5)))

func is_ethereal() -> bool:
	return _ethereal

func physics(delta: float) -> void:
	if not cat.is_alarmed():
		if _ethereal:
			_set_ethereal(false)
		_left = _rand(params.get("solid_time", Vector2(1.7, 2.5)))
	else:
		_left -= delta
		if _left <= 0.0:
			_set_ethereal(not _ethereal)
	_blend = move_toward(_blend, 0.0 if _ethereal else 1.0, delta * 4.0)
	var view: CatPresentation = cat.presentation()
	if view != null:
		view.set_solidity(_blend)

func can_be_caught() -> bool:
	return not _ethereal

func ignores_obstacles() -> bool:
	return _ethereal

func on_captured() -> void:
	_set_ethereal(false)

func on_landed() -> void:
	_set_ethereal(false)
	_left = _rand(params.get("solid_time", Vector2(1.7, 2.5)))

func _set_ethereal(on: bool) -> void:
	_ethereal = on
	_left = _rand(params.get("ethereal_time" if on else "solid_time", Vector2(2.0, 3.0)))
	# Through the world's solids while ethereal; never through the world's edge, which
	# the cat's own steering keeps it inside.
	cat.set_collision_mask_value(1, not on)
	Events.cat_phased.emit(cat, on)

func _rand(range_s: Vector2) -> float:
	return rng.randf_range(range_s.x, range_s.y)
