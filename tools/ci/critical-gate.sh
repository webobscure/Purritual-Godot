#!/usr/bin/env bash
# Fast fail-closed gameplay gate in a disposable, runtime+selected-tests checkout.
# Full regression / boss matrix remain separate; this runs BEFORE export/upload.
set -euo pipefail
export LC_ALL=C
root="$(cd "$(dirname "$0")/../.." && pwd -P)"
godot=$(command -v "${GODOT:-godot}")
[[ $("$godot" --version) = 4.7.2.stable.official.* ]] || { echo 'Wrong Godot version' >&2; exit 2; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export XDG_DATA_HOME="$work/import/data" XDG_CONFIG_HOME="$work/import/config" XDG_CACHE_HOME="$work/import/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
checked() {
  local name=$1; shift
  "$@" 2>&1 | tee "$work/$name.log"
  if grep -Eq '(^|[[:space:]])(SCRIPT ERROR|SHADER ERROR|ERROR):|\[FAIL\]' "$work/$name.log"; then
    echo "Critical gate failed: $name" >&2; return 1
  fi
}
checked localization python3 "$root/tools/ci/check-localization.py"
# Developer-only reuse for an already imported disposable test copy (e.g.
# intentionally broken negative-control proof). CI never passes this flag.
if [[ "${1:-}" == --reuse-import ]]; then
  [[ $# == 1 && -f "$root/.godot/global_script_class_cache.cfg" ]] || { echo 'No reusable disposable import' >&2; exit 2; }
else
  [[ $# == 0 ]] || { echo 'Unknown critical gate option' >&2; exit 2; }
  checked import timeout 180s "$godot" --headless --path "$root" --import
fi
scene_test() {
  local name=$1
  local profile="$work/$name/profile"
  mkdir -p "$profile"/{data,config,cache}
  checked "$name" timeout 180s env XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" \
    "$godot" --headless --path "$root" "res://tests/$name.tscn" -- --test-language=en
  grep -Fqx 'RESULT: ALL PASS' "$work/$name.log" || { echo "Missing pass result: $name" >&2; return 1; }
}
# Storage safety first, then two compact ordinary native F5 journeys.
scene_test profile_archive_protection_test
GODOT="$godot" bash "$root/tools/ci/test-title-menu.sh"
for seed in 14 31; do
  export XDG_DATA_HOME="$work/critical-$seed/data" XDG_CONFIG_HOME="$work/critical-$seed/config" XDG_CACHE_HOME="$work/critical-$seed/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  checked "critical-$seed" timeout 240s "$godot" --headless --path "$root" --main-loop CriticalGameplayJourneyTree --fixed-fps 60 --quit-after 10800 -- --run-seed="$seed"
  grep -Fqx "RESULT: ALL PASS ($seed)" "$work/critical-$seed.log" || { echo "Missing native journey pass result: $seed" >&2; exit 1; }
done
echo 'CRITICAL GATE: ALL PASS'
