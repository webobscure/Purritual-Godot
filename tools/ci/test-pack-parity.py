#!/usr/bin/env python3
"""Exercise the cross-platform PCK policy, separately from archive format tests."""
import hashlib
import importlib.util
import pathlib
import struct
import tempfile
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "archive_verifier", pathlib.Path(__file__).with_name("verify-desktop-archives.py"))
verifier = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verifier)


def simulate(directory, artwork):
    """Model three independently valid exports with the exact same compiled scripts."""
    reports = [{"sha256": hashlib.sha256(payload).hexdigest(),
                "script_digests": {"main.gdc": "same compiled script"}} for payload in artwork]
    parsed = (b"native executable", b"pack", ["x86_64"], [])
    with patch.object(verifier, "tar_linux", return_value=parsed), \
         patch.object(verifier, "zip_windows", return_value=parsed), \
         patch.object(verifier, "zip_macos", return_value=parsed), \
         patch.object(verifier, "check_pck", side_effect=reports):
        return verifier.verify(directory)


def pack(entries):
    """Minimal in-memory PCK v4 fixture; structure only, not a playable game."""
    base = 112
    contents = bytearray(base)
    index = bytearray(struct.pack("<I", len(entries)))
    for name, payload in entries.items():
        name = name.encode()
        name = name.ljust((len(name) + 3) // 4 * 4, b"\0")
        index.extend(struct.pack("<I", len(name)) + name)
        index.extend(struct.pack("<QQ16sI", len(contents)-base, len(payload),
                                 hashlib.md5(payload).digest(), 0))
        contents.extend(payload)
    struct.pack_into("<4s5I2Q", contents, 0, b"GDPC", 4, 4, 7, 2, 2, base, len(contents))
    return bytes(contents + index)


def remap(path):
    return f'[remap]\npath="res://{path}"\n'.encode()


def runtime_fixture():
    entries = {}
    scenes = []
    for name in sorted(verifier.REQUIRED_PCK):
        if name.endswith(".gd.remap"):
            target = name.removesuffix(".gd.remap") + ".gdc"
            entries[name], entries[target] = remap(target), b"GDSC"
        elif name.endswith(".tscn.remap"):
            suffix = pathlib.PurePosixPath(name).name.removesuffix(".tscn.remap")
            target = f".godot/exported/42/export-{hashlib.md5(name.encode()).hexdigest()}-{suffix}.scn"
            entries[name], entries[target] = remap(target), b"RSRC"
            scenes.append(target)
        else:
            entries.setdefault(name, b"fixture")
    return entries, scenes


def material_remap_contract():
    base, scenes = runtime_fixture()
    material = "assets/models/processional/thief/hide.tres.remap"
    target = ".godot/exported/42/export-" + "0"*32 + "-hide.res"
    assert verifier.check_pck(pack(base))["compiled_scenes"] == len(scenes)
    with_material = base | {material: remap(target), target: b"RSRC"}
    assert verifier.check_pck(pack(with_material))["compiled_scenes"] == len(scenes)
    compressed = with_material | {target: b"RSCC"}
    assert verifier.check_pck(pack(compressed))["compiled_scenes"] == len(scenes)
    ash = "assets/models/processional/fast/ash.tres.remap"
    ash_target = ".godot/exported/42/export-" + "1"*32 + "-ash.res"
    with_ash = base | {ash: remap(ash_target), ash_target: b"RSRC"}
    assert verifier.check_pck(pack(with_ash))["compiled_scenes"] == len(scenes)
    both = with_material | {ash: remap(ash_target), ash_target: b"RSCC"}
    assert verifier.check_pck(pack(both))["compiled_scenes"] == len(scenes)


    def rejected(entries, message):
        try:
            verifier.check_pck(pack(entries))
        except ValueError as exc:
            assert message in str(exc), (message, str(exc))
        else:
            raise AssertionError(f"Invalid material/remap accepted: {message}.")

    # Cross-role spoof, wrong compiled name or omitted target is not approved.
    rejected(with_material | {ash: remap(target)}, "material")
    rejected(with_ash | {material: remap(ash_target)}, "material")
    rejected(base | {ash: remap(ash_target)}, "missing remap target")
    rejected(both | {ash_target: b"JUNK"}, "material")

    # Unknown remap adds no orphan: the referenced scene is already accounted
    # for. This must fail independently of the separate asset inventory audit.
    rejected(base | {"assets/fake.tres.remap": remap(scenes[0])}, "unapproved compiled material remap")
    rejected(base | {"assets/fake.TRES.REMAP": remap(scenes[0])}, "unapproved compiled material remap")
    rejected(base | {"scenes/alias.tscn.remap": remap(scenes[0])}, "duplicate compiled resource target")
    rejected(base | {target: b"RSRC"}, "orphan or missing exported")
    rejected(with_material | {target: b"FAKE"}, "compiled material mismatch")
    wrong = target.replace("-hide.res", "-fake.res")
    rejected(base | {material: remap(wrong), wrong: b"RSRC"}, "compiled material mismatch")
    rejected(base | {material: remap(target)}, "missing remap target")
    rejected(base | {material: remap("../outside.res")}, "unsafe member")
    rejected(with_material | {material: remap(target) + remap(target)}, "invalid remap")
    print("PASS: genuine scene/material remaps accepted; fake remap, duplicate target, orphan, header, path and multiple targets rejected.")


def standing_fold_import_contract():
    spec = importlib.util.spec_from_file_location("packed_audit", pathlib.Path(__file__).with_name("audit-packed-assets.py"))
    audit = importlib.util.module_from_spec(spec); spec.loader.exec_module(audit)
    assert len(audit.STANDING_FOLD_ART) == 5
    assert set(audit.STANDING_FOLD_ART) <= audit.HISTORICAL_MISSING
    legacy = "assets/models/great_one/export/great_one.glb.import"
    assert legacy in audit.ASSETS and legacy not in audit.STANDING_FOLD_ART
    def reject(name, paths, files):
        try: audit.check_standing_fold_payload(name, paths, files)
        except ValueError as exc: assert "standing Fold" in str(exc), exc
        else: raise AssertionError(f"Invalid standing Fold role payload accepted: {name}")
    for name in sorted(audit.STANDING_FOLD_ART):
        if name == audit.STANDING_FOLD_MOTION:
            audit.check_standing_fold_payload(name, [], {name:b"RSRC"})
            reject(name, [], {name:b"JUNK"})
            reject(name, [".godot/imported/other.scn"], {name:b"RSRC"})
            continue
        base = pathlib.Path(name.removesuffix(".import")).name
        ext = "scn" if name == audit.STANDING_FOLD_GLTF else "ctex"
        magic = b"RSCC" if ext == "scn" else b"GST2"
        target = f".godot/imported/{base}-{'a'*32}.{ext}"
        other = f".godot/imported/other-role-{'a'*32}.{ext}"
        audit.check_standing_fold_payload(name, [target], {target:magic})
        reject(name, [other], {other:magic})
        reject(name, [target], {target:b"JUNK"})
        reject(name, [target], {})
        reject(name, [target,target], {target:magic})
    print("PASS: standing Fold exact role imports/motion resource accepted; alias, wrong header, missing or duplicate target rejected; legacy historical asset policy preserved.")


def continuous_lunar_import_contract():
    import hashlib
    spec = importlib.util.spec_from_file_location("packed_audit", pathlib.Path(__file__).with_name("audit-packed-assets.py"))
    audit = importlib.util.module_from_spec(spec); spec.loader.exec_module(audit)
    assert len(audit.LUNAR_CONTINUOUS_ART) == 5
    assert set(audit.LUNAR_CONTINUOUS_ART) <= audit.HISTORICAL_MISSING
    assert len(audit.STANDING_FOLD_ART) == 5
    assert not set(audit.LUNAR_CONTINUOUS_ART) & set(audit.STANDING_FOLD_ART)
    assert "assets/models/great_one/export/boss_feline_anatomy.res" in audit.ASSETS
    def reject(name, paths, files):
        try: audit.check_lunar_continuous_payload(name, paths, files)
        except ValueError as exc: assert "continuous Lunar" in str(exc), exc
        else: raise AssertionError(f"Invalid continuous Lunar role payload accepted: {name}")
    for name in sorted(audit.LUNAR_CONTINUOUS_ART):
        source=name.removesuffix(".import")
        base=pathlib.Path(source).name
        ext="scn" if name==audit.LUNAR_CONTINUOUS_GLTF else "ctex"
        magic=b"RSCC" if ext=="scn" else b"GST2"
        digest=hashlib.md5(("res://"+source).encode("utf-8")).hexdigest()
        target=f".godot/imported/{base}-{digest}.{ext}"
        other=f".godot/imported/{base}-{'0'*32}.{ext}"
        audit.check_lunar_continuous_payload(name,[target],{target:magic})
        reject(name,[other],{other:magic}) # Same basename with wrong canonical path hash.
        reject(name,[target],{target:b"JUNK"})
        reject(name,[target],{})
        reject(name,[target,target],{target:magic})
        reject(name,[],{})
    print("PASS: exact continuous Lunar role remap paths and magic; alias, wrong hash/header, missing/duplicate target rejected; standing Fold policy retained.")

def standing_oracle_import_contract():
    import hashlib
    spec = importlib.util.spec_from_file_location("packed_audit", pathlib.Path(__file__).with_name("audit-packed-assets.py"))
    audit = importlib.util.module_from_spec(spec); spec.loader.exec_module(audit)
    assert len(audit.STANDING_ORACLE_ART) == 8
    assert set(audit.STANDING_ORACLE_ART) <= audit.HISTORICAL_MISSING
    assert len(audit.STANDING_FOLD_ART) == len(audit.LUNAR_CONTINUOUS_ART) == 5
    assert not set(audit.STANDING_ORACLE_ART) & (set(audit.STANDING_FOLD_ART) | set(audit.LUNAR_CONTINUOUS_ART))
    assert "assets/models/great_one/oracle/oracle_natural.glb.import" in audit.ASSETS
    def reject(name, paths, files):
        try: audit.check_standing_oracle_payload(name, paths, files)
        except ValueError as exc: assert "standing Oracle" in str(exc), exc
        else: raise AssertionError(f"Invalid standing Oracle role payload accepted: {name}")
    name=audit.STANDING_ORACLE_TREE
    digest=hashlib.md5(('res://'+name.removesuffix('.remap')).encode()).hexdigest()
    good=f'.godot/exported/123/export-{digest}-oracle_surface_tree.res'
    audit.check_standing_oracle_payload(name,[good],{good:b'RSRC'})
    for paths,files in [([],{good:b'RSRC'}),([good],{}),([good],{good:b'GST2'}),([good,good],{good:b'RSRC'}),([good+'X'],{good+'X':b'RSRC'})]:
        reject(name,paths,files)
    for name in sorted(set(audit.STANDING_ORACLE_ART)-{name}):
        source=name.removesuffix(".import")
        base=pathlib.Path(source).name
        ext="scn" if name==audit.STANDING_ORACLE_GLTF else "ctex"
        magic=b"RSCC" if ext=="scn" else b"GST2"
        digest=hashlib.md5(("res://"+source).encode("utf-8")).hexdigest()
        target=f".godot/imported/{base}-{digest}.{ext}"
        other=f".godot/imported/{base}-{'0'*32}.{ext}"
        audit.check_standing_oracle_payload(name,[target],{target:magic})
        reject(name,[other],{other:magic})
        reject(name,[target],{target:b"JUNK"})
        reject(name,[target],{})
        reject(name,[target,target],{target:magic})
        reject(name,[],{})
    print("PASS: exact standing Oracle role remap paths and magic; alias, wrong hash/header, missing/duplicate target rejected; legacy Oracle, Fold and Lunar policy retained.")

def main():
    material_remap_contract()
    standing_fold_import_contract()
    continuous_lunar_import_contract()
    standing_oracle_import_contract()
    with tempfile.TemporaryDirectory() as work:
        root = pathlib.Path(work)
        for package in (verifier.LINUX, verifier.WINDOWS, verifier.MACOS):
            (root/package).write_bytes(b"fixture")
        assert simulate(root, [b"new art"]*3)["identical_pcks"]
        for different in range(3):
            content = [b"new art"]*3
            content[different] = b"old art"
            try:
                simulate(root, content)
            except ValueError as exc:
                assert "runtime PCK differs" in str(exc)
            else:
                raise AssertionError(f"Different content accepted on export {different}.")
    print("PASS: matching release accepted; independently mismatched game data rejected on all three platforms.")


if __name__ == "__main__":
    main()
