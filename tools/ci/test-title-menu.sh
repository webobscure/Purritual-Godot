#!/usr/bin/env bash
# Real native title/menu/intro/first-run UI, isolated English/Russian sessions.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd -P)"
godot=$(command -v "${GODOT:-godot}")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export LANG=C LC_ALL=C HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_TITLE_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$HOME" "$PURRITUAL_TITLE_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_TITLE_USER/.title-probe"
for size in 800x600 850x480 1280x720; do
  # Each size is a fresh first launch followed by an independent cold restart.
  export XDG_DATA_HOME="$tmp/data-$size"
  export PURRITUAL_TITLE_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_TITLE_USER"
  touch "$PURRITUAL_TITLE_USER/.title-probe"
  for phase in first return quit; do
    PURRITUAL_TITLE_PHASE=$phase timeout 150s "$godot" --headless --path "$root" --script "$root/tools/ci/probe-title-menu.gd" --resolution "$size" --fixed-fps 60 --quit-after 15000 |& tee "$tmp/$size-$phase.log"
    grep -Fqx "RESULT: ALL PASS (title $phase)" "$tmp/$size-$phase.log"
    if grep -Eq '(^|[[:space:]])(SCRIPT ERROR|SHADER ERROR|ERROR|WARNING):|\[FAIL\]' "$tmp/$size-$phase.log"; then exit 1; fi
  done
done

# Preserve the documented environment-only development launcher (no game arguments).
PURRITUAL_DEV=1 PURRITUAL_TITLE_PHASE=dev-env timeout 150s "$godot" --headless --path "$root" --script "$root/tools/ci/probe-title-menu.gd" --fixed-fps 60 --quit-after 15000 |& tee "$tmp/dev-env.log"
grep -Fqx "RESULT: ALL PASS (title dev-env)" "$tmp/dev-env.log"
if grep -Eq '(^|[[:space:]])(SCRIPT ERROR|SHADER ERROR|ERROR|WARNING):|\[FAIL\]' "$tmp/dev-env.log"; then exit 1; fi
