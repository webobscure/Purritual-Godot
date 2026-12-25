#!/usr/bin/env bash
# Runs one headless test scene.
#
#   ./run_tests.sh res://tests/<name>.tscn
#
# The scene is started with Godot's --scene, so project.godot is never touched: any number
# of runs can go at once (Stage D0). Earlier versions rewrote run/main_scene and put it back
# on exit; two runs at once then "restored" each other's test scene, and the regression's
# MAIN SCENE step ran a test instead of the game.
#
# Each run writes Godot's own log to a private file instead of the shared user://logs, so
# parallel runs never share or rotate one file.
#
# Exit code: Godot's own (each test quits non-zero on a failure); 2 when the scene file
# does not exist; 3 when Godot could not load it (Godot itself exits 0 then).
set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
SCENE="${1:-res://tests/slice_tests.tscn}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# A large frame budget: headless spins idle frames uncapped while physics ticks on a 60 Hz
# clock, so a small budget would end a run after a fraction of a second of game time.
FRAMES="${TEST_FRAMES:-400000}"

case "$SCENE" in
	res://*) ;;
	*) echo "RUN_TESTS: not a res:// path: $SCENE" >&2; exit 2 ;;
esac
if [ ! -f "$HERE/${SCENE#res://}" ]; then
	echo "RUN_TESTS: no such scene: $SCENE" >&2
	exit 2
fi

RUN_DIR="$(mktemp -d "${TMPDIR:-/tmp}/purritual-test.XXXXXX")"
trap 'rm -rf "$RUN_DIR"' EXIT

"$GODOT" --headless --path "$HERE" --scene "$SCENE" --log-file "$RUN_DIR/godot.log" \
	--quit-after "$FRAMES" -- --test-language=en 2>&1 | tee "$RUN_DIR/out.log"
CODE=${PIPESTATUS[0]}

if grep -qE "Failed loading scene|Cannot open file '$SCENE'" "$RUN_DIR/out.log"; then
	echo "RUN_TESTS: Godot could not load $SCENE" >&2
	exit 3
fi
exit "$CODE"
