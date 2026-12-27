#!/usr/bin/env bash
# Four actual F5 sessions, one generated district per disposable profile.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
if (($# == 0)); then set -- 42 83 3 6; fi
for n in "$@"; do
    export XDG_DATA_HOME="$tmp/$n/data" XDG_CONFIG_HOME="$tmp/$n/config" XDG_CACHE_HOME="$tmp/$n/cache"
    export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
    mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
    touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
    "$godot" --headless --path "$root" --main-loop DistrictPressureRoutesJourneyTree --fixed-fps 60 --quit-after 25000 -- --run-seed="$n" 2>&1 | tee "$tmp/$n.log"
    grep -Fqx "RESULT: ALL PASS ($n)" "$tmp/$n.log"
    ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$n.log" || exit 1
done
