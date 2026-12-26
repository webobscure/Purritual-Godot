#!/usr/bin/env bash
# Real F5 from isolated EN/RU profiles with two seeds that genuinely contain
# the optional quiet road (checked by quiet_branch_test's actual planner).
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for seed in 3 6; do
  export XDG_DATA_HOME="$tmp/$seed/data" XDG_CONFIG_HOME="$tmp/$seed/config" XDG_CACHE_HOME="$tmp/$seed/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  "$godot" --headless --path "$root" --main-loop QuietBranchJourneyTree --fixed-fps 60 --quit-after 22000 \
    -- --run-seed="$seed" 2>&1 | tee "$tmp/$seed.log"
  grep -Fqx "RESULT: ALL PASS ($seed)" "$tmp/$seed.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$seed.log" || exit 1
done
