# What was checked

State of 5 December 2026, pre-release 0.1. The game is the Japanese game of the Ultimate Edition patch v1.1.5 (the
eleven archives the README names), from a player's own copy.

## Checked

**Without game files** (every build on GitHub runs these):

| Check | Result |
|---|---|
| `build/kit/dict_test kit` (dictionaries, import, Yomitan's inflection tests) | 1,666 checks pass |
| `build/kit/kit_test kit` (the kit against a made-up AnkiConnect and audio source) | 195 checks pass |
| `build/kit/anki_app_test`, `build/kit/anki_target_test kit` | 189 and 100 checks pass |
| `node --test kit/tests/page/*.test.mjs` (the popup page's arithmetic) | 12 pass |
| `app/Tests/FolderImportTests.swift` (the import from Files: what is copied, what is refused) | 8 checks pass |

**The hook, on krkr2 for Linux** (`tools/linux/hook_lines.py 120`): the first 120 lines of the prologue, 19 of them
with a voice. Every line had its text and a place for each character; three taps on characters of each line came
back as those characters; a tap beside the text was the game's; lines of one page had their own voices; the voice's
file was found (TCW and Ogg). A character's place was compared with the picture for two lines.

**The game on KiriKit's Mac harness** (macOS 26.6, Apple silicon):

* The game starts in half a second and reaches the prologue; the first line is drawn as on the PC.
* `kag.voice.play` of a voice gives the status "play", the music's status is "play", the engine's sound output runs.
* The system saves are written.
* `shiorikrkr_decode_sound`: a TCW voice (104,112 frames at 22,050 Hz, mono) and an Ogg voice (111,744 frames at
  24,000 Hz, mono) decode; a name that is no sound is refused.
* The game stops and starts again in the same process.

**The app in the iPhone Simulator** (iPhone 17 Pro, iOS 27.2, on Apple silicon), with a made-up AnkiConnect, audio
source and dictionary (`tools/mining_page/neighbours.mjs`):

* The launcher finds the game folder; the game runs in the app and reads on by taps.
* A tap on 稲妻 in an earlier line of the page marks the word and shows the dictionary. The card has the word, its
  reading and meaning, the sentence of that line with the word in bold, and the picture of the screen.
* A tap on 問おう in a voiced line finds 問う. The card has the line's voice as AAC (4.7 s, mono, 22,050 Hz; its
  loudness over time has the shape of the spoken line) and the picture.
* A word Anki has already is marked as known.
* With an audio source set, the popup has its loudspeaker, and playing a word reports no error.
* The unsigned package builds (5.3 MB).

## Not checked yet

* **A real iPhone or iPad**: sound by ear, speed, memory, heat, a long session.
* **The import from Files on a device** (a copy of 5 GB); its rules are checked, the copy itself is not.
* **AnkiMobile** in this app. The code is the mining kit's, which was checked in the Oretsuba port.
* **The game beyond its first 120 lines**: choices, the save and load menus, the opening films, the later days and
  routes, the extras.
* **The optional archives** `patch_vita_ost.xp3` and `patch_h.xp3`: the app gives them to the engine when they are
  in the folder; neither was tried.
* **Leaving the game and starting it again from the launcher**, and the app going to the background and back.
* **A word's sound by ear**, and whether the game's sound goes on beside it on a device.

## Known limits

* The game runs at its own 800x600. The patch's scripts turn their high-resolution mode off on this engine, so the
  HD picture sets are not used.
* The newer opening films (`patch_op.xp3`) are H.264, which the engine's film decoder does not have; the app leaves
  that archive out. Whether the original films in `video.xp3` play was not tried.
* The patch's switches that live in the PC version's menu bar (soundtrack version and others) have no place in the
  app yet.
* No auto save and continue yet, and no sending of lines to a VN Mining Server.
