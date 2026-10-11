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
var _span: float = 1.0

func setup() -> void:
	_left = _rand(params.get("solid_time", Vector2(1.7, 2.5)))

func is_ethereal() -> bool:
	return _ethereal

func physics(delta: float) -> void:
	if not cat.is_alarmed():
		if _ethereal:
			_set_ethereal(false)
		_left = _rand(params.get("solid_time", Vector2(1.7, 2.5)))
	elif not _held():
		_left -= delta
		if _left <= 0.0:
			_set_ethereal(not _ethereal)
	_blend = move_toward(_blend, 0.0 if _ethereal else 1.0, delta * 4.0)
	var view: CatPresentation = cat.presentation()
	if view != null:
		view.set_solidity(_blend)

## GHOST WHISPERER (Stage D1): solid and being grabbed by the player, its clock stops — it
## cannot phase out of a grab begun while it was solid. The hold ends the moment the grab
## does (taken, cancelled, out of reach, the player down), and only ever while solid.
func _held() -> bool:
	if _ethereal or BlessingRules.level(BlessingRegistry.GHOST_WHISPERER) < 1:
		return false
	var p := cat.get_tree().get_first_node_in_group("player") if cat.is_inside_tree() else null
	return p != null and p.has_method("is_grabbing") and p.is_grabbing(cat)

func is_held() -> bool:
	return _held()

## Time to its next change, and how long this phase lasts in all (the whisperer's ring).
func phase_left() -> float:
	return _left

func phase_span() -> float:
	return _span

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
	_span = rng.randf_range(range_s.x, range_s.y)
	return _span
