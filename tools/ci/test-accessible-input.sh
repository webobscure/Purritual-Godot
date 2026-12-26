#!/usr/bin/env bash
# Four real F5 processes: each locale starts with a new profile, then reloads it
# with a controller. No external files/services or hardware controller needed.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || { echo "Requires Linux/XDG profile isolation" >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for lang in en ru; do
  export XDG_DATA_HOME="$tmp/$lang/data" XDG_CONFIG_HOME="$tmp/$lang/config" XDG_CACHE_HOME="$tmp/$lang/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PURRITUAL_JOURNEY_LANGUAGE="$lang"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  for stage in keyboard pad; do
    export PURRITUAL_ACCESS_STAGE="$stage"
    log="$tmp/$lang-$stage.log"
    "$godot" --headless --path "$root" --main-loop AccessibleInputJourneyTree --resolution 800x600 --fixed-fps 60 --quit-after 20000 \
      -- --run-seed=42 >"$log" 2>&1 || { cat "$log"; exit 1; }
    cat "$log"
    grep -Fqx "RESULT: ALL PASS ($lang/$stage)" "$log"
    if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$log"; then exit 1; fi
  done
done
