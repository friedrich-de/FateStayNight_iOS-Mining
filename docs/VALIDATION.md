# What was checked

State of 5 December 2026, pre-release 0.1 (build 0.1.6). The game is the Japanese game of the Ultimate Edition patch
v1.1.5 (the eleven archives the README names), from a player's own copy.

## Checked

**Without game files** (every build on GitHub runs these):

| Check | Result |
|---|---|
| `build/kit/dict_test kit` (dictionaries, import, Yomitan's inflection tests) | 1,666 checks pass |
| `build/kit/kit_test kit` (the kit against a made-up AnkiConnect and audio source) | 195 checks pass |
| `build/kit/anki_app_test`, `build/kit/anki_target_test kit` | 189 and 100 checks pass |
| `node --test kit/tests/page/*.test.mjs` (the popup page's arithmetic) | 12 pass |
| `app/Tests/FolderImportTests.swift` (the import from Files: what is copied, what is refused) | 8 checks pass |

**Every scene of the game, fast-forwarded** ([how](DEVELOPING.md#every-scene-fast-forwarded)). Each of the 724
scene files was opened in a fresh game through the patch's own flow chart and fast-forwarded until the game was in
another scene or back at the title; at every choice of the flow chart the first button was taken. 719 of the files
are in the flow chart; five are not and cannot be opened this way.

| Where | Result |
|---|---|
| krkr2 for Linux (`tools/sweep/linux_pass.py`) | 718 of the 719 scenes run through: 669 into a next scene, 49 to the title (the endings, the bad ends and their Tiger Dojo), 112 choices taken. No script error of the game and no note of the hook in any of them. The last episode's staff roll outlasts the driver's patience on this engine's clock; clicked through from outside it runs to the title. The engine has no `extrans` plugin: 20 warnings for its two transitions. |
| KiriKit's Mac harness, the engine of the app, as build 0.1.1 had it (`tools/sweep/mac_pass.sh`) | Of the 719 scenes, 710 run through and nine crash, all at the same place in the engine: where the game mirrors a picture (`セイバールート三日目-04`, `十一日目-09`, `-11`, `-12`, `十三日目-02`, `凛ルート十四日目-26`, `桜ルート十四日目-04`, `十五日目-05`, `-10`). No message box and no script error in any scene. |
| KiriKit's Mac harness with `engine/patches/krkr2.patch`, as the builds from 0.1.2 on have it | All 719 scenes run through, the nine among them: 603 into a next scene, 66 to the title, 50 that the driver of that run did not see by name and that were run again with the driver as it is now (it looks at every frame): 49 seen, one that goes by within a single frame of fast-forward. No message box and no script error. In two of the 719 runs the engine crashed after the scene was through, while the game was quitting (once in the sound thread, once freeing a picture that was still being loaded). |

On both engines the three routes' five epilogues and the last episode run to the title, staff rolls included.

**Reading on line by line, on krkr2 for Linux**, with a click for every line and the hook asked at each: the whole
prologue (2,324 lines, 759 with a voice) and 4,773 lines of the first days of two routes (1,840 with a voice). Every
line had its text, and no line a note of a problem. `tools/linux/hook_lines.py 120` checks more of each line: a place
for each character, three taps on characters that come back as those characters, a tap beside the text that is the
game's, the voice's file (TCW and Ogg). A character's place was compared with the picture for two lines.

**Every tag and every member of the game's window the scripts use.** The 433 KAG tags in the game's 1,015 script
files are all known to the running game or defined by a plugin script the game loads later, but for a handful in
files the game never runs. Of the 136 members of the window the scripts name, the ones the engine lacks are given
by `hook/fate_compat.tjs` or stand in code that is not run.

**The game on KiriKit's Mac harness** (macOS 26.6, Apple silicon):

* The game starts in half a second and reaches the prologue; the first line is drawn as on the PC.
* With fast-forward held, the whole prologue (three days, 680 pages) runs to the title.
* `kag.voice.play` of a voice gives the status "play", the music's status is "play", the engine's sound output runs.
* The system saves are written.
* `shiorikrkr_decode_sound`: a TCW voice (104,112 frames at 22,050 Hz, mono) and an Ogg voice (111,744 frames at
  24,000 Hz, mono) decode; a name that is no sound is refused.
* The game stops and starts again in the same process.
* A layer with marked pixels, mirrored left-right and then up-down, has the marks where they belong.

**The app in the iPhone Simulator** (iPhone 17 Pro, iOS 27.2, on Apple silicon), with a made-up AnkiConnect, audio
source and dictionary (`tools/mining_page/neighbours.mjs`):

* The launcher finds the game folder; the game runs in the app and reads on by taps.
* A tap on 稲妻 in an earlier line of the page marks the word and shows the dictionary. The card has the word, its
  reading and meaning, the sentence of that line with the word in bold, and the picture of the screen.
* A tap on 問おう in a voiced line finds 問う. The card has the line's voice as AAC (4.7 s, mono, 22,050 Hz; its
  loudness over time has the shape of the spoken line) and the picture.
* A word Anki has already is marked as known.
* With an audio source set, the popup has its loudspeaker, and playing a word reports no error.
* Build 0.1.2 starts and draws the prologue's first line; the unsigned package builds (5.3 MB).
* The import: the system's folder picker opens, a folder under "On My iPhone" is chosen and its archives are
  copied (three small files that stand in for archives; an English archive and a text file beside them are left).

**Auto save and continue** ([AUTOSAVE.md](AUTOSAVE.md)), as build 0.1.6 has it:

* On KiriKit's Mac harness, `tools/autosave/mac_check.py`, five starts of the game, all as they have to be. In a
  game without saves 23 lines are read: a save is written at each page where two seconds have passed since the
  last (six of seven pages), in 4 ms, 105 KB. The game is killed. The next start goes on at the first line of the
  page of the last save, at its eighth frame, with the same music and settings as before; a picture of the screen
  shows the page as it was. A save asked for as the app asks when it leaves the screen is written, with the pages
  before it (277 KB after three pages). A start with the logo in its way goes on from that page too. At the title,
  reached by a start and by the game's own way back, a save that is asked for is refused and the file stays as it
  is. A file that is no save leaves the game at its title, without a message box.
* In the Simulator: the launcher's card and switch; "Start game" without a save and "Continue" with one, and when
  the place was saved last. The game saves while it is read, saves again when another app comes to the front (the
  log says so and the file is the larger one), goes on when it is brought back, and after the app was ended the next
  start is at the page that was on the screen, in the middle of the prologue's first day.

**The touch controls** of build 0.1.6, in the Simulator, the mouse standing in for one finger and for two (with the
Option key): a finger held for a second opens the game's menu, and lifting it is no tap; a tap with two fingers
closes the menu again; two fingers held for three and a half seconds skip through the pages for as long as they are
held, and lifting them opens no menu; taps read on as before. The launcher lists the controls.

## Not checked yet

* **A real iPhone or iPad**: sound by ear, speed, memory, heat, a long session. The game was reported from an
  iPhone as running, with the game folder copied in through the Files app (build 0.1.4).
* **Auto save and the touch controls on a device**: real fingers, and the system ending the app while it is in the
  background. In the Simulator the app was ended from outside after it had left the screen.
* **The import from Files on a device** (a copy of 5 GB, from the device or from iCloud Drive). Its rules are
  checked, and the picker and a small copy in the Simulator; a real iPhone and a folder in iCloud Drive are not.
  The picker the builds up to 0.1.3 had was reported from a real iPhone as not reacting; 0.1.4 has another.
* **AnkiMobile** in this app. The code is the mining kit's, which was checked in the Oretsuba port.
* **Playing at reading speed beyond the first days**: the pass over all scenes fast-forwards, takes the first choice
  everywhere and starts every scene with the game's flags as a new game has them, so a branch inside a scene that
  depends on earlier choices is taken one way only.
* **The save and load menus, the flow chart's own screen, the settings, the extras**, and the opening films.
* **The optional archives** `patch_vita_ost.xp3` and `patch_h.xp3`: the app gives them to the engine when they are
  in the folder; neither was tried.
* **Leaving the game and starting it again from the launcher** without ending the app. The engine can crash while
  a game is quitting (two of 719 runs of the pass above).
* **A word's sound by ear**, and whether the game's sound goes on beside it on a device.

## Known limits

* The game runs at its own 800x600. The patch's scripts turn their high-resolution mode off on this engine, so the
  HD picture sets are not used.
* The newer opening films (`patch_op.xp3`) are H.264, which the engine's film decoder does not have; the app leaves
  that archive out. Whether the original films in `video.xp3` play was not tried.
* The text of a choice cannot be looked up: a tap on a choice takes it.
* The patch's switches that live in the PC version's menu bar (soundtrack version and others) have no place in the
  app yet.
* After an ending, or after "Return Top", the auto save still holds the last page of the story, and "Continue"
  goes back to it.
* Build 0.1.5 had a first auto save: it saved every five lines, and a save taken while the game stood at its title
  put the title in the place of the reader's page. 0.1.6 saves at every page and never at the title.
* No sending of lines to a VN Mining Server.
