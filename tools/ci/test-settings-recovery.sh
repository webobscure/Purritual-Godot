#!/usr/bin/env bash
# Real F5 fresh processes, historical V1/legacy cfg, actual setting writes,
# corrupt recovery and unknown newer versions. Never use a player profile.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
profile() {
  export XDG_DATA_HOME="$tmp/$1/data" XDG_CONFIG_HOME="$tmp/$1/config" XDG_CACHE_HOME="$tmp/$1/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
}
legacy() {
  cat > "$PURRITUAL_JOURNEY_USER/accessibility_v1.json" <<'JSON'
{"version":1,"large_text":true,"large_cursor":true,"reduced":true,"volume_master":70,"volume_environment":60,"volume_effects":80,"opaque":{"keep":[true,7]}}
JSON
  cat > "$PURRITUAL_JOURNEY_USER/controls_v1.json" <<'JSON'
{"version":1,"keys":{"move_up":87,"move_down":83,"move_left":65,"move_right":68,"interact":84,"attack":32,"ritual_cast":67,"dash":4194325,"spectral_leash":81,"spectral_decoy":70,"pause":4194305},"mouse":{"attack":1,"ritual_cast":3},"opaque":"retain controls extension"}
JSON
  printf '[interface]\nlanguage="ru"\n[opaque]\nkeep="retain language section"\n' > "$PURRITUAL_JOURNEY_USER/language.cfg"
  printf '[guide]\nseen=true\n[opaque]\nkeep="retain guide section"\n' > "$PURRITUAL_JOURNEY_USER/first_run_guide.cfg"
  printf '%s' '{"version":1,"stamps":{"cat/fat_cat":7,"cat/future":1}}' > "$PURRITUAL_JOURNEY_USER/field_bestiary.json"
}
run() {
  export PURRITUAL_PROFILE_STAGE="$1"
  "$godot" --headless --path "$root" --main-loop SettingsRecoveryJourneyTree --fixed-fps 60 --quit-after 9000 \
    -- --run-seed=42 > "$tmp/$1.log" 2>&1 || { cat "$tmp/$1.log"; exit 1; }
  cat "$tmp/$1.log"
  grep -Fqx "RESULT: ALL PASS ($1)" "$tmp/$1.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$1.log" || exit 1
  # Manual replay of the unknown future guide intentionally refuses the save.
  if [[ "$1" == future ]]; then
    ! grep -E 'WARNING:' "$tmp/$1.log" | grep -v 'First-run guide could not save its preference' || exit 1
  else
    ! grep -Eq 'WARNING:' "$tmp/$1.log" || exit 1
  fi
}
profile legacy; legacy
run legacy
run reload
for name in accessibility_v1.json controls_v1.json language.cfg first_run_guide.cfg; do
  printf '\377\000\376\001' > "$PURRITUAL_JOURNEY_USER/$name"
done
run recover
profile future; legacy
for name in accessibility_v1.json controls_v1.json language.cfg first_run_guide.cfg; do
  cp "$PURRITUAL_JOURNEY_USER/$name" "$PURRITUAL_JOURNEY_USER/$name.bak"
done
printf '%s\n' '{"version":99,"opaque":{"keep":true}}' > "$PURRITUAL_JOURNEY_USER/accessibility_v1.json"
printf '%s\n' '{"version":99,"futureControls":true}' > "$PURRITUAL_JOURNEY_USER/controls_v1.json"
printf '[profile]\nversion=99\n[interface]\nlanguage="xx"\n[opaque]\nkeep=true\n' > "$PURRITUAL_JOURNEY_USER/language.cfg"
printf '[profile]\nversion=99\n[guide]\nseen=true\n[opaque]\nkeep=true\n' > "$PURRITUAL_JOURNEY_USER/first_run_guide.cfg"
run future
