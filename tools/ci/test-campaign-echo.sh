#!/usr/bin/env bash
# A single new journal over 7 Godot processes: 5 unique wins, 2 repeats.
# The matrix skips hunt buildup; the actual boss fights are never shortened.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
for row in 'great_one 2 0 new' 'great_one 2 1 repeat' 'veiled_oracle 17 1 new' 'briar_regent 4 2 new' 'bengal_huntress 1 3 new' 'lunar_guardian 0 4 new' 'great_one 2 5 repeat'; do
  read -r boss seed before kind <<<"$row"
  "$godot" --headless --path "$root" --main-loop CampaignEchoJourneyTree --fixed-fps 60 --quit-after 65000 \
    -- --run-seed="$seed" --matrix-boss="$boss" --matrix-build=attack --campaign-before="$before" --campaign-kind="$kind" 2>&1 | tee "$tmp/run.log"
  grep -Fqx "RESULT: ALL PASS ($boss/attack)" "$tmp/run.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/run.log" || exit 1
done
