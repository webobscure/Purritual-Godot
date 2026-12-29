#!/usr/bin/env python3
"""Exercise the cross-platform PCK policy, separately from archive format tests."""
import hashlib
import importlib.util
import pathlib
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


def main():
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
