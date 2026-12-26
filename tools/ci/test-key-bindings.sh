#!/usr/bin/env bash
# Five fresh game processes. Use a disposable user:// only; don't run on a player's save.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
[[ "$(uname -s)" == Linux ]] || { echo 'Requires Linux XDG isolation' >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export PURRITUAL_BINDING_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$PURRITUAL_BINDING_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$PURRITUAL_BINDING_USER/.binding-test"
for stage in set reload corrupt future oversize; do
	export PURRITUAL_BINDING_STAGE="$stage"
	if [[ "$stage" == corrupt ]]; then
		python3 - "$PURRITUAL_BINDING_USER/controls_v1.json" <<'PY'
import json,sys
p=sys.argv[1]
obj=json.load(open(p))
obj["keys"]["move_up"]=73 # valid I along with invalid duplicate for interact
obj["keys"]["interact"]=obj["keys"]["attack"]
with open(p,"w") as f: json.dump(obj,f)
PY
	elif [[ "$stage" == future ]]; then
		printf '%s\n' '{"version":42,"futureData":true}' > "$PURRITUAL_BINDING_USER/controls_v1.json"
	elif [[ "$stage" == oversize ]]; then
		python3 -c 'import json; print(json.dumps({"version": 2, "extra": "x"*9050}))' > "$PURRITUAL_BINDING_USER/controls_v1.json"
	fi
	"$godot" --headless --path "$root" --main-loop KeyBindingsJourney --fixed-fps 60 --quit-after 6000 -- --run-seed=42 > "$tmp/test.log" 2>&1 || { cat "$tmp/test.log"; exit 1; }
	cat "$tmp/test.log"
	grep -Fqx "RESULT: ALL PASS ($stage)" "$tmp/test.log"
	if grep -Eq 'SCRIPT ERROR|ERROR:|WARNING:|\[FAIL\]' "$tmp/test.log"; then exit 1; fi
done
