#!/usr/bin/env python3
"""Bundle only offline instructions and exact archive identities, without re-packaging binaries."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import tarfile
import zipfile

PLATFORMS = (
    ("PURRITUAL-Windows-x86_64.zip", "Windows", ["x86_64"]),
    ("PURRITUAL-Linux-x86_64.tar.gz", "Linux", ["x86_64"]),
    ("PURRITUAL-macOS-universal.zip", "macOS", ["x86_64", "arm64"]),
)
DOCS = ("START_RU.md", "START_EN.md", "PLAYTEST_RU.md", "PLAYTEST_EN.md", "FEEDBACK.txt")

def sha256(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()

def archive_members(path):
    if path.name.endswith(".zip"):
        with zipfile.ZipFile(path) as archive:
            return [{"path": f.filename, "bytes": f.file_size} for f in archive.infolist() if not f.is_dir()]
    with tarfile.open(path, "r:gz") as archive:
        return [{"path": f.name, "bytes": f.size} for f in archive.getmembers() if f.isfile()]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("packages", type=Path)
    ap.add_argument("revision", help="Exact public Git commit of the three packages")
    args = ap.parse_args()
    if not re.fullmatch(r"[0-9a-f]{40}", args.revision):
        ap.error("expected an exact lowercase 40-hex source commit")
    packages = args.packages.resolve()
    docs = Path(__file__).resolve().parents[2] / "docs" / "playtest"
    info = {"commit": args.revision, "version_prefix": args.revision[:12], "archives": []}
    for name, platform, arches in PLATFORMS:
        path = packages / name
        if not path.is_file(): raise SystemExit(f"Missing package: {name}")
        entries = archive_members(path)
        if not entries: raise SystemExit(f"Empty package: {name}")
        info["archives"].append({"name": name, "platform": platform, "architectures": arches,
                                 "sha256": sha256(path), "bytes": path.stat().st_size, "members": entries})
    sums = "".join(f"{a['sha256']}  {a['name']}\n" for a in info["archives"])
    out = packages / "PURRITUAL-Playtest-kit.zip"
    staged = out.with_suffix(".zip.new")
    with zipfile.ZipFile(staged, "w", zipfile.ZIP_DEFLATED) as kit:
        for name in DOCS:
            kit.writestr(name, (docs / name).read_bytes())
        kit.writestr("BUILD.json", json.dumps(info, ensure_ascii=False, indent=2) + "\n")
        kit.writestr("SHA256SUMS.txt", sums)
    with zipfile.ZipFile(staged) as kit:
        if kit.testzip() is not None or set(kit.namelist()) != set(DOCS) | {"BUILD.json", "SHA256SUMS.txt"}:
            raise SystemExit("Invalid playtest kit")
    staged.replace(out)
    print(f"PLAYTEST_KIT {out.name} {sha256(out)}")
    print(sums, end="")

if __name__ == "__main__": main()
