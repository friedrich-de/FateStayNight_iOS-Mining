"""Opens the game's scenes one after another in the Android app, on an emulator or a device
that adb reaches, and lets the in-game driver (fate_sweep.tjs) fast-forward through each: the
pass over all scenes (docs/DEVELOPING.md), with the app as it is built, its scripts and its
switches. One JSON line a scene, and the pictures the driver asked for.

    python3 tools/sweep/android_pass.py scenes.txt OUT [--serial emulator-5558] [--worker W --workers N]
        [--hd on|off] [--shots 3,15,45,120,300] [--stalls 120] [--seconds 300] [--box-seconds 15]

The app has to be a build for testing (./gradlew :app:assembleDebug): only that takes a driver.
The game folder is in the app's folder already. scenes.txt holds one scene file's name a line
(tools/sweep/scene_names.py writes it). With --worker and --workers only every N-th scene from
the W-th on is taken, so that several emulators can share a list; a scene that OUT/pass.jsonl
names already is left out, so a pass that was stopped goes on where it was.

For every scene the app is ended, its saves are removed (no scene counts as read, and no auto
save is gone on from), and the app is started into the game with the driver. A line says how
the scene ended: the driver's own word ("next <scene>", "title", "other", "stuck <where>"),
"crash" when the app's process was gone before the driver's line, "box" when the game asked
with a message box and was not through --box-seconds later (the patch's report of a script
error is one, and the game goes nowhere after it; 0: wait on), or "time" when the scene was not
through after --seconds. It also has the message boxes' texts, what Android's log says of a
crash, and the pictures' names:
OUT/shots/<number of the scene in the list>-<place>.jpg, where the place is the count of the
scene's click waits (--shots; none with --shots "").

ADB names the adb to use (adb); ANDROID_SERIAL works as with adb itself.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time

PACKAGE = "io.github.friedrich_de.fatestaynight"
ADB = os.environ.get("ADB", "adb")
HERE = os.path.dirname(os.path.abspath(__file__))
DRIVER = os.path.join(HERE, "fate_sweep.tjs")
# The app's folder on the shared storage, as the app names it and as adb reaches it.
PROBE = "/storage/emulated/0/Android/data/%s/files/probe" % PACKAGE


def adb(serial, *arguments, timeout=120, check=False):
    command = [ADB] + (["-s", serial] if serial else []) + list(arguments)
    done = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    text = done.stdout.decode("utf-8", "replace")
    if check and done.returncode != 0:
        raise SystemExit("adb %s: %s" % (" ".join(arguments), text.strip()))
    return text


def shell(serial, command, timeout=120, check=False):
    return adb(serial, "shell", command, timeout=timeout, check=check)


def running(serial):
    return shell(serial, "pidof " + PACKAGE).strip() != ""


def log_lines(serial):
    """The app's own lines and the system's word of a crash, since the log was emptied."""
    return adb(serial, "logcat", "-d", "-v", "brief", "-s", "FateStayNight:V", "libc:F", "DEBUG:F",
               "AndroidRuntime:E").splitlines()


def run_scene(serial, number, scene, options, out):
    result = {"number": number, "scene": scene, "result": "time"}
    began = time.time()
    shell(serial, "am force-stop " + PACKAGE)
    shell(serial, "run-as %s sh -c 'rm -rf files/Saves files/Game'" % PACKAGE)
    shell(serial, "rm -rf %s/out" % PROBE)
    before = ('global.__sweepOpen = "%s", global.__sweepQuit = 1, global.__sweepStalls = %d%s, 1'
              % (scene, options.stalls, ', global.__sweepShots = "%s"' % options.shots if options.shots else ""))
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".txt", delete=False) as file:
        file.write(before + "\n")
    try:
        adb(serial, "push", file.name, PROBE + "/before.txt", check=True)
    finally:
        os.unlink(file.name)
    adb(serial, "logcat", "-c")
    started = shell(serial, "am start -n %s/.LauncherActivity --ez autostart true --ez hd %s --es probe %s"
                    % (PACKAGE, "true" if options.hd == "on" else "false", PROBE))
    if "Error" in started:
        result["result"] = "no start"
        result["error"] = started.strip()[-300:]
        return result
    seen_running = False
    box_since = 0.0
    lines = []
    while time.time() - began < options.seconds:
        time.sleep(1.0)
        lines = log_lines(serial)
        end = next((line for line in lines if "SWEEP-END" in line), None)
        if end:
            result["result"] = end[end.index("SWEEP-END") + 10:].split(" | ")[0].strip()
            result["driver"] = end[end.index("SWEEP-END"):][:500]
            break
        alive = running(serial)
        seen_running = seen_running or alive
        if seen_running and not alive:
            result["result"] = "crash"
            break
        # A message box of the game (a driver's game answers it by itself): no scene of the
        # flow chart shows one, and after the patch's report of a script error the game goes
        # nowhere. So the scene is given a moment for its end and then left.
        if any("game message [" in line for line in lines):
            box_since = box_since or time.time()
            if options.box_seconds > 0 and time.time() - box_since > options.box_seconds:
                result["result"] = "box"
                break
        # The app says "probe: ..." as soon as the game runs with the driver.
        if time.time() - began > 60 and not any("probe:" in line for line in lines):
            result["result"] = "no driver"
            break
    # A moment for the game to quit after its driver's line: a crash on the way out shows here.
    if "driver" in result:
        time.sleep(1.5)
        lines = log_lines(serial)
    result["seconds"] = round(time.time() - began, 1)
    result["boxes"] = [line[line.index("game message"):][:600] for line in lines if "game message [" in line]
    fatal = [line for line in lines if "Fatal signal" in line or "FATAL EXCEPTION" in line or "backtrace:" in line
             or re.search(r"#0[0-9] pc ", line)]
    if fatal:
        result["fatal"] = [line[:300] for line in fatal[:14]]
        if "driver" in result:
            result["after"] = "crash after the driver's line"
    notes = [line[line.index("probe:"):][:200] for line in lines if "probe:" in line and "picture" in line]
    result["pictures"] = len(notes)
    if any("NOT written" in note for note in notes):
        result["pictures_failed"] = True
    steps = [line for line in lines if " steps: " in line]
    if steps:
        result["steps"] = steps[-1][steps[-1].index(" steps: ") - 3:].strip()[:160]
    # The pictures, named by the scene's number in the list.
    if options.shots:
        names = shell(serial, "ls %s/out 2>/dev/null" % PROBE).split()
        kept = []
        for name in names:
            if not name.endswith(".jpg"):
                continue
            target = os.path.join(out, "shots", "%04d-%s" % (number, name))
            adb(serial, "pull", "%s/out/%s" % (PROBE, name), target)
            if os.path.isfile(target):
                kept.append(os.path.basename(target))
        result["shots"] = sorted(kept)
    shell(serial, "am force-stop " + PACKAGE)
    return result


def main():
    parser = argparse.ArgumentParser(description="The pass over the game's scenes, in the Android app.")
    parser.add_argument("scenes")
    parser.add_argument("out")
    parser.add_argument("--serial", default="")
    parser.add_argument("--worker", type=int, default=0)
    parser.add_argument("--workers", type=int, default=1)
    parser.add_argument("--hd", choices=("on", "off"), default="on")
    parser.add_argument("--shots", default="3,15,45,120,300")
    parser.add_argument("--stalls", type=int, default=120)
    parser.add_argument("--seconds", type=int, default=300)
    parser.add_argument("--box-seconds", type=int, default=15)
    options = parser.parse_args()

    scenes = [line.strip() for line in open(options.scenes, encoding="utf-8") if line.strip()]
    os.makedirs(os.path.join(options.out, "shots"), exist_ok=True)
    log_name = os.path.join(options.out, "pass.jsonl" if options.workers == 1 else "pass-w%d.jsonl" % options.worker)
    done = set()
    if os.path.isfile(log_name):
        for line in open(log_name, encoding="utf-8"):
            try:
                done.add(json.loads(line)["scene"])
            except (ValueError, KeyError):
                pass

    if "uid=" not in shell(options.serial, "run-as %s id 2>&1" % PACKAGE):
        raise SystemExit("The app on the device is not a build for testing (assembleDebug): it takes no driver.")
    shell(options.serial, "mkdir -p " + PROBE, check=True)
    adb(options.serial, "push", DRIVER, PROBE + "/probe.tjs", check=True)

    mine = [(number, scene) for number, scene in enumerate(scenes, 1) if (number - 1) % options.workers == options.worker]
    with open(log_name, "a", encoding="utf-8") as log:
        for count, (number, scene) in enumerate(mine, 1):
            if scene in done:
                continue
            result = run_scene(options.serial, number, scene, options, options.out)
            log.write(json.dumps(result, ensure_ascii=False) + "\n")
            log.flush()
            print("%d/%d %s: %s (%s s, %d pictures)%s" % (
                count, len(mine), scene, result["result"], result.get("seconds", "?"), result.get("pictures", 0),
                " BOXES " + " | ".join(result["boxes"])[:200] if result.get("boxes") else ""), flush=True)


if __name__ == "__main__":
    main()
