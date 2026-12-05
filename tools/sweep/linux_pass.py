"""Opens the game's scenes one after another on the Linux test engine (docs/DEVELOPING.md says
how it is built) and lets the in-game driver (fate_sweep.tjs) fast-forward through each, to
find places where the game's scripts or the hook fail. One JSON line a scene.

    FSN_KRKR2=<krkr2 checkout> FSN_GAME=<game folder> \\
        python3 tools/sweep/linux_pass.py scenes.txt out.jsonl [WORKER WORKERS]

scenes.txt holds one scene file's name a line (tools/sweep/scene_names.py writes it). With
WORKER and WORKERS, only every WORKERS-th scene from the WORKER-th on is taken, so that several
of these can run side by side. Every scene starts with no saves (a folder of its own beside
out.jsonl, with links to the game's archives), so that no scene counts as read.

A line says how the scene ended ("next <scene>", "title", "other" when the game played other
scenes of the block and not this one, "stuck <where>", or "frames" when it was not through
after FSN_FRAMES frames), the message boxes the game asked for (the test engine prints them;
the patch's report of a script error is one), and the hook's own note of a problem.
"""
import json
import os
import shutil
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "linux"))
from fate_headless import GAME, Game  # noqa: E402

DRIVER = os.path.join(HERE, "fate_sweep.tjs")
FRAMES = int(os.environ.get("FSN_FRAMES", "40000"))
STALLS = int(os.environ.get("FSN_STALLS", "900"))


def run_folder(out, worker):
    folder = os.path.join(os.path.dirname(os.path.abspath(out)), "run-w%d" % worker)
    os.makedirs(folder, exist_ok=True)
    for name in os.listdir(GAME):
        target = os.path.join(folder, name)
        if name.lower().endswith(".xp3") and not os.path.lexists(target):
            os.symlink(os.path.realpath(os.path.join(GAME, name)), target)
    return folder


def boxes_of(said):
    """The message boxes in the engine's output; the patch's exception report with what it names."""
    found = []
    lines = said.splitlines()
    for number, line in enumerate(lines):
        if "MESSAGE BOX" not in line:
            continue
        text = line[line.index("MESSAGE BOX"):][:300]
        rest = []
        for more in lines[number + 1:number + 60]:
            if more.startswith("[20") or "MESSAGE BOX" in more:
                break
            rest.append(more)
        rest = "\n".join(rest)
        mark = "下記の"  # "the following (error) happened"
        if mark in rest:
            text += " || " + " / ".join(part for part in rest[rest.index(mark):].splitlines() if part.strip("-"))[:900]
        if text not in found:
            found.append(text)
    return found


def run_scene(scene, folder):
    saves = os.path.join(folder, "savedata")
    shutil.rmtree(saves, ignore_errors=True)
    os.makedirs(saves)
    result = {"scene": scene, "result": "frames"}
    began = time.time()
    game = None
    try:
        game = Game(game=folder)
        game.ev('global.__sweepOpen = "%s", global.__sweepStalls = %d, Scripts.execStorage("file://.%s"), 1'
                % (scene, STALLS, DRIVER))
        frames = 0
        while frames < FRAMES:
            game.step(60)
            frames += 60
            done = str(game.ev("global.__sweep.done"))
            if done:
                result["result"] = done
                break
        result["frames"] = frames
        result["scenes"] = str(game.ev('global.__sweep.scenes.join(" ")')).split()
        result["stalls"] = int(game.ev("global.__sweep.stalls"))
        result["choices"] = int(game.ev("global.__sweep.choices"))
        result["problem"] = str(game.ev("global.__mine.problem"))
        result["at"] = str(game.ev('kag.conductor.curStorage + ":" + kag.conductor.curLine'))
    except Exception as error:
        result["result"] = "engine"
        result["error"] = str(error)[:300]
    result["boxes"] = boxes_of(game.said() if game else "")
    result["seconds"] = round(time.time() - began, 1)
    if game:
        game.close()
    return result


def main():
    scenes = [line.strip() for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
    out = sys.argv[2]
    worker = int(sys.argv[3]) if len(sys.argv) > 4 else 0
    workers = int(sys.argv[4]) if len(sys.argv) > 4 else 1
    mine = scenes[worker::workers]
    folder = run_folder(out, worker)
    with open(out, "a", encoding="utf-8") as log:
        for index, scene in enumerate(mine):
            result = run_scene(scene, folder)
            log.write(json.dumps(result, ensure_ascii=False) + "\n")
            log.flush()
            print("%d/%d %s: %s %s" % (index + 1, len(mine), scene, result["result"],
                                       " | ".join(result["boxes"])[:160]), flush=True)


main()
