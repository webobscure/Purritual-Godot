#!/usr/bin/env bash
# External editor-hosted PCK simulation. This is not a native release-executable input test.
set -euo pipefail
[[ $# == 2 ]] || { echo "Usage: GODOT=/path/to/pinned-editor $0 LINUX.tar.gz NEW-EVIDENCE-DIRECTORY" >&2; exit 2; }
root="$(cd "$(dirname "$0")/../.." && pwd)"
archive="$(realpath "$1")"; out="$(realpath -m "$2")"
[[ ! -e "$out" ]] || { echo "Evidence directory must not exist" >&2; exit 2; }
[[ "$(uname -s)" == Linux ]] || { echo "Linux/XDG isolation required" >&2; exit 2; }
godot="$(command -v "${GODOT:-godot}")"; godot="$(realpath "$godot")"
mkdir -p "$out"; tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
# Extract only the one known shipped PCK member (not arbitrary archive paths or executable).
mapfile -t packs < <(tar -tzf "$archive" | grep -E '(^|/)PURRITUAL\.pck$')
[[ "${#packs[@]}" == 1 ]] || { echo "Expected exactly one shipped PURRITUAL.pck" >&2; exit 2; }
tar -xOzf "$archive" -- "${packs[0]}" > "$tmp/PURRITUAL.pck"
test -s "$tmp/PURRITUAL.pck"
archive_sha="$(sha256sum "$archive" | cut -d' ' -f1)"; pack_sha="$(sha256sum "$tmp/PURRITUAL.pck" | cut -d' ' -f1)"
printf 'execution=external editor-hosted immutable shipped PCK; NOT native release input\narchive_sha256=%s\npck_sha256=%s\nhost=%s\nseed=42\nwindow=1280x720\n' "$archive_sha" "$pack_sha" "$("$godot" --version)" | tee "$out/provenance.txt"
for mode in record replay; do
  export HOME="$tmp/$mode/home" XDG_DATA_HOME="$tmp/$mode/data" XDG_CONFIG_HOME="$tmp/$mode/config" XDG_CACHE_HOME="$tmp/$mode/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice" PURRITUAL_PACKED_MODE="$mode" PURRITUAL_PACKED_TAPE="$out/input-tape.json" PURRITUAL_PACKED_RESULT="$out/$mode.json"
  mkdir -p "$HOME" "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$tmp/$mode/empty"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  (
    cd "$tmp/$mode/empty"
    "$godot" --headless --path . --main-pack "$tmp/PURRITUAL.pck" --script "$root/tools/ci/repro-packaged-run.gd" --resolution 1280x720 --fixed-fps 60 --quit-after 30000 -- --run-seed=42 --dev
  ) 2>&1 | tee "$out/$mode.log"
  grep -Fq 'RESULT: ALL PASS' "$out/$mode.log"
  if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$out/$mode.log"; then exit 1; fi
  if [[ "$mode" == record ]]; then tape_sha="$(sha256sum "$out/input-tape.json" | cut -d' ' -f1)"; chmod a-w "$out/input-tape.json"; fi
  [[ "$(sha256sum "$out/input-tape.json" | cut -d' ' -f1)" == "$tape_sha" && "$(sha256sum "$tmp/PURRITUAL.pck" | cut -d' ' -f1)" == "$pack_sha" ]]
done
cmp "$out/record.json" "$out/replay.json"
[[ "$(sha256sum "$archive" | cut -d' ' -f1)" == "$archive_sha" ]]
printf 'input_tape_sha256=%s\nsemantic_result_sha256=%s\n' "$tape_sha" "$(sha256sum "$out/record.json" | cut -d' ' -f1)" | tee -a "$out/provenance.txt"
echo 'PASS: two clean processes, identical observed semantic events and UI report, immutable archived PCK and input tape'
