#!/bin/bash
# Fetches and builds the engine the game runs on: KiriKit (github.com/OWCramer/KiriKit,
# MPL-2.0), which is krkr2's KiriKiri core with an environment of its own for iOS, at a
# pinned commit and with this repository's changes: engine/patches/kirikit.patch to KiriKit
# itself, engine/patches/krkr2.patch to the core it fetches.
# Everything goes to engine/Vendor (not in git). Needs a Mac with Xcode, CMake, Ninja and
# Bison 3.8 or newer (brew install cmake ninja bison); the script finds Homebrew's Bison.
#
#   engine/build.sh ios      # engine/Vendor/ShioriKrkr.xcframework, for the app (device and simulator)
#   engine/build.sh macos    # KiriKit's test harness for a Mac, engine/Vendor/KiriKit/build/shiorikrkr/macos/shiorikrkr-harness
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
VENDOR="$HERE/Vendor"
WHAT="${1:-ios}"

KIRIKIT_URL=https://github.com/OWCramer/KiriKit
KIRIKIT_COMMIT=c1393f79f669cbe801c71af08ff6e8ed8ab5e72d   # 2026-11-01
# Shiori (MPL-2.0) is fetched for its FFmpeg build scripts only (LGPL build, films).
SHIORI_URL=https://github.com/OWCramer/shiori
SHIORI_COMMIT=d337d85d874b2dd7ad420707001b76da06843757    # 2026-11-01

checkout() { # dir url commit [patch]
    local dir=$1 url=$2 commit=$3 patch=${4:-}
    if [ ! -d "$dir/.git" ]; then
        mkdir -p "$dir"
        git -C "$dir" init -q
        git -C "$dir" remote add origin "$url"
    fi
    if [ "$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null || true)" != "$commit" ]; then
        git -C "$dir" fetch -q --depth 1 origin "$commit"
        git -C "$dir" checkout -q -f FETCH_HEAD
    fi
    if [ -n "$patch" ]; then
        # The patch is applied to the files as the commit has them, every time.
        git -C "$dir" checkout -q -f HEAD -- .
        git -C "$dir" apply --whitespace=nowarn "$patch"
    fi
}

# KiriKit's fetch puts the core back as it was and applies KiriKit's own changes, every time;
# this repository's changes to the core go on top.
fetch_core() { # slices...
    Scripts/krkr2/fetch.sh "$@"
    git -C Vendor/krkr2 apply --whitespace=nowarn "$HERE/patches/krkr2.patch"
}

for dir in /opt/homebrew/opt/bison/bin /usr/local/opt/bison/bin; do
    [ -x "$dir/bison" ] && PATH="$dir:$PATH"
done
export PATH
case "$(bison --version | head -1)" in
    *" 3."[89]*|*" 3."[1-9][0-9]*|*" "[4-9].*) ;;
    *) echo "Bison 3.8 or newer is needed (brew install bison); found: $(bison --version | head -1)" >&2; exit 1 ;;
esac

mkdir -p "$VENDOR"
checkout "$VENDOR/KiriKit" "$KIRIKIT_URL" "$KIRIKIT_COMMIT" "$HERE/patches/kirikit.patch"
checkout "$VENDOR/shiori" "$SHIORI_URL" "$SHIORI_COMMIT"
export SHIORI_FFMPEG="$VENDOR/shiori"
[ -d "$VENDOR/shiori/Vendor/ffmpeg" ] || (cd "$VENDOR/shiori" && Scripts/ffmpeg/fetch-ffmpeg.sh)

cd "$VENDOR/KiriKit"
case "$WHAT" in
macos)
    fetch_core arm64-osx
    # A CMake cache made with the system's old Bison keeps naming it.
    grep -qs '/usr/bin/bison' build/shiorikrkr/macos/CMakeCache.txt && rm -rf build/shiorikrkr/macos
    Scripts/krkr2/build-framework.sh macos
    ;;
ios)
    [ -d "$VENDOR/shiori/Vendor/ShioriFFmpeg.xcframework" ] || (cd "$VENDOR/shiori" && Scripts/ffmpeg/build-ios-ffmpeg.sh)
    fetch_core arm64-ios-simulator arm64-ios
    for slice in simulator device; do
        grep -qs '/usr/bin/bison' "build/shiorikrkr/$slice/CMakeCache.txt" && rm -rf "build/shiorikrkr/$slice"
    done
    Scripts/krkr2/build-framework.sh simulator device
    rm -rf "$VENDOR/ShioriKrkr.xcframework"
    cp -R Vendor/ShioriKrkr.xcframework "$VENDOR/ShioriKrkr.xcframework"
    echo "== $VENDOR/ShioriKrkr.xcframework"
    # The licences of everything the engine is built from, for the app to carry (the folder
    # "licenses" in the app; app/Resources/ThirdPartyNotices.txt names them).
    rm -rf "$VENDOR/licenses"
    mkdir -p "$VENDOR/licenses"
    cp LICENSE "$VENDOR/licenses/KiriKit.txt"
    cp Vendor/krkr2/LICENSE "$VENDOR/licenses/krkr2.txt"
    [ -f Vendor/krkrsdl3/LICENSE ] && cp Vendor/krkrsdl3/LICENSE "$VENDOR/licenses/krkrsdl3.txt"
    for plugin in Vendor/upstream-plugins/wamsoft/*; do
        for name in LICENSE LICENSE.txt license.txt; do
            [ -f "$plugin/$name" ] && cp "$plugin/$name" "$VENDOR/licenses/wamsoft-$(basename "$plugin").txt"
        done
    done
    cp "$VENDOR/shiori/Vendor/ffmpeg/COPYING.LGPLv2.1" "$VENDOR/licenses/FFmpeg.txt"
    for copyright in Vendor/krkr2-deps/arm64-ios/arm64-ios/share/*/copyright; do
        cp "$copyright" "$VENDOR/licenses/$(basename "$(dirname "$copyright")").txt"
    done
    ls "$VENDOR/licenses" | tr '\n' ' '
    echo
    ;;
*)
    echo "usage: engine/build.sh ios|macos" >&2
    exit 2
    ;;
esac
