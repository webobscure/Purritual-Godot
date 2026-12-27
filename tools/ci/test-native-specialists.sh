#!/usr/bin/env bash
# Two natural expanded F5 censuses and one mature legacy route-trial census.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
"$root/tools/ci/test-windfall.sh" NativeSpecialistJourneyTree
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
"$godot" --headless --path "$root" --main-loop NativeSpecialistJourneyTree --fixed-fps 60 --quit-after 3500 \
  -- --run-seed=42 --route-trial 2>&1 | tee "$tmp/legacy.log"
grep -Fqx "RESULT: ALL PASS (legacy)" "$tmp/legacy.log"
! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/legacy.log"
