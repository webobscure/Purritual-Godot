#!/usr/bin/env bash
# Opt-in actual real-time 100-Feral ABBA; no GPU/FPS or CI timing gate.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || exit 2
if [[ -n "${PERF_LOG_DIR:-}" ]]; then mkdir -p "$PERF_LOG_DIR"; out="$(cd "$PERF_LOG_DIR" && pwd)"; else out="$(mktemp -d)"; trap 'rm -rf -- "$out"' EXIT; fi
( cd "$root"; find scripts scenes shaders assets -type f -print0 | sort -z | xargs -0 sha256sum; sha256sum project.godot export_presets.cfg tools/ci/runtime.sparse ) > "$out/runtime.sha256"
export PERF_RUNTIME_MANIFEST_SHA="$(sha256sum "$out/runtime.sha256" | awk '{print $1}')"
base="$(mktemp -d "$out/profile.XXXXXX")"
trap 'rm -rf -- "$base"; if [[ -z "${PERF_LOG_DIR:-}" ]]; then rm -rf -- "$out"; fi' EXIT
export XDG_DATA_HOME="$base/data" XDG_CONFIG_HOME="$base/config" XDG_CACHE_HOME="$base/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
code=0
"$godot" --headless --path "$root" --main-loop FeralSupportProductionJourneyTree --max-fps 60 --quit-after 60000 -- --run-seed=2026 >"$out/profile.log" 2>&1 || code=$?
printf '%s\n' "$code" >"$out/profile.status"
cat "$out/profile.log"
[[ "$code" == 0 ]] && grep -Fqx 'RESULT: ALL PASS (production exact support A/B/B/A and distinct arena)' "$out/profile.log" && ! grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$out/profile.log"
