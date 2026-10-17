class_name DevMode
## The one gate for developer shortcuts (Stage D7-A): the F1 debug readout and everything
## that bends a run — F2 +10 energy, F3 summon, F4 damage the boss, N / J / K enemies — and
## the F5-F9 presentation toggles. Off unless asked for at launch; a playtest started from
## Godot, debug build or not, gets none of them.
##
## On with either:
##   Godot --path . -- --dev              (a user argument, after the "--")
##   PURRITUAL_DEV=1 Godot --path .       (an environment variable)
##
## Not gated: R (restart), F10 (RUN <-> SLICE, a fresh run) and ESC (pause) — the player's.

## Tests set this to force the gate: -1 follows the launch, 0 off, 1 on.
static var override: int = -1
static var _from_launch: int = -1

static func enabled() -> bool:
	if override >= 0:
		return override == 1
	if _from_launch < 0:
		var on := OS.get_cmdline_user_args().has("--dev") or OS.get_environment("PURRITUAL_DEV") == "1"
		_from_launch = 1 if on else 0
	return _from_launch == 1
