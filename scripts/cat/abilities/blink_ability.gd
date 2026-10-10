extends CatAbility
## Black Cat (and Void Kitten): when it is nervous it blinks out of reality and reappears a
## few metres on — the 2D build's rollEscapeTeleport (src/cats/CatAI.ts, Cat.ts): at most
## every `cooldown` s, with `chance` each time it gets one, `distance` m roughly onward
## along its flight. The destination must be free ground inside the world, so a cat with
## a tree or the edge ahead of it has fewer places to go — which is how it is cornered.
##
## Not while it is winded: the tired window is the way to catch it.

const PUFF_COLOUR := Color(0.48, 0.36, 1.0)

var _cooldown: float = 0.0
var _roll_wait: float = 0.0

func setup() -> void:
	# 2D starts each cat's ability cooldown at 1.2-3.4 s, so a pack of black cats does not
	# blink in unison.
	_cooldown = rng.randf_range(1.2, 3.4)

func physics(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown > 0.0 or not cat.is_alarmed() or cat.is_tired():
		return
	# One roll every 0.2 s while ready, rather than every frame, so `chance` means the same
	# at any frame rate.
	_roll_wait -= delta
	if _roll_wait > 0.0:
		return
	_roll_wait = 0.2
	if rng.randf() >= float(params.get("chance", 0.55)):
		return
	var dest := _destination()
	if dest == Vector3.INF:
		return
	_cooldown = float(params.get("cooldown", 2.6))
	var from: Vector3 = cat.global_position
	cat.teleport_to(dest)
	var fx := cat.get_tree().get_first_node_in_group("effects")
	if fx != null:
		fx.puff(from + Vector3.UP * 0.25, PUFF_COLOUR)
		fx.puff(dest + Vector3.UP * 0.25, PUFF_COLOUR)
	Events.cat_blinked.emit(cat, from, dest)

## A free spot `distance` m away, within 0.8 rad of its flight; null-ish if none.
func _destination() -> Vector3:
	var heading: Vector3 = cat.away_from_player()
	var distance := float(params.get("distance", 3.8))
	for attempt in 6:
		var offset: Vector3 = heading.rotated(Vector3.UP, rng.randf_range(-0.8, 0.8)) * distance
		var at: Vector3 = cat.global_position + offset
		if World.is_free(at, 0.45):
			return at
	return Vector3.INF
