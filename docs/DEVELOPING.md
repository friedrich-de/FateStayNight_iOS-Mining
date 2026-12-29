# Developing

## The parts

| Folder | What |
|---|---|
| `engine/` | Fetches and builds the engine: [KiriKit](https://github.com/OWCramer/KiriKit) at a pinned commit, with `engine/patches/kirikit.patch`, and the krkr2 core KiriKit fetches, with `engine/patches/krkr2.patch`. `engine/sound/` has [the arithmetic of the sound output](#the-sound-output) and its check. For Android, `engine/patches/kirikit-android.patch` on top and `engine/android/` ([the Android build](#the-android-build)). Everything it fetches and builds goes to `engine/Vendor` (not in git). |
| `kit/` | The mining kit: dictionaries, Anki, the popup's page (see [MINING.md](MINING.md)). |
| `hook/` | The scripts the app runs in the game once the game's window object exists: `fate_compat.tjs` (members of the window that the patch's scripts read but define only in their high-resolution mode, in that mode the window of a film, which the patch sizes a film through, and [the furigana](#the-furigana)), `fate_mining.tjs` (the script that knows the game's page), `fate_touch.tjs` ([the game's sliders under a finger](#the-sliders-under-a-finger)), `fate_autosave.tjs` (auto save and continue) and `fate_choices.tjs` (a save at every choice; both in [AUTOSAVE.md](AUTOSAVE.md)). |
| `app/` | The Swift app and, in `app/Sources/Native`, the layer between the app, the engine and the kit. The layer is shared with the Android app. |
| `android/` | The Android app: a Gradle project with the Kotlin launcher and game screen, and in `android/app/src/main/cpp` the JNI code around the layer ([ANDROID.md](ANDROID.md)). |
| `tools/` | Project generation and packaging (`tools/apple`), the hook's check on Linux (`tools/linux`), the pass over all of the game's scenes (`tools/sweep`), the starts that check auto save and continue (`tools/autosave`), the driver that checks the save at every choice (`tools/choices`), the check of the sound output with the game (`tools/sound`), the popup page's test stage (`tools/mining_page`). |

### What the patches to the engine change

`engine/patches/kirikit.patch`, to KiriKit:

* **`-osname=<name>`**, an engine setting: `System.osName` answers with it. The Ultimate Edition's scripts take
  their path for phone runtimes when the name begins with "iPhone" (saves in the game's own folder, no question about
  a save folder, the plugins a phone runtime has built in). Without it the game asks for a folder through a dialog
  the engine does not have and cannot go on.
* **`shiorikrkr_decode_sound`**: a sound of the game, in whatever format the game plays it, as 16-bit PCM. The
  game's voices are in the TCW format and a few in Ogg Vorbis; a card gets them as AAC.
* The Mac harness's option `--decode FRAME:STORAGE`, which tries that function.
* **The mixer** (`Engine/environ/shiori_audio.mm`): how it limits the sum of all sounds and how it brings a sound to
  the output's sample rate, see [the sound output](#the-sound-output).
* **Where krkrsdl3 comes from**: its repository was deleted in December 2026. KiriKit's author keeps a copy of the
  commit, `OWCramer/krkrsdl3`, which has the original's tree; KiriKit itself fetches it from there since then. An
  `engine/Vendor` from before that goes on asking the old address and stops: delete
  `engine/Vendor/KiriKit/Vendor/krkrsdl3` there once.

`engine/patches/krkr2.patch`, to the krkr2 core:

* **The engine setting `ppvalues`** (`-ppvalues=NAME=VALUE,NAME=VALUE`): values for the script preprocessor,
  given before the first script is read. The patch's scripts turn their high-resolution mode on for Kirikiri Z
  alone; with `HD_MODE=1` given this way, and `patch_hd.xp3` among the archives, they run it on this engine: a
  picture of 1280x960 over the game's own coordinates of 800x600.

* **Mirrored pictures** (`Layer.flipLR`, `Layer.flipUD`). The core's software copy wrote a mirrored picture through
  a pointer it is not given, and began each row one pixel early. KiriKit hands these operations to that software
  copy, so the game crashed wherever it mirrors a picture: in nine scenes, days 14 and 15 of one route among them.
  The copy now writes to its target and mirrors in place where source and target are the same.

* **A picture freed after the game ended.** The step that ends a game frees the allocator pictures take their
  memory from, and then the pictures that were put aside to be freed. Those are software pictures in the Android
  build, which draws on the CPU, and "Exit game" crashed there. The memory is `malloc`'s with or without the
  allocator, and is now freed as that.

* **A save cut short.** A save is a compressed text file that gives its sizes in its header, and the core copied as
  many bytes as the header said, whether the file had them or not. A save cut short, as one written while the device
  lost power can be, was a crash at every start of the game, because the patch's scripts read every save while the
  game starts (with "Auto save and continue" off too): the player could not get back into the game until the file
  was removed by hand. Sizes the file does not hold, or beyond reason, are now a file that cannot be read, as a
  failed decompression is, and the game says so as for any save it cannot read.

* **The patch's high-resolution transition rules.** `patch_hd.xp3` has all 89 of the game's transition rules again,
  as WebP 1.6 times larger (1280x960 for the full-screen ones, the rest small tiles), beside the 800x600 PNGs of
  `rule.xp3`. A rule is the one picture the patch names without its extension (its backgrounds and figures it
  looks up itself, WebP first, and names in full), and it relies on the engine finding the WebP first, as KiriKiri
  on Windows does: there WebP comes from a plug-in registered after the built-in formats, and a name without an
  extension is looked for from the last registered format on. krkr2 registers WebP among the first, so it took the
  PNG and, as KiriKiri does with a rule smaller than its layer, tiled it over the 1280x960 screen: every wipe played
  twice, its pattern starting again at row 600 and column 800. WebP is now registered last
  (`GraphicsLoaderIntf.cpp`). With it, krkr2's WebP loader had to hand its picture over line by line, as the other
  loaders do (`LoadWEBP.cpp`): it decoded the whole picture into the first line's buffer and reported one line,
  so of a tiled rule only the first line was tiled and the shutter wipe became a plain fade. A WebP loaded as
  greyscale (a rule) is made grey from colour as a PNG is, not from the decoder's luma, which is in video range
  (16 to 235). Without `patch_hd.xp3` nothing changes: no rule of the other archives is WebP.

### The sound output

`engine/sound/shiori_sound.h`, which `engine/build.sh` copies beside KiriKit's mixer, does two things on both systems:

* **It keeps the mix below full scale** (`Limiter`). The game's voices are recorded at about nine tenths of full scale
  and more, and the game plays them at full volume with the music at 70%, so a voice over music goes past full scale
  all the time. KiriKit put every value past it through `tanh`, which makes 0.76 of a 1.01 beside a 1.00 that stays:
  each loud peak got a dent, heard as a rattle in the voices. The mix is now held back for 5 ms; where a peak is
  coming, the volume of everything goes down over those 5 ms, just as far as the peak needs, and is back about a
  tenth of a second later. A mix that stays below the ceiling (0.97) goes out value for value.
* **It brings a sound to the output's sample rate** (`Kernel`) by a windowed sinc over 96 samples. KiriKit drew a
  straight line from one sample to the next. The voices have 22,050 samples a second and a phone's output 48,000, and
  the lines between them added tones above the voices' range, 25 dB below the voice, and dulled their treble by 4 dB.

`engine/sound/sound_test.cpp` checks both with made-up sounds ([below](#checks-without-game-files)). With the game:

* `tools/sound/voices.tjs` is a driver that opens a scene with music and plays five loud voice lines over it, three
  times (about 100 s in all). In the Android app, a build for testing takes it as [the sweep](#every-scene-fast-forwarded)'s:
  put it on the device as `Android/data/io.github.friedrich_de.fatestaynight/files/probe/probe.tjs` and start
  `.LauncherActivity` with `--ez autostart true --es probe <that folder>`; its lines are in the log. On
  [the Mac harness](#the-game-on-a-mac-without-the-app) a line is played by
  `--eval '3400:kag.voice.playVoice(%[storage: "sav1207_rin_0040"]), 1'`.
* What goes out: on Android 11 and later [scrcpy](https://github.com/Genymobile/scrcpy) records it value for value,
  also from an emulator that makes no sound (`scrcpy --no-video --no-window --no-playback --no-control
  --audio-source=output --audio-codec=raw --record=out.wav --time-limit=130`). Android gives the recording a volume
  of its own, a third of the way up: once scrcpy runs, `adb shell cmd media_session volume --stream 3 --set 15`
  puts it at the highest. The dents can be counted without that, but the highest value comes out far too low. On
  the Mac harness `SHIORIKRKR_AUDIO_DUMP=out.f32` in the environment writes it.
* `python3 tools/sound/dents.py out.wav` counts the dents: over a thousand with the old limiter, a
  handful of steep waves that pass for one with this.

### The sliders under a finger

The game's sliders are made for a mouse: a knob of 11 by 20 pixels that is pressed and pulled, and a click on the
bar beside it does nothing. Where a finger comes down, the app asks `ore_touch_knob`
(`app/Sources/Native/api/ore_api.h`), which asks `global.__touch.knob(x, y, pw, ph)` of `hook/fate_touch.tjs`:
whether the finger is on a slider (a `SliderLayer`) or within 12 pixels of its bar, on the plain ground the slider
lies on. When it is, the app presses the mouse on the middle of the knob and moves it to the finger, and on with the
finger until that is lifted, so a tap on the bar puts the knob there. The knob of a scroll bar (a
`ScrollSliderLayer`) is taken the same way when the finger is on the knob itself. Such a finger is no tap, hold or
swipe (`GameViewController`, the touches methods).

The mining hook answers that no text is being read while the game's menu is open (`kag.leftClickHook` is set for
as long as it shows) or while a layer above the text is fully transparent, so a tap on a menu or a slider is not
taken for a tap on the word behind it.

### The furigana

The game draws a reading two pixels deep in the row of its word (one in its smaller fonts). With the PC's font
that leaves a gap; with the system's font this engine draws the text in, the two touch. The end of
`hook/fate_compat.tjs` (`global.__ruby`) wraps `drawRuby` of every message layer, and `kag.allocateMessageLayers`
for the layers the game makes later, and draws the reading `global.__ruby.lift` (2) pixels of the game higher, to
the left in vertical text. Two lines are 13 pixels apart and a reading is 12 high, so there is no room for more.
The history draws its text and its readings by itself (`drawPage` through the layer's `drawText`): there the script
wraps both, and lifts what a page draws in a font half as high as its text or smaller.

`engine/patches/kirikit-android.patch`, to KiriKit, for Android alone (the Apple build does not apply it, and
everything in it is behind `__ANDROID__`, `__APPLE__` or CMake's `ANDROID`): see [the Android build](#the-android-build).

## Building

On a Mac with Xcode, and `brew install cmake ninja bison xcodegen`:

```sh
engine/build.sh ios          # engine/Vendor/ShioriKrkr.xcframework and engine/Vendor/licenses
tools/apple/gen_project.sh   # app/FateStayNight.xcodeproj
tools/apple/package.sh       # build/packages/FateStayNight-iOS-unsigned.ipa
```

For the Simulator:

```sh
xcodebuild -project app/FateStayNight.xcodeproj -scheme FateStayNight -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO build
```

For Android, on Linux or a Mac ([ANDROID.md](ANDROID.md#building-from-source) names the tools):

```sh
engine/build.sh android                   # engine/Vendor/android/<abi>/libShioriKrkr.so, include/, and engine/Vendor/licenses
(cd android && ./gradlew :app:assembleRelease :app:lintRelease)
```

### The Android build

KiriKit is krkr2's core, which runs on Android in krkr2's own app, with an environment written for Apple's systems.
`engine/patches/kirikit-android.patch` makes that environment build and run on Android:

* **One library, C++ only.** KiriKit's Objective-C++ files (`shiorikrkr_host.mm`, `environ/*.mm`,
  `cursor_decode.mm`) are compiled as C++; their few calls into Foundation each have a POSIX version beside them
  (the temporary folder from `TMPDIR`, making folders, memory figures from `/proc/meminfo`, the language from
  `SHIORIKRKR_LANGUAGE`). CMake takes the Android branch when the NDK's toolchain is given, links the static
  libraries of `engine/android/deps.sh` instead of vcpkg's, and exports only the `shiorikrkr_*` functions.
* **The picture** is composed by krkr2's software renderer (`SHIORIKRKR_RENDERER=software` is the default there).
  The Metal compositor is left out; `engine/android/shiori_metal_android.cpp` answers its questions with "not
  mine", which sends KiriKit's own drawing code down its processor paths. `shiorikrkr_frame` hands out the pixels,
  as it does on the iPhone, and the app copies them to its surface.
* **Sound**: KiriKit's mixer is kept; its output is an AAudio stream (float, stereo) in place of the AudioUnit. A
  stream that was disconnected (headphones pulled) is opened again from another thread.
  `shiorikrkr_suspend_audio`, new in the C interface, stops and starts the stream when the app leaves and comes
  back, since an Android app's process runs on in the background.
* **Shift-JIS**: Android's C library converts none (and has `iconv` only from Android 9). `compat/boost/locale.hpp`
  reads Shift-JIS and CP932 with krkr2's own table, the one its TJS uses.
* **Modal windows**: where the game waits in `Window.showModal`, the iPhone build turns the run loop. Android has
  none on the engine's thread, so `shiorikrkr_set_modal_pump`, new in the C interface, lets the app run one of its
  frames there (`GameActivity.modalFrame`: the waiting input, a step, the picture).
* **Smaller things**: no pointer pictures are decoded (a phone shows none); the phase vocoder's two helpers are
  compiled in, because Android's linker wants every name answered where Apple's drops unused code first; a header
  whose name is written in another case than its file gets a forwarding header (a Mac's file system does not care).

`engine/android/deps.sh ABI` builds what vcpkg builds for the Apple app, with the NDK, as static libraries into
`engine/Vendor/android-deps/ABI`: zlib, libpng, libjpeg-turbo, libwebp, libogg, libvorbis, opus, opusfile, FreeType,
plutovg, fmt, spdlog, lz4, uchardet, xxHash, Oniguruma, and FFmpeg with the decoders of the game's films only. The
versions are the ones KiriKit's `vcpkg.json` baseline gives the Apple build, each fetched with git at a pinned
commit (`PINS` in the script) into `engine/Vendor/android-src`. A library is built once; delete its stamp in
`engine/Vendor/android-deps/ABI/.stamps` to build it again.

**Changing the Android patch.** `engine/build.sh android` leaves KiriKit's tree with `kirikit.patch` staged and the
Android changes unstaged. Edit under `engine/Vendor/KiriKit`, build in
`engine/Vendor/KiriKit/build/shiorikrkr/android-ABI` with `cmake --build .`, and write the patch anew with

```sh
git -C engine/Vendor/KiriKit diff > engine/patches/kirikit-android.patch
```

Running `engine/build.sh` again puts the tree back to what the patches say, so write the patch first.

**The app's native side.** `android/app/src/main/cpp/CMakeLists.txt` builds `libfate.so` from
`app/Sources/Native/fate_engine.mm` (as C++; its lines for Apple's system have a POSIX version each), `kit/src`,
`kit/android/android_kit_host.cpp`, SQLite and the JNI code (`jni_main.cpp`: the game, its picture and its input;
`jni_bridge.cpp`: what the kit asks of Kotlin). Every call into the engine is made on one thread
(`GameActivity.EngineThread`); the two exceptions are the answer to a message box, which the engine's thread waits
for inside a frame, and the surface, which comes and goes on the main thread under a lock. Every ten seconds of the
game the log has a line under the tag `FateStayNight` with how long a step and a picture took.

`adb shell am start -n io.github.friedrich_de.fatestaynight/.LauncherActivity --ez autostart true` starts the game
without a press on the launcher's button.

## Checks without game files

```sh
make -C kit tests
build/kit/dict_test kit          # dictionaries, the import, Yomitan's inflection tests
build/kit/kit_test kit           # the kit against a made-up AnkiConnect and audio source
build/kit/anki_app_test
build/kit/anki_target_test kit   # AnkiMobile and AnkiDroid as places for cards
node --test kit/tests/page/*.test.mjs   # the popup page's own arithmetic
c++ -std=c++17 -O2 engine/sound/sound_test.cpp -o build/sound_test && build/sound_test   # the sound output
```

They need a C++17 compiler and the headers of SQLite and zlib, on Linux or on a Mac.

## Checks with the game

These need your own game folder. Nothing of the game belongs into this repository; `.gitignore` names its files.

A game folder for the engine holds links to (or copies of) the eleven archives the Japanese game is made of
(`data`, `patch`, `bgimage`, `fgimage`, `image`, `etc`, `rule`, `sound`, `bgm`, `voice`, `video`, each `.xp3`) and an
empty folder `savedata`.

### The hook on Linux

[krkr2](https://github.com/2468785842/krkr2), the engine KiriKit is made of, builds on Linux and has a mode
without a window in which a script steps frames, runs TJS and clicks. That is where the hook is worked on.

1. Build krkr2 for Linux as its `CONTRIBUTING.md` says (Release; with `-DKRKR2_ENABLE_CIALLLANG=OFF` when the
   Ciallang submodule is checked out). One change makes it answer to the patch's scripts as a phone runtime does, in
   `cpp/core/environ/sdl3/linux/NativeHost.cpp`:

   ```cpp
   ttstr TVPGetOSName() {
       if (const char *given = std::getenv("KRKR2_OSNAME"); given && *given) return ttstr(given);
       return TVPGetPlatformName();
   }
   ```

   A second change lets the game's message boxes be seen where there is no window: the patch's scripts report a
   script error in one, and without a display the engine would end there. In `TVPShowSimpleMessageBox` of
   `cpp/core/environ/platform/Platform_linux.cpp`, before the GTK dialog is made:

   ```cpp
   if(const char *given = std::getenv("KRKR2_OSNAME"); given && *given) {
       std::fprintf(stderr, "MESSAGE BOX [%s] %s\n", caption.AsStdString().c_str(), text.AsStdString().c_str());
       return 0;
   }
   ```

2. Run the check:

   ```sh
   FSN_KRKR2=<krkr2 checkout> FSN_GAME=<game folder> python3 tools/linux/hook_lines.py 120
   ```

   It reads the first lines of the game, prints for each where it stands in its page, its voice and its text, taps
   three characters of every line and a place beside the text, and ends with `ok`.

### Every scene, fast-forwarded

The Ultimate Edition can open any scene through its flow chart. `tools/sweep` uses that to go through all of the
game: each scene file is opened in a fresh game with no saves, fast-forwarded to its end, and the run notes how it
ended. A script error of the game shows as the patch's own report in a message box, a fault of the engine as a
crash, a fault of the hook as the hook's note.

* `fate_sweep.tjs` is the driver, a script inside the game: it waits for the title, opens the scene with the
  function the patch has behind its argument `-flowchartopenbyscenario`, keeps fast-forward on, presses the first
  button at each choice of the flow chart, answers the game's own questions with yes, and ends when the game has
  come to another scene or to the title.
* `scene_names.py <game folder> > scenes.txt` lists the scene files (the scripts at the top of `patch.xp3`).
* `linux_pass.py scenes.txt out.jsonl [WORKER WORKERS]` runs them on the Linux test engine, one JSON line a scene.
  krkr2 for Linux has no `extrans` plugin, so the two transitions of it the game uses (`mosaic`, `wave`) show as a
  warning there; KiriKit has the plugin.
* `mac_pass.sh GAME scenes.txt OUT [WORKER WORKERS [FRAMES [STALLS]]]` runs them on KiriKit's Mac harness (below),
  with the files laid out as the app does, one line a scene in `OUT/summary-wN.txt` and the logs of the scenes
  that did not end as expected in `OUT/logs`. The harness runs in real time: a scene takes about six seconds, the
  last episode with its staff roll three minutes (`FRAMES` 20000, `STALLS` 900). `FSN_HD=1` runs them with the
  patch's high-resolution pictures (`patch_hd.xp3` in `GAME`), as the app does when the player has them.

* `android_pass.py scenes.txt OUT [--serial S] [--worker W --workers N] [--hd on|off] [--shots 3,15,45,120,300]`
  runs them in the Android app, on an emulator or a device that `adb` reaches, with the app's own scripts and
  switches: one JSON line a scene in `OUT/pass.jsonl` (how it ended, the message boxes the game asked for, what
  Android's log says of a crash), and in `OUT/shots` the pictures of the places `--shots` names. A place is the
  count of the scene's click waits; the driver stops fast-forward there for eight frames, and the app writes the
  picture as the player would see it. The same place is the same moment of the story on every run, so the
  pictures of two runs (with and without the high-resolution pictures, or before and after a change) can be laid
  side by side. The app has to be a build for testing (`./gradlew :app:assembleDebug`, the same native code as the
  published build): only that takes a driver, through `ore_probe` of `app/Sources/Native/api/ore_api.h`. Several
  emulators can share a list (`--worker`, `--workers`), and a pass that was stopped goes on where it was.
  On a PC's emulator a scene takes 17 to 22 s; three read-only copies of one AVD side by side (`emulator -avd
  NAME -read-only -port N`, the app installed on the AVD first) run a pass in an hour and a half. The staff rolls
  outlast the default patience: run the epilogues again with `--stalls 900 --seconds 700`, and the last episode
  with more than that (its staff roll alone takes five and a half minutes).

Five of the 724 files are not in the flow chart and cannot be opened this way
(`セイバールート五日目-01.ks`, `セイバールート六日目-02.ks`, `セイバールート十四日目-01.ks`, `凛ルート十四日目-30.ks`,
`タイガー道場すぺしゃる.ks`); the patch answers "Flowchart passed in is invalid" for them.

### The game on a Mac, without the app

`engine/build.sh macos` builds KiriKit's harness, which runs the game through the same interface the app uses, for a
number of frames, with scripted clicks, TJS and captures:

```sh
H=engine/Vendor/KiriKit/build/shiorikrkr/macos/shiorikrkr-harness
$H --base <game folder> --work /tmp/fsn --exe Fate.exe --frames 900 \
    --eval '880:kag.conductor.curStorage + ":" + kag.conductor.curLine' --capture 880:/tmp/fsn/880.bmp \
    --decode 890:prg01_sav_0000.tcw -- '-osname=iPhone OS'
```

### Auto save and continue

```sh
python3 tools/autosave/mac_check.py <game folder> /tmp/fsn-autosave
```

Five starts of the game on the Mac harness, about three minutes: lines are read by a driver inside the game
(`fate_autosave_check.tjs`), the game is killed, started again and told to go on, taken to its title, and given a
save it cannot read. [AUTOSAVE.md](AUTOSAVE.md#checks) says what has to hold in each. It ends with `ok`.
`FSN_HARNESS` names another harness than the one `engine/build.sh macos` builds; `FSN_HD=1` runs the five starts
with the patch's high-resolution pictures.

### A save at every choice

No script runs this one from end to end yet; the driver is run by hand on the Mac harness, with the game laid out
as `tools/autosave/mac_check.py` lays it out (links to the archives and to the scripts in the base folder) and the
scripts run in the app's order:

```sh
$H --base BASE --work WORK --exe Fate.exe --font FONT --frames 14000 --keydown 30:0x11 \
    --eval '5:Scripts.execStorage(System.exePath + "fate_compat.tjs"), 1' \
    --eval '6:Scripts.execStorage(System.exePath + "fate_mining.tjs"), 1' \
    --eval '7:Scripts.execStorage(System.exePath + "fate_touch.tjs"), 1' \
    --eval '10:Scripts.execStorage(System.exePath + "fate_choices.tjs"), global.__choice.start()' \
    --eval '120:global.__choice.start()' --eval '480:global.__choice.start()' --eval '900:global.__choice.start()' \
    --eval "12:global.__choiceCheckOpen = 'セイバールート一日目-09.ks', global.__choiceCheckWant = 2, global.__choiceCheckQuit = 1, Scripts.execStorage(System.exePath + 'fate_choices_check.tjs'), 1" \
    -- '-osname=iPhone OS'
```

(The app asks `global.__choice.start()` every frame until it answers 1; here a few frames stand in for that.)
The log then has one line for each choice, `CHOICE-CHECK choice N | <flow chart file>:<step> | <state>`, with the
script's state as JSON (the save's file number in `last`, the milliseconds it took in `took`), the line of the
load, and `CHOICE-CHECK end: after the load the first choice stands again`. An eval of several statements runs the
first one only, so they are written as one expression with commas. To see the pages full, make them small before
the first choice (`global.__choice.count = 3`); to make a save the player's, change the time the game noted for it
(`global.kag.bookMarkEpochDates[101] = 1`).

Things that cost time here: a scene's name needs its `.ks`; the patch's function opens scenes of the flow chart
only (not the prologue), and only once the title really stands, which with Ctrl held from frame 30 is before
frame 2700; a link in the base folder that points nowhere keeps the engine from laying the game out
("Member "__t" does not exist"); `kag.conductor.curLine` is not the line's number in the file.

### The app in the Simulator

Debug builds read two environment variables:

* `FSN_AUTOSTART`: the game starts at once, past the launcher (and goes on from the auto save when the switch
  is on and there is one, as the start button would).
* `FSN_KIT_CALLS=<file in the app's Documents>`: the file holds `[[method, params], ...]`; each is put to the mining
  kit in turn and the answers are written beside it as `<file>.out`. That sets mining up without a hand on the
  screen.

`node tools/mining_page/neighbours.mjs 稲妻:いなずま:n 問う:とう:v5` runs a made-up AnkiConnect (with the Lapis note
type), an audio source and a small dictionary of the words named, at `127.0.0.1:8765` to `8767`, which the Simulator
reaches. A file of calls that uses them:

```json
[["dict.download", {"url": "http://127.0.0.1:8767/small.zip"}],
 ["anki.check", {"address": "http://127.0.0.1:8765", "adopt": true}],
 ["secrets.set", {"audioAddress": "http://127.0.0.1:8766/list?term={term}&reading={reading}"}],
 ["settings.set", {"direct": true}]]
```

```sh
xcrun simctl install booted build/sim/Build/Products/Debug-iphonesimulator/FateStayNight.app
DATA=$(xcrun simctl get_app_container booted org.local.fatestaynight.player data)
# the game folder and the file of calls go to $DATA/Documents
SIMCTL_CHILD_FSN_AUTOSTART=1 SIMCTL_CHILD_FSN_KIT_CALLS=calls.json \
    xcrun simctl launch --console-pty booted org.local.fatestaynight.player
```

A finger is the mouse in the Simulator's window (`cliclick c:X,Y` from outside). A drag needs steps between the
press and the release, and time between them, or the app sees no swipe: `cliclick -w 60 dd:X,Y dm:X,Y ... du:X,Y`.
