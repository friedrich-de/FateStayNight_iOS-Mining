# Android

The Android app is the same game layer, the same scripts beside the game's own and the same mining kit as on the
iPhone, behind a launcher and a game screen written in Kotlin. It needs Android 8.0 or later on a 64-bit device.
Like every build of this project it contains nothing of the game.

What was checked on Android, and what was not, is in [VALIDATION.md](VALIDATION.md#android).

## Installing

1. Download `FateStayNight-Android.apk` from the [latest build](../../../releases/latest) on the phone or tablet.
2. Open the file. The first time, Android asks whether your browser or file manager may install apps: allow it.
   Play Protect may offer to scan the app, because it does not come from the Play Store.
3. Open Fate/stay night and bring the game files in, as described below.

**Updating.** Install a newer `FateStayNight-Android.apk` over the app. The game files, the saves, the dictionaries
and the mining settings stay. Do not uninstall the app first: the game files and the saves are in the app's own
folders, and Android removes them with the app (from Android 10 on the system asks whether to keep the data).

Every published build is signed with the same key, which is why one build installs over another. A build you make
yourself is signed with another key and does not install over a published one, see
[The signing key](#the-signing-key).

## Bringing the game files in

The game folder is the folder of the installed game with the Ultimate Edition patch: the one with `data.xp3`,
`patch.xp3`, `voice.xp3` and the other archives ([which of them the app uses](../README.md#the-game-files)). It is
5 GB, or 6.6 GB with the high-resolution pictures. The app looks for it in one folder of the device's storage:

```text
Android/data/io.github.friedrich_de.fatestaynight/files/
```

The launcher says whether it found the files and names an archive that is missing; "Check again" looks once more.

* **With a cable.** Connect the device to a computer, choose "File transfer" on the device, and copy the game folder
  into the folder above. On a Mac this needs a tool for Android file transfer. Some devices do not show
  `Android/data` to a computer: use the other way there.
* **On the device.** Have the folder on the device first (in Downloads, on a memory card, on a USB stick), press
  **Import a folder…** in the launcher and choose the folder. The app makes its own copy of the archives it uses and
  shows how far it is, so the original can be deleted afterwards. Keep the app open while it copies; it takes some
  minutes. If the copy is interrupted, nothing half-copied stays behind, and a game folder that was already there
  is only replaced once the new one is complete.

## Controls

The game plays in landscape. The picture keeps its 4:3 shape, with black bars at the sides, and the system's bars
are hidden: swipe in from the edge of the screen to see them. The controls are the iPhone app's:

| Action | Touch | Mouse / keyboard |
|---|---|---|
| Advance / confirm | Tap | Left button, Enter |
| Look a word up, with [mining in the game](MINING.md) on | Tap the word | Click the word |
| Menu / hide the text | Hold with one finger, tap with two fingers, or Back (the button or the gesture) | Right button |
| History (text log) | Swipe down; Back or a swipe up closes it | Wheel up; right button |
| Skip | Hold with two fingers, for as long as both stay down | Hold Ctrl |

The sliders of the game's settings, the volumes among them, follow a finger: a tap on a slider's bar puts the knob
there, and a finger that is pulled takes the knob along. A mouse and a keyboard work as on the PC. Game controllers
work too: A confirms, B opens the menu, the right trigger skips, up and down on the D-pad scroll.

Back does not close the game, because the game uses the right button for its menu. Leave the game through its own
menu, which leads back to the launcher, or with the Home gesture.

## Auto save, a save at every choice, high-resolution pictures

The launcher has the same three switches as on the iPhone, each on unless you turn it off:
[Auto save and continue](AUTOSAVE.md) (leaving the app, by Home, another app or the screen lock, saves at once),
[Save at every choice](AUTOSAVE.md#a-save-at-every-choice), and, when the game folder has `patch_hd.xp3`,
[High-resolution pictures](../README.md#high-resolution-pictures). To add `patch_hd.xp3` later, copy it into the game
folder with a cable, or import the folder again.

On Android the engine draws the picture on the processor, not on the graphics chip as on the iPhone. With the
high-resolution pictures that is two and a half times the work; where the game does not run smoothly with them, turn
the switch off.

## Saves

The saves are inside the app, where no other app and no cable reaches them, as on the iPhone. They stay over
updates.

## Mining

[MINING.md](MINING.md) describes mining in the game; all of it is in the Android app. In the launcher, under
"Mining in the game", press **Set up…**.

* **Send cards to** chooses between an AnkiConnect and AnkiDroid on the same device. With AnkiDroid, Android asks
  once whether Fate/stay night may read and write AnkiDroid's cards; after that the decks and note types are
  AnkiDroid's and no address is needed. [ANKI_APPS.md](ANKI_APPS.md) has the steps.
* **Dictionaries** come in with **Import a file…**, which opens the system's file picker (have the zip file on the
  device first), or with **Download from an address…**. The app keeps its own copy inside the app.
* **The dictionary is shown by Android System WebView**, the part of Android that shows web pages inside apps and
  that the Play Store keeps up to date. It has to be version 88 or newer. Where it is older, the launcher says so
  and the game plays as it does without mining; update "Android System WebView" in the Play Store.
* **Back** closes the dictionary. While it is open the game waits.
* The AnkiConnect's key and the address of the audio source are kept on the device only, sealed with a key that
  the device's Keystore holds.

## Letters

The game brings its own fonts in its archives. For text that names none, the app gives the engine a Japanese font
of the device (Noto Sans CJK on nearly every device).

## When something goes wrong

When a game does not start, the launcher says why in a line. More is in Android's log, which a computer reads over
a cable with `adb`, from the Android SDK's platform tools:

```sh
adb logcat -s FateStayNight FateStayNightEngine
```

`FateStayNight` has the app's own lines, among them, every 600 steps of the game, how long a step took and how
long it took to put a picture on the screen. `FateStayNightEngine` has the engine's lines.

## Building from source

The app is built in two steps, on Linux or a Mac; no Mac is needed.

```sh
engine/build.sh android          # the engine: engine/Vendor/android/<abi>/libShioriKrkr.so, about 15 minutes the first time
cd android
./gradlew :app:assembleRelease   # app/build/outputs/apk/release/app-release.apk
./gradlew :app:lintRelease       # the lint check, warnings count as errors
adb install -r app/build/outputs/apk/release/app-release.apk
```

**The engine** needs the Android NDK 27.3.13750724 (`ANDROID_NDK_HOME`, or `ANDROID_HOME` with the NDK in it),
CMake 3.28 or newer, Ninja, Bison 3.8 or newer, Python 3, make, perl, git and, for the films' decoders on x86_64,
nasm. `engine/build.sh android` fetches KiriKit and krkr2 at their pinned commits, applies
`engine/patches/kirikit.patch` and, on top of it, `engine/patches/kirikit-android.patch`, has
`engine/android/deps.sh` build the libraries the engine is made of (the ones vcpkg builds for the Apple app, at the
same versions, fetched with git at pinned commits) and builds `libShioriKrkr.so` for `arm64-v8a` (phones and
tablets) and `x86_64` (emulators, Chromebooks). `FSN_ANDROID_ABIS="x86_64"` builds one of them.
[DEVELOPING.md](DEVELOPING.md#the-android-build) says what the Android patch changes and how to change it.

**The app** needs a JDK (17 or newer) and the Android SDK with its licences accepted (`ANDROID_HOME`). Gradle
fetches what else it needs: the SDK platform 36 and CMake 3.31.6. The package holds two libraries for each ABI: the
engine, and `libfate.so`, which is the layer between the app and the engine (`app/Sources/Native/fate_engine.mm`,
shared with the iPhone app and compiled as C++ here), the mining kit and SQLite, which the dictionaries are kept in.
Android has no SQLite for native code, so the build fetches SQLite's source from sqlite.org the first time, in the
one file its makers publish (version 3.54.1), checks it against its hash and compiles it in. For a build without
the network, put `sqlite3.c` and `sqlite3.h` of that version into `kit/third_party/sqlite`.

`FSN_BUILD_NUMBER` in the environment sets the build number (`versionCode`), which Android wants to grow from one
update to the next, and the last part of the version (`versionName`, 0.1.N). The build on GitHub passes the same
number to the iPhone package; a build that was given none is 0.1.0.

### The signing key

Android installs an update only over a package that was signed with the same key.

* Without any setting, the release build is signed with the debug key of the machine that builds it. Such a package
  installs and runs, but not over a published build, and not over a build from another machine.
* The builds GitHub publishes are signed with one fixed key. The workflow takes it from two secrets of the
  repository, `ANDROID_KEYSTORE_BASE64` (the keystore file, base64) and `ANDROID_KEYSTORE_PASSWORD`, and hands it to
  Gradle through `FSN_KEYSTORE`, `FSN_KEYSTORE_PASSWORD`, `FSN_KEY_ALIAS` (`fatestaynight`) and `FSN_KEY_PASSWORD`.
  The key itself is not in the repository. Where the secrets are not to be had, as in a pull request from a fork,
  the package is built and kept with the run, signed with the runner's debug key, and not published. The
  certificate of the published builds' key has the SHA-256 fingerprint
  `AB:D8:D5:71:27:4B:75:B1:9F:9C:5D:D1:58:10:00:08:1A:AC:4C:6D:80:CE:4C:ED:D5:E0:D6:1D:35:55:6D:6C`;
  `apksigner verify --print-certs FateStayNight-Android.apk` shows a package's.
* To sign a build of your own with your own key, set the same four variables before `./gradlew :app:assembleRelease`.
