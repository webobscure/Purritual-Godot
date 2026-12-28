#!/usr/bin/env bash
# The real pose capture followed by Blender's offline BVH audit.
# Never touch a real game profile, even if the script fails.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
export CULTIST_CAPTURE="$tmp/capture" CULTIST_EXTRA_MOTION=1
mkdir -p "$HOME" "$PURRITUAL_JOURNEY_USER" "$CULTIST_CAPTURE"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
"${GODOT:-godot}" --headless --path "$repo" --main-loop CultistClothCapture --fixed-fps 60 --quit-after 1200 -- --run-seed=42 > "$tmp/probe.log" 2>&1
cat "$tmp/probe.log"
grep -Fqx 'RESULT: ALL PASS (cultist cloth capture)' "$tmp/probe.log"
! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/probe.log"
"${BLENDER:-blender}" -t 2 -b --factory-startup --python-exit-code 1 \
 --python "$repo/tools/audit_cultist_cloth.py" -- --rig --assert-clear "$CULTIST_CAPTURE/skin.json"
