#!/bin/sh
# Generate app/FateStayNight.xcodeproj from app/project.yml with XcodeGen.
#   FSN_TEAM=<your team id> tools/apple/gen_project.sh
# Without FSN_TEAM the team id is read from app/.team (one line, not in git)
# when that file exists. The engine has to be built first (engine/build.sh ios).
# XcodeGen comes from the PATH or build/tools (downloaded on first use).
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
if [ ! -d "$ROOT/engine/Vendor/ShioriKrkr.xcframework" ]; then
	echo "The engine is not built yet: run engine/build.sh ios first." >&2
	exit 1
fi
XG="$(command -v xcodegen || true)"
if [ -z "$XG" ]; then
	XG="$ROOT/build/tools/xcodegen/bin/xcodegen"
	if [ ! -x "$XG" ]; then
		mkdir -p "$ROOT/build/tools"
		curl -sL -o "$ROOT/build/tools/xcodegen.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.46.0/xcodegen.zip
		unzip -q -o "$ROOT/build/tools/xcodegen.zip" -d "$ROOT/build/tools"
	fi
fi
if [ -z "${FSN_TEAM:-}" ] && [ -f "$ROOT/app/.team" ]; then
	FSN_TEAM="$(tr -d ' \n' < "$ROOT/app/.team")"
fi
export FSN_TEAM="${FSN_TEAM:-}"
export FSN_BUNDLE_SUFFIX="${FSN_TEAM:-player}"
"$XG" generate --spec "$ROOT/app/project.yml" --project "$ROOT/app"
