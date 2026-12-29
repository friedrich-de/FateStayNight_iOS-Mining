#!/bin/bash
# Fetches and builds the engine the game runs on: KiriKit (github.com/OWCramer/KiriKit,
# MPL-2.0), which is krkr2's KiriKiri core with an environment of its own for iOS, at a
# pinned commit and with this repository's changes: engine/patches/kirikit.patch to KiriKit
# itself, engine/patches/krkr2.patch to the core it fetches, and engine/sound/shiori_sound.h,
# the arithmetic of the sound output, which KiriKit's mixer includes.
# Everything goes to engine/Vendor (not in git). The Apple builds need a Mac with Xcode, CMake,
# Ninja and Bison 3.8 or newer (brew install cmake ninja bison); the script finds Homebrew's
# Bison. The Android build needs Linux (or a Mac) with the Android NDK, CMake 3.28 or newer,
# Ninja, Bison 3.8, Python 3, make and git; engine/patches/kirikit-android.patch goes on top of
# kirikit.patch there, and engine/android/deps.sh builds the libraries vcpkg builds for Apple.
#
#   engine/build.sh ios      # engine/Vendor/ShioriKrkr.xcframework, for the app (device and simulator)
#   engine/build.sh macos    # KiriKit's test harness for a Mac, engine/Vendor/KiriKit/build/shiorikrkr/macos/shiorikrkr-harness
#   engine/build.sh android  # engine/Vendor/android/<abi>/libShioriKrkr.so for arm64-v8a and x86_64
#                            # (FSN_ANDROID_ABIS="arm64-v8a" for one), and engine/Vendor/licenses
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
if [ "$WHAT" = android ]; then
    # kirikit.patch is staged first, so that "git -C engine/Vendor/KiriKit diff" shows the
    # Android changes alone: that is how kirikit-android.patch is written anew after a change.
    git -C "$VENDOR/KiriKit" add -A
    git -C "$VENDOR/KiriKit" apply --whitespace=nowarn "$HERE/patches/kirikit-android.patch"
else
    checkout "$VENDOR/shiori" "$SHIORI_URL" "$SHIORI_COMMIT"
    export SHIORI_FFMPEG="$VENDOR/shiori"
    [ -d "$VENDOR/shiori/Vendor/ffmpeg" ] || (cd "$VENDOR/shiori" && Scripts/ffmpeg/fetch-ffmpeg.sh)
fi

cd "$VENDOR/KiriKit"
# Beside the mixer that includes it, and out of the tree's own "git add" and "git diff".
grep -qsx 'Engine/environ/shiori_sound.h' .git/info/exclude || { mkdir -p .git/info; echo 'Engine/environ/shiori_sound.h' >> .git/info/exclude; }
cp "$HERE/sound/shiori_sound.h" Engine/environ/shiori_sound.h
case "$WHAT" in
android)
    # KiriKit's fetch of the core and its plug-ins, without vcpkg (the patch lets it stop there).
    KIRIKIT_NO_VCPKG=1 fetch_core
    NDK="${ANDROID_NDK_HOME:-${ANDROID_HOME:-/opt/android-sdk}/ndk/27.3.13750724}"
    [ -f "$NDK/build/cmake/android.toolchain.cmake" ] || { echo "No Android NDK at $NDK (set ANDROID_NDK_HOME)" >&2; exit 1; }
    export ANDROID_NDK_HOME="$NDK"
    # RelWithDebInfo as KiriKit's Apple build and krkr2's own Android build have it (-O2): the
    # level the engine's code is known to run at. The library is stripped below.
    for abi in ${FSN_ANDROID_ABIS:-arm64-v8a x86_64}; do
        "$HERE/android/deps.sh" "$abi"
        out="build/shiorikrkr/android-$abi"
        cmake -S Engine -B "$out" -G Ninja \
            -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
            -DANDROID_ABI="$abi" -DANDROID_PLATFORM=26 -DANDROID_STL=c++_static \
            -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON -DCMAKE_BUILD_TYPE=RelWithDebInfo \
            -DSHIORIKRKR_ANDROID_DEPS="$VENDOR/android-deps/$abi" \
            -DSHIORIKRKR_ANDROID_SOURCES="$HERE/android/shiori_metal_android.cpp"
        cmake --build "$out" -j "${FSN_JOBS:-$(nproc 2>/dev/null || echo 4)}"
        mkdir -p "$VENDOR/android/$abi"
        rm -f "$VENDOR/android/$abi/STUB"
        "$NDK"/toolchains/llvm/prebuilt/*/bin/llvm-strip --strip-unneeded -o "$VENDOR/android/$abi/libShioriKrkr.so" \
            "$out/libShioriKrkr.so"
        echo "== $VENDOR/android/$abi/libShioriKrkr.so"
    done
    # The engine's C interface, beside the libraries: the app's build needs nothing else of KiriKit.
    mkdir -p "$VENDOR/android/include"
    cp Sources/CKiriKit/include/shiorikrkr.h "$VENDOR/android/include/"
    # The licences of everything the engine is built from, for the app to carry.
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
    first="$(echo ${FSN_ANDROID_ABIS:-arm64-v8a} | cut -d ' ' -f 1)"
    cp "$VENDOR/android-deps/$first/licenses/"*.txt "$VENDOR/licenses/"
    ls "$VENDOR/licenses" | tr '\n' ' '
    echo
    ;;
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
    echo "usage: engine/build.sh ios|macos|android" >&2
    exit 2
    ;;
esac
