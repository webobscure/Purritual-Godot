#!/usr/bin/env bash
# A positive loot seed and its negative control, not a command that hands out a weapon.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for run in en:1016 ru:1016 en:1017; do
  lang="${run%:*}"; seed="${run#*:}"
  export XDG_DATA_HOME="$tmp/$run/data" XDG_CONFIG_HOME="$tmp/$run/config" XDG_CACHE_HOME="$tmp/$run/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PURRITUAL_JOURNEY_LANGUAGE="$lang"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  "$godot" --headless --path "$root" --main-loop AshKatanaJourneyTree --fixed-fps 60 --quit-after 40000 -- --run-seed="$seed" 2>&1 | tee "$tmp/$run.log"
  grep -Fqx "RESULT: ALL PASS ($lang)" "$tmp/$run.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$run.log" || exit 1
done
