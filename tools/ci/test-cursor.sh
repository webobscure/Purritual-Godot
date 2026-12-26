#!/usr/bin/env bash
# Independent instances of the normal main, using a fresh Linux/XDG profile.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || { echo "Requires Linux XDG isolation" >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_CURSOR_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_CURSOR_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_CURSOR_USER/.cursor-test"
file="$PURRITUAL_CURSOR_USER/accessibility_v1.json"
printf '%s\n' '{"version":1,"keep_extra":"v1"}' > "$file"
for stage in set reload off future oversize; do
	export PURRITUAL_CURSOR_STAGE="$stage"
	if [[ "$stage" == future ]]; then printf '%s\n' '{"version":2,"untouched":true}' > "$file"; fi
	if [[ "$stage" == oversize ]]; then python3 -c 'import json;print(json.dumps({"version":3,"x":"x"*16400}))' > "$file"; fi
	"$godot" --headless --path "$root" --main-loop CursorJourneyTree --fixed-fps 60 --quit-after 2000 -- --run-seed=42 >"$tmp/$stage.log" 2>&1 || { cat "$tmp/$stage.log"; exit 1; }
	cat "$tmp/$stage.log"
	grep -Fqx "RESULT: ALL PASS ($stage)" "$tmp/$stage.log"
	if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$stage.log"; then exit 1; fi
done
