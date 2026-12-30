#!/usr/bin/env python3
"""Verify the exact distributed desktop archive bytes, never the source tree.

No platform executable is run here. The Godot 4.7.2 pack v4 parser checks
directory, bounds and each stored entry's MD5 in all three actual PCKs.
Linux native-input execution is a separate external check.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import pathlib
import plistlib
import re
import stat
import struct
import tarfile
import zipfile

LINUX = "PURRITUAL-Linux-x86_64.tar.gz"
WINDOWS = "PURRITUAL-Windows-x86_64.zip"
MACOS = "PURRITUAL-macOS-universal.zip"
MAX_MEMBER = 512 * 1024 * 1024
MAX_ARCHIVE_EXPANSION = 2 * 1024 * 1024 * 1024
MAX_MEMBERS = 10000
REQUIRED_PCK = {
    "project.binary",
    ".godot/global_script_class_cache.cfg",
    ".godot/uid_cache.bin",
    "scenes/world/ritual_clearing.tscn.remap",
    "scenes/entities/player.tscn.remap",
    "scenes/entities/cat.tscn.remap",
    "scenes/entities/enemy.tscn.remap",
    "scripts/core/report_build.gd.remap",
    "scripts/core/report_build.gdc",
    "scripts/core/input_setup.gd.remap",
    "scripts/ui/pause_menu.gd.remap",
    "scripts/ui/hud.gd.remap",
    "scripts/ui/run_report_card.gd.remap",
    "scripts/i18n/language.gd.remap",
    "scripts/i18n/ru.po",
}
DEV_RUNTIME = {
    "enemy_concept_view", "feral_combat_adapter", "feral_combat_pose",
    "feral_hit_impulse_view", "feral_run_recovery_view", "feral_hit_view",
    "feral_readability_view",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha_bytes(data):
    return hashlib.sha256(data).hexdigest()


def sha_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def safe_name(raw, *, tar=False):
    """Reject ambiguous/absolute/traversing names before reading a member."""
    require(isinstance(raw, str) and raw and "\\" not in raw and "\0" not in raw,
            f"unsafe member name: {raw!r}")
    if tar and raw.startswith("./"):
        raw = raw[2:]
    raw = raw.rstrip("/")
    if tar and raw in ("", "."):
        return "."
    parts = raw.split("/")
    require(bool(raw) and all(part not in ("", ".", "..") for part in parts)
            and not any(":" in part for part in parts), f"unsafe member: {raw!r}")
    return raw


def forbidden(name):
    parts = pathlib.PurePosixPath(name).parts
    lowered = tuple(p.lower() for p in parts)
    if any(p in {"tests", "docs", "tools", "source", "review", ".git", "__pycache__"}
           for p in lowered):
        return True
    if len(lowered) >= 2 and lowered[:2] == ("scenes", "dev"):
        return True
    if len(lowered) >= 3 and lowered[:2] == ("scripts", "dev"):
        stem = lowered[2].split(".", 1)[0]
        if len(lowered) != 3 or stem not in DEV_RUNTIME:
            return True
    if name.lower().endswith((".blend", ".blend1", ".py", ".sh", ".pyc")):
        return True
    return False


def check_pck(data: bytes):
    """Pinned unencrypted PCK v4; Godot stores offsets relative to file_base."""
    require(112 <= len(data) <= MAX_MEMBER, "PCK has invalid size")
    magic, version, major, minor, patch, flags, base, directory = struct.unpack_from(
        "<4s5I2Q", data)
    require((magic, version, major, minor, patch, flags) ==
            (b"GDPC", 4, 4, 7, 2, 2), "unsupported/encrypted or wrong-version PCK")
    require(112 <= base <= directory <= len(data)-4, "PCK directory/base out of bounds")
    count, = struct.unpack_from("<I", data, directory)
    require(0 < count <= 100000, "PCK entry count out of bounds")
    pos = directory + 4
    entries = {}
    ranges = []
    for _ in range(count):
        require(pos + 4 <= len(data), "truncated PCK entry length")
        length, = struct.unpack_from("<I", data, pos)
        pos += 4
        require(0 < length <= 4096 and length % 4 == 0 and
                pos + length + 36 <= len(data), "PCK path/entry bounds")
        raw = data[pos:pos+length]
        path = raw.rstrip(b"\0")
        require(path and b"\0" not in path and len(raw)-len(path) < 4,
                "PCK path padding is invalid")
        name = safe_name(path.decode("utf-8", errors="strict"))
        pos += length
        offset, size, checksum, entry_flags = struct.unpack_from("<QQ16sI", data, pos)
        pos += 36
        start, end = base + offset, base + offset + size
        require(entry_flags == 0 and base <= start <= end <= directory,
                f"unsupported or out-of-bounds PCK entry {name}")
        require(name not in entries and not forbidden(name), f"duplicate/excluded PCK path {name}")
        content = data[start:end]
        require(hashlib.md5(content).digest() == checksum, f"PCK checksum differs: {name}")
        entries[name] = content
        if size:
            ranges.append((start, end, name))
    require(pos == len(data), "unexpected/trailing bytes after PCK directory")
    ranges.sort()
    require(all(a[1] <= b[0] for a, b in zip(ranges, ranges[1:])), "PCK entry extent overlap")
    missing = REQUIRED_PCK - entries.keys()
    require(not missing, "PCK runtime resources missing: " + ", ".join(sorted(missing)))
    # Generated compiled scenes cannot sneak in as hashed .godot files:
    # each must have a genuine shipped scene remap and vice versa.
    scene_targets = set()
    # Exceptional original runtime material compiled to a .res by Godot. Never
    # permit arbitrary .res files, nor count this as an exported scene.
    material_paths = {"assets/models/processional/thief/hide.tres.remap": "hide",
                      "assets/models/processional/fast/ash.tres.remap": "ash",
                      "assets/models/great_one/oracle/standing/oracle_surface_tree.tres.remap": "oracle_surface_tree"}
    material_targets = set()
    scripts = {}
    for name, content in entries.items():
        require(not name.lower().endswith(".tres.remap") or name in material_paths,
                f"unapproved compiled material remap: {name}")
        if name.endswith((".gd.remap", ".tscn.remap")) or name in material_paths:
            matches = re.findall(rb'^path="res://([^"\r\n]+)"', content, flags=re.MULTILINE)
            require(len(matches) == 1, f"invalid remap {name}")
            target = safe_name(matches[0].decode("utf-8", errors="strict"))
            require(target in entries and not forbidden(target), f"missing remap target {target}")
            if name.endswith(".gd.remap"):
                require(target == name.removesuffix(".gd.remap") + ".gdc",
                        f"script remap mismatch {name}")
            elif name in material_paths:
                suffix = re.escape(material_paths[name])
                require(re.fullmatch(r"\.godot/exported/[0-9]+/export-[0-9a-f]{32}-" + suffix + r"\.res", target)
                        and entries[target][:4] in (b"RSRC", b"RSCC"),
                        f"compiled material mismatch {name}")
                if name.endswith("/oracle_surface_tree.tres.remap"):
                    digest=hashlib.md5(('res://'+name.removesuffix('.remap')).encode('utf-8')).hexdigest()
                    require(target.endswith('/export-'+digest+'-oracle_surface_tree.res'), 'standing Oracle topology remap mismatch')
                require(target not in material_targets and target not in scene_targets,
                        f"duplicate compiled resource target: {target}")
                material_targets.add(target)
            else:
                require(target.startswith(".godot/exported/") and target.endswith(".scn"),
                        f"scene remap mismatch {name}")
                require(target not in scene_targets and target not in material_targets,
                        f"duplicate compiled resource target: {target}")
                scene_targets.add(target)
        if name.endswith(".gdc"):
            require(name.removesuffix(".gdc") + ".gd.remap" in entries,
                    f"orphan compiled script {name}")
            scripts[name] = sha_bytes(content)
        if name.startswith(".godot/"):
            require(name in {".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin"}
                    or name.startswith((".godot/exported/", ".godot/imported/")),
                    f"unexpected editor cache {name}")
        if name.endswith(".import"):
            matches = re.findall(rb'^path(?:\.[A-Za-z0-9_]+)?="res://([^"\r\n]+)"',
                                 content, flags=re.MULTILINE)
            require(matches and all(safe_name(x.decode("utf-8")) in entries for x in matches),
                    f"missing imported asset remap target {name}")
    generated = {name for name in entries if name.startswith(".godot/exported/")}
    require(generated == scene_targets | material_targets, "orphan or missing exported scene/approved material")
    return {
        "sha256": sha_bytes(data), "bytes": len(data), "entries": count,
        "compiled_scripts": len(scripts), "compiled_scenes": len(scene_targets),
        "script_manifest_sha256": sha_bytes(json.dumps(scripts, sort_keys=True,
                                                     separators=(",", ":")).encode()),
        "script_digests": scripts,
    }


def check_elf(blob):
    require(len(blob) > 64 and blob[:7] == b"\x7fELF\x02\x01\x01", "not ELF64 little endian")
    etype, machine, version = struct.unpack_from("<HHI", blob, 16)
    entry, phoff = struct.unpack_from("<QQ", blob, 24)
    ehsize, phentsize, phnum = struct.unpack_from("<HHH", blob, 52)
    require(etype in (2, 3) and machine == 62 and version == 1 and entry > 0
            and ehsize == 64 and phentsize == 56 and 0 < phnum <= 1024
            and phoff >= 64 and phoff + phentsize*phnum <= len(blob),
            "invalid Linux x86_64 executable/program headers")
    return ["x86_64"]


def check_pe(blob):
    require(len(blob) > 256 and blob[:2] == b"MZ", "missing Windows DOS header")
    peoff, = struct.unpack_from("<I", blob, 0x3c)
    require(64 <= peoff <= len(blob)-24 and blob[peoff:peoff+4] == b"PE\0\0",
            "invalid PE signature/offset")
    machine, count, _, _, _, optlen, characteristics = struct.unpack_from("<HHIIIHH", blob, peoff+4)
    start = peoff+24
    require(machine == 0x8664 and 0 < count <= 96 and 112 <= optlen <= 4096
            and characteristics & 2 and not characteristics & 0x2000 and
            start+optlen+40*count <= len(blob), "not an AMD64 PE executable")
    require(struct.unpack_from("<H", blob, start)[0] == 0x20b and
            struct.unpack_from("<I", blob, start+16)[0] != 0,
            "not a PE32+ executable with entry point")
    for pos in range(start+optlen, start+optlen+40*count, 40):
        size, offset = struct.unpack_from("<II", blob, pos+16)
        require(not size or (offset > 0 and offset+size <= len(blob)), "PE section outside member")
    return ["x86_64"]


def check_mach_fat(blob):
    require(len(blob) > 48 and blob[:4] == b"\xca\xfe\xba\xbe",
            "not a universal Mach-O FAT32")
    count, = struct.unpack_from(">I", blob, 4)
    require(count == 2, "expected exactly two Mach-O architectures")
    slices = []
    mapping = {0x01000007: "x86_64", 0x0100000c: "arm64"}
    for i in range(count):
        cpu, subtype, off, size, align = struct.unpack_from(">5I", blob, 8+20*i)
        require(cpu in mapping and 48 <= off < len(blob) and 32 <= size <= len(blob)-off and
                align <= 30 and off % (1 << align) == 0, "invalid fat slice extent or CPU")
        # Inspect actual inner Mach-O, not only an asserted fat table tag.
        magic, actual_cpu, actual_subtype, filetype, ncmds, commands_size, _, _ = struct.unpack_from(
            "<8I", blob, off)
        require(magic == 0xfeedfacf and actual_cpu == cpu and
                filetype == 2 and 0 < ncmds <= 4096 and 8*ncmds <= commands_size <= size-32,
                "fat table does not match an executable 64-bit Mach-O slice")
        cmd_pos = off+32
        for _ in range(ncmds):
            require(cmd_pos+8 <= off+32+commands_size, "truncated Mach-O load command")
            _, command_size = struct.unpack_from("<II", blob, cmd_pos)
            require(command_size >= 8 and cmd_pos+command_size <= off+32+commands_size,
                    "invalid Mach-O load command extent")
            cmd_pos += command_size
        require(cmd_pos == off+32+commands_size, "Mach-O load command length mismatch")
        slices.append((off, off+size, cpu, subtype, actual_subtype))
    slices.sort()
    require(slices[0][1] <= slices[1][0] and {s[2] for s in slices} == set(mapping),
            "overlapping or missing Intel/Apple silicon slices")
    return sorted(mapping[s[2]] for s in slices)


def tar_linux(path):
    # Explicitly read compressed stream to its CRC trailer before member access.
    total = 0
    with gzip.open(path, "rb") as stream:
        for block in iter(lambda: stream.read(1024*1024), b""):
            total += len(block)
            require(total <= MAX_ARCHIVE_EXPANSION, "Linux archive expands beyond bound")
    with tarfile.open(path, "r:gz") as archive:
        members = {}
        for member in archive:
            name = safe_name(member.name, tar=True)
            require(member.isfile() or member.isdir(), f"unexpected Linux member type {name}")
            if member.isdir():
                require(name == ".", f"unexpected Linux package directory {name}")
                continue
            require(name not in members and not forbidden(name) and 0 <= member.size <= MAX_MEMBER,
                    f"unsafe Linux package member {name}")
            require(name in {"PURRITUAL", "PURRITUAL.pck"} or
                    ("/" not in name and name.endswith(".so")), f"unexpected Linux member {name}")
            members[name] = member
            require(len(members) <= MAX_MEMBERS, "Linux member limit")
        require({"PURRITUAL", "PURRITUAL.pck"} <= members.keys(), "missing sibling Linux executable/PCK")
        require(members["PURRITUAL"].mode & stat.S_IXUSR, "Linux executable bit missing")
        exe = archive.extractfile(members["PURRITUAL"]).read()
        pack = archive.extractfile(members["PURRITUAL.pck"]).read()
        return exe, pack, check_elf(exe), sorted(members)


def zip_members(archive):
    members = {}
    total = 0
    for member in archive.infolist():
        name = safe_name(member.filename)
        require(name not in members and not forbidden(name), f"duplicate/excluded ZIP member {name}")
        mode = member.external_attr >> 16
        require(not stat.S_ISLNK(mode) and (not stat.S_IFMT(mode) or
                stat.S_ISREG(mode) or stat.S_ISDIR(mode)), f"unsupported ZIP member type {name}")
        require(not member.flag_bits & 1 and 0 <= member.file_size <= MAX_MEMBER,
                f"encrypted/outsize ZIP member {name}")
        total += member.file_size
        require(total <= MAX_ARCHIVE_EXPANSION and len(members) < MAX_MEMBERS, "ZIP expansion/member limit")
        members[name] = member
    require(archive.testzip() is None, "ZIP member CRC failure")
    return members


def zip_windows(path):
    with zipfile.ZipFile(path) as archive:
        members = zip_members(archive)
        require({"PURRITUAL.exe", "PURRITUAL.pck"} <= members.keys(),
                "missing sibling Windows executable/PCK")
        require(all(name in ("PURRITUAL.exe", "PURRITUAL.pck") or
                    ("/" not in name and name.lower().endswith(".dll") and not m.is_dir())
                    for name, m in members.items()), "unexpected Windows archive member")
        exe, pack = (archive.read(members[name]) for name in ("PURRITUAL.exe", "PURRITUAL.pck"))
        return exe, pack, check_pe(exe), sorted(members)


def zip_macos(path):
    with zipfile.ZipFile(path) as archive:
        members = zip_members(archive)
        roots = {name.split("/")[0] for name in members}
        require(len(roots) == 1 and next(iter(roots)).endswith(".app"), "expected one top-level macOS app")
        contents = next(iter(roots))+"/Contents/"
        required = {contents+"Info.plist", contents+"_CodeSignature/CodeResources"}
        require(required <= members.keys(), "missing macOS plist/signature resources")
        info = plistlib.loads(archive.read(members[contents+"Info.plist"]))
        require(info.get("CFBundlePackageType") == "APPL" and
                info.get("CFBundleIdentifier") == "com.webobscure.purritual", "wrong macOS bundle metadata")
        exe_name = safe_name(info["CFBundleExecutable"])
        require("/" not in exe_name, "invalid bundle executable name")
        exe_path = contents+"MacOS/"+exe_name
        pack_path = contents+"Resources/"+exe_name+".pck"
        packs = [n for n in members if n.startswith(contents+"Resources/") and n.endswith(".pck")]
        require(exe_path in members and packs == [pack_path], "missing/ambiguous macOS executable or matching PCK")
        require((members[exe_path].external_attr >> 16) & stat.S_IXUSR, "macOS executable bit missing")
        require(members[contents+"_CodeSignature/CodeResources"].file_size > 0,
                "empty macOS signature resources")
        exe, pack = archive.read(members[exe_path]), archive.read(members[pack_path])
        return exe, pack, check_mach_fat(exe), sorted(members)


def verify(directory: pathlib.Path, *, expected=None):
    results = {}
    script_manifests = []
    for platform, name, reader in (
        ("linux", LINUX, tar_linux), ("windows", WINDOWS, zip_windows), ("macos", MACOS, zip_macos)
    ):
        path = directory/name
        require(path.is_file() and 0 < path.stat().st_size <= MAX_ARCHIVE_EXPANSION, f"missing/outsize {name}")
        initial_sha = sha_file(path)
        if expected is not None:
            require(expected.get(name) == initial_sha, f"provided archive SHA mismatch {name}")
        exe, pack, arch, members = reader(path)
        result = check_pck(pack)
        script_manifests.append(result.pop("script_digests"))
        # Bind the actual inspected archive bytes, not a mutable/sibling build.
        require(initial_sha == sha_file(path), f"archive changed during verification: {name}")
        results[platform] = {
            "archive": name, "archive_sha256": initial_sha, "archive_bytes": path.stat().st_size,
            "executable_sha256": sha_bytes(exe), "executable_bytes": len(exe),
            "architectures": arch, "archive_members": members, "pck": result,
        }
    require(script_manifests[0] == script_manifests[1] == script_manifests[2],
            "compiled runtime scripts differ across distributed platforms")
    # Only the Linux pack is booted and provenance-audited downstream.
    # Do not let a valid, differently packaged model/texture/translation on
    # another platform inherit that result merely because scripts matched.
    hashes = {platform: result["pck"]["sha256"] for platform, result in results.items()}
    require(len(set(hashes.values())) == 1,
            "runtime PCK differs across desktop exports: " +
            ", ".join(f"{platform}={digest}" for platform, digest in hashes.items()))
    return {"schema": 1, "platforms": results,
            "same_compiled_scripts": True, "identical_pcks": True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("packages", type=pathlib.Path)
    parser.add_argument("--expected-sha", type=pathlib.Path,
                        help="optional JSON map of expected exact archive name -> SHA256")
    parser.add_argument("--report", type=pathlib.Path, required=True)
    args = parser.parse_args()
    expected = json.loads(args.expected_sha.read_text()) if args.expected_sha else None
    data = verify(args.packages, expected=expected)
    args.report.write_text(json.dumps(data, indent=2, sort_keys=True)+"\n")
    for key, result in data["platforms"].items():
        print(f"PACKAGED {key}: {result['archive_sha256']} architectures={','.join(result['architectures'])} "
              f"PCK={result['pck']['sha256']} entries={result['pck']['entries']}")
    print("PACKAGED compiled script manifests match; identical PCKs:", data["identical_pcks"])


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, struct.error, zipfile.BadZipFile, tarfile.TarError) as error:
        raise SystemExit(f"Archive verification failed: {error}") from None
