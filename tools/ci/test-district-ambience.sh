#!/usr/bin/env bash
# Real ordinary F5, two independent disposable profile locales.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for language in en ru; do
  base="$tmp/$language"
  export XDG_DATA_HOME="$base/data" XDG_CONFIG_HOME="$base/config" XDG_CACHE_HOME="$base/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  export PURRITUAL_JOURNEY_LANGUAGE="$language"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  "$godot" --headless --path "$root" --main-loop DistrictAmbienceJourneyTree --fixed-fps 60 --quit-after 15000 -- --run-seed=42 >"$tmp/$language.log" 2>&1 || { cat "$tmp/$language.log"; exit 1; }
  cat "$tmp/$language.log"
  grep -Fqx "RESULT: ALL PASS ($language)" "$tmp/$language.log"
  if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$language.log"; then exit 1; fi
done
# Original noise is deterministic across language/mute and separate processes.
diff -u <(grep '^AMBIENCE_PCM ' "$tmp/en.log") <(grep '^AMBIENCE_PCM ' "$tmp/ru.log")

# Real terminal defeat and explicit stop-all on a living district bed.
base="$tmp/terminal"
export XDG_DATA_HOME="$base/data" XDG_CONFIG_HOME="$base/config" XDG_CACHE_HOME="$base/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PURRITUAL_JOURNEY_LANGUAGE=en
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
"$godot" --headless --path "$root" --main-loop DistrictAmbienceJourneyTree --fixed-fps 60 --quit-after 6000 -- --run-seed=42 --ambience-terminal-only >"$tmp/terminal.log" 2>&1 || { cat "$tmp/terminal.log"; exit 1; }
cat "$tmp/terminal.log"
grep -Fqx "RESULT: ALL PASS (terminal)" "$tmp/terminal.log"
if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/terminal.log"; then exit 1; fi
