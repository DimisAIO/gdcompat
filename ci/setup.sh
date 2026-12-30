#!/bin/sh
# Installs the toolchain on an ubuntu-24.04 GitHub runner:
# clang/lld 18, ldid, iOS SDK stubs and the Python packages used by the tests.
set -eu
DEPS=${DEPS:-$PWD/.deps}
LDID_VERSION=v2.1.5-procursus8
LDID_SHA256=d7d8c8b06ec913b2778e3e2e0306b5383e83fafe994a3f8acf25f4a525e2a9e9
SDKS_COMMIT=87295f1333980f7d0d6f69a0c6ba57fa11fe5c6d   # github.com/theos/sdks

sudo apt-get update -qq
sudo apt-get install -y -qq clang-18 lld-18 zip unzip >/dev/null
python3 -m pip install -q --break-system-packages lief==1.0.0 PyYAML==6.0.3 unicorn==2.1.4

mkdir -p "$DEPS/bin"
curl -sSfL -o "$DEPS/bin/ldid" \
    "https://github.com/ProcursusTeam/ldid/releases/download/$LDID_VERSION/ldid_linux_x86_64"
echo "$LDID_SHA256  $DEPS/bin/ldid" | sha256sum -c -
chmod +x "$DEPS/bin/ldid"

git init -q "$DEPS/sdks"
git -C "$DEPS/sdks" remote add origin https://github.com/theos/sdks.git
git -C "$DEPS/sdks" sparse-checkout set iPhoneOS10.3.sdk iPhoneOS12.4.sdk
git -C "$DEPS/sdks" fetch -q --depth 1 --filter=blob:none origin "$SDKS_COMMIT"
git -C "$DEPS/sdks" checkout -q FETCH_HEAD

# Make the settings available to the following workflow steps.
echo "$DEPS/bin" >> "$GITHUB_PATH"
{
    echo "SDKS=$DEPS/sdks"
    echo "SDK=$DEPS/sdks/iPhoneOS10.3.sdk"
    echo "CC=clang-18"
    echo "LDFLAGS=-fuse-ld=/usr/bin/ld64.lld-18 -mlinker-version=705"
} >> "$GITHUB_ENV"
