#!/usr/bin/env bash
# Real Settings + FileDialog selected path + explicit confirm; second real
# launch installs or rolls back. No live player profile or external account.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
for case in ${PROFILE_TRANSFER_CASES:-en ru force interrupted future_marker}; do
  locale=en; [[ "$case" != ru ]] || locale=ru
  export XDG_DATA_HOME="$tmp/$case/data" XDG_CONFIG_HOME="$tmp/$case/config" XDG_CACHE_HOME="$tmp/$case/cache"
  export PURRITUAL_JOURNEY_USER="$XDG_DATA_HOME/godot/app_userdata/PURRITUAL 3D Slice"
  export PURRITUAL_JOURNEY_LANGUAGE="$locale" PURRITUAL_TRANSFER_PORT="$tmp/$case/port"
  mkdir -p "$PURRITUAL_JOURNEY_USER" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  touch "$PURRITUAL_JOURNEY_USER/.disposable-journey"
  python3 "$root/tools/ci/profile-transfer-fixtures.py" "$PURRITUAL_JOURNEY_USER" "$PURRITUAL_TRANSFER_PORT" "$locale"
  if [[ "$case" == future_marker ]]; then
    tx="$PURRITUAL_JOURNEY_USER/.purritual_profile_import"
    mkdir "$tx"
    printf '%s\n' '{"version":99,"future":"opaque journal state"}' > "$tx/manifest.next"
    printf '%s\n' 'future opaque snapshot' > "$tx/old_0.bin"
    export PURRITUAL_TRANSFER_STAGE=blocked PURRITUAL_TRANSFER_EXPECT=blocked
    "$godot" --headless --path "$root" --main-loop ProfileTransferJourneyTree --fixed-fps 60 --quit-after 12000 -- --run-seed=42 >"$tmp/$case/boot.log" 2>&1 || { cat "$tmp/$case/boot.log"; exit 1; }
    cat "$tmp/$case/boot.log"
    grep -Fqx 'RESULT: ALL PASS' "$tmp/$case/boot.log"
    ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$case/boot.log" || exit 1
    python3 - "$PURRITUAL_JOURNEY_USER" "$PURRITUAL_TRANSFER_PORT" <<'PYF'
import json,pathlib,sys
base,port=map(pathlib.Path,sys.argv[1:3])
old=json.loads((port/"old-profile.json").read_text())
for name,data in old.items(): assert (base/name).read_bytes().hex()==data,name
tx=base/".purritual_profile_import"
assert (tx/"manifest.next").read_text()=='{"version":99,"future":"opaque journal state"}\n'
assert (tx/"old_0.bin").read_text()=='future opaque snapshot\n'
assert {p.name for p in tx.iterdir()}=={"manifest.next","old_0.bin"}
print("checks: 4    failures: 0\nRESULT: ALL PASS (future marker exact bytes)")
PYF
    continue
  fi
  export PURRITUAL_TRANSFER_STAGE=confirm PURRITUAL_TRANSFER_EXPECT=none
  "$godot" --headless --path "$root" --main-loop ProfileTransferJourneyTree --fixed-fps 60 --quit-after 12000 -- --run-seed=42 >"$tmp/$case/confirm.log" 2>&1 || { cat "$tmp/$case/confirm.log";exit 1; }
  cat "$tmp/$case/confirm.log"
  grep -Fqx 'RESULT: READY TO CONFIRM' "$tmp/$case/confirm.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$case/confirm.log" || exit 1
  python3 - "$PURRITUAL_JOURNEY_USER" "$PURRITUAL_TRANSFER_PORT" "$case" <<'PY'
import json,pathlib,sys
base,port=map(pathlib.Path,sys.argv[1:3])
old=json.loads((port/"old-profile.json").read_text())
for name,data in old.items(): assert (base/name).read_bytes().hex()==data,name
tx=base/".purritual_profile_import"
manifest=json.loads((tx/"manifest.json").read_text())
assert manifest["state"]=="prepared" and len(manifest["items"])>=8
if sys.argv[3]=="force":
    # Genuine OS write impediment at second operation; first live write
    # already occurred and must be rolled back, including previous backup.
    (tx/"apply_1.bin").mkdir()
elif sys.argv[3]=="interrupted":
    # Simulate the durable COMMITTING marker plus real first installed
    # candidate after a terminated process. Next startup must roll back.
    assert manifest["items"][0]["id"]=="accessibility"
    manifest["state"]="committing"
    (tx/"manifest.json").write_text(json.dumps(manifest),encoding="utf-8")
    (base/"accessibility_v1.json").write_bytes((tx/"new_0.bin").read_bytes())
    # The attempted candidate snapshot may also be lost after a crash.
    # Original verified bytes still suffice for safe rollback.
    (tx/"new_0.bin").unlink()
PY
  export PURRITUAL_TRANSFER_STAGE=applied PURRITUAL_TRANSFER_EXPECT=imported
  if [[ "$case" == force || "$case" == interrupted ]]; then
    export PURRITUAL_TRANSFER_STAGE=rolled_back PURRITUAL_TRANSFER_EXPECT=rolled_back
  fi
  "$godot" --headless --path "$root" --main-loop ProfileTransferJourneyTree --fixed-fps 60 --quit-after 12000 -- --run-seed=42 >"$tmp/$case/boot.log" 2>&1 || { cat "$tmp/$case/boot.log"; exit 1; }
  cat "$tmp/$case/boot.log"
  grep -Fqx 'RESULT: ALL PASS' "$tmp/$case/boot.log"
  ! grep -Eq 'SCRIPT ERROR|ERROR:|\[FAIL\]' "$tmp/$case/boot.log" || exit 1
  python3 - "$PURRITUAL_JOURNEY_USER" "$PURRITUAL_TRANSFER_PORT" "$case" <<'PY'
import json,pathlib,sys
base,port=map(pathlib.Path,sys.argv[1:3])
old=json.loads((port/"old-profile.json").read_text())
new=json.loads((port/"new-profile.json").read_text())
if sys.argv[3] in ("en","ru"):
    for name in new:
        assert (base/(name+".bak")).read_bytes().hex()==old[name],name
    old.update({name+".bak":old[name] for name in new})
    old.update(new)
    old.pop("field_bestiary.json.tmp")
for name,data in old.items(): assert (base/name).read_bytes().hex()==data,name
assert not (base/".purritual_profile_import").exists()
actual={p.name for p in base.iterdir() if p.is_file() and p.name!=".disposable-journey" and p.suffix in (".json",".cfg",".bak",".tmp",".next",".new",".corrupt")}
assert actual==set(old),(actual,set(old))
print("checks: 4    failures: 0\nRESULT: ALL PASS (exact bytes "+sys.argv[3]+")")
PY
done
