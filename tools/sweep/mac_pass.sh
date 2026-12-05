#!/bin/bash
# Opens the game's scenes one after another on KiriKit's Mac harness (engine/build.sh macos),
# which runs the game through the interface the app uses, and lets the in-game driver
# (fate_sweep.tjs) fast-forward through each. One line a scene in OUT/summary-wN.txt:
#
#   <scene>|exit <code>|<seconds> s|<how the harness ended>|boxes <message boxes>|<the driver's line>
#
# The log of a scene that did not end with the driver's line, asked for a message box or ended
# with another exit code (139 is a crash; the harness prints where) is kept in OUT/logs.
#
#   tools/sweep/mac_pass.sh GAME LIST OUT [WORKER WORKERS [FRAMES [STALLS]]]
#
# GAME is the game folder, LIST a file with one scene's name a line (scene_names.py writes it),
# FRAMES the most frames a scene gets (3600, a minute; the last episode needs 20000), STALLS the
# driver's patience (120 turns of 0.3 s; 900 for the epilogues and the last episode).
# FSN_HARNESS names another harness than the one engine/build.sh macos builds. FSN_HD=1 runs
# the game with the patch's high-resolution pictures (patch_hd.xp3 in GAME), as the app does
# when the player has them.
set -u
GAME=$1; LIST=$2; OUT=$3; WORKER=${4:-0}; WORKERS=${5:-1}; FRAMES=${6:-3600}; STALLS=${7:-120}
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HARNESS="${FSN_HARNESS:-$ROOT/engine/Vendor/KiriKit/build/shiorikrkr/macos/shiorikrkr-harness}"
FONT="/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc"
mkdir -p "$OUT/logs"
ARGUMENTS=('-osname=iPhone OS')
[ "${FSN_HD:-}" = 1 ] && ARGUMENTS+=('-ppvalues=HD_MODE=1')

# What the app lays out for the engine: the archives it uses and the scripts it runs.
BASE="$OUT/base"
if [ ! -d "$BASE" ]; then
    mkdir -p "$BASE.new"
    for archive in "$GAME"/*.xp3; do
        name=$(basename "$archive" | tr '[:upper:]' '[:lower:]')
        case "$name" in patch_lang_*|patch_op.xp3) continue ;; esac
        case "$name" in patch_hd*) [ "${FSN_HD:-}" = 1 ] && [ "$name" = patch_hd.xp3 ] || continue ;; esac
        ln -s "$(cd "$(dirname "$archive")" && pwd)/$(basename "$archive")" "$BASE.new/$name"
    done
    for script in hook/fate_compat.tjs hook/fate_mining.tjs tools/sweep/fate_sweep.tjs; do
        ln -s "$ROOT/$script" "$BASE.new/"
    done
    mv "$BASE.new" "$BASE" 2>/dev/null || rm -rf "$BASE.new"   # another worker was first
fi

number=0
while IFS= read -r scene; do
    number=$((number + 1))
    [ -z "$scene" ] && continue
    [ $(((number - 1) % WORKERS)) -eq "$WORKER" ] || continue
    work="$OUT/work-w$WORKER"
    rm -rf "$work"
    log="$OUT/logs/w$WORKER.log"
    began=$(date +%s)
    "$HARNESS" --base "$BASE" --work "$work" --exe Fate.exe --font "$FONT" --frames "$FRAMES" \
        --eval '5:Scripts.execStorage(System.exePath + "fate_compat.tjs"), global.__compat' \
        --eval '6:Scripts.execStorage(System.exePath + "fate_mining.tjs"), global.__mine.version' \
        --eval "7:global.__sweepOpen = '$scene', global.__sweepQuit = 1, global.__sweepStalls = $STALLS, Scripts.execStorage(System.exePath + 'fate_sweep.tjs'), typeof(global.__sweep)" \
        --keydown 30:0x11 \
        -- "${ARGUMENTS[@]}" > "$log" 2>&1
    code=$?
    end=$(grep -a -m1 'SWEEP-END' "$log" | sed 's/.*SWEEP-END/SWEEP-END/' | cut -c1-400)
    boxes=$(grep -a -c '== message box' "$log")
    ended=$(grep -a -m1 -o -E '== game quit at frame [0-9]+|== ran [0-9]+ frames|== signal [0-9]+' "$log")
    echo "$scene|exit $code|$(($(date +%s) - began)) s|$ended|boxes $boxes|$end" >> "$OUT/summary-w$WORKER.txt"
    if [ -z "$end" ] || [ "$boxes" != "0" ] || [ "$code" != "0" ]; then cp "$log" "$OUT/logs/trouble-w$WORKER-$number.log"; fi
done < "$LIST"
echo "WORKER $WORKER DONE" >> "$OUT/summary-w$WORKER.txt"
