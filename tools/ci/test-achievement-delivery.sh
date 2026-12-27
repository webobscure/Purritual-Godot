#!/usr/bin/env bash
# Real F5 in both locales, a separate process reusing only each disposable
# profile, plus a trial negative control. No Steam account, SDK or network.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for language in en ru trial; do
  seed=42; [[ "$language" != ru ]] || seed=83
  export XDG_DATA_HOME="$tmp/$language/data" XDG_CONFIG_HOME="$tmp/$language/config" XDG_CACHE_HOME="$tmp/$language/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  export PURRITUAL_JOURNEY_LANGUAGE="$language"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  phases=(earn relaunch); args=(--run-seed="$seed")
  if [[ "$language" == trial ]]; then phases=(trial);args+=(--route-trial --boss=lunar_guardian);export PURRITUAL_JOURNEY_LANGUAGE=en; fi
  for phase in "${phases[@]}"; do
    export PURRITUAL_DELIVERY_PHASE="$phase"
    "$godot" --headless --path "$root" --main-loop AchievementDeliveryJourneyTree --fixed-fps 60 --quit-after 23000 -- "${args[@]}" 2>&1 | tee "$tmp/$language-$phase.log"
    grep -Fqx "RESULT: ALL PASS ($PURRITUAL_JOURNEY_LANGUAGE/$phase)" "$tmp/$language-$phase.log"
    ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$language-$phase.log" || exit 1
  done
done
