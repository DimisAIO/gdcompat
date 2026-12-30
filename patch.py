#!/usr/bin/env python3
"""Patch the load commands of the Geometry Dash 2.2091 iOS executable, in place.

usage: patch.py EXECUTABLE {chkstk|objc|coreservices|all} [LOGFILE]

  chkstk        load libgdsys.dylib instead of libSystem (iOS < 13)
  objc          load libgdobj.dylib instead of libobjc   (iOS < 13)
  coreservices  make CoreServices a weak dependency      (iOS < 12)

Load commands are located by library name. Nothing is written unless every
requested step can be applied.
"""
import hashlib
import json
import os
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
CPU_TYPE_ARM64 = 0x0100000C
LC_LOAD_DYLIB = 0x0C
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_ENCRYPTION_INFO_64 = 0x2C

CORESERVICES = "/System/Library/Frameworks/CoreServices.framework/CoreServices"
RENAMES = {
    "chkstk": ("/usr/lib/libSystem.B.dylib", "@executable_path/libgdsys.dylib",
               "___chkstk_darwin (iOS < 13)"),
    "objc": ("/usr/lib/libobjc.A.dylib", "@executable_path/libgdobj.dylib",
             "objc_opt_* (iOS < 13), objc_alloc_init (iOS < 12.2)"),
}
STEPS = ("chkstk", "objc", "coreservices")


def load_commands(data):
    if len(data) < 32 or struct.unpack_from("<II", data) != (MH_MAGIC_64, CPU_TYPE_ARM64):
        sys.exit("error: expected a thin arm64 Mach-O file")
    offset = 32
    for _ in range(struct.unpack_from("<I", data, 16)[0]):
        cmd, size = struct.unpack_from("<II", data, offset)
        yield offset, cmd, size
        offset += size


def dylibs(data):
    """Yields (command offset, command, name offset, name field size, name)."""
    for offset, cmd, size in load_commands(data):
        if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            start = offset + struct.unpack_from("<I", data, offset + 8)[0]
            name = bytes(data[start:offset + size]).split(b"\0")[0].decode()
            yield offset, cmd, start, offset + size - start, name


def plan(data, step):
    """Returns (file offset, new bytes, reason), or None if nothing to do."""
    found = list(dylibs(data))
    if step == "coreservices":
        for offset, cmd, _, _, name in found:
            if name == CORESERVICES and cmd == LC_LOAD_DYLIB:
                return offset, struct.pack("<I", LC_LOAD_WEAK_DYLIB), "weak CoreServices (iOS < 12)"
        return None
    old, new, reason = RENAMES[step]
    if any(entry[4] == new for entry in found):
        return None
    for _, _, start, room, name in found:
        if name == old:
            if len(new) >= room:
                sys.exit(f"error: no room to write {new}")
            return start, new.encode().ljust(room, b"\0"), reason
    sys.exit(f"error: {old} is not loaded by this executable")


def main():
    if len(sys.argv) not in (3, 4) or sys.argv[2] not in STEPS + ("all",):
        sys.exit(__doc__)
    path, wanted = sys.argv[1], sys.argv[2]
    log_path = sys.argv[3] if len(sys.argv) == 4 else path + ".patchlog.json"
    with open(path, "rb") as handle:
        data = bytearray(handle.read())

    for offset, cmd, _ in load_commands(data):
        if cmd == LC_ENCRYPTION_INFO_64 and struct.unpack_from("<I", data, offset + 16)[0]:
            sys.exit("error: this executable is still encrypted, use a decrypted IPA")

    log = []
    for step in (STEPS if wanted == "all" else (wanted,)):
        change = plan(data, step)
        if change is None:
            print(f"{step}: nothing to do")
            continue
        offset, new, reason = change
        old = bytes(data[offset:offset + len(new)])
        before = hashlib.sha256(data).hexdigest()
        data[offset:offset + len(new)] = new
        log.append({"step": step, "offset": hex(offset), "old": old.hex(), "new": new.hex(),
                    "reason": reason, "sha256_before": before,
                    "sha256_after": hashlib.sha256(data).hexdigest()})
        print(f"{step}: patched at {offset:#x}")

    if log:
        with open(path, "wb") as handle:
            handle.write(data)
        if os.path.exists(log_path):
            with open(log_path) as handle:
                log = json.load(handle) + log
        with open(log_path, "w") as handle:
            json.dump(log, handle, indent=2)


if __name__ == "__main__":
    main()
