#!/usr/bin/env bash
# Real native release (not stage/forced trial), disposable ordinary seed0.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
"$godot" --headless --path "$root" --main-loop LunarChasePressureJourneyTree --fixed-fps 60 --quit-after 6000 -- --run-seed=0 2>&1 | tee "$tmp/pressure.log"
grep -Fqx "RESULT: ALL PASS (0)" "$tmp/pressure.log"
! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/pressure.log" || exit 1
