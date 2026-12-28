#!/usr/bin/env bash
# Source mode or supply one compiled PCK. The dummy driver still mixes PCM.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" XDG_DATA_HOME="$tmp/data" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config"
user="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$user" "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME"
touch "$user/.disposable-score"
args=(--path "$root")
if [[ $# -eq 1 ]]; then args=(--main-pack "$1"); fi
"$godot" --headless --audio-driver Dummy --max-fps 120 "${args[@]}" --script "$root/tools/ci/probe-ritual-score.gd" >"$tmp/out" 2>&1 || { cat "$tmp/out"; exit 1; }
cat "$tmp/out"
grep -Fqx 'RESULT: ALL PASS (score)' "$tmp/out"
! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/out"
