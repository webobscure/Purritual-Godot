#!/usr/bin/env bash
# Deterministic native F5 main-loop probe. No change to a real player's profile.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
"${GODOT:-godot}" --headless --path "$repo" --main-loop CultistRealismCapture --fixed-fps 60 --quit-after 600 -- --run-seed=42 > "$tmp/probe.log" 2>&1
cat "$tmp/probe.log"
grep -Fqx 'RESULT: ALL PASS (cultist-realism)' "$tmp/probe.log"
! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/probe.log"
