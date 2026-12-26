#!/usr/bin/env bash
# Independent F5 game processes; never read or write a real player profile.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || { echo "Requires Linux XDG isolation" >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_LARGE_TEXT_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_LARGE_TEXT_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_LARGE_TEXT_USER/.large-text-test"
file="$PURRITUAL_LARGE_TEXT_USER/accessibility_v1.json"
printf '%s\n' '{"version":1,"keep_extra":"v1"}' > "$file"
for stage in set reload future; do
	export PURRITUAL_LARGE_TEXT_STAGE="$stage" PURRITUAL_LARGE_TEXT_LANG=en
	[[ "$stage" == set ]] || export PURRITUAL_LARGE_TEXT_LANG=ru
	if [[ "$stage" == future ]]; then printf '%s\n' '{"version":2,"untouched":true}' > "$file"; fi
	log="$tmp/$stage.log"
	"$godot" --headless --path "$root" --main-loop LargeTextJourney --resolution 800x600 --fixed-fps 60 --quit-after 6000 -- --run-seed=42 >"$log" 2>&1 || { cat "$log"; exit 1; }
	cat "$log"
	grep -Fqx "RESULT: ALL PASS ($stage, $PURRITUAL_LARGE_TEXT_LANG)" "$log"
	if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$log"; then exit 1; fi
done
# Exercise the populated gameplay HUD (both secondary tools, carry/aim, full
# offering history, timer & boss) at each desktop size in the opted-in mode.
printf '%s\n' '{"version":1,"large_text":true}' > "$file"
"$godot" --headless --path "$root" --scene res://tests/hud_redesign_test.tscn --fixed-fps 60 --quit-after 2000 -- --test-language=en > "$tmp/docks.log" 2>&1 || { cat "$tmp/docks.log"; exit 1; }
cat "$tmp/docks.log"
grep -Fqx 'RESULT: ALL PASS' "$tmp/docks.log"
if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/docks.log"; then exit 1; fi
