# Auto save and continue

A switch in the launcher, on unless it is turned off. With it on, the app keeps the reader's place by itself, and the
game starts where it was left, without the logo, the title menu and the load screen.

## What it does

* **It saves without a sound** every 5 lines, and at once when the app leaves the screen (the home gesture, another
  app, the lock) or the game is closed. There is no message, no sound and no pause. Where fast-forward passes many
  lines in a moment, two seconds lie between two saves.
* **It saves into a slot of its own**, the file `data1200.ksd` in the save folder. The game keeps the player's saves
  in the slots 0 to 959 and shows only those in its menus, so no menu shows this one: it cannot be written over a
  save or a quick save of the player's, and the player's saves do not touch it.
* **The game starts at the page that was being read.** The launcher's button reads "Continue" when there is such a
  save. It is a save of the game's own kind, and it comes back the way any load of the game does: the picture, the
  music and the text history as they were, and the page from its first line.
* The title menu is still there: the game's menu leads to it (a tap with two fingers, then タイトルに戻る), for a new
  game, another save, the flow chart, the gallery or the settings. Whatever is read after that becomes the new place
  after five lines.

It does not save where the game itself would take no save: at the title, in the menus, and while the game has
saving turned off. There the last save, at most five lines old, stays.

With the switch off nothing is saved, the game starts at its title, and an existing `data1200.ksd` is left alone.

## How it works

`hook/fate_autosave.tjs` runs beside the game's scripts, as the mining hook does.

* It counts the lines as they come to their click wait and calls the game's own save function
  (`kag.saveBookMark`) for slot 1200. The game names the files of slots from 999 on `data<N>.ksd` and uses a few
  of them for itself (1000 for its own restart); 1200 is none of them.
* When the app is sent to the background or the game is closed, the app asks for one more save and has the game
  write what it keeps beside its saves (what was read, the settings), which it otherwise writes when it is closed.
* At the start the app asks the script, frame by frame, to go on from the save. The script waits until the game's
  start script is through and then calls the game's own load function (`kag.loadBookMark`). Without a save the
  logo and the title come as always.

## Trying it without the app

`tools/linux/autosave_check.py` (the Linux test engine of [DEVELOPING.md](DEVELOPING.md)) reads 23 lines with the
auto save on, ends the game, starts it again and checks that the page that was being read is shown from its first
line and that reading goes on from there.
