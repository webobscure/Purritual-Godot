#!/usr/bin/env bash
# Run in a fresh runtime-only checkout; see docs/BUILD.md.
set -euo pipefail
export LC_ALL=C
root=$(cd "$(dirname "$0")/../.." && pwd -P)
out=$(realpath -m "${1:?Usage: export-desktop.sh /absolute/path/outside/the/project}")
case "$out/" in "$root/"*) echo 'Output must be outside the project.' >&2; exit 2;; esac
[[ ! -d "$root/tests" && ! -d "$root/scenes/dev" ]] || {
  echo 'Use a fresh runtime sparse checkout (docs/BUILD.md), not the full editing tree.' >&2; exit 2;
}
[[ ! -e "$root/.godot" ]] || { echo 'A fresh project without a .godot cache is required.' >&2; exit 2; }
godot=$(command -v "${GODOT:-godot}")
version=$("$godot" --version)
[[ "$version" = 4.7.2.stable.official.* ]] || { echo "Wrong Godot version: $version" >&2; exit 2; }
work=$(mktemp -d)
# The game gets an immutable, public revision, never a path, remote URL or machine ID.
stamp="$root/scripts/core/report_build.gd"
cp -- "$stamp" "$work/stamp.original"
trap 'cp -- "$work/stamp.original" "$stamp"; rm -rf -- "$work"' EXIT
[[ -z $(git -C "$root" status --porcelain --untracked-files=normal) ]] || {
  echo 'Use a clean runtime checkout so the build ID names exactly the packaged code.' >&2; exit 2;
}
revision=$(git -C "$root" rev-parse --verify HEAD)
[[ "$revision" =~ ^[0-9a-f]{40}$ || "$revision" =~ ^[0-9a-f]{64}$ ]] || { echo 'Missing Git revision.' >&2; exit 2; }
printf 'extends RefCounted\nconst ID := "%s"\n' "${revision:0:12}" > "$stamp"
mkdir -p "$out" "$work"/{linux,windows,packages,test-home,unpacked,empty}
export XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
mac=PURRITUAL-macOS-universal.zip
win=PURRITUAL-Windows-x86_64.zip
lin=PURRITUAL-Linux-x86_64.tar.gz
# Godot can log resource/script errors and still return success. Don't publish partial exports.
checked() {
  local name=$1
  shift
  "$@" 2>&1 | tee "$work/$name.log"
  if grep -Eq '(SCRIPT ERROR|SHADER ERROR|ERROR):' "$work/$name.log"; then
    echo "$name reported engine errors" >&2
    return 1
  fi
}
python3 "$root/tools/ci/check-localization.py"
# Catch missing literal resource paths, even paths only touched in a later boss/upgrade state.
python3 - "$root" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
bad = set()
pattern = re.compile(r'''res://([^"'\n]+?\.(?:gd|tscn|tres|res|po|gdshader|gdshaderinc|glb|png|svg|ogg|wav))["']''')
files = [root / "project.godot", *(f for d in ("scripts", "shaders", "scenes")
         for f in (root / d).rglob("*") if f.suffix in {".gd", ".tscn", ".gdshader", ".gdshaderinc"})]
for f in files:
    for path in pattern.findall(f.read_text()):
        if not (root / path).is_file():
            bad.add(f"{f.relative_to(root)}: {path}")
if bad: sys.exit("Missing runtime resource(s); update tools/ci/runtime.sparse:\n" + "\n".join(sorted(bad)))
PY
checked import "$godot" --headless --path "$root" --import
# Project Manager Run does not necessarily rescan scripts after a Git pull.
# Exercise a copy of the imported source against a pre-routes and pre-map class index.
# Keep the real import cache and the player's profile untouched.
mkdir -p "$work/stale-project"
cp -a "$root"/{project.godot,scripts,scenes,shaders,assets,.godot} "$work/stale-project/"
python3 - "$work/stale-project/.godot/global_script_class_cache.cfg" <<'PY_CACHE'
from pathlib import Path
import re, sys
p = Path(sys.argv[1])
raw = p.read_text()
for name in ("PilgrimMapState", "RitualRoutes"):
    raw, count = re.subn(r'\{[^{}]*"class": &"' + name + r'"[^{}]*\},?\s*', '', raw)
    if count != 1:
        sys.exit(f"Expected exactly one {name} cache entry")
p.write_text(raw)
PY_CACHE
checked stale-cache timeout 90s env XDG_DATA_HOME="$work/stale-profile/data" \
  XDG_CONFIG_HOME="$work/stale-profile/config" XDG_CACHE_HOME="$work/stale-profile/cache" \
  "$godot" --headless --path "$work/stale-project" --fixed-fps 60 --quit-after 600 -- --run-seed=42
checked linux "$godot" --headless --path "$root" --export-release Linux "$work/linux/PURRITUAL"
checked windows "$godot" --headless --path "$root" --export-release 'Windows Desktop' "$work/windows/PURRITUAL.exe"
checked macos "$godot" --headless --path "$root" --export-release macOS "$work/packages/$mac"
test -s "$work/linux/PURRITUAL.pck"
test -s "$work/windows/PURRITUAL.pck"
test -x "$work/linux/PURRITUAL"
file "$work/linux/PURRITUAL" | grep -Eq 'ELF 64-bit.*x86-64'
file "$work/windows/PURRITUAL.exe" | grep -Eq 'PE32\+.*x86-64'
(cd "$work/windows" && zip -q -r "$work/packages/$win" .)
tar -C "$work/linux" -czf "$work/packages/$lin" .
unzip -tq "$work/packages/$win"
unzip -tq "$work/packages/$mac"
python3 - "$work/packages/$mac" <<'PY'
import pathlib, plistlib, stat, struct, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    plists = [p for p in z.namelist() if len(pathlib.PurePosixPath(p).parts) == 3 and p.endswith(".app/Contents/Info.plist")]
    if len(plists) != 1: sys.exit("Expected exactly one top-level macOS app")
    contents = plists[0].removesuffix("Info.plist")
    if contents + "_CodeSignature/CodeResources" not in z.namelist(): sys.exit("Missing app signature resources")
    info = plistlib.loads(z.read(plists[0]))
    exe = contents + "MacOS/" + info["CFBundleExecutable"]
    if not z.getinfo(exe).external_attr >> 16 & stat.S_IXUSR: sys.exit("App executable bit missing")
    if not any(n.startswith(contents + "Resources/") and n.endswith(".pck") for n in z.namelist()):
        sys.exit("Missing macOS PCK")
    with z.open(exe) as f:
        magic, count = struct.unpack(">II", f.read(8))
        if magic != 0xcafebabe or count != 2: sys.exit("Not a two-slice universal Mach-O")
        cpus = {struct.unpack(">5I", f.read(20))[0] for _ in range(count)}
        if cpus != {0x01000007, 0x0100000c}: sys.exit("Missing x86_64 or arm64 slice")
PY
# Verify the actual compressed files, their inner executables, and every stored
# PCK entry before extraction. No test/source scene may ship in any PCK.
python3 "$root/tools/ci/test-pack-parity.py"
python3 "$root/tools/ci/verify-desktop-archives.py" "$work/packages" --report "$work/archive-verification.json"
# Start the executable from the DISTRIBUTED archive with an empty HOME/CWD,
# never the editor or repository. A broken or missing PCK must fail the build.
tar -C "$work/unpacked" -xzf "$work/packages/$lin"
# All three validated PCKs must be identical. Audit the actual extracted
# archive resource set and per-asset provenance before publishing.
python3 "$root/tools/ci/audit-packed-assets.py" "$work/unpacked/PURRITUAL.pck" --source-root "$root" --report "$work/asset-license-audit.json"
(cd "$work/empty" && checked boot timeout 90s env HOME="$work/test-home" \
  XDG_DATA_HOME="$work/test-home/data" XDG_CONFIG_HOME="$work/test-home/config" XDG_CACHE_HOME="$work/test-home/cache" \
  "$work/unpacked/PURRITUAL" --headless --fixed-fps 60 --quit-after 600)
# Separately exercise genuine packed gameplay/UI through an external same-version
# host. This script is never in the distributed PCK. Use an isolated profile
# and pre-read guide preference; no --dev, scene fixture or source project.
pack_home="$work/packed-input-home"
pack_user="$pack_home/data/godot/app_userdata/PURRITUAL 3D Slice"
mkdir -p "$pack_home/home" "$pack_user"
touch "$pack_user/.disposable-pack-probe"
printf '[guide]\nseen=true\n' > "$pack_user/first_run_guide.cfg"
printf '[interface]\nlanguage="en"\n' > "$pack_user/language.cfg"
for stage in first relaunch; do
  (cd "$work/empty"
    [[ -z $(find . -mindepth 1 -print -quit) ]]
    checked "pack-$stage" timeout 180s env HOME="$pack_home/home" \
      XDG_DATA_HOME="$pack_home/data" XDG_CONFIG_HOME="$pack_home/config" XDG_CACHE_HOME="$pack_home/cache" \
      PURRITUAL_PACK_USER="$pack_user" PURRITUAL_PACK_EMPTY="$work/empty" \
      "$godot" --headless --path . --main-pack "$work/unpacked/PURRITUAL.pck" \
      --script "$root/tools/ci/probe-packaged-linux.gd" --fixed-fps 60 --quit-after 6000 -- \
      "--pack-revision=${revision:0:12}" "--pack-stage=$stage")
  grep -Fq "RESULT: ALL PASS ($stage), packed input host" "$work/pack-$stage.log"
done
for f in "$lin" "$win" "$mac"; do mv "$work/packages/$f" "$out/$f"; done
cp "$work/archive-verification.json" "$out/archive-verification.json"
cp "$work/asset-license-audit.json" "$out/asset-license-audit.json"
(cd "$out" && sha256sum "$lin" "$win" "$mac" | tee SHA256SUMS)
