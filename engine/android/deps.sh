#!/bin/bash
# Builds, for one Android ABI, the static libraries the engine (KiriKit) links: the ones iOS gets
# from vcpkg (KiriKit's Scripts/krkr2/vcpkg.json) at the same versions, and FFmpeg as Shiori's
# scripts configure it for iOS (LGPL, the few demuxers and decoders the games' films need).
#
#   engine/android/deps.sh arm64-v8a
#   engine/android/deps.sh x86_64        # the emulator
#
# Installs into engine/Vendor/android-deps/<abi>/:
#   include/                 the headers (FreeType's as vcpkg lays them out: include/ft2build.h,
#                            include/freetype/; also include/opus, include/plutovg, include/uchardet)
#   lib/*.a                  static, release (-O2, no debug info; FFmpeg with its own -O3, as on
#                            iOS), position-independent; lib/cmake and lib/pkgconfig too, for
#                            find_package(... CONFIG) as KiriKit's CMake does it
#   licenses/<name>.txt      each library's licence, for the app's notices
#   ffmpeg-libs.txt          FFmpeg's static libraries, in link order, one per line (names in lib/)
# Sources go to engine/Vendor/android-src (shared by both ABIs), build trees to
# engine/Vendor/android-build/<abi> (a library's tree and log are kept only if it fails).
# A library already installed for the ABI (its stamp in <prefix>/.stamps names the same version)
# is skipped, so a run after a failure resumes where it stopped.
#
# Needs: git, the Android NDK 27.3.13750724 ($ANDROID_NDK_HOME, default
# $ANDROID_HOME/ndk/27.3.13750724, ANDROID_HOME default /opt/android-sdk), CMake (the SDK's
# $ANDROID_HOME/cmake/3.31.6 if there, else the one on PATH), Ninja, make, and nasm for x86_64's
# assembly (without it the x86_64 build goes without: it is only for the emulator).
# JOBS (default 3) sets the build's parallelism.
set -euo pipefail

ABI=${1:-}
case "$ABI" in
arm64-v8a) ARCH=aarch64; TRIPLE=aarch64-linux-android ;;
x86_64)    ARCH=x86_64;  TRIPLE=x86_64-linux-android ;;
*) echo "usage: $0 arm64-v8a|x86_64" >&2; exit 2 ;;
esac

HERE="$(cd "$(dirname "$0")" && pwd)"
VENDOR="$(dirname "$HERE")/Vendor"
SRC="$VENDOR/android-src"
PREFIX="$VENDOR/android-deps/$ABI"
BUILD="$VENDOR/android-build/$ABI"
API=26
JOBS=${JOBS:-3}

ANDROID_HOME=${ANDROID_HOME:-/opt/android-sdk}
NDK=${ANDROID_NDK_HOME:-$ANDROID_HOME/ndk/27.3.13750724}
NDK_WANTED=27.3.13750724
[ -f "$NDK/build/cmake/android.toolchain.cmake" ] || { echo "No Android NDK at $NDK (set ANDROID_NDK_HOME)" >&2; exit 1; }
NDK_HAVE=$(sed -n 's/^Pkg.Revision *= *//p' "$NDK/source.properties" 2>/dev/null || true)
[ "$NDK_HAVE" = "$NDK_WANTED" ] || echo "warning: NDK $NDK_HAVE at $NDK, the build is pinned to $NDK_WANTED" >&2
case "$(uname -s)" in
Darwin) HOST_TAG=darwin-x86_64 ;;
*)      HOST_TAG=linux-x86_64 ;;
esac
LLVM="$NDK/toolchains/llvm/prebuilt/$HOST_TAG"
if [ -x "$ANDROID_HOME/cmake/3.31.6/bin/cmake" ]; then
    CMAKE="$ANDROID_HOME/cmake/3.31.6/bin/cmake"
    NINJA="$ANDROID_HOME/cmake/3.31.6/bin/ninja"
else
    CMAKE=$(command -v cmake || true)
    NINJA=$(command -v ninja || true)
fi
[ -n "$CMAKE" ] && [ -n "$NINJA" ] || { echo "CMake and Ninja are needed (or the SDK's cmake;3.31.6)." >&2; exit 1; }

# ---------------------------------------------------------------------------------------------
# The pins. Versions are those vcpkg resolves for KiriKit's manifest on iOS: its
# "builtin-baseline" 8e8dfb4ba483886936ded5ca201b500b8d8b0096 (2026-07-14) decides them, not the
# vcpkg checkout (e456309491fd875487bf02b8a0dca76c1b1b00cc, 2026-10-10, whose own ports are
# newer for libpng 1.6.59, opus 1.6.1 and xxhash 0.8.4). Configure options follow the ports'
# portfile.cmake with their default features (FreeType without brotli and bzip2).
# Each line: name  url  tag-or-commit  commit (checked after the fetch)
PINS=(
# zlib 1.3.2 (vcpkg port zlib 1.3.2#1)
"zlib          https://github.com/madler/zlib                 v1.3.2      da607da739fa6047df13e66a2af6b8bec7c2a498"
# libpng 1.6.58 (vcpkg port libpng 1.6.58)
"libpng        https://github.com/pnggroup/libpng             v1.6.58     3061454d980de7d53608f594194cfac722721d2a"
# libjpeg-turbo 3.2.0 (vcpkg port libjpeg-turbo 3.2.0): libjpeg and libturbojpeg
"libjpeg-turbo https://github.com/libjpeg-turbo/libjpeg-turbo 3.2.0       c85e6b905bf237038faa936dab160ebfc5da0344"
# libwebp 1.6.0 (vcpkg port libwebp 1.6.0#2; default features libwebpmux, nearlossless, simd)
"libwebp       https://github.com/webmproject/libwebp         v1.6.0      4fa21912338357f89e4fd51cf2368325b59e9bd9"
# libogg 1.3.6 (vcpkg port libogg 1.3.6#1)
"libogg        https://github.com/xiph/ogg                    v1.3.6      be05b13e98b048f0b5a0f5fa8ce514d56db5f822"
# libvorbis 1.3.7 (vcpkg port libvorbis 1.3.7#4): vorbis, vorbisfile, vorbisenc
"libvorbis     https://github.com/xiph/vorbis                 v1.3.7      0657aee69dec8508a0011f47f3b69d7538e9d262"
# opus 1.5.2 (vcpkg port opus 1.5.2#1)
"opus          https://github.com/xiph/opus                   v1.5.2      ddbe48383984d56acd9e1ab6a090c54ca6b735a6"
# opusfile 0.12+20221121 (vcpkg port opusfile: the commit after v0.12 that vcpkg pins)
"opusfile      https://github.com/xiph/opusfile               9d718345ce03b2fad5d7d28e0bcd1cc69ab2b166 9d718345ce03b2fad5d7d28e0bcd1cc69ab2b166"
# FreeType 2.14.3 (vcpkg port freetype 2.14.3; fetched by vcpkg from gitlab.freedesktop.org,
# here from FreeType's GitHub mirror, same tag and commit)
"freetype      https://github.com/freetype/freetype           VER-2-14-3  0a0221a1347e2f1e07c395263540026e9a0aa7c7"
# plutovg 1.3.3 (vcpkg port plutovg 1.3.3)
"plutovg       https://github.com/sammycage/plutovg           v1.3.3      bbd91f0d06a71491691b36330f29dffa4af87ccf"
# fmt 12.2.0 (vcpkg port fmt 12.2.0)
"fmt           https://github.com/fmtlib/fmt                  12.2.0      1be298e1bd68957e4cd352e1f676f00e07dcfb57"
# spdlog 1.17.0 (vcpkg port spdlog 1.17.0#1, with its two backports below; external fmt)
"spdlog        https://github.com/gabime/spdlog               v1.17.0     79524ddd08a4ec981b7fea76afd08ee05f83755d"
# lz4 1.10.0 (vcpkg port lz4 1.10.0)
"lz4           https://github.com/lz4/lz4                     v1.10.0     ebb370ca83af193212df4dcbadcc5d87bc0de2f0"
# uchardet 0.0.8 (vcpkg port uchardet 0.0.8), freedesktop.org's GitLab; the release tarball
# of www.freedesktop.org if that cannot be reached (UCHARDET_TARBALL below)
"uchardet      https://gitlab.freedesktop.org/uchardet/uchardet.git v0.0.8 ae6302a016088ad07177f86d417b20010053632b"
# xxHash 0.8.3 (vcpkg port xxhash 0.8.3)
"xxhash        https://github.com/Cyan4973/xxHash             v0.8.3      e626a72bc2321cd320e953a0ccf1584cad60f363"
# Oniguruma 6.9.10 (vcpkg port oniguruma 6.9.10)
"oniguruma     https://github.com/kkos/oniguruma              v6.9.10     4ef89209a239c1aea328cf13c05a2807e5c146d1"
# FFmpeg n8.0.3, as Shiori (github.com/OWCramer/shiori at d337d85, Scripts/ffmpeg) fetches it
"ffmpeg        https://github.com/FFmpeg/FFmpeg               n8.0.3      8ae0b34901ba60a802f183ee75a250a9fc3e09a5"
)
UCHARDET_TARBALL=https://www.freedesktop.org/software/uchardet/releases/uchardet-0.0.8.tar.xz
UCHARDET_TARBALL_SHA256=e97a60cfc00a1c147a674b097bb1422abd9fa78a2d9ce3f3fdcc2e78a34ac5f0
# spdlog: the two upstream commits vcpkg's port applies to 1.17.0 (format_string with fmt 12).
SPDLOG_BACKPORTS="1685e694c5cd8328280c48f8b94b1281c17c6fee d5af52d903ed69f96c7350155e94aeff248b31eb"
# Bumped when what prepare_<name> does to a source changes, so prepared sources are redone.
PREPARE_REV=2

# FFmpeg's configuration: Shiori's build-ios-ffmpeg.sh (COMMON) with Android's target.
FFMPEG_CONFIG=(
    --disable-everything --disable-autodetect --disable-programs --disable-doc --disable-network
    --disable-avdevice --disable-avfilter --disable-swscale --disable-swresample --disable-pixelutils
    --disable-debug --enable-static --disable-shared --enable-pic --enable-cross-compile
    --enable-demuxer=asf,mpegps,mpegvideo
    --enable-decoder=wmv1,wmv2,wmv3,vc1,wmav1,wmav2,wmapro,wmalossless,mpeg1video,mpeg2video,mp2,mp3
    --enable-parser=mpegvideo,mpegaudio
)

# ---------------------------------------------------------------------------------------------
pin() { # name -> url ref commit
    local line
    for line in "${PINS[@]}"; do
        set -- $line
        [ "$1" = "$NAME_WANTED" ] && { echo "$2 $3 $4"; return; }
    done
    echo "no pin for $NAME_WANTED" >&2
    return 1
}
srcgit() { # dir git-args... (never falls through to an enclosing repository)
    local dir=$1; shift
    git --git-dir="$dir/.git" --work-tree="$dir" -C "$dir" "$@"
}

# Fetches (if needed) and prepares the source of one library in $SRC/<name>.
get_source() { # name
    local name=$1 url ref commit dir=$SRC/$1 marker=$SRC/.prepared/$1
    read -r url ref commit < <(NAME_WANTED=$name pin)
    local want="$commit $PREPARE_REV" have
    have=$(cat "$marker" 2>/dev/null || true)
    if [ -d "$dir" ] && { [ "$have" = "$want" ] || [ "$have" = "tarball $PREPARE_REV" ]; }; then
        return 0
    fi
    rm -f "$marker"
    echo "-- fetching $name ($ref)"
    if [ "$(srcgit "$dir" rev-parse -q --verify HEAD 2>/dev/null || true)" != "$commit" ]; then
        rm -rf "$dir"
        mkdir -p "$dir"
        git init -q "$dir"
        srcgit "$dir" remote add origin "$url"
        local what=$ref
        [ "$ref" = "$commit" ] || what="refs/tags/$ref"
        if ! srcgit "$dir" fetch -q --depth 1 origin "$what"; then
            if [ "$name" = uchardet ]; then
                rm -rf "$dir"
                fetch_uchardet_tarball "$dir"
                commit=tarball
                want="tarball $PREPARE_REV"
            else
                echo "could not fetch $name from $url" >&2
                return 1
            fi
        else
            srcgit "$dir" -c advice.detachedHead=false checkout -q FETCH_HEAD
            local got
            got=$(srcgit "$dir" rev-parse HEAD)
            [ "$got" = "$commit" ] || { echo "$name: $ref is $got, expected $commit" >&2; return 1; }
        fi
    elif [ -d "$dir/.git" ]; then
        # Back to the commit as it is, before preparing it again.
        srcgit "$dir" checkout -q -f HEAD -- .
        srcgit "$dir" clean -q -fdx
    fi
    if declare -F "prepare_${name//-/_}" >/dev/null; then
        (cd "$dir" && "prepare_${name//-/_}")
    fi
    mkdir -p "$SRC/.prepared"
    echo "$want" > "$marker"
}
fetch_uchardet_tarball() { # dir
    local dir=$1 tmp
    echo "-- uchardet: freedesktop.org's GitLab unreachable, using $UCHARDET_TARBALL"
    tmp=$(mktemp -d)
    curl -sSfL -o "$tmp/u.tar.xz" "$UCHARDET_TARBALL"
    echo "$UCHARDET_TARBALL_SHA256  $tmp/u.tar.xz" | sha256sum -c --quiet -
    mkdir -p "$dir"
    tar -xJf "$tmp/u.tar.xz" -C "$dir" --strip-components=1
    rm -rf "$tmp"
}

# Changes to sources, done once after the fetch (the trees are shared by both ABIs).
# Opus and opusfile take their version from git describe in a git checkout (a shallow clone has
# no tags to describe), else from the file package_version that release tarballs carry (vcpkg
# builds from a tarball): the file is written, and read.
package_version() { # version cmake-file
    echo "PACKAGE_VERSION=\"$1\"" > package_version
    sed -i.orig 's/if(GIT_FOUND AND EXISTS/if(FALSE AND GIT_FOUND AND EXISTS/' "$2"
    rm -f "$2.orig"
    grep -q 'if(FALSE AND GIT_FOUND' "$2"
}
prepare_opus() {
    package_version 1.5.2 cmake/OpusPackageVersion.cmake
}
prepare_opusfile() {
    package_version 0.12+20221121 cmake/OpusFilePackageVersion.cmake
    # As vcpkg's port: the config names its targets file wrongly.
    sed -i.orig 's/opusfileTargets\.cmake/OpusFileTargets.cmake/' cmake/OpusFileConfig.cmake.in
    rm -f cmake/OpusFileConfig.cmake.in.orig
}
prepare_spdlog() {
    local c
    for c in $SPDLOG_BACKPORTS; do
        srcgit . fetch -q --depth 2 origin "$c"
        srcgit . diff "$c^" "$c" | srcgit . apply --whitespace=nowarn
    done
}
prepare_lz4() {
    # vcpkg's target-lz4-lz4.diff: the lz4::lz4 target KiriKit's CMake links.
    cat >> build/cmake/lz4Config.cmake.in <<'EOF'

if(NOT TARGET lz4::lz4)
    add_library(lz4::lz4 INTERFACE IMPORTED)
    set_target_properties(lz4::lz4 PROPERTIES INTERFACE_LINK_LIBRARIES LZ4::lz4_static)
endif()
EOF
}
prepare_libwebp() {
    # vcpkg's 0009-cpufeatures-android.patch: no NDK cpufeatures library (only armv7 uses it).
    awk '
        /^if\(ANDROID\)$/ && !done { skip = 1; print "set(HAVE_CPU_FEATURES_H 0)"; next }
        skip && /^endif\(\)$/ { skip = 0; done = 1; next }
        !skip { print }
    ' CMakeLists.txt > CMakeLists.txt.new
    grep -q 'cpufeatures' CMakeLists.txt.new && { echo "libwebp: cpufeatures block not removed" >&2; return 1; }
    mv CMakeLists.txt.new CMakeLists.txt
}

# ---------------------------------------------------------------------------------------------
CMAKE_ARGS=(
    -G Ninja -DCMAKE_MAKE_PROGRAM="$NINJA" -Wno-dev
    -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake"
    -DANDROID_ABI="$ABI" -DANDROID_PLATFORM=$API -DANDROID_STL=c++_static
    -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON
    -DCMAKE_BUILD_TYPE=Release
    # -g0: the NDK's toolchain adds -g to every configuration.
    -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG -g0" -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG -g0"
    -DBUILD_SHARED_LIBS=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON
    -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include
    -DCMAKE_PREFIX_PATH="$PREFIX" -DCMAKE_FIND_ROOT_PATH="$PREFIX"
    -DBUILD_TESTING=OFF
)
# The zlib and libpng built here, never the NDK's.
ZLIB_ARGS=(-DZLIB_ROOT="$PREFIX" -DZLIB_INCLUDE_DIR="$PREFIX/include" -DZLIB_LIBRARY="$PREFIX/lib/libz.a")
PNG_ARGS=(-DPNG_PNG_INCLUDE_DIR="$PREFIX/include" -DPNG_LIBRARY="$PREFIX/lib/libpng16.a")

cmake_build() { # source-dir cmake-args...
    local src=$1; shift
    local b="$BUILD/$CURRENT"
    rm -rf "$b"
    "$CMAKE" -S "$src" -B "$b" "${CMAKE_ARGS[@]}" "$@"
    "$CMAKE" --build "$b" --parallel "$JOBS"
    "$CMAKE" --install "$b"
}

licence() { # file... (from the library's source) -> licenses/<name>.txt
    local out="$PREFIX/licenses/$CURRENT.txt" f
    mkdir -p "$PREFIX/licenses"
    if [ $# -eq 1 ]; then
        cp "$SRC/$CURRENT/$1" "$out"
    else
        : > "$out"
        for f in "$@"; do
            printf '%s:\n\n' "$(basename "$f")" >> "$out"
            cat "$SRC/$CURRENT/$f" >> "$out"
            printf '\n\n' >> "$out"
        done
    fi
}

build_zlib() {
    cmake_build "$SRC/zlib" -DZLIB_BUILD_TESTING=OFF -DZLIB_BUILD_SHARED=OFF -DZLIB_BUILD_STATIC=ON
    licence LICENSE
}
build_libpng() {
    # Android: vcpkg turns the linker version script off; hardware optimisations stay on.
    cmake_build "$SRC/libpng" "${ZLIB_ARGS[@]}" -DPNG_STATIC=ON -DPNG_SHARED=OFF -DPNG_FRAMEWORK=OFF \
        -DPNG_TESTS=OFF -DPNG_TOOLS=OFF -DSKIP_INSTALL_EXECUTABLES=ON -DSKIP_INSTALL_PROGRAMS=ON \
        -DSKIP_INSTALL_FILES=OFF -Dld-version-script=OFF
    licence LICENSE
}
build_libjpeg_turbo() {
    local simd=(-DWITH_SIMD=ON)
    if [ "$ARCH" = aarch64 ]; then
        simd+=(-DNEON_INTRINSICS=ON)
    elif ! command -v nasm >/dev/null && ! command -v yasm >/dev/null; then
        simd=(-DWITH_SIMD=OFF)
    fi
    # TurboJPEG's PNG reading uses the zlib built here (WITH_SYSTEM_ZLIB), not a copy of its own
    # inside libturbojpeg.a whose symbols would be zlib's too.
    cmake_build "$SRC/libjpeg-turbo" "${ZLIB_ARGS[@]}" -DENABLE_STATIC=ON -DENABLE_SHARED=OFF \
        -DWITH_TOOLS=OFF -DWITH_TESTS=OFF -DWITH_JPEG7=OFF -DWITH_JPEG8=OFF -DWITH_SYSTEM_ZLIB=ON \
        "${simd[@]}"
    licence LICENSE.md
}
build_libwebp() {
    cmake_build "$SRC/libwebp" -DWEBP_BUILD_ANIM_UTILS=OFF -DWEBP_BUILD_CWEBP=OFF -DWEBP_BUILD_DWEBP=OFF \
        -DWEBP_BUILD_EXTRAS=OFF -DWEBP_BUILD_GIF2WEBP=OFF -DWEBP_BUILD_IMG2WEBP=OFF \
        -DWEBP_BUILD_VWEBP=OFF -DWEBP_BUILD_WEBPINFO=OFF -DWEBP_BUILD_WEBPMUX=OFF \
        -DWEBP_BUILD_LIBWEBPMUX=ON -DWEBP_NEAR_LOSSLESS=ON -DWEBP_ENABLE_SIMD=ON \
        -DWEBP_ENABLE_SWAP_16BIT_CSP=OFF -DWEBP_UNICODE=OFF -DCMAKE_DISABLE_FIND_PACKAGE_SDL=ON
    licence COPYING PATENTS
}
build_libogg() {
    cmake_build "$SRC/libogg" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DINSTALL_DOCS=OFF \
        -DINSTALL_PKG_CONFIG_MODULE=ON
    licence COPYING
}
build_libvorbis() {
    cmake_build "$SRC/libvorbis" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DOGG_INCLUDE_DIR="$PREFIX/include" -DOGG_LIBRARY="$PREFIX/lib/libogg.a"
    licence COPYING
}
build_opus() {
    # No AVX2 (a vcpkg feature, off by default); the DNN parts stay off as upstream has them.
    cmake_build "$SRC/opus" -DPACKAGE_VERSION=1.5.2 -DOPUS_STACK_PROTECTOR=ON \
        -DOPUS_INSTALL_PKG_CONFIG_MODULE=ON -DOPUS_INSTALL_CMAKE_CONFIG_MODULE=ON \
        -DOPUS_BUILD_PROGRAMS=OFF -DOPUS_BUILD_TESTING=OFF -DAVX2_SUPPORTED=OFF
    licence COPYING
}
build_opusfile() {
    cmake_build "$SRC/opusfile" -DOP_DISABLE_HTTP=ON -DOP_DISABLE_DOCS=ON -DOP_DISABLE_EXAMPLES=ON
    # As vcpkg: <opus/opusfile.h> then needs no include/opus on the include path.
    sed -i.orig 's/# include <opus_multistream.h>/# include "opus_multistream.h"/' "$PREFIX/include/opus/opusfile.h"
    rm -f "$PREFIX/include/opus/opusfile.h.orig"
    licence COPYING
}
build_freetype() {
    cmake_build "$SRC/freetype" "${ZLIB_ARGS[@]}" "${PNG_ARGS[@]}" -DFT_DISABLE_HARFBUZZ=ON \
        -DFT_REQUIRE_ZLIB=ON -DFT_REQUIRE_PNG=ON -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_BROTLI=ON \
        -DFT_ENABLE_ERROR_STRINGS=OFF
    # vcpkg's layout, which KiriKit is built against: include/ft2build.h and include/freetype/.
    rm -rf "$PREFIX/include/freetype" "$PREFIX/include/ft2build.h"
    mv "$PREFIX/include/freetype2/freetype" "$PREFIX/include/freetype"
    mv "$PREFIX/include/freetype2/ft2build.h" "$PREFIX/include/ft2build.h"
    rmdir "$PREFIX/include/freetype2"
    local f
    for f in "$PREFIX"/lib/cmake/freetype/*.cmake "$PREFIX/lib/pkgconfig/freetype2.pc"; do
        sed -i.orig -e 's|/include/freetype2|/include|g' -e 's|{includedir}/freetype2|{includedir}|g' "$f"
        rm -f "$f.orig"
    done
    licence LICENSE.TXT docs/FTL.TXT docs/GPLv2.TXT
}
build_plutovg() {
    # The font-face cache stays off (a vcpkg feature, off by default).
    cmake_build "$SRC/plutovg" -DPLUTOVG_BUILD_EXAMPLES=OFF -DPLUTOVG_DISABLE_FONT_FACE_CACHE_LOAD=ON
    sed -i.orig 's/defined(PLUTOVG_BUILD_STATIC)/1/' "$PREFIX/include/plutovg/plutovg.h"
    rm -f "$PREFIX/include/plutovg/plutovg.h.orig"
    licence LICENSE
}
build_fmt() {
    cmake_build "$SRC/fmt" -DFMT_TEST=OFF -DFMT_DOC=OFF -DFMT_INSTALL=ON
    licence LICENSE
}
build_spdlog() {
    cmake_build "$SRC/spdlog" -DSPDLOG_FMT_EXTERNAL=ON -DSPDLOG_USE_STD_FORMAT=OFF \
        -DSPDLOG_NO_TZ_OFFSET=OFF -DSPDLOG_WCHAR_SUPPORT=OFF -DSPDLOG_BUILD_BENCH=OFF \
        -DSPDLOG_INSTALL=ON -DSPDLOG_BUILD_SHARED=OFF -DSPDLOG_WCHAR_FILENAMES=OFF \
        -DSPDLOG_BUILD_EXAMPLE=OFF -DSPDLOG_BUILD_TESTS=OFF -Dfmt_DIR="$PREFIX/lib/cmake/fmt"
    # As vcpkg: the headers themselves say the fmt is external.
    perl -0pi -e 's|// #define SPDLOG_FMT_EXTERNAL|#ifndef SPDLOG_FMT_EXTERNAL\n#define SPDLOG_FMT_EXTERNAL\n#endif|' \
        "$PREFIX/include/spdlog/tweakme.h"
    licence LICENSE
}
build_lz4() {
    cmake_build "$SRC/lz4/build/cmake" -DLZ4_BUILD_CLI=OFF -DLZ4_BUILD_LEGACY_LZ4C=OFF
    licence lib/LICENSE
}
build_uchardet() {
    cmake_build "$SRC/uchardet" -DBUILD_STATIC=ON -DBUILD_BINARY=OFF
    licence COPYING
}
build_xxhash() {
    cmake_build "$SRC/xxhash/cmake_unofficial" -DXXHASH_BUILD_XXHSUM=OFF
    licence LICENSE
}
build_oniguruma() {
    cmake_build "$SRC/oniguruma" -DENABLE_POSIX_API=ON -DMSVC_STATIC_RUNTIME=OFF -DBUILD_TEST=OFF \
        -DINSTALL_DOCUMENTATION=OFF -DINSTALL_EXAMPLES=OFF
    licence COPYING
}
build_ffmpeg() {
    local b="$BUILD/ffmpeg" asm=()
    rm -rf "$b"
    mkdir -p "$b"
    if [ "$ARCH" = x86_64 ] && ! command -v nasm >/dev/null; then
        asm=(--disable-x86asm)   # only the emulator's build; no nasm, no assembly
    fi
    # Installed through DESTDIR (as Shiori does), so the configuration FFmpeg embeds names
    # no prefix of this machine. Hidden visibility: FFmpeg's assembly addresses its C tables
    # directly, which a shared library (the engine's) can link only if they are not
    # preemptible.
    (cd "$b" && "$SRC/ffmpeg/configure" "${FFMPEG_CONFIG[@]}" ${asm[@]+"${asm[@]}"} \
        --target-os=android --arch="$ARCH" --prefix=/usr/local \
        --sysroot="$LLVM/sysroot" \
        --cc="$LLVM/bin/$TRIPLE$API-clang" --cxx="$LLVM/bin/$TRIPLE$API-clang++" \
        --ar="$LLVM/bin/llvm-ar" --ranlib="$LLVM/bin/llvm-ranlib" --nm="$LLVM/bin/llvm-nm" \
        --strip="$LLVM/bin/llvm-strip" \
        --extra-cflags="-fvisibility=hidden -D__BIONIC_NO_PAGE_SIZE_MACRO")
    make -C "$b" -j"$JOBS"
    make -C "$b" install DESTDIR="$b/stage"
    local stage="$b/stage/usr/local" lib list=()
    rm -rf "$PREFIX"/include/libav* "$PREFIX"/include/libsw* "$PREFIX"/lib/libav*.a "$PREFIX"/lib/libsw*.a
    cp -R "$stage"/include/. "$PREFIX/include/"
    for lib in avdevice avfilter avformat avcodec swresample swscale avutil; do
        if [ -f "$stage/lib/lib$lib.a" ]; then
            cp "$stage/lib/lib$lib.a" "$PREFIX/lib/"
            list+=("lib$lib.a")
        fi
    done
    printf '%s\n' "${list[@]}" > "$PREFIX/ffmpeg-libs.txt"
    licence COPYING.LGPLv2.1
    mv "$PREFIX/licenses/ffmpeg.txt" "$PREFIX/licenses/FFmpeg.txt"
}

# ---------------------------------------------------------------------------------------------
ORDER=(zlib libpng libjpeg-turbo libwebp libogg libvorbis opus opusfile freetype plutovg fmt spdlog
       lz4 uchardet xxhash oniguruma ffmpeg)

stamp_of() { # name -> the version stamp
    local url ref commit
    read -r url ref commit < <(NAME_WANTED=$1 pin)
    echo "$1 $ref $commit $API"
}

mkdir -p "$SRC" "$PREFIX/.stamps" "$BUILD/logs"
START=$SECONDS
echo "== Android dependencies for $ABI (API $API) -> $PREFIX"

# The sources, under a lock (both ABIs may run at once and share them).
todo=()
for name in "${ORDER[@]}"; do
    [ "$(cat "$PREFIX/.stamps/$name" 2>/dev/null || true)" = "$(stamp_of "$name")" ] || todo+=("$name")
done
if [ ${#todo[@]} -gt 0 ]; then
    exec 9>"$SRC/.lock"
    if command -v flock >/dev/null; then flock 9; fi
    for name in "${todo[@]}"; do
        get_source "$name"
    done
    exec 9>&-
fi

for name in "${ORDER[@]}"; do
    stamp=$(stamp_of "$name")
    if [ "$(cat "$PREFIX/.stamps/$name" 2>/dev/null || true)" = "$stamp" ]; then
        echo "-- $name: installed"
        continue
    fi
    CURRENT=$name
    log="$BUILD/logs/$name.log"
    t0=$SECONDS
    printf -- '-- %s ... ' "$name"
    set +e
    ( set -e; "build_${name//-/_}" ) > "$log" 2>&1
    rc=$?
    set -e
    if [ $rc -ne 0 ]; then
        echo "FAILED"
        tail -n 40 "$log" >&2
        echo "$name failed for $ABI; log: $log" >&2
        exit 1
    fi
    echo "$stamp" > "$PREFIX/.stamps/$name"
    rm -rf "${BUILD:?}/$name" "$log"
    echo "$((SECONDS - t0)) s"
done

# Only the static libraries and what describes them.
rm -rf "$PREFIX/bin" "$PREFIX/share/man" "$PREFIX/share/doc"
find "$PREFIX/lib" -maxdepth 1 \( -name '*.so' -o -name '*.so.*' \) -delete
rmdir "$BUILD/logs" 2>/dev/null || true
rmdir "$BUILD" "$VENDOR/android-build" 2>/dev/null || true

echo "== $ABI done in $((SECONDS - START)) s: $PREFIX"
