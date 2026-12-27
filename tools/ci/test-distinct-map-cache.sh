#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)";godot="${GODOT:-godot}"
tmp="$(mktemp -d)";trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache" PURRITUAL_JOURNEY_USER="$tmp/data/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME";touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
printf '[guide]\nseen=true\n' > "$PURRITUAL_JOURNEY_USER/first_run_guide.cfg"
printf '[interface]\nlanguage="en"\n' > "$PURRITUAL_JOURNEY_USER/language.cfg"
"$godot" --headless --path "$root" --main-loop DistinctMapCacheJourneyTree --fixed-fps 60 --quit-after 14000 -- --run-seed=101 > "$tmp/cache.log" 2>&1 || { cat "$tmp/cache.log";exit 1; }
cat "$tmp/cache.log";grep -Fqx 'RESULT: ALL PASS (distinct maps)' "$tmp/cache.log";! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/cache.log"
