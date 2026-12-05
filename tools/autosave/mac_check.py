#!/usr/bin/env python3
"""Auto save and continue (hook/fate_autosave.tjs) with the real game on KiriKit's Mac harness
(engine/build.sh macos), which runs the game through the interface the app uses.

    python3 tools/autosave/mac_check.py GAME OUT [RUN ...]

GAME is the game folder, OUT a folder for the runs' logs and the saves they share (it is made
anew when the first run is among those asked for). FSN_HARNESS names another harness than the
one engine/build.sh macos builds. FSN_HD=1 runs the game with the patch's high-resolution
pictures (patch_hd.xp3 in GAME), as the app does when the player has them.

The runs, each a start of the game, in this order (all of them unless some are named):

  read     A game without saves, the auto save on. The in-game driver (fate_autosave_check.tjs)
           reads 23 lines; then the game is killed, as an app is that the system ends: nothing
           asks for a save. There has to be a save by then.
  again    The next start, told to go on from the save, asked every frame as the app asks. The
           first line that waits has to be the first line of the page the last save was written
           at. Reads 9 lines; then a save is asked for, as the app asks when it leaves the
           screen: it has to be written, with the pages before it. The game is then told that
           the prologue was seen, so that the next start shows the logo and the title.
  title    A start that is not told to go on: the logo, the title. A save asked for at the title
           has to be refused and the save's file has to stay as it is.
  back     A start told to go on, now with the logo in its way: the first line has to be the
           first line of the page "again" stood at. Reads 4 lines, goes back to the title the
           way the game's menu does, asks for a save there: refused, the file stays as it is.
  broken   The save's file is made unreadable and the game told to go on from it: it has to
           come to its title.

Ends with "ok" or with what failed.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HARNESS = os.environ.get("FSN_HARNESS") or os.path.join(
    ROOT, "engine/Vendor/KiriKit/build/shiorikrkr/macos/shiorikrkr-harness")
FONT = "/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc"
SCRIPTS = ["hook/fate_compat.tjs", "hook/fate_mining.tjs", "hook/fate_autosave.tjs",
           "tools/autosave/fate_autosave_check.tjs"]
ORDER = ["read", "again", "title", "back", "broken"]
HD = os.environ.get("FSN_HD") == "1"
TITLE = "タイトル"

failures = []


def check(run, what, good, detail=""):
    print("  %s %s%s" % ("ok  " if good else "FAIL", what, (": " + str(detail)) if detail != "" else ""))
    if not good:
        failures.append("%s: %s" % (run, what))


def lay_out(game, base):
    """What the app lays out for the engine: the archives it uses and the scripts it runs."""
    shutil.rmtree(base, ignore_errors=True)
    os.makedirs(base)
    for name in os.listdir(game):
        lower = name.lower()
        if not lower.endswith(".xp3") or lower.startswith("patch_lang_") or lower == "patch_op.xp3":
            continue
        if lower.startswith("patch_hd") and not (HD and lower == "patch_hd.xp3"):
            continue
        os.symlink(os.path.realpath(os.path.join(game, name)), os.path.join(base, lower))
    for script in SCRIPTS:
        os.symlink(os.path.join(ROOT, script), os.path.join(base, os.path.basename(script)))


def digest(path):
    if not os.path.exists(path):
        return None
    with open(path, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()


class Run:
    """One start of the game. `evals` are (frame, TJS); `stop_at` is the driver's line after
    which the game is killed; `on_line` is called with every line of the log."""

    def __init__(self, out, name, frames, resume, driver, evals=(), stop_at=None, on_line=None):
        self.name = name
        self.lines = []
        args = [HARNESS, "--base", os.path.join(out, "base"), "--work", os.path.join(out, "work"), "--exe", "Fate.exe",
                "--font", FONT, "--frames", str(frames),
                "--eval", '5:Scripts.execStorage(System.exePath + "fate_compat.tjs"), global.__compat',
                "--eval", '6:Scripts.execStorage(System.exePath + "fate_mining.tjs"), global.__mine.version',
                "--eval", '7:Scripts.execStorage(System.exePath + "fate_autosave.tjs"), global.__auto.start(1, %d)' % resume]
        if resume:
            # As the app: asked after every frame, until the answer is another than 0.
            for frame in range(8, 608):
                args += ["--eval", "%d:global.__auto.resume()" % frame]
        args += ["--eval", '8:%s, Scripts.execStorage(System.exePath + "fate_autosave_check.tjs"), typeof(global.__check)' % driver]
        for frame, script in evals:
            args += ["--eval", "%d:%s" % (frame, script)]
        args += ["--", "-osname=iPhone OS"] + (["-ppvalues=HD_MODE=1"] if HD else [])
        began = time.time()
        self.killed = False
        with open(os.path.join(out, name + ".log"), "w", encoding="utf-8") as log:
            game = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            for raw in game.stdout:
                line = raw.decode("utf-8", "replace").rstrip("\n")
                log.write(line + "\n")
                self.lines.append(line)
                if on_line:
                    on_line(line)
                if stop_at and stop_at in line and not self.killed:
                    self.killed = True
                    game.kill()
            self.code = game.wait()
        self.seconds = time.time() - began
        self.boxes = [line for line in self.lines if "== message box" in line]
        print("%s: %.0f s, %s, %d message boxes" % (name, self.seconds, "killed" if self.killed else "exit %d" % self.code, len(self.boxes)))

    def said(self, what):
        """The parts of the driver's lines that begin with `what`."""
        found = []
        for line in self.lines:
            at = line.find("AUTOCHECK " + what + " | ")
            if at >= 0:
                found.append(line[at + len("AUTOCHECK " + what + " | "):].split(" | "))
        return found

    def evals(self, frame):
        """What the evals of a frame answered, in their order."""
        start = "== frame %d: eval [" % frame
        return [line[line.index("] ", len(start) - 1) + 2:] for line in self.lines if line.startswith(start)]

    def resumed(self):
        """(frame, answer) of the first answer to "go on from the save" that was not 0."""
        for frame in range(8, 608):
            answers = self.evals(frame)
            if answers and answers[0] != "0":
                return frame, answers[0]
        return None, "0"


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    game, out = sys.argv[1], os.path.abspath(sys.argv[2])
    asked = sys.argv[3:] or ORDER
    saves = os.path.join(out, "work", "saves")
    save = os.path.join(saves, "data1200.ksd")
    notes = os.path.join(out, "notes.json")
    if "read" in asked:
        shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out, exist_ok=True)
    lay_out(game, os.path.join(out, "base"))
    known = json.load(open(notes, encoding="utf-8")) if os.path.exists(notes) else {}

    for name in [run for run in ORDER if run in asked]:
        if name == "read":
            run = Run(out, name, 7200, 0, "global.__checkLines = 23", stop_at="AUTOCHECK read | ")
            written, read = run.said("saved"), run.said("read")
            check(name, "23 lines read", bool(read), read[0][:2] if read else run.said("gave up"))
            check(name, "saves written while reading", len(written) >= 2, len(written))
            check(name, "the save is data1200.ksd in the save folder", os.path.exists(save), sorted(os.listdir(saves)))
            check(name, "no message box", not run.boxes, run.boxes[:1])
            if written and read:
                state = json.loads(read[0][-1])
                known["place"], known["first"] = written[-1][1], written[-1][2]
                known["bytes"] = os.path.getsize(save) if os.path.exists(save) else 0
                print("  the last save: %s, its page begins: %s" % (known["place"], known["first"][:30]))
                print("  a save took %d ms, the file has %d bytes, the game stood at %s" % (
                    state["took"], os.path.getsize(save) if os.path.exists(save) else 0, read[0][1]))
                check(name, "nothing went wrong in the script", state["problem"] == "" and not state["broken"], state["problem"])

        elif name == "again":
            run = Run(out, name, 1800, 1, "global.__checkLines = 9", evals=[
                (1740, "global.__auto.save(1)"),
                (1750, "global.__auto.state()"),
                (1760, "kag.sflags.sawPrologue = true, kag.saveSystemVariables(), 1")])
            frame, answer = run.resumed()
            first, read = run.said("first"), run.said("read")
            check(name, "the game went on from the save", answer == "1", "answer %s at frame %s" % (answer, frame))
            check(name, "at the page of the last save", bool(first) and first[0][0] == known.get("place"), first[0][0] if first else "")
            check(name, "at the page's first line", bool(first) and first[0][1] == "0" and first[0][2] == known.get("first"),
                  first[0][2][:30] if first else "")
            check(name, "9 lines read from there", bool(read), read[0][:2] if read else run.said("gave up"))
            check(name, "no message box", not run.boxes, run.boxes[:1])
            small = known.get("bytes", 0)
            check(name, "the save asked for holds the pages before it too, a page's own save does not",
                  (run.evals(1740) or ["?"])[0] == "1" and os.path.getsize(save) > small * 2,
                  "%d bytes after %d" % (os.path.getsize(save), small))
            state = json.loads((run.evals(1750) or ["{}"])[0])
            check(name, "the save asked for on leaving holds the page on the screen",
                  bool(read) and state.get("fresh") is False and state.get("whole") is True
                  and state.get("place") == read[0][1] and state.get("problem") == "",
                  "save(1) answered %s, %s" % ((run.evals(1740) or ["?"])[0], state))
            if read:
                known["place"], known["first"] = read[0][1], read[0][2]
                print("  the page on the screen: %s, it begins: %s" % (known["place"], known["first"][:30]))

        elif name == "title":
            before = digest(save)
            run = Run(out, name, 1800, 0, "global.__checkTitle = 1", evals=[
                (1740, "global.__auto.save(1)"), (1750, "global.__auto.state()")])
            title = run.said("title")
            check(name, "the title came", bool(title), title[0][0] if title else run.said("gave up"))
            state = json.loads((run.evals(1750) or ["{}"])[0])
            print("  at the title: %s" % state)
            check(name, "a save asked for at the title is refused", (run.evals(1740) or ["?"])[0] == "0" and state.get("saves") == 0)
            check(name, "the save's file is as it was", before is not None and digest(save) == before)
            check(name, "no message box", not run.boxes, run.boxes[:1])
            check(name, "the game wrote its way back to the title", os.path.exists(os.path.join(saves, "data999.ksd")))

        elif name == "back":
            marks = {}

            def on_line(line):
                if "AUTOCHECK read | " in line:
                    marks["read"] = digest(save)
                if line.startswith("== frame 1500: eval"):
                    marks["left"] = digest(save)

            run = Run(out, name, 2100, 1, "global.__checkLines = 4", on_line=on_line, evals=[
                (1500, "kag.goToStart(), 1"),
                (2040, "global.__auto.save(1)"),
                (2050, "global.__auto.state()")])
            frame, answer = run.resumed()
            first, read = run.said("first"), run.said("read")
            check(name, "the game went on from the save, the logo in its way", answer == "1", "answer %s at frame %s" % (answer, frame))
            check(name, "at the page the game stood at when the app left the screen",
                  bool(first) and first[0][0] == known.get("place") and first[0][1] == "0" and first[0][2] == known.get("first"),
                  first[0] if first else "")
            check(name, "4 lines read from there", bool(read) and "read" in marks, read[0][:2] if read else run.said("gave up"))
            state = json.loads((run.evals(2050) or ["{}"])[0])
            print("  after the way back to the title: %s" % state)
            check(name, "the game's way back to the title leads there", str(state.get("place", "")).startswith(TITLE))
            check(name, "a save asked for at the title is refused", (run.evals(2040) or ["?"])[0] == "0")
            check(name, "the save's file is as it was before the title", marks.get("left") is not None and digest(save) == marks.get("left"))
            check(name, "no message box", not run.boxes, run.boxes[:1])

        elif name == "broken":
            with open(save, "wb") as f:
                f.write(b"not a save of the game\n" * 40)
            run = Run(out, name, 1800, 1, "global.__checkTitle = 1", evals=[(1750, "global.__auto.state()")])
            frame, answer = run.resumed()
            check(name, "the game does not go on from an unreadable save", answer == "-1", "answer %s at frame %s" % (answer, frame))
            title = run.said("title")
            check(name, "the title came instead", bool(title), title[0][0] if title else run.said("gave up"))
            print("  message boxes: %s" % run.boxes[:2])
            print("  %s" % (run.evals(1750) or ["?"])[0])

        with open(notes, "w", encoding="utf-8") as f:
            json.dump(known, f, ensure_ascii=False)

    print("ok" if not failures else "FAILED: " + "; ".join(failures))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
