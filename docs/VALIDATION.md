# What was checked

State of 5 December 2026, pre-release 0.1 (build 0.1.9). The game is the Japanese game of the Ultimate Edition patch
v1.1.5 (the eleven archives the README names), from a player's own copy.

The sections below are about the engine, the scripts and the iPhone and iPad app. The Android app, which was added
on 9 December 2026, has [a section of its own](#android) at the end.

## Checked

**Without game files** (every build on GitHub runs these):

| Check | Result |
|---|---|
| `build/kit/dict_test kit` (dictionaries, import and updates, Yomitan's inflection tests) | 1,711 checks pass |
| `build/kit/kit_test kit` (the kit against a made-up AnkiConnect and audio source) | 220 checks pass |
| `build/kit/anki_app_test`, `build/kit/anki_target_test kit` | 189 and 100 checks pass |
| `node --test kit/tests/page/*.test.mjs` (the popup page's arithmetic) | 12 pass |
| `app/Tests/FolderImportTests.swift` (the import from Files: what is copied, what is refused) | 9 checks pass |
| `engine/sound/sound_test.cpp` (the limiter and the change of sample rate, with made-up sounds) | 25 checks pass |

**Every scene of the game, fast-forwarded** ([how](DEVELOPING.md#every-scene-fast-forwarded)). Each of the 724
scene files was opened in a fresh game through the patch's own flow chart and fast-forwarded until the game was in
another scene or back at the title; at every choice of the flow chart the first button was taken. 719 of the files
are in the flow chart; five are not and cannot be opened this way.

| Where | Result |
|---|---|
| krkr2 for Linux (`tools/sweep/linux_pass.py`) | 718 of the 719 scenes run through: 669 into a next scene, 49 to the title (the endings, the bad ends and their Tiger Dojo), 112 choices taken. No script error of the game and no note of the hook in any of them. The last episode's staff roll outlasts the driver's patience on this engine's clock; clicked through from outside it runs to the title. The engine has no `extrans` plugin: 20 warnings for its two transitions. |
| KiriKit's Mac harness, the engine of the app, as build 0.1.1 had it (`tools/sweep/mac_pass.sh`) | Of the 719 scenes, 710 run through and nine crash, all at the same place in the engine: where the game mirrors a picture (`セイバールート三日目-04`, `十一日目-09`, `-11`, `-12`, `十三日目-02`, `凛ルート十四日目-26`, `桜ルート十四日目-04`, `十五日目-05`, `-10`). No message box and no script error in any scene. |
| KiriKit's Mac harness with `engine/patches/krkr2.patch`, as the builds from 0.1.2 on have it | All 719 scenes run through, the nine among them: 603 into a next scene, 66 to the title, 50 that the driver of that run did not see by name and that were run again with the driver as it is now (it looks at every frame): 49 seen, one that goes by within a single frame of fast-forward. No message box and no script error. In two of the 719 runs the engine crashed after the scene was through, while the game was quitting (once in the sound thread, once freeing a picture that was still being loaded). |

| KiriKit's Mac harness with the patch's high-resolution pictures (`FSN_HD=1`), the engine as the builds from 0.1.7 on have it | All 719 scenes run through, and no message box once a film has its window: before that, the four scenes that begin an opening film (`プロローグ3日目`, `セイバールート三日目-12`, `凛ルート三日目-06`, `-07`) stopped with the patch's report of a script error; run again with `hook/fate_compat.tjs` as it is now, they are through. In one of the 719 runs the engine crashed after the scene was through, while the game was quitting. |

On both engines, and with the high-resolution pictures, the three routes' five epilogues and the last episode run
to the title, staff rolls included.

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

**The high-resolution pictures** (`patch_hd.xp3`, the README's [section](../README.md#high-resolution-pictures)),
as build 0.1.7 has them:

* On KiriKit's Mac harness: the picture is 1280x960 over the game's coordinates of 800x600, and the prologue's
  first line is drawn sharp. A tap at a character's place in the picture is that character for the mining hook
  (three characters of a line and a place beside the text). `tools/autosave/mac_check.py` with `FSN_HD=1`: the
  five starts all as they have to be (a page's save 129 KB in 7 ms).
* In the Simulator: the launcher shows the switch when the folder has the file. With it on the game shows the
  larger pictures; taps read on, a held finger opens the menu, a tap on the menu's "History" opens the history
  and a tap with two fingers closes it, so a touch lands where it is seen. A tap on 静か in a voiced line marks the
  word where it stands and shows the dictionary; the card has the word, the sentence, the line's voice and the
  picture of the screen at 1280x960 (214 KB). The auto save writes its saves; a save written without the pictures
  goes on with them, and one written with them goes on without. A new game from the title reaches the
  prologue. With the pictures the app took 181 MB of memory in the middle of the prologue's first day, without
  them 134 MB.

**The touch controls** of build 0.1.6, in the Simulator, the mouse standing in for one finger and for two (with the
Option key): a finger held for a second opens the game's menu, and lifting it is no tap; a tap with two fingers
closes the menu again; two fingers held for three and a half seconds skip through the pages for as long as they are
held, and lifting them opens no menu; taps read on as before. The launcher lists the controls.

**The sliders under a finger** and the dictionary under the game's menu, as build 0.1.8 has them, in the Simulator
with the high-resolution pictures on, the mouse standing in for a finger: in the game's settings a tap on the bar of
the music's volume puts the knob there (the game then says 30), and a finger pulled along the bar of the effects'
volume takes the knob with it. A tap on 稲妻 shows the dictionary; with the game's menu open over the text the same
tap shows none and is the menu's; with the menu closed again it shows the dictionary as before.

**A save at every choice** ([AUTOSAVE.md](AUTOSAVE.md#a-save-at-every-choice)), as build 0.1.8 has it:

* On KiriKit's Mac harness, with `tools/choices/fate_choices_check.tjs`: a scene of the first day is opened and
  fast-forwarded. At its choice (three answers) the game writes a save to place 101 in 17 ms, with the note
  "Auto: " and the three answers; the first answer is taken, and the next choice, on the third day, is saved to
  place 102. The save of the first choice is then loaded: the first choice stands again, and is saved to place
  103. A second run on the same saves, with the pages made three places small and the save at place 102 made the
  player's (another time noted for it): the first choice, which is the one saved last, takes its own place again;
  the next finds no place empty and is written over the oldest save of a choice; the player's is left as it is
  (7 to 23 ms a save).
* In the Simulator, with those saves in the app: page 6 of the game's Load screen shows them, each with its
  picture and, below, its name, time and note; one is loaded from there, and the game comes back and shows the
  choice. The launcher's card "Your place in the story" has the switch with its text, and the app's log says that
  the script tied itself to the game at once.

**The furigana**, as build 0.1.9 has them, on KiriKit's Mac harness, with and without the high-resolution
pictures, on pictures of the screen enlarged: a reading on the first line of a page (一成) and one on a later line
(柳洞一成) stand clear of the word below and of the line above, where before the outlines of reading and word
ran into each other; three and four pixels higher were tried too and left it too near the line above. In the
history a reading (衛宮) stands clear of its word the same way, and the page is otherwise as it was. In the
Simulator the history of build 0.1.9 opens with a swipe and shows its page.

**The sound output** ([how it works](DEVELOPING.md#the-sound-output); 29 December 2026, after a player's recording from
a phone had a rattle in the voices). The recording holds five voice lines over music of one scene. Put together
again from the game's files, the lines and the music match the recording at the loud peaks only with the fault of
KiriKit's limiter in the sum (-28 to -32 dB off, -15 to -19 dB without it). The same scene and lines on KiriKit's
Mac harness, the engine's output before and after the change:

| | before | after |
|---|---|---|
| Dents (a loud value followed at once by one a fifth to a quarter lower) in 90 s | 554 | 3 |
| Highest value (1.0 is full scale) | 1.000 | 0.970 |
| How far the loud peaks are off from the plain sum, its volume aside | -17 dB | -43 to -51 dB |

With the lines and the music fed to the mixer alone, the tones the change of sample rate adds above the voices' own
range fell from -25 dB to -93 dB, and the loss of 4 dB between 7 and 9.4 kHz is gone. The mixer takes about half a
percent of one core of a PC. These are measurements; build 0.1.34 was then reported to sound good, without the
rattle.

## Not checked yet

* **The transitions with the high-resolution pictures on the iPhone** (0.1.25 and 0.1.28): the engine change is
  the Android one, checked there; the iPhone package was built with it, not run.
* **A real iPhone or iPad**: sound by ear, speed, memory, heat, a long session. The game was reported from an
  iPhone as running, with the game folder copied in through the Files app (build 0.1.4).
* **Auto save and the touch controls on a device**: real fingers, and the system ending the app while it is in the
  background. In the Simulator the app was ended from outside after it had left the screen.
* **The sliders, the save at every choice and the furigana on a device.** The sliders were tried with a mouse, not
  a finger, and of the sliders the two volumes; the knob of a scroll bar was not tried. No choice was reached by
  reading in the app: the saves were written on the Mac harness in fast-forward, and of the three one has the
  picture of a logo where the other two show the choice's answers, which was not looked into. The furigana were
  looked at in the game's main font; the smaller fonts of the interludes and the night scenes, and vertical
  text, were not.
* **The high-resolution pictures on a device**: speed, memory and heat with the larger pictures, and adding the
  file to the game folder in the Files app. Whether an opening film plays with them was not tried either: the
  pass over all scenes fast-forwards past the films.
* **The import from Files on a device** (a copy of 5 GB, from the device or from iCloud Drive). Its rules are
  checked, and the picker and a small copy in the Simulator; a real iPhone and a folder in iCloud Drive are not.
  The picker the builds up to 0.1.3 had was reported from a real iPhone as not reacting; 0.1.4 has another.
* **AnkiMobile** in this app. The code is the mining kit's, which was checked in the Oretsuba port.
* **Playing at reading speed beyond the first days**: the pass over all scenes fast-forwards, takes the first choice
  everywhere and starts every scene with the game's flags as a new game has them, so a branch inside a scene that
  depends on earlier choices is taken one way only.
* **The save and load menus, the flow chart's own screen, the settings, the extras**, and the opening films.
* **The optional archives** `patch_vita_ost.xp3` and `patch_h.xp3`: the app gives them to the engine when they are
  in the folder; neither was tried. Nor were the two together with the high-resolution pictures.
* **Leaving the game and starting it again from the launcher** without ending the app. The engine can crash while
  a game is quitting (two of 719 runs of the pass above).
* **A word's sound by ear**, and whether the game's sound goes on beside it on a device.

## Known limits

* Without `patch_hd.xp3` the game runs at its own 800x600. Of the patch's high-resolution sets the app uses that
  first one (1280x960); the larger ones are left out.
* With the high-resolution pictures the patch sets the text a little narrower: a line was seen to hold one
  character more, so a page can break its lines at other places than without them.
* The newer opening films (`patch_op.xp3`) are H.264, which the engine's film decoder does not have; the app leaves
  that archive out. Whether the original films in `video.xp3` play was not tried.
* The text of a choice cannot be looked up: a tap on a choice takes it.
* Two lines of the text are 13 pixels apart and a reading is 12 high: the furigana stand clear of their word and
  of the line above by a pixel or two, and cannot be given more without changing where the pages break.
* The patch's switches that live in the PC version's menu bar (soundtrack version and others) have no place in the
  app yet.
* After an ending, or after "Return Top", the auto save still holds the last page of the story, and "Continue"
  goes back to it.
* Build 0.1.5 had a first auto save: it saved every five lines, and a save taken while the game stood at its title
  put the title in the place of the reader's page. 0.1.6 saves at every page and never at the title.
* No sending of lines to a VN Mining Server.

## Android

State of 9 December 2026: the Android app as it came into `main`, its first published build 0.1.16, and the
fixes after it. It was tried in an Android emulator with the real game: first by hand, then with every scene of the
game played to its end and pictures of 2,141 places looked at, and by hand again on the published package. **It has not run on a phone or a tablet yet**, and the code for their
processors (arm64) has not run at all: the emulator runs the x86_64 build.

### Checked on Android

**Without game files** (every build on GitHub): `engine/build.sh android` builds the 17 libraries and the engine for
`arm64-v8a` and `x86_64`, the app builds, and lint finds nothing (a warning counts as an error). The checks of the
mining kit run in the iPhone job; the kit's code is the same in both apps.

**With the real game in an Android emulator**: a Pixel 6 profile with Android 15 (API 35, x86_64, 1080x2400, 4
cores, 4 GB of memory, Android System WebView 124), on a PC, with the emulator's own software graphics and without
sound output. The game folder, the eleven archives and `patch_hd.xp3`, was copied into the app's folder with `adb`.
Sound was checked through what Android says about the app's audio stream, not by ear.

* **The launcher** finds the game folder and shows the three switches, the one for the high-resolution pictures
  when the folder has `patch_hd.xp3`. The button reads "Start game" without an auto save and "Continue" with one.
* **The first start**, without the high-resolution pictures: the prologue's first line, sharp, the colours right
  (red and blue are not swapped), the Japanese text and the furigana where they belong. Ten taps read ten lines on.
* **The controls**: a finger held opens the game's menu and Back closes it; a swipe down opens the history, Back or
  a swipe up closes it; two fingers held skip for as long as they are held, and so does a held Ctrl key. In the
  game's settings the music's slider follows a pulled finger both ways. Once, a finger held while a picture faded
  did nothing.
* **The voices' rattle** (29 December 2026, [the sound output](DEVELOPING.md#the-sound-output)), in builds for testing
  with the old and the new sound, `tools/sound/voices.tjs` recorded with scrcpy, 130 s each: 1,261 dents with the
  old, 4 with the new, which look like steep waves of the sound itself. The highest value fell from 1.000 to 0.970.
  No gap in either; 5.7% and 6.0% of one core for the whole app. Leaving the app and coming back, and four changes
  of the audio output, end with the music running. The voices have 2 to 4 dB more between 4 and 11 kHz, the treble
  the old change of sample rate took away. The published package 0.1.34, installed over 0.1.23, keeps the game folder
  and the saves, goes on from the auto save and, read on by 20 taps, has no dent and the same highest value.
* **Sound**: while the game plays, its stream runs at 48 kHz in stereo without a gap. It stops within a millisecond
  of the app leaving the screen (Home), also while a question of the game is open, and starts again when the app
  comes back; five quick rounds of leaving and coming back end with the game in front and the stream running.
* **Auto save and continue**: leaving the app writes the save. After the app was ended from outside, the next start
  is at the beginning of the saved page within three seconds.
* **The game's own saves**: Save from the game's menu writes a place, Load loads it after the game's question, and
  the place is still there after the app was ended and started again.
* **Exit game**: the game asks in a window it draws itself. Cancel goes on with the game; OK leads back to the
  launcher, three times in a row in the same run of the app, and "Continue" starts the game again each time.
* **Android closing the game screen in the background** (the developer option "Don't keep activities"), with the
  game's question open: the auto save is written and the sound closed; coming back starts the game again from the
  auto save.
* **The high-resolution pictures**: the picture is 1280x960 and the text visibly crisper; the slider and a tap on
  a word work as without them.
* **A long run**: two minutes of skipping, through the end of the prologue to the title, with the high-resolution
  pictures. The title shows and its music plays.
* **The import from a folder**: the system's picker opens, a folder in Downloads is chosen (eleven small files
  that stand in for the archives, and an English archive beside them, which is left out), and the launcher then
  finds the game folder.
* **The icon pressed while the game runs** brings the game to the front, also when the app was first opened
  another way than by its icon (Android puts a second launcher over the game then, which closes itself).

**Mining in the game**, in that emulator, with the made-up AnkiConnect, audio source and dictionary of
`tools/mining_page/neighbours.mjs`: the settings connect to the AnkiConnect and find its note type, download the
dictionary from an address, and the audio source answers. In the game a tap on 稲妻 marks the word and shows the
dictionary, and the game waits; Back closes the dictionary, and a tap beside the text reads on. The popup's
loudspeaker plays. "Add" makes a card with the word, its reading and meaning, the line with the word in bold and
the picture of the screen (800x600, and 1280x960 with the high-resolution pictures). From a voiced line the card
also has the line's voice as AAC (2.5 s, mono, 22,050 Hz). A word that has a card is shown as known. With the
game's menu open, a tap where the text was is the menu's.

**Every scene of the game, fast-forwarded in the app** ([how](DEVELOPING.md#every-scene-fast-forwarded)): each of
the 724 scene files opened in a fresh game, with the app's own scripts and switches, in a build for testing of the
code of 0.1.16, on three copies of that emulator side by side:

| | With the high-resolution pictures | Without them |
|---|---|---|
| Into a next scene | 667 | 667 |
| To the title | 42 | 42 |
| A staff roll that outlasted the driver's patience; run again with more, each reaches the title | 8 | 8 |
| Not in the flow chart: the patch's box, as on the Mac | 5 | 5 |
| Begun elsewhere in the scene's block, the scene itself not reached | 2 | 2 |
| Crashes, script errors, fatal lines in Android's log | none | none |
| Time for the 724 scenes | 1 h 38 min | 1 h 22 min |

So every scene of the flow chart runs to a next scene or to the title, with and without the high-resolution
pictures. The six epilogues and the two scenes that run into them reach the title in two to three minutes, the
last episode in nine (541 s and 489 s), its staff roll taking five and a half of them. Of the two scenes not reached,
`セイバールート二日目-09` lies behind an answer the driver never takes: reached by hand with the other answer and read
at reading speed with the high-resolution pictures, about 190 pages, it is fine. `桜ルート十五日目-16` opens at
`-17` and goes on to `-20` and `-29`. Four scenes ended in a later scene with the pictures than without, or the other
way round, and the passes took 109 and 111 choices: the driver looked for the next scene every 0.3 s, and fast-forward
passed a scene of a few lines in less (the four are followed by scenes of about 500 bytes). It looks at every frame
now; run again, the four end in that short scene, with no choice, both ways.

**The pictures of those passes**: at the 3rd, 15th, 45th, 120th and 300th place where a scene waits for a click,
2,141 places, each with and without the high-resolution pictures. All 4,282 were looked at on contact sheets, every
one that stood out at full size, and the two pictures of each place were compared by program: they show the same
moment, the largest difference (6.6 of 255) where the text breaks its lines elsewhere. No wrong colours, garbage,
seams, cut or doubled figures, text outside its window, missing characters or misplaced readings. One fault, only
while skipping: in `凛ルート十三日目-19` Rin's figure shows for two pages of fast-forward as the black page of the day
card ("13") before her picture is there; at reading speed she fades in as she should (none of 248 frames recorded
there shows it). Everything else that stood out is the game's own: Berserker's roar written as black squares, night
skies in a narrow strip that stays for pages, cut-in panels, a whispered line in a small font, negative and grey
pictures, letterboxed pages, a figure over the bars.

**At reading speed, on the published package 0.1.16** (the release's file, its SHA-256 and signature checked): the
app takes 29 MB installed, its data 12 MB, the game folder 6.2 GiB. From the tap on the start button to the game's
first picture: 1.5 s. The title and its menu, every page of CONFIG, the Load screen with three saves, the
Relationship screen, the history, three choices, 30 lines read with their readings where they belong, transitions
caught every 100 ms (no broken frame), a look-up in the mining popup, Home and back, "Exit game" and a second start:
all as they should be. **The opening film** plays from EXTRA, Movie (its pictures change and its sound plays); a new
game opens with the chant, not with the film. The font list in CONFIG names the PC's fonts: one Android does not
have (Tahoma) leaves the game's own face, MS Mincho gives a Mincho face, and the default brings the text back as it
was.

**The second copy of the auto save** ([AUTOSAVE.md](AUTOSAVE.md#what-comes-back)), in a build for testing: a copy is
written when a start has read the save, once a minute while reading (none while a page stands for two minutes) and
when the app leaves the screen (save and copy within about 40 ms, the same bytes). The emulator cut off hard three
times while pages were turned: each time the save came back unreadable, 86,016 bytes long, and the game went on from
the copy, 20, 41 and 24 seconds of reading earlier, with no message on the screen. A save of zeros, an empty save,
one cut to half its length and one whose header claims sizes beyond reason: the game goes on from the copy at its
page. Both files unreadable: the game starts from the beginning, and saves and copies are written again. No hitch in
the picture when a copy is written.

**A save cut short crashed the game at every start**, found while checking the copy: the engine read as many bytes
as the save's header named, past the end of a shorter file, and the patch's scripts read every save while the game
starts. A new game crashed too, so the player could not get back into the game until the file was removed. Fixed in
`engine/patches/krkr2.patch` ([DEVELOPING.md](DEVELOPING.md#what-the-patches-to-the-engine-change)) and checked in a
build for testing: the auto save cut to half goes on from the copy, on the page it was left at, and with "Auto save
and continue" off a new game starts; a save of the game's own cut to half shows on the Load screen with the game's
mark for a save that cannot be loaded, and loading it does nothing; the game's system file cut to half is read from
its backup. Eleven scenes of the pass and the four above, run again with this build, end as before. The iPhone app
has the same engine code; it was built, not run, with this change.

**The transitions with the high-resolution pictures** (11 December 2026, after a tester reported from a phone that
a transition looked "cut in half", as if it played twice, split about two thirds of the way over): up to 0.1.23 every
wipe with the high-resolution pictures on played twice, its pattern starting again at row 600 of 960 and column 800
of 1280; the circle wipe showed four circles and the day card wiped in twice. The cause was in the engine
([DEVELOPING.md](DEVELOPING.md#what-the-patches-to-the-engine-change)), so the iPhone app had it too. 0.1.25
stretched the 800x600 rules to the screen; 0.1.28 uses the patch's own high-resolution rules instead. Checked in the
emulator, now on the PC's graphics card (`-gpu host`): with 0.1.28 every wipe plays once over the whole screen, the
circle wipe shows one circle, and the twelve tiled rules show their pattern at the patch's size (the shutter wipe's
strips 51 pixels wide, where 0.1.25 had 32); the rules' grey levels span 0 to 255 as the PNGs' do. Without the
high-resolution pictures 294 of 302 pictures of the wipes are the same as before and the other 8 differ only in
timing. The pictures of ten scenes at reading speed with the high-resolution pictures, against 0.1.25's code: 153 of
153 the same. A few minutes of play: no error in the log, the same speed. Published packages installed over one
another, 0.1.23, 0.1.25 and 0.1.28: the game folder and the saves stay.

**Two crashes were found in the first runs and fixed**: one at the first start (the engine relies on a check that the
compiler removed at its highest optimisation level; the Android build keeps the check now) and one at "Exit game"
(a picture freed after the game had ended, see [DEVELOPING.md](DEVELOPING.md#what-the-patches-to-the-engine-change)).
No other crash and no "not responding" came up.

**How long a step of the game takes** there (the log's "600 steps" lines; a step has 16.7 ms on a 60 Hz screen).
The emulator's processor is a PC's, so a phone's numbers will differ:

| | 800x600 | 1280x960 |
|---|---|---|
| A page stands still | 0.2 ms | 0.8 ms |
| Reading on by taps | 0.4 ms, the longest 12 ms | 2.1 ms, the longest 32 ms |
| Skipping | 13 to 19 ms | 17 ms |
| Putting a changed picture on the screen | 0.7 to 1.1 ms | 1.4 to 5.3 ms |

**Memory**: with the high-resolution pictures the app took 266 MB shortly after a game's start and 444 MB after
the long run above, in a run of the app that had started several games. Back at the launcher, after games of a
minute each with the high-resolution pictures: 50 MB at a fresh start, 226, 312 and 398 MB after one, two and three
games (below, under the known limits).

**The key of the published builds**: a release package signed with it passes `apksigner verify`.

### Not checked yet on Android

* **A phone or a tablet**: the arm64 build, sound by ear, speed on a phone's processor (the engine draws on the
  processor there too), memory, heat, the battery, a long session, screens with a cutout, tablets, a split screen.
* **Android versions other than 15.** The app is built for Android 8.0 and later; older versions hide the system's
  bars and read the screen's cutout through other calls, which never ran.
* **A message box of the engine** (an error of the game's scripts, say), which the app shows as an Android dialog.
  None came up while a game ran, in all the scenes; the question at "Exit game" is drawn by the game. Messages
  during the game's start are only logged (below, the system file).
* **The opening films started by the story** at reading speed (the film from EXTRA plays).
* **A Tiger Dojo, a night fight and a staff roll at reading speed** by hand: their pictures in the passes are fine.
* **The real game folder through the import**, 5 GB from Downloads, a memory card or a USB stick, and the copy
  with a cable (the files went in with `adb`).
* **AnkiDroid in this app**, a dictionary from a file, a game controller, a mouse. The code for them is the
  Oretsuba port's, where it was checked.

### Known limits on Android

* **A game that ended leaves about 85 MB behind** for as long as the app runs: back at the launcher the app took
  226 MB after one game, 312 MB after two and 398 MB after three, where a fresh start takes 50 MB (with the
  high-resolution pictures). The app hands freed memory back to the system when a game ends and logs what the
  native side still holds: 128, 210 and 297 MB, so the memory is in use, not only kept for later; the number of
  threads does not grow. Android frees it when the app is closed (swiped away from the list of recent apps) or
  ended in the background. What holds it was not looked into, nor whether the iPhone app does the same.
* **A power cut can cost the last minute of reading**: a save written as the device loses power can come back
  unreadable, and the game then goes on from the copy kept beside it (above). The player's own saves in the game's
  menu have no copy, as on the PC; one that is cut short shows as a save that cannot be loaded.
* **While skipping**, `凛ルート十三日目-19` shows the day card's black page in Rin's place for a moment (above).
* **No flow chart in the app.** The patch's menus for phones have none (System.osName is "iPhone OS" on Android
  too), and on the PC the flow chart is a PDF beside the game, not in it.
* **The game's system file and its backup both unreadable** (`datasu.ksd`, `datasu.ksd.bak`, which the game writes
  one after the other): the game says so only in the log and stays black; it has removed both files by then, and
  the next start begins with the settings reset.
* The engine draws the picture on the processor, not on the graphics chip as on the iPhone.
* A second game folder beside the first is not offered for choice: the launcher takes the first by name.
