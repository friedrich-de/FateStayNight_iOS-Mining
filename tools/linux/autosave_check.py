"""Auto save and continue (hook/fate_autosave.tjs) on the Linux test engine: reads into the
game with the auto save on, ends the game, starts it again and looks whether it goes on from
the page that was being read.

    FSN_KRKR2=<krkr2 checkout> FSN_GAME=<game folder> python3 tools/linux/autosave_check.py [LINES]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fate_headless import GAME, ROOT, Game  # noqa: E402

AUTO = os.path.join(ROOT, "hook", "fate_autosave.tjs")
lines = int(sys.argv[1]) if len(sys.argv) > 1 else 23
save = os.path.join(GAME, "savedata", "data1200.ksd")


def begin(resume):
    game = Game()
    game.ev('Scripts.execStorage("file://.%s")' % AUTO)
    print("auto save version:", game.ev("global.__auto.version"), "| start:", game.ev("global.__auto.start(5, %d)" % resume))
    return game


def read(game, count):
    """Clicks through `count` lines and answers the pages' beginnings and the last line's state."""
    seen, last, state = 0, None, {}
    pages = []
    for _ in range(20000):
        game.step(6)
        if not game.waiting():
            continue
        state = game.js("global.__mine.state()")
        key = (state.get("page"), state.get("start"))
        if state.get("text") and key != last:
            last = key
            seen += 1
            if state["start"] == 0:
                pages.append(state["text"])
            if seen >= count:
                break
        game.click()
    return pages, state


if os.path.exists(save):
    os.remove(save)
first = begin(0)
pages, state = read(first, lines)
where = first.ev('kag.conductor.curStorage + ":" + kag.conductor.curLine')
print("read %d lines, %d pages begun; the game stands at %s" % (lines, len(pages), where))
print("saves taken:", first.ev("global.__auto.saves"), "| problem:", repr(first.ev("global.__auto.problem")),
      "| the file:", os.path.exists(save), "| slots in the menus:", first.ev("kag.numBookMarks"))
print("asked for one more:", first.ev("global.__auto.save(1)"))
page_text = pages[-1] if pages else ""
first.close()

second = begin(1)
answer = 0
for _ in range(600):
    second.step(1)
    answer = int(second.ev("global.__auto.resume()"))
    if answer != 0:
        break
print("resume answered", answer, "| problem:", repr(second.ev("global.__auto.problem")))
state = {}
for _ in range(2000):
    second.step(6)
    if second.waiting():
        state = second.js("global.__mine.state()")
        if state.get("text"):
            break
print("after the start the game stands at", second.ev('kag.conductor.curStorage + ":" + kag.conductor.curLine'))
print("the page's first line before:", page_text[:40])
print("the line shown after:        ", str(state.get("text", ""))[:40])
ok = answer == 1 and state.get("start") == 0 and state.get("text") == page_text
more, _ = read(second, 6)
print("reading on works:", bool(_.get("text")), "| hook problem:", repr(second.ev("global.__mine.problem")))
second.close()
print("ok" if ok and _.get("text") else "FAILED")
sys.exit(0 if ok else 1)
