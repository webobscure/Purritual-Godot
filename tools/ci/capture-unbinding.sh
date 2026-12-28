#!/usr/bin/env bash
# Real rendered F5 epilogues through UnbindingJourneyTree, not a staged model viewer.
# Use an existing X11 display, or start a software-rendered X server first.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
out="${1:?supply an empty output directory}"
mkdir -p "$out"; out="$(cd "$out" && pwd)"
if [[ -n "$(ls -A "$out")" ]]; then echo "Use a fresh output directory" >&2; exit 2; fi
for spec in '2 great_one' '17 veiled_oracle' '4 briar_regent' '1 bengal_huntress' '0 lunar_guardian'; do
  read -r seed UNBINDING_BOSS <<<"$spec"
  export UNBINDING_BOSS UNBINDING_CASE=natural UNBINDING_LANGUAGE="${UNBINDING_LANGUAGE:-en}"
  dest="$out/$UNBINDING_BOSS"
  export XDG_DATA_HOME="$dest/data" XDG_CONFIG_HOME="$dest/config" XDG_CACHE_HOME="$dest/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  "$godot" --path "$root" --main-loop UnbindingJourneyTree --rendering-method gl_compatibility \
    --audio-driver Dummy --fixed-fps 60 --quit-after 3200 -- --run-seed="$seed" >"$dest/capture.log" 2>&1
  grep -Fqx 'RESULT: ALL PASS (natural)' "$dest/capture.log"
  cp "$PURRITUAL_JOURNEY_USER"/epilogue_*.jpg "$dest/"
done
