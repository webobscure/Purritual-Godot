#!/usr/bin/env bash
# Real F5 ordinary hunt both locales and five explicit boss trials. Each
# process has isolated data/settings, no Steam/network/native device required.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for test in en:hunt ru:hunt en:great_one ru:veiled_oracle en:briar_regent ru:bengal_huntress en:lunar_guardian; do
  if [[ -n "${WARNING_CASE:-}" && "$test" != "$WARNING_CASE" ]];then continue;fi
  language=${test%%:*}; boss=${test#*:};seed=42; [[ "$language" != ru ]] || seed=83
  export XDG_DATA_HOME="$tmp/$test/data" XDG_CONFIG_HOME="$tmp/$test/config" XDG_CACHE_HOME="$tmp/$test/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  export PURRITUAL_JOURNEY_LANGUAGE="$language"
  export PURRITUAL_WARNING_BOSS=""
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  args=(--run-seed="$seed")
  if [[ "$boss" != hunt ]];then args+=(--route-trial --boss="$boss");export PURRITUAL_WARNING_BOSS="$boss";fi
  "$godot" --headless --path "$root" --main-loop HostileWarningJourneyTree --fixed-fps 60 --quit-after 23000 -- "${args[@]}" 2>&1 | tee "$tmp/$test.log"
  grep -Fqx "RESULT: ALL PASS ($language/$boss)" "$tmp/$test.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$test.log" || exit 1
done
