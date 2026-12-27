#!/usr/bin/env bash
# 090 actual native real-time headless profile. No fixed fps or GPU claim.
# Intentionally serial repeats; PERF_LOG_DIR retains complete raw evidence.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
if [[ -n "${PERF_LOG_DIR:-}" ]]; then mkdir -p "$PERF_LOG_DIR"; out="$(cd "$PERF_LOG_DIR" && pwd)"; else out="$(mktemp -d)"; trap 'rm -rf -- "$out"' EXIT; fi
# Exact source identity checked once for all repeats; excludes imported cache.
( cd "$root"; find scripts scenes shaders assets -type f -print0 | sort -z | xargs -0 sha256sum; sha256sum project.godot export_presets.cfg tools/ci/runtime.sparse ) > "$out/runtime.sha256"
export PERF_RUNTIME_MANIFEST_SHA="$(sha256sum "$out/runtime.sha256" | awk '{print $1}')"
echo "PERF_RUNTIME_MANIFEST_SHA $PERF_RUNTIME_MANIFEST_SHA" >&2
for repetition in 1 2 3; do
  base="$(mktemp -d "$out/profile-$repetition.XXXXXX")"
  export XDG_DATA_HOME="$base/data" XDG_CONFIG_HOME="$base/config" XDG_CACHE_HOME="$base/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PERF_REPETITION="$repetition"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  log="$out/profile-$repetition.log"
  code=0
  echo "PERF_START repetition=$repetition" >&2
  "$godot" --headless --path "$root" --main-loop PerformanceBudgetJourneyTree --max-fps 60 --quit-after 60000 -- --run-seed=42 >"$log" 2>&1 || code=$?
  printf '%s\n' "$code" >"$out/profile-$repetition.status"
  rm -rf -- "$base"
  cat "$log"
  echo "PERF_FINISH repetition=$repetition exit=$code" >&2
  if [[ "$code" != 0 ]] || ! grep -Fqx "RESULT: ALL PASS (performance measurement $repetition; diagnostic budgets reported separately)" "$log" || grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$log"; then exit 1;fi
done
python3 "$root/tools/ci/summarize-performance-budget.py" "$out"
