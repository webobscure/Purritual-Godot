#!/usr/bin/env bash
# Runs a headless test scene.
#
# Earlier this script copied project.godot aside and restored it on exit, which silently
# reverted any edit made to that file while a test was running. It now rewrites only the
# run/main_scene line, in place, and puts the original line back — nothing else in the
# file is touched.
set -e
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
SCENE="${1:-res://tests/slice_tests.tscn}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$HERE/project.godot"

ORIGINAL="$(grep '^run/main_scene=' "$PROJECT")"
restore() { sed -i '' "s|^run/main_scene=.*|$ORIGINAL|" "$PROJECT"; }
trap restore EXIT

sed -i '' "s|^run/main_scene=.*|run/main_scene=\"$SCENE\"|" "$PROJECT"
"$GODOT" --headless --path "$HERE" --quit-after 400000
