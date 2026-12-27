#!/usr/bin/env python3
"""Deliberately corrupt in-memory copies of actual package data, never artifacts."""
import importlib.util
import pathlib
import struct
import sys

spec = importlib.util.spec_from_file_location('desktop_archive_verifier', pathlib.Path(__file__).with_name('verify-desktop-archives.py'))
verify = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verify)


def rejects(label, operation):
    try:
        operation()
    except (ValueError, KeyError, OSError, struct.error) as error:
        print(f'[PASS] {label}: {error}')
    else:
        raise AssertionError(f'Accepted mutation: {label}')


def main(packages):
    for unsafe in ('../outside', '/absolute', 'folder/../escape', 'C:/absolute', 'back\\slash'):
        rejects('unsafe archive name', lambda: verify.safe_name(unsafe))
    exe, pack, _, _ = verify.tar_linux(packages / verify.LINUX)
    exe = bytearray(exe)
    struct.pack_into('<H', exe, 18, 3)
    rejects('wrong ELF machine', lambda: verify.check_elf(exe))
    del exe
    pack = bytearray(pack)
    _, _, _, _, _, _, base, directory = struct.unpack_from('<4s5I2Q', pack)
    count, = struct.unpack_from('<I', pack, directory)
    pos = directory + 4
    payload = excluded = None
    for _ in range(count):
        length, = struct.unpack_from('<I', pack, pos)
        pos += 4
        raw = pack[pos:pos+length].rstrip(b'\0')
        if raw.startswith(b'scripts/') and excluded is None:
            excluded = pos
        pos += length
        offset, size, _, _ = struct.unpack_from('<QQ16sI', pack, pos)
        if size and payload is None:
            payload = base + offset
        pos += 36
    assert payload is not None and excluded is not None
    pack[payload] ^= 1
    rejects('corrupt actual stored PCK entry', lambda: verify.check_pck(bytes(pack)))
    pack[payload] ^= 1
    pack[excluded:excluded+8] = b'tests/a/'
    rejects('forbidden test path in PCK', lambda: verify.check_pck(bytes(pack)))
    del pack
    exe, pack, _, _ = verify.zip_windows(packages / verify.WINDOWS)
    del pack
    exe = bytearray(exe)
    off, = struct.unpack_from('<I', exe, 0x3c)
    struct.pack_into('<H', exe, off+4, 0x014c)
    rejects('PE32+ advertises wrong CPU', lambda: verify.check_pe(exe))
    del exe
    exe, pack, _, _ = verify.zip_macos(packages / verify.MACOS)
    del pack
    exe = bytearray(exe)
    cpu, _, off, _, _ = struct.unpack_from('>5I', exe, 8)
    struct.pack_into('<I', exe, off+4, 0x0100000c if cpu == 0x01000007 else 0x01000007)
    rejects('macOS FAT table valid but inner Mach-O CPU forged', lambda: verify.check_mach_fat(exe))
    print('RESULT: ALL PASS, actual archive mutation tests')


if __name__ == '__main__':
    main(pathlib.Path(sys.argv[1]))
