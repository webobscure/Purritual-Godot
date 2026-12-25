#!/usr/bin/env bash
# Full checkout, Linux, after Godot --import. Two *different* processes, real default
# user://language.cfg, no user settings/saves touched, no third-party dependencies.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export LC_ALL=C LANG=C PURRITUAL_ISOLATED_HOME="$tmp" HOME="$tmp" XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
for mode in write read; do
  PURRITUAL_LOCALE_PROBE="$mode" "${GODOT:-godot}" --headless --path "$root" --fixed-fps 60 \
    --scene res://tests/localization_test.tscn --quit-after 600 --log-file "$tmp/$mode.log" >"$tmp/$mode.out" 2>&1
  grep "COLD $mode: PASS (ru)" "$tmp/$mode.out"
  ! grep -Eq '(SCRIPT ERROR|ERROR):' "$tmp/$mode.out" || { cat "$tmp/$mode.out" >&2; exit 1; }
done
