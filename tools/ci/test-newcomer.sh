#!/usr/bin/env bash
# Linux headless gate; no GUI screenshots, no real player profiles. Start the engine
# with the configured project scene and no --scene override. The standard import
# must have indexed tests/newcomer_journey.gd before this invocation.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || { echo "Newcomer gate requires Linux/XDG profile isolation" >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
driver=NewcomerJourneyTree
[[ "${1:-}" != --patient-pilgrim ]] || driver=PatientPilgrimJourneyTree
[[ "${1:-}" != --orange-cat ]] || driver=OrangeCatJourneyTree
[[ "${1:-}" != --armament-ranks ]] || driver=ArmamentRanksJourneyTree
[[ "${1:-}" != --lunar-sickle ]] || driver=LunarSickleJourneyTree
[[ "${1:-}" != --enemy-intent ]] || driver=EnemyIntentJourneyTree
[[ "${1:-}" != --cat-rescue ]] || driver=CatRescueJourneyTree
[[ "${1:-}" != --ruins-sentinel ]] || driver=RuinsSentinelJourneyTree
[[ "${1:-}" != --pilgrim-waypoint ]] || driver=PilgrimWaypointJourneyTree
[[ "${1:-}" != --input-hints ]] || driver=InputHintsJourneyTree
[[ "${1:-}" != --gamepad-menu ]] || driver=GamepadMenuJourneyTree
[[ "${1:-}" != --wayfinding-shapes ]] || driver=WayfindingShapesJourneyTree
[[ "${1:-}" != --pilgrim-map ]] || driver=PilgrimMapJourneyTree
seed=42
# Fixed ordinary seed with a naturally sampled timed Orange birth (051).
[[ "$driver" != OrangeCatJourneyTree ]] || seed=21
for lang in en ru; do
  export XDG_DATA_HOME="$tmp/$lang/data" XDG_CONFIG_HOME="$tmp/$lang/config" XDG_CACHE_HOME="$tmp/$lang/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PURRITUAL_JOURNEY_LANGUAGE="$lang"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  # A genuinely fresh process restores Large text for the Russian waypoint fixture.
  if [[ ( "$driver" == PilgrimWaypointJourneyTree || "$driver" == PatientPilgrimJourneyTree ) && "$lang" == ru ]]; then
    printf '%s\n' '{"version":1,"large_text":true}' > "$PURRITUAL_JOURNEY_USER/accessibility_v1.json"
  fi
  size=800x600
  [[ "$lang" != ru ]] || size=1280x720
  "$godot" --headless --path "$root" --main-loop "$driver" --resolution "$size" --fixed-fps 60 --quit-after 20000 \
    -- --run-seed="$seed" 2>&1 | tee "$tmp/$lang.log"
  grep -Fqx "RESULT: ALL PASS ($lang)" "$tmp/$lang.log"
  if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$lang.log"; then exit 1; fi
done
