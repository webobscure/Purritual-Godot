#!/usr/bin/env bash
# Real F5, native graphics controls, exact same-seed restart + fresh process.
# Disposable profiles only. Headless workload properties, not GPU benchmarks.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for locale in ${GRAPHICS_LOCALES:-en ru}; do
  export XDG_DATA_HOME="$tmp/$locale/data" XDG_CONFIG_HOME="$tmp/$locale/config" XDG_CACHE_HOME="$tmp/$locale/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PURRITUAL_JOURNEY_LANGUAGE="$locale"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  printf '[guide]\nseen=true\n' > "$PURRITUAL_JOURNEY_USER/first_run_guide.cfg"
  printf '[interface]\nlanguage="%s"\n' "$locale" > "$PURRITUAL_JOURNEY_USER/language.cfg"
  reduced=false; [[ "$locale" != ru ]] || reduced=true
  printf '{"version":1,"reduced":%s,"large_cursor":false,"large_text":false,"volume_master":67,"opaque":{"keep":[true,7]}}\n' "$reduced" > "$PURRITUAL_JOURNEY_USER/accessibility_v1.json"
  for phase in ${GRAPHICS_PHASES:-cycle reload future}; do
    if [[ "$phase" == future ]]; then
      cp "$PURRITUAL_JOURNEY_USER/accessibility_v1.json" "$PURRITUAL_JOURNEY_USER/accessibility_v1.json.bak"
      printf '{"version":99,"opaque":{"future":"unchanged"}}\n' > "$PURRITUAL_JOURNEY_USER/accessibility_v1.json"
    fi
    export PURRITUAL_GRAPHICS_PHASE="$phase"
    "$godot" --headless --path "$root" --main-loop GraphicsQualityJourneyTree --fixed-fps 60 --quit-after 14000 -- --run-seed=0 >"$tmp/$locale/$phase.log" 2>&1 || { cat "$tmp/$locale/$phase.log";exit 1; }
    cat "$tmp/$locale/$phase.log"
    grep -Fqx "RESULT: ALL PASS ($locale $phase)" "$tmp/$locale/$phase.log"
    ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$locale/$phase.log" || exit 1
  done
done
