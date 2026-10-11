class_name ExperienceSystem
extends RefCounted
## The player's experience for one run. RunState makes a new one in every begin_run(), so
## nothing carries over. It knows nothing of enemies, orbs or the pit: whatever banks XP
## calls add_xp() (today the XpField, when an orb reaches the player), and whatever offers
## upgrades takes the level-ups it has queued (take_pending()). XP and ritual energy are
## separate resources.
##
## Curve: XP to go from `level` to `level + 1` is
##
##     5 + 3 * (level - 1) + floor((level - 1)^1.25)       5, 9, 13, 17, 22, 27, 32 ...
##
## (the 2D build has no XP: its blessings come from ritual thresholds). At one XP a Shadow
## Creature that is 50 / 100 / 150 / 250 / 400 kills -> level 5 / 7 / 8 / 10 / 13.

signal xp_changed(xp: int, to_next: int, level: int)
signal leveled(level: int)

var level: int = 1
## XP into the current level.
var xp: int = 0
var total_xp: int = 0
## Level-ups reached and not yet turned into a choice.
var pending: int = 0

static func xp_to_next(at_level: int) -> int:
	var l := maxi(1, at_level) - 1
	return 5 + 3 * l + floori(pow(float(l), 1.25))

func to_next() -> int:
	return xp_to_next(level)

## Banks `amount`; any number of level-ups at once, none lost, none doubled.
func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	total_xp += amount
	xp += amount
	while xp >= to_next():
		xp -= to_next()
		level += 1
		pending += 1
		leveled.emit(level)
	xp_changed.emit(xp, to_next(), level)

## One queued level-up taken for a choice; false if none.
func take_pending() -> bool:
	if pending <= 0:
		return false
	pending -= 1
	return true

func drop_pending() -> void:
	pending = 0
