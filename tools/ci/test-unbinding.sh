#!/usr/bin/env bash
# Real F5 flow; isolated profiles; bypass hunt length and boss HP only in the test fixture.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
# Retain the independent ordinary C2 skin contact regression. The actual
# same-guardian ending identity is verified in the full F5 cases below.
"$godot" --headless --path "$root" --script res://tests/unbinding_contact_check.gd
specs=('bengal_huntress 1 natural ru' 'briar_regent 4 natural en' 'veiled_oracle 17 natural en' 'great_one 2 natural en' 'veiled_oracle 17 escape en' 'briar_regent 4 quiet ru' 'bengal_huntress 1 pad ru' 'lunar_guardian 0 natural ru' 'great_one 2 restart en' 'great_one 2 restart_close en' 'bengal_huntress 1 escape_close ru' 'bengal_huntress 1 shadows_off ru' 'great_one 2 defeat en' 'great_one 2 abandon en' 'great_one 2 practice en' 'lunar_guardian 0 trial en' 'bengal_huntress 1 dev en')
for spec in "${specs[@]}"; do
  read -r UNBINDING_BOSS seed UNBINDING_CASE UNBINDING_LANGUAGE <<<"$spec"
  export UNBINDING_BOSS UNBINDING_CASE UNBINDING_LANGUAGE
  d="$tmp/$UNBINDING_BOSS-$UNBINDING_CASE"
  export XDG_DATA_HOME="$d/data" XDG_CONFIG_HOME="$d/config" XDG_CACHE_HOME="$d/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  args=(--run-seed="$seed")
  [[ "$UNBINDING_CASE" != trial ]] || args+=(--route-trial --boss=lunar_guardian)
  [[ "$UNBINDING_CASE" != dev ]] || args+=(--dev)
  "$godot" --headless --path "$root" --main-loop UnbindingJourneyTree --fixed-fps 60 --quit-after 3200 -- "${args[@]}" 2>&1 | tee "$d/log"
  grep -Fqx "RESULT: ALL PASS ($UNBINDING_CASE)" "$d/log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$d/log" || exit 1
done
