#!/usr/bin/env bash
# Real-time F5. No --fixed-fps, no frame-time threshold in CI. The frame
# measurements are evidence only; behavior/geometry/RNG are hard gates.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for stage in returning pause; do
  base="$tmp/$stage"
  export XDG_DATA_HOME="$base/data" XDG_CONFIG_HOME="$base/config" XDG_CACHE_HOME="$base/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  args=(--run-seed=42)
  if [[ "$stage" == returning ]]; then
    printf '[guide]\nseen=true\n' > "$PURRITUAL_JOURNEY_USER/first_run_guide.cfg"
  else args+=(--startup-pause-probe); fi
  "$godot" --headless --path "$root" --main-loop StartupPreparationJourneyTree --max-fps 60 --quit-after 3000 -- "${args[@]}" >"$tmp/$stage.log" 2>&1 || { cat "$tmp/$stage.log"; exit 1; }
  cat "$tmp/$stage.log"
  grep -Fqx 'RESULT: ALL PASS (startup preparation)' "$tmp/$stage.log"
  if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$stage.log"; then exit 1; fi
done
grep -q '^PREP_PAUSE pass=true .*no_hidden_work=true' "$tmp/pause.log"
diff -u <(grep '^PREP_BIRTH ' "$tmp/returning.log") <(grep '^PREP_BIRTH ' "$tmp/pause.log")
diff -u <(grep '^PREP_SIGNATURE ' "$tmp/returning.log") <(grep '^PREP_SIGNATURE ' "$tmp/pause.log")
