#!/usr/bin/env bash
# Real ordinary F5 with native menu, honest accepted gameplay events and two locales.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for lang in en ru trial future; do
  seed=42; [[ "$lang" != ru ]] || seed=83
  export XDG_DATA_HOME="$tmp/$lang/data" XDG_CONFIG_HOME="$tmp/$lang/config" XDG_CACHE_HOME="$tmp/$lang/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PURRITUAL_JOURNEY_LANGUAGE="$lang"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  args=(--run-seed="$seed"); [[ "$lang" != trial ]] || args+=(--route-trial)
  [[ "$lang" != future ]] || args+=(--trial-future-profile)
  "$godot" --headless --path "$root" --main-loop OptionalChallengesJourneyTree --fixed-fps 60 --quit-after 25000 -- "${args[@]}" 2>&1 | tee "$tmp/$lang.log"
  grep -Fqx "RESULT: ALL PASS ($lang)" "$tmp/$lang.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$lang.log" || exit 1
done
