#!/bin/sh
# Turns a decrypted Geometry Dash 2.2091 IPA into one that runs on iOS 10+.
# usage: sh patch_ipa.sh input.ipa output.ipa [directory_with_dylibs]
# needs: python3, ldid, zip, unzip
set -eu
[ $# -ge 2 ] || { echo "usage: sh patch_ipa.sh input.ipa output.ipa [dylib_dir]" >&2; exit 1; }
HERE=$(cd "$(dirname "$0")" && pwd)
IN=$1
OUT=$2
LIBS=${3:-$HERE/build}
command -v ldid >/dev/null || { echo "error: ldid is required" >&2; exit 1; }
for lib in libgdsys.dylib libgdobj.dylib; do
    [ -f "$LIBS/$lib" ] || { echo "error: $LIBS/$lib not found, run build.sh first" >&2; exit 1; }
done

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
unzip -q "$IN" -d "$WORK/ipa"
APP=$(find "$WORK/ipa/Payload" -mindepth 1 -maxdepth 1 -type d -name '*.app' | head -n 1)
[ -n "$APP" ] || { echo "error: no Payload/*.app in the IPA" >&2; exit 1; }
EXE=$(python3 -c 'import plistlib,sys; print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$APP/Info.plist")

# Save the entitlements before the file is modified.
ldid -e "$APP/$EXE" > "$WORK/ent.plist"
python3 "$HERE/patch.py" "$APP/$EXE" all "$WORK/patchlog.json"
cp "$LIBS/libgdsys.dylib" "$LIBS/libgdobj.dylib" "$APP/"

# Set MinimumOSVersion to 10.0, keeping the plist format (binary or XML).
python3 - "$APP/Info.plist" <<'PY'
import plistlib, sys
path = sys.argv[1]
with open(path, "rb") as handle:
    raw = handle.read()
info = plistlib.loads(raw)
info["MinimumOSVersion"] = "10.0"
fmt = plistlib.FMT_BINARY if raw.startswith(b"bplist") else plistlib.FMT_XML
with open(path, "wb") as handle:
    handle.write(plistlib.dumps(info, fmt=fmt, sort_keys=False))
PY

ldid -S "$APP/libgdsys.dylib"
ldid -S "$APP/libgdobj.dylib"
if [ -s "$WORK/ent.plist" ]; then
    ldid "-S$WORK/ent.plist" "$APP/$EXE"
else
    ldid -S "$APP/$EXE"
fi
chmod +x "$APP/$EXE"

mkdir -p "$(dirname "$OUT")"
OUT_ABS=$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")
rm -f "$OUT_ABS"
(cd "$WORK/ipa" && zip -qry "$OUT_ABS" .)
[ ! -f "$WORK/patchlog.json" ] || cp "$WORK/patchlog.json" "$OUT_ABS.patchlog.json"
echo "Wrote $OUT"
