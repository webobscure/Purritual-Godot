#!/usr/bin/env bash
# Ten seeded genuine wave-peak births, controlled max-rank actual damage
# cohorts, native player inputs, receipts, warning/wound/critical lanes.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for locale in ${EFFECT_LIMIT_LOCALES:-en ru}; do
  seed=42; [[ "$locale" != ru ]] || seed=83
  export XDG_DATA_HOME="$tmp/$locale/data" XDG_CONFIG_HOME="$tmp/$locale/config" XDG_CACHE_HOME="$tmp/$locale/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  export PURRITUAL_JOURNEY_LANGUAGE="$locale"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  printf '[guide]\nseen=true\n' >"$PURRITUAL_JOURNEY_USER/first_run_guide.cfg"
  printf '[interface]\nlanguage="%s"\n' "$locale" >"$PURRITUAL_JOURNEY_USER/language.cfg"
  "$godot" --headless --path "$root" --main-loop LongFightEffectsJourneyTree --fixed-fps 60 --quit-after 20000 -- "--run-seed=$seed" 2>&1 | tee "$tmp/$locale.log"
  grep -Fqx 'RESULT: ALL PASS' "$tmp/$locale.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$locale.log" || exit 1
done
