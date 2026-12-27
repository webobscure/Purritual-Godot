#!/usr/bin/env bash
# Real ordinary F5, one forest-affinity seed and one off-affinity seed.
# No --route-trial or --boss; --release-case is only a driver fixture label.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
if (($# == 0)); then set -- 8 6; fi
for seed in "$@"; do
  case=far
  [[ "$seed" != 8 ]] || case=forest
  export XDG_DATA_HOME="$tmp/$seed/data" XDG_CONFIG_HOME="$tmp/$seed/config" XDG_CACHE_HOME="$tmp/$seed/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  "$godot" --headless --path "$root" --main-loop BengalReleaseJourneyTree --fixed-fps 60 --quit-after 22000 \
    -- --run-seed="$seed" --release-case="$case" 2>&1 | tee "$tmp/$seed.log"
  grep -Fqx "RESULT: ALL PASS ($seed)" "$tmp/$seed.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$seed.log" || exit 1
done
