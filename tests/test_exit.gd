class_name TestExit
extends RefCounted
## How a test scene ends (Stage D0): every sound stopped, then the exit a moment later.
##
## The placeholder sounds play on AudioManager's AudioStreamPlayer pool. Quitting while one
## plays — or within a few milliseconds of stop() — leaves the AudioServer still holding its
## AudioStreamPlaybackWAV, and Godot reports it and its AudioStreamWAV as leaked at exit (two
## ObjectDB instances). The audio thread lets go once it has mixed past the stop, so the
## exit waits SETTLE_S of real time: frames are no measure here, a headless run spins them
## uncapped. The tree is paused meanwhile, so nothing more happens in the game.

const SETTLE_S := 0.1

static var _leaving := false

## In place of TestExit.quit(get_tree(), code). Only the first call counts.
static func quit(tree: SceneTree, code: int) -> void:
	if _leaving:
		return
	_leaving = true
	tree.paused = true
	var audio := tree.root.get_node_or_null("AudioManager")
	if audio != null and audio.has_method("stop_all"):
		audio.stop_all()
	# Real time, ticking while paused and whatever Engine.time_scale a hit-stop left behind.
	tree.create_timer(SETTLE_S, true, false, true).timeout.connect(func() -> void: tree.quit(code))
