#!/usr/bin/env bash
# Real F5 process, one isolated preferences location. Compare the same attack
# in audible-by-configuration and master-muted modes. No speaker claim.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || { echo "Requires Linux XDG isolation" >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
file="$PURRITUAL_JOURNEY_USER/accessibility_v1.json"
printf '%s\n' '{"version":1,"extras":"keep"}' > "$file"
for stage in normal set muted invalid future oversize corrupt; do
	export PURRITUAL_AUDIO_STAGE="$stage"
	case "$stage" in
		invalid) printf '%s\n' '{"version":1,"volume_master":"0","volume_environment":1.5,"volume_effects":110,"volume_music":-1}' > "$file";;
		future) printf '%s\n' '{"version":2,"untouched":true}' > "$file";;
		oversize) python3 -c 'import json;print(json.dumps({"version":3,"x":"x"*16400}))' > "$file";;
		corrupt) printf 'partial' > "$file";;
	esac
	"$godot" --headless --path "$root" --main-loop AudioMixJourney --fixed-fps 60 --quit-after 3000 -- --run-seed=42 >"$tmp/$stage.log" 2>&1 || { cat "$tmp/$stage.log"; exit 1; }
	cat "$tmp/$stage.log"
	grep -Fqx "RESULT: ALL PASS ($stage)" "$tmp/$stage.log"
	if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/$stage.log"; then exit 1; fi
done
diff -u <(grep '^TRACE ' "$tmp/normal.log") <(grep '^TRACE ' "$tmp/muted.log")
