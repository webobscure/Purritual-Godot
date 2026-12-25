class_name ModalDirector
extends Node
## One rule for the two choices that pause the game (Stage D1): the Ritual Blessing and the
## level-up. At most one is open; when both are owed, the blessing goes first; one never
## opens in a state that forbids it; and between two of them no tick of play passes.
##
## It decides on physics ticks (the D0 contract), while it runs paused (PROCESS_MODE_ALWAYS).
## A screen closing calls handoff() before it lets go of its own pause reason, so if the
## other is waiting it opens — and takes its reason — first; the tree never unpauses in
## between. Priority, highest first: DEFEAT, then RITUAL_COMPLETE / BOSS_SUMMON (blessings
## owed are cancelled there; level-ups wait in their queue as in C1), then the Ritual
## Blessing, then the level-up.

var level_up: LevelUpScreen
var blessing: BlessingScreen
## Diagnostics: windows opened, and handoffs that went straight from one to the next.
var opened: int = 0
var handoffs: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("modal_director")
	Events.level_state_changed.connect(_on_level_state)

func bind(level_up_screen: LevelUpScreen, blessing_screen: BlessingScreen) -> void:
	level_up = level_up_screen
	blessing = blessing_screen
	level_up.director = self
	blessing.director = self

func any_open() -> bool:
	return (level_up != null and level_up.is_open()) or (blessing != null and blessing.is_open())

## Stage D14-A: the ritual pointer while a choice is up, the system's when none is. Checked
## every frame (it runs paused), so it follows whichever way a window opened or closed.
func _process(_delta: float) -> void:
	RitualCursor.set_active(any_open())

## A restart or quit with a choice up must not leave the ritual pointer behind.
func _exit_tree() -> void:
	RitualCursor.set_active(false)

func _physics_process(_delta: float) -> void:
	if any_open() or get_tree().paused:
		return                                     # someone else's pause: wait it out
	if _open_next() != null:
		opened += 1

## The next window by priority, opened; null if nothing is owed or allowed now.
func _open_next() -> Node:
	if blessing != null and blessing.wants_open() and blessing.open():
		return blessing
	if level_up != null and level_up.wants_open() and level_up.open():
		return level_up
	return null

## `from` has just been answered and is about to let go of its pause: open the next one
## first, if any. Returns what opened.
func handoff(from: Node) -> Node:
	if any_open():
		return null
	var next := _open_next()
	if next != null:
		opened += 1
		handoffs += 1
	return next

func _on_level_state(s: String) -> void:
	if s in ["RITUAL_COMPLETE", "BOSS_SUMMON", "DEFEAT", "VICTORY"]:
		RunState.ledger.cancel(s)
		if blessing != null:
			blessing.close_now()
