#!/usr/bin/env bash
# Real F5 ordinary English/Russian and explicit route trial negative control.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for mode in en ru trial; do
  seed=42; [[ "$mode" != ru ]] || seed=83
  export XDG_DATA_HOME="$tmp/$mode/data" XDG_CONFIG_HOME="$tmp/$mode/config" XDG_CACHE_HOME="$tmp/$mode/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  export PURRITUAL_JOURNEY_LANGUAGE="$mode"; [[ "$mode" != trial ]] || export PURRITUAL_JOURNEY_LANGUAGE=en
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  args=(--run-seed="$seed"); [[ "$mode" != trial ]] || args+=(--route-trial --boss=lunar_guardian)
  "$godot" --headless --path "$root" --main-loop RunHistoryJourneyTree --fixed-fps 60 --quit-after 23000 -- "${args[@]}" 2>&1 | tee "$tmp/$mode.log"
  grep -Fqx "RESULT: ALL PASS ($mode)" "$tmp/$mode.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$mode.log" || exit 1
done
