"""Reads the game's opening on a Linux build of krkr2 and prints what the mining hook holds for each
line: where it stands in its page, its voice, its text, and for the first lines what a tap is.

    FSN_KRKR2=<krkr2 checkout> FSN_GAME=<folder with the archives> python3 tools/linux/hook_lines.py [LINES]

Ends with "ok" when every line read had its text, every tap on a character came back as that
character, a tap beside the text was the game's, and the hook met no problem.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fate_headless import Game  # noqa: E402

lines = int(sys.argv[1]) if len(sys.argv) > 1 else 12
problems = []
seen = voiced = 0
g = Game()
try:
    last = None
    for _ in range(lines * 60):
        g.step(6)
        if not g.waiting():
            continue
        s = g.js("global.__mine.state()")
        if not isinstance(s, dict) or "text" not in s:
            problems.append("no page while the game waits: %r" % (s,))
            break
        key = (s["page"], s["start"])
        if not s["text"]:
            # The game waits with no text on the screen (a picture alone): nothing to read.
            if s["reading"] and key != last:
                problems.append("the game waits with an empty page that counts as read")
            last = key
        elif key != last:
            last = key
            seen += 1
            voiced += 1 if s["voice"] else 0
            print("%3d [%d-%d] voice=%s | %s" % (seen, s["start"], s["end"], s["voiceFile"] or "-", s["sentence"]))
            if s.get("problem"):
                problems.append("line %d: %s" % (seen, s["problem"]))
            if not s["reading"] or not s["text"] or len(s["rects"]) != len(s["text"]):
                problems.append("line %d: reading %r, %d characters, %d places" % (seen, s["reading"], len(s["text"]), len(s["rects"])))
            elif s["voice"] and not s["voiceFile"]:
                problems.append("line %d: the voice %s has no file" % (seen, s["voice"]))
            else:
                # A tap in the middle of each character is that character; one in the corner is the game's.
                for index in {0, len(s["rects"]) // 2, len(s["rects"]) - 1}:
                    x, y, w, h = s["rects"][index]
                    t = g.js("global.__mine.tap(%d, %d)" % (x + w // 2, y + h // 2))
                    if not isinstance(t, dict) or t.get("hit") != 1 or t.get("index") != index or t.get("text") != s["text"]:
                        problems.append("line %d: a tap on character %d came back as %r" % (seen, index, t))
                t = g.js("global.__mine.tap(798, 598)")
                if not isinstance(t, dict) or t.get("hit") != 0:
                    problems.append("line %d: a tap beside the text came back as %r" % (seen, t))
        if seen >= lines:
            break
        g.click()
    print("lines read: %d, with a voice: %d" % (seen, voiced))
    print("the game stands at:", g.ev('kag.conductor.curStorage + ":" + kag.conductor.curLine'))
    if os.environ.get("FSN_SHOT"):
        print("picture:", g.shot(os.environ["FSN_SHOT"]))
    if seen < lines:
        problems.append("only %d of %d lines came" % (seen, lines))
    left = g.ev("global.__mine.problem")
    if left:
        problems.append("the hook says: %s" % left)
except Exception as error:
    # The engine went away: what it said last tells why.
    problems.append("the engine stopped after %d lines: %s" % (seen, error))
    print(g.said()[-3000:])
finally:
    g.close()
for p in problems:
    print("PROBLEM:", p)
print("ok" if not problems else "FAILED")
sys.exit(0 if not problems else 1)
