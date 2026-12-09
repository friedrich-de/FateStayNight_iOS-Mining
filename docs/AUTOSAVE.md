# Auto save and continue, and a save at every choice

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

**A second copy.** The game writes a save over the one before it, and a device that loses power in that moment can
come back with a save that cannot be read. So the app keeps a copy of the auto save beside it,
`data1200.ksd.kept`: after a start has gone on from the save, when the app leaves the screen, and once a minute
while reading. A start that cannot read the save puts the copy in its place and goes on from there, which is at
most a minute of reading earlier; nothing on the screen says so, the app's log does. When neither can be read, the
game starts at its title. (A save cut short, as a power cut can leave one, crashed the engine at every start until
the fix in `engine/patches/krkr2.patch`; it is now a save that cannot be read like any other.)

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

* **The second copy** is the app's work, not the script's (`keep_place` and `resume_step` in
  `app/Sources/Native/fate_engine.mm`, the file calls in `save_keep.h`). Whenever the save's file is another than
  the one the copy was made of, the save is made certain on the disk and copied: under a name of its own first,
  made certain too, and only then renamed to `data1200.ksd.kept`, so the copy is a whole save or the copy that was
  there before. Nothing is copied while a start has yet to read the save, nor a save that a start could not read,
  nor, at a start from the title, the save that was there before it. When the script answers that the save could
  not be read, the copy is written over the save (once a start) and the script is asked again.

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

The harness is not the app, so the second copy is not part of these starts: `build/kit/save_keep_test`
(`make -C kit test`) checks the file calls, and the copy at work was checked in the Android app.

[VALIDATION.md](VALIDATION.md) says what these and the runs in the Simulator and the Android emulator found.

## A save at every choice

With the launcher's switch **Save at every choice** on (it is on unless turned off), the game writes a save by
itself whenever it shows a choice. Unlike the auto save above, this is one of the game's own saves, on its Save and
Load screens like any other, so the reader can go back to any choice of the story without having saved there.

* **Where they go.** The game's screens show 300 places for saves, 20 a page on 15 pages. The saves of the choices
  take the places 101 to 300, pages 6 to 15, and of those only places that are empty: no save of the player's is
  written over, wherever it lies, and pages 1 to 5 are the player's alone. When no place on those pages is empty,
  the oldest save of a choice is written over, so the pages hold the last 200 choices (the whole story has 111).
  A save the player has locked on the game's screen, or has moved to pages 1 to 5, is the player's from then on.
  The same choice shown again right after (a save of it was loaded) takes its own place again.
* **What a save holds.** It is the game's own save and comes back as any save does: at the beginning of the last
  page before the choice; one tap, and the choice is there. Its picture shows the choice, and its note names the
  answers ("Auto: ... / ..."). It is written without the game's way back through the pages read before, which
  makes it a twentieth of the size (about 100 kB).

With the switch off the game writes none; the saves that are there stay, as the player's own do.

`hook/fate_choices.tjs` is the script, run after the others (`OreConfig.choices_path`, `GamePaths.savesChoices`).
The app calls `global.__choice.start()` every frame until it answers 1: the script ties itself to the step of the
game's flow chart, whose answer 2 says that a choice is shown, and to the end of the fade the choice's buttons come
in with, so the save's picture shows the choice. The save is `kag.saveBookMark(place, false)` with the note set
before it. Which saves are the script's is kept in the game's own settings file (`sf.autoChoiceSaves`: for each its
file number, the choice, and the time the game noted for it); a place the player has saved to since has another
time and is left alone. `global.__choice.state()` says where it stands, as JSON.

`tools/choices/fate_choices_check.tjs` is the check's driver inside the game, for KiriKit's Mac harness: it opens a
scene that ends in a choice, fast-forwards, notes at every choice what the script says, takes the first answer, and
at the choice it is told to stop at loads the save of the first choice instead, after which that first choice has to
stand again ([DEVELOPING.md](DEVELOPING.md#a-save-at-every-choice)).
