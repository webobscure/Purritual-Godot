#!/usr/bin/env bash
# Focused read-only geometry, pigment, binding and actual camera/model tests.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
for scene in boss_breed_library_test briar_regent_model_test bengal_huntress_model_test lunar_guardian_model_test; do
  "$godot" --headless --path "$root" "res://tests/$scene.tscn" 2>&1 | tee "$tmp/$scene.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$scene.log" || exit 1
done
