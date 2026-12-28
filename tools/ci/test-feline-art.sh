#!/usr/bin/env bash
# Real ordinary F5 art pilot, independent EN/RU profiles and optional native
# geometry evidence. Never writes the real player's profile.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
python3 "$root/tools/ci/check-feline-source.py"
python3 "$root/tools/ci/check-natural-feline.py"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for seed in 42 83; do
  export XDG_DATA_HOME="$tmp/$seed/data" XDG_CONFIG_HOME="$tmp/$seed/config" XDG_CACHE_HOME="$tmp/$seed/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  export PURRITUAL_FELINE_CAPTURE=0
  if [[ "$seed" == 42 && -n "${CAPTURE_DEST:-}" ]]; then export PURRITUAL_FELINE_CAPTURE=1; fi
  "$godot" --headless --path "$root" --main-loop FelineArtJourneyTree --fixed-fps 60 --quit-after 25000 -- --run-seed="$seed" 2>&1 | tee "$tmp/$seed.log"
  grep -Fqx "RESULT: ALL PASS ($seed)" "$tmp/$seed.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$seed.log" || exit 1
  if [[ "$seed" == 42 && -n "${CAPTURE_DEST:-}" ]]; then cp "$PURRITUAL_JOURNEY_USER/feline_native_pose_capture.json" "$CAPTURE_DEST"; fi
done
