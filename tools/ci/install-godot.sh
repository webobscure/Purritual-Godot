#!/usr/bin/env bash
# Install into an isolated runner directory. Only the editor and selected desktop
# templates are cached; never cache the TPZ, project assets, or user:// data.
set -euo pipefail
: "${XDG_DATA_HOME:?Set a dedicated XDG_DATA_HOME first}"
version=4.7.2
base="https://github.com/godotengine/godot-builds/releases/download/${version}-stable"
editor="Godot_v${version}-stable_linux.x86_64"
archive="Godot_v${version}-stable_export_templates.tpz"
dest="$XDG_DATA_HOME/godot/export_templates/${version}.stable"
mkdir -p "$dest" "$XDG_DATA_HOME/bin"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
fetch() {
  curl --proto '=https' --tlsv1.2 --fail --location --silent --show-error \
    --retry 3 --retry-all-errors --connect-timeout 20 --max-time 600 -o "$1" "$base/$1"
  printf '%s  %s\n' "$2" "$1" | sha256sum --check --strict -
}
fetch "$editor.zip" cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4
unzip -p "$editor.zip" "$editor" > "$XDG_DATA_HOME/bin/godot"
chmod 0755 "$XDG_DATA_HOME/bin/godot"
fetch "$archive" f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011
unzip -j -q -o "$archive" -d "$dest" 'templates/version.txt' 'templates/macos.zip' \
  'templates/linux_release.x86_64' 'templates/windows_release_x86_64.exe'
test "$(<"$dest/version.txt")" = "${version}.stable"
"$XDG_DATA_HOME/bin/godot" --version
