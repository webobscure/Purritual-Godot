#!/usr/bin/env bash
# Independent 080 D23/V1 contract fixtures, real F5, native first-autoload
# import/rollback. Only disposable XDG paths and explicitly named test archive.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for case in ${COMPAT_CASES:-d23 v1 recovery future force interrupted}; do
  export XDG_DATA_HOME="$tmp/$case/data" XDG_CONFIG_HOME="$tmp/$case/config" XDG_CACHE_HOME="$tmp/$case/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  export PURRITUAL_COMPAT_CASE="$case" PURRITUAL_COMPAT_PORT="$tmp/$case/port"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  python3 "$root/tools/ci/profile-compatibility-fixtures.py" "$PURRITUAL_JOURNEY_USER" "$PURRITUAL_COMPAT_PORT" "$case"
  export PURRITUAL_COMPAT_PHASE=prepare
  echo "COMPAT 080 scenario $case initial F5"
  "$godot" --headless --path "$root" --main-loop ProfileCompatibilityJourneyTree --fixed-fps 60 --quit-after 12000 -- --run-seed=42 >"$tmp/$case/prepare.log" 2>&1 || { cat "$tmp/$case/prepare.log";exit 1; }
  cat "$tmp/$case/prepare.log"
  grep -Fqx 'RESULT: ALL PASS' "$tmp/$case/prepare.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$case/prepare.log"
  python3 - "$PURRITUAL_JOURNEY_USER" "$PURRITUAL_COMPAT_PORT" "$case" <<'PY'
import json,pathlib,sys
base,port=map(pathlib.Path,sys.argv[1:3]);case=sys.argv[3]
def actual():return {p.name:p.read_bytes().hex() for p in base.iterdir() if p.is_file() and p.name!='.disposable-journey' and not p.name.startswith('bestiary_test_080_compat')}
old=json.loads((port/('healed-bytes.json' if case=='recovery' else 'old-bytes.json')).read_text());assert actual()==old, (actual(),old)
tx=base/'.purritual_profile_import'
if case in ['future','recovery']:assert not tx.exists()
else:
    manifest=json.loads((tx/'manifest.json').read_text());assert manifest['state']=='prepared' and len(manifest['items'])>=4
    if case=='force':
        # Genuine native second apply failure; first write actually ran.
        assert manifest['items'][0]['id']=='accessibility' and manifest['items'][1]['suffix']=='.bak'
        (tx/'apply_1.bin').mkdir()
    elif case=='interrupted':
        # Durable committing marker and actual first installed candidate bytes
        # stand in for interruption after the first native update.
        assert manifest['items'][0]['id']=='accessibility'
        manifest['state']='committing';(tx/'manifest.json').write_text(json.dumps(manifest),encoding='utf-8')
        (base/'accessibility_v1.json').write_bytes((tx/'new_0.bin').read_bytes())
        # Forward staging may be lost after the interrupted install; old-only
        # recovery must still restore the exact original bytes.
        (tx/'new_0.bin').unlink()
print('checks: 1    failures: 0\nRESULT: ALL PASS (preboot exact bytes '+case+')')
PY
  [[ "$case" != future && "$case" != recovery ]] || continue
  export PURRITUAL_COMPAT_PHASE=boot
  echo "COMPAT 080 scenario $case second F5"
  "$godot" --headless --path "$root" --main-loop ProfileCompatibilityJourneyTree --fixed-fps 60 --quit-after 12000 -- --run-seed=42 >"$tmp/$case/boot.log" 2>&1 || { cat "$tmp/$case/boot.log";exit 1; }
  cat "$tmp/$case/boot.log"
  grep -Fqx 'RESULT: ALL PASS' "$tmp/$case/boot.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$case/boot.log"
  python3 - "$PURRITUAL_JOURNEY_USER" "$PURRITUAL_COMPAT_PORT" "$case" <<'PY'
import json,pathlib,sys
base,port=map(pathlib.Path,sys.argv[1:3]);case=sys.argv[3]
old=json.loads((port/'old-bytes.json').read_text());new=json.loads((port/'incoming-bytes.json').read_text());expected=old.copy()
if case in ['d23','v1']:
    for name,value in new.items():
        if old.get(name)!=value:
            if name in old:expected[name+'.bak']=old[name]
            expected[name]=value
actual={p.name:p.read_bytes().hex() for p in base.iterdir() if p.is_file() and p.name!='.disposable-journey' and not p.name.startswith('bestiary_test_080_compat')}
assert actual==expected,(set(actual)^set(expected),[name for name in set(actual)&set(expected) if actual[name]!=expected[name]])
assert not (base/'.purritual_profile_import').exists()
print('checks: 2    failures: 0\nRESULT: ALL PASS (postboot exact bytes and cleaned journal '+case+')')
PY
done
