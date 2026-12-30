#!/bin/sh
# Builds libgdsys.dylib and libgdobj.dylib into ./build (override with OUT=dir).
#   macOS: sh build.sh                      (uses the Xcode iPhoneOS SDK)
#   Linux: SDK=/path/iPhoneOS10.3.sdk CC=clang-18 LDFLAGS=... sh build.sh
#          (ci/setup.sh shows the exact values)
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-$HERE/build}
if [ -z "${SDK:-}" ]; then
    command -v xcrun >/dev/null || { echo "Set SDK=/path/to/iPhoneOS10.3.sdk" >&2; exit 1; }
    SDK=$(xcrun --sdk iphoneos --show-sdk-path)
fi
CC=${CC:-clang}
mkdir -p "$OUT"
FLAGS="-target arm64-apple-ios10.0 -isysroot $SDK -dynamiclib -Os ${LDFLAGS:-}"
# dyld checks compatibility_version against what the game asks for: 1.0.0 is required.
VERSIONS="-Wl,-compatibility_version,1.0.0 -Wl,-current_version,1.0.0"

$CC $FLAGS $VERSIONS -Wl,-reexport-lSystem \
    -install_name @executable_path/libgdsys.dylib \
    -o "$OUT/libgdsys.dylib" "$HERE/src/chkstk.s"

# Keep -lSystem BEFORE -reexport-lobjc. Otherwise lld binds dyld_stub_binder
# to libobjc and dyld refuses to launch the app.
$CC $FLAGS $VERSIONS -fno-objc-arc -lSystem -Wl,-reexport-lobjc \
    -install_name @executable_path/libgdobj.dylib \
    -o "$OUT/libgdobj.dylib" "$HERE/src/objc_compat.m"

if command -v ldid >/dev/null; then
    ldid -S "$OUT/libgdsys.dylib"
    ldid -S "$OUT/libgdobj.dylib"
else
    echo "Note: ldid not found, sign the dylibs with 'ldid -S' before installing." >&2
fi
echo "Built into $OUT"
