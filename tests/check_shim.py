#!/usr/bin/env python3
"""Checks that every import of the built dylibs exists on iOS 10.3 and 12.4.

usage: SDKS=/path/to/theos-sdks python3 tests/check_shim.py build/*.dylib
"""
import glob
import os
import sys

import lief
import yaml


class Loader(getattr(yaml, "CSafeLoader", yaml.SafeLoader)):
    pass


Loader.add_multi_constructor("!", lambda loader, suffix, node: loader.construct_mapping(node))


def load_sdk(root):
    libs = {}
    for path in glob.glob(f"{root}/usr/lib/**/*.tbd", recursive=True):
        if os.path.islink(path):
            continue
        with open(path) as handle:
            for doc in yaml.load_all(handle, Loader=Loader):
                if not doc:
                    continue
                lib = libs.setdefault(doc["install-name"], {"symbols": set(), "reexports": set()})
                for section in doc.get("exports") or []:
                    if "arm64" in section.get("archs", []):
                        lib["symbols"].update(section.get("symbols", []))
                        lib["reexports"].update(section.get("re-exports", []))
    return libs


def exported(libs, name, seen=None):
    seen = seen if seen is not None else set()
    if name in seen or name not in libs:
        return set()
    seen.add(name)
    symbols = set(libs[name]["symbols"])
    for child in libs[name]["reexports"]:
        symbols |= exported(libs, child, seen)
    return symbols


failed = False
for version in ("10.3", "12.4"):
    libs = load_sdk(os.path.join(os.environ["SDKS"], f"iPhoneOS{version}.sdk"))
    for path in sys.argv[1:]:
        binary = lief.MachO.parse(path).at(0)
        for binding in binary.dyld_info.bindings:
            if binding.has_symbol and binding.has_library:
                symbol, library = binding.symbol.name, binding.library.name
                if symbol not in exported(libs, library):
                    print(f"iOS {version}: {path}: {symbol} is not exported by {library}")
                    failed = True
sys.exit(1 if failed or len(sys.argv) < 2 else 0)
