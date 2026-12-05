# Developing

## The parts

| Folder | What |
|---|---|
| `engine/` | Fetches and builds the engine: [KiriKit](https://github.com/OWCramer/KiriKit) at a pinned commit, with `engine/patches/kirikit.patch`, and the krkr2 core KiriKit fetches, with `engine/patches/krkr2.patch`. Everything it fetches and builds goes to `engine/Vendor` (not in git). |
| `kit/` | The mining kit: dictionaries, Anki, the popup's page (see [MINING.md](MINING.md)). |
| `hook/` | The scripts the app runs in the game once the game's window object exists: `fate_compat.tjs` (members of the window that the patch's scripts read but define only in their high-resolution mode, and in that mode the window of a film, which the patch sizes a film through), `fate_mining.tjs` (the script that knows the game's page) and `fate_autosave.tjs` (auto save and continue, [AUTOSAVE.md](AUTOSAVE.md)). |
| `app/` | The Swift app and, in `app/Sources/Native`, the layer between the app, the engine and the kit. |
| `tools/` | Project generation and packaging (`tools/apple`), the hook's check on Linux (`tools/linux`), the pass over all of the game's scenes (`tools/sweep`), the starts that check auto save and continue (`tools/autosave`), the popup page's test stage (`tools/mining_page`). |

### What the patches to the engine change

`engine/patches/kirikit.patch`, to KiriKit:

* **`-osname=<name>`**, an engine setting: `System.osName` answers with it. The Ultimate Edition's scripts take
  their path for phone runtimes when the name begins with "iPhone" (saves in the game's own folder, no question about
  a save folder, the plugins a phone runtime has built in). Without it the game asks for a folder through a dialog
  the engine does not have and cannot go on.
* **`shiorikrkr_decode_sound`**: a sound of the game, in whatever format the game plays it, as 16-bit PCM. The
  game's voices are in the TCW format and a few in Ogg Vorbis; a card gets them as AAC.
* The Mac harness's option `--decode FRAME:STORAGE`, which tries that function.

`engine/patches/krkr2.patch`, to the krkr2 core:

* **The engine setting `ppvalues`** (`-ppvalues=NAME=VALUE,NAME=VALUE`): values for the script preprocessor,
  given before the first script is read. The patch's scripts turn their high-resolution mode on for Kirikiri Z
  alone; with `HD_MODE=1` given this way, and `patch_hd.xp3` among the archives, they run it on this engine: a
  picture of 1280x960 over the game's own coordinates of 800x600.

* **Mirrored pictures** (`Layer.flipLR`, `Layer.flipUD`). The core's software copy wrote a mirrored picture through
  a pointer it is not given, and began each row one pixel early. KiriKit hands these operations to that software
  copy, so the game crashed wherever it mirrors a picture: in nine scenes, days 14 and 15 of one route among them.
  The copy now writes to its target and mirrors in place where source and target are the same.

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

## Checks without game files

```sh
make -C kit tests
build/kit/dict_test kit          # dictionaries, the import, Yomitan's inflection tests
build/kit/kit_test kit           # the kit against a made-up AnkiConnect and audio source
build/kit/anki_app_test
build/kit/anki_target_test kit   # AnkiMobile and AnkiDroid as places for cards
node --test kit/tests/page/*.test.mjs   # the popup page's own arithmetic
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
