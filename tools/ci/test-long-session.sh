#!/usr/bin/env bash
# 25 actual ordinary R restarts in ONE real Godot process. Explicit test
# seed and Health/meter/optional placement fixtures, never player profiles.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
printf '[guide]\nseen=true\n' > "$PURRITUAL_JOURNEY_USER/first_run_guide.cfg"
printf '[interface]\nlanguage="en"\n' > "$PURRITUAL_JOURNEY_USER/language.cfg"
limit="${PURRITUAL_LONG_LIMIT:-25}"
"$godot" --headless --path "$root" --main-loop LongSessionJourneyTree --fixed-fps 60 --quit-after 200000 -- --run-seed=15 >"$tmp/run.log" 2>&1 || { cat "$tmp/run.log";exit 1; }
cat "$tmp/run.log"
grep -Fqx "RESULT: ALL PASS ($limit restarts)" "$tmp/run.log"
! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/run.log"
