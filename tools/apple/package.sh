#!/bin/sh
# Build the unsigned iPhone and iPad package, without game files or signing credentials.
# Usage: tools/apple/package.sh        (the engine first: engine/build.sh ios)
set -eu
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
name=FateStayNight-iOS-unsigned.ipa
"$ROOT/tools/apple/gen_project.sh"
derived="$ROOT/build/package-ios"
out="$ROOT/build/packages"
mkdir -p "$out"
# FSN_BUILD_NUMBER, when set, becomes the package's build number and the last part of its version (the
# build on GitHub passes its run number): 0.1.0 in app/project.yml becomes 0.1.<number>, so that every
# published build is newer than the one before, also for a sideloading app that compares versions.
version=""
if [ -n "${FSN_BUILD_NUMBER:-}" ]; then
    case "$FSN_BUILD_NUMBER" in
        *[!0-9]*) echo 'FSN_BUILD_NUMBER has to be a number' >&2; exit 2 ;;
    esac
    base="$(sed -n 's/^ *MARKETING_VERSION: *"\([0-9][0-9]*\.[0-9][0-9]*\)\.[0-9][0-9]*" *$/\1/p' "$ROOT/app/project.yml")"
    [ -n "$base" ] || { echo 'app/project.yml: MARKETING_VERSION is not of the form "0.1.0"' >&2; exit 1; }
    version="$base.$FSN_BUILD_NUMBER"
fi
xcodebuild -project "$ROOT/app/FateStayNight.xcodeproj" -scheme FateStayNight \
    -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$derived" \
    CODE_SIGNING_ALLOWED=NO ${FSN_BUILD_NUMBER:+"CURRENT_PROJECT_VERSION=$FSN_BUILD_NUMBER"} \
    ${version:+"MARKETING_VERSION=$version"} build
app="$derived/Build/Products/Release-iphoneos/FateStayNight.app"
# Packaging only the built application prevents inclusion of local game folders.
staging="$(mktemp -d "$derived/payload.XXXXXX")"
trap 'rm -rf "$staging"' EXIT HUP INT TERM
mkdir "$staging/Payload"
ditto "$app" "$staging/Payload/FateStayNight.app"
ditto -c -k --keepParent "$staging/Payload" "$out/$name"
(cd "$out" && shasum -a 256 "$name" > "$name.sha256")
echo "Created $out/$name (unsigned; sign it with your own certificate to install it)"
