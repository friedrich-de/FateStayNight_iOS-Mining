# Developing

## The parts

| Folder | What |
|---|---|
| `engine/` | Fetches and builds the engine: [KiriKit](https://github.com/OWCramer/KiriKit) at a pinned commit, with `engine/patches/kirikit.patch`. Everything it fetches and builds goes to `engine/Vendor` (not in git). |
| `kit/` | The mining kit: dictionaries, Anki, the popup's page (see [MINING.md](MINING.md)). |
| `hook/` | The two scripts the app runs in the game once the game's window object exists: `fate_compat.tjs` (members of the window that the patch's scripts read but define only in their high-resolution mode) and `fate_mining.tjs` (the script that knows the game's page). |
| `app/` | The Swift app and, in `app/Sources/Native`, the layer between the app, the engine and the kit. |
| `tools/` | Project generation and packaging (`tools/apple`), the hook's check on Linux (`tools/linux`), the popup page's test stage (`tools/mining_page`). |

### What the patch to KiriKit adds

* **`-osname=<name>`**, an engine setting: `System.osName` answers with it. The Ultimate Edition's scripts take
  their path for phone runtimes when the name begins with "iPhone" (saves in the game's own folder, no question about
  a save folder, the plugins a phone runtime has built in). Without it the game asks for a folder through a dialog
  the engine does not have and cannot go on.
* **`shiorikrkr_decode_sound`**: a sound of the game, in whatever format the game plays it, as 16-bit PCM. The
  game's voices are in the TCW format and a few in Ogg Vorbis; a card gets them as AAC.
* The Mac harness's option `--decode FRAME:STORAGE`, which tries that function.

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

2. Run the check:

   ```sh
   FSN_KRKR2=<krkr2 checkout> FSN_GAME=<game folder> python3 tools/linux/hook_lines.py 120
   ```

   It reads the first lines of the game, prints for each where it stands in its page, its voice and its text, taps
   three characters of every line and a place beside the text, and ends with `ok`.

### The game on a Mac, without the app

`engine/build.sh macos` builds KiriKit's harness, which runs the game through the same interface the app uses, for a
number of frames, with scripted clicks, TJS and captures:

```sh
H=engine/Vendor/KiriKit/build/shiorikrkr/macos/shiorikrkr-harness
$H --base <game folder> --work /tmp/fsn --exe Fate.exe --frames 900 \
    --eval '880:kag.conductor.curStorage + ":" + kag.conductor.curLine' --capture 880:/tmp/fsn/880.bmp \
    --decode 890:prg01_sav_0000.tcw -- '-osname=iPhone OS'
```

### The app in the Simulator

Debug builds read two environment variables:

* `FSN_AUTOSTART`: the game starts at once, past the launcher.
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
