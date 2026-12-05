# Auto save and continue

With the launcher's switch **Auto save and continue** on (it is on unless turned off), the game keeps the reader's
place by itself:

* it saves, without a sound or a picture, at **every page** that is read and **when the app leaves the screen**;
* the next start goes on from there: the start button reads **Continue**, and the game comes up at the beginning of
  the page that was being read, past the logo and the title.

The save is the game's own kind of save in a slot of its own, `data1200.ksd` in the save folder. The game shows the
slots 0 to 959 in its menus (the last ten are the quick saves) and keeps 999 and 1000 for itself, so no menu shows
this one and none of the player's saves is written over. Loading one of your own saves, or starting anew, moves the
place the auto save keeps: it follows what is read.

With the switch off nothing is saved and the game starts at its title; a save that is there stays as it is.

## What comes back

A save of this game holds the place the game noted last, and it notes one at the beginning of every page. So the
game comes back at the page's first line, with the picture, the music and the variables of that moment, as after any
load from the game's menu. The lines of the page that were read are shown again as they are clicked through.

The game also keeps the last 24 places for its way back through the pages read, and a save holds those too: one to
two megabytes, where the place alone is a twentieth of that. The save at every page leaves them out; the save when
the app leaves the screen has them. After the app was left and later ended by the system, which is how an app
usually ends, the game comes back whole. After a crash it comes back at its page, without the way back to the pages
before it.

The title is never saved: a place at the title (after an ending, or after "Return Top" in the game's menu) leaves
the last page of the story in the save. "Continue" then goes back to that page; the game's menu leads to the title
from there, or turn the switch off for a start at the title.

A save that cannot be read is left alone and the game starts at its title.

The save is the same with and without the patch's high-resolution pictures: one written with them is read without
them, and the other way round.

## How it is made

`hook/fate_autosave.tjs` is a script run in the game after the mining hook. The app calls four functions of it:

| | |
|---|---|
| `global.__auto.start(lines, resume)` | once, when the game's window object exists |
| `global.__auto.resume()` | after every frame until it answers 1 (loaded) or -1 (no save, or not readable) |
| `global.__auto.save(1)` | before the game is paused (the app leaves the screen) and before it is closed |
| `global.__auto.state()` | for checks: where the auto save stands, as JSON |

* **When there is something to save.** The script wraps `kag.storeFlags`, which the game calls where it notes a
  place, and the two functions behind a click wait. At a click wait it saves when a place was noted since the last
  save, the game allows saving (`kag.canStore()`), the place is one of the story's (not the title's script, not the
  start script's) and two seconds have passed since the last save nobody asked for: fast-forward passes many pages a
  second.
* **The save** is `kag.saveBookMark(1200, false)` at a page and `kag.saveBookMark(1200, true)` when asked for. The
  game's own note "nothing has changed since the last save" is put back after it, so the game still warns before
  the title or the end that a place is in none of the player's saves. A save that is asked for also writes the
  game's system variables (what was read, the settings), which the game otherwise writes when it is closed.
* **Going on** waits until the game's start script (`first.ks`) has handed over to the title's script, which is
  within the first frames, and loads the save with `kag.loadBookMark(1200)`, as the patch itself does where it loads
  a save at the start (`-loadsaveatindex`). The title's script has by then switched the player's setting "show
  effects at once" off for its logo; the script puts it back.
* **The way back to the title** ("Return Top") is a save of the game's own, slot 999, written whenever the title's
  menu comes up. A start that goes on past the title uses the one an earlier start wrote.

In the app: `OreConfig.autosave_path`, `.autosave_lines` (1: every page) and `.resume`
(`app/Sources/Native/api/ore_api.h`), `GamePaths.keepsPlace` and the card "Your place in the story" in the launcher.

## Checks

`tools/autosave/mac_check.py GAME OUT` runs five starts of the real game on KiriKit's Mac harness, which drives the
game through the interface the app uses (see [DEVELOPING.md](DEVELOPING.md)); `fate_autosave_check.tjs` is the
driver inside the game that reads and reports.

| Start | What has to hold |
|---|---|
| `read` | 23 lines are read in a game without saves, then the game is killed. There is a save by then. |
| `again` | Told to go on: the first line that waits is the first line of the page the last save was written at. 9 lines are read, a save is asked for as when the app leaves the screen, and it holds the page on the screen and the pages before it. |
| `title` | Not told to go on: logo, title. A save asked for at the title is refused; the save's file is as it was. |
| `back` | Told to go on, with the logo in its way: the first line is the first line of the page `again` stood at. After the game's way back to the title a save asked for is refused. |
| `broken` | The save's file is made unreadable: the game comes to its title. |

[VALIDATION.md](VALIDATION.md) says what these and the runs in the Simulator found.
