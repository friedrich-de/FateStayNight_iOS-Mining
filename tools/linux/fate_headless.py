"""Drives the game without a window on a Linux build of krkr2 (github.com/2468785842/krkr2), for
working on the mining hook where no Mac is at hand. krkr2 is the engine KiriKit is made of, and its
headless control channel steps frames, runs TJS and clicks. docs/DEVELOPING.md says how the build
and the game folder are set up.

    FSN_KRKR2=<krkr2 checkout> FSN_GAME=<folder with the archives> python3 tools/linux/hook_lines.py 12
"""
import json
import os
import sys

KRKR2 = os.environ.get("FSN_KRKR2", "")
GAME = os.environ.get("FSN_GAME", "")
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(KRKR2, "tools", "game-smoke", "core"))
from krkr2_headless import HeadlessClient  # noqa: E402

ENGINE = os.path.join(KRKR2, "out", "linux", "release", "bin", "krkr2", "krkr2")
HOOK = os.path.join(ROOT, "hook", "fate_mining.tjs")
COMPAT = os.path.join(ROOT, "hook", "fate_compat.tjs")


class Game:
    """The running game. `hook` runs the mining hook as soon as the game's window object is there."""

    def __init__(self, hook=True, boot_frames=20, args=(), game=None):
        # The patch's scripts take their phone path when the system names itself as one (the
        # test build of krkr2 reads the name from here; docs/DEVELOPING.md has the change).
        # `args` are further engine arguments, "-name=value", which the game's scripts can read.
        os.environ["KRKR2_OSNAME"] = "iPhone OS"
        self.client = HeadlessClient(ENGINE, game or GAME, seed=0,
                                     engine_args=("--loglevel=" + os.environ.get("FSN_LOGLEVEL", "warn"),) + tuple(args))
        self.client.step(boot_frames)
        if hook:
            # As the app does: what the patch's scripts miss on this engine, then the hook. A
            # script outside the game's archives is found by its full name only.
            self.ev('Scripts.execStorage("file://.%s")' % COMPAT)
            print("compat gave the window:", self.ev("global.__compat"))
            self.ev('Scripts.execStorage("file://.%s")' % HOOK)
            print("hook version:", self.ev("global.__mine.version"))

    def ev(self, script):
        """Runs TJS and gives the result as the engine prints it."""
        return self.client.evaluate(script)

    def js(self, script):
        """A hook call that answers JSON."""
        out = self.ev(script)
        try:
            return json.loads(out)
        except Exception:
            return out

    def step(self, n=1):
        return self.client.step(n)

    def click(self, x=780, y=590):
        return self.client.click(x, y)

    def waiting(self):
        return self.ev("kag.clickWaiting") in (1, "1", True)

    def shot(self, path):
        self.client.screenshot(path)
        return path

    def said(self):
        """What the engine wrote to its error output so far."""
        try:
            return self.client._stderr_text()
        except Exception:
            return ""

    def close(self):
        try:
            self.client.quit()
        except Exception:
            pass
        self.client.close()
