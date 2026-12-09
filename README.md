# Fate/stay night [Réalta Nua] on iPhone, iPad and Android, with mining

Plays the Japanese visual novel Fate/stay night [Réalta Nua] (TYPE-MOON), in the form of the Ultimate Edition
patch, natively on iPhone, iPad and Android devices,
and makes Anki cards from what you read: a tap on a word of the text shows a dictionary over the game, and a button
makes the card with the sentence, its voice, a picture of the scene and the word's sound.

**This repository contains nothing of the game.** You need your own copy of the game with the Ultimate Edition patch
installed, and you bring its folder onto the device yourself. The app plays the Japanese original only.

> **Pre-release 0.1.** What was checked, on which devices and how, is in [docs/VALIDATION.md](docs/VALIDATION.md).
> Not everything of the game has been played through on this engine.

## How it is made

* **The engine** is [KiriKit](https://github.com/OWCramer/KiriKit) (MPL-2.0): the KiriKiri core of
  [krkr2](https://github.com/2468785842/krkr2) with an environment of its own for iOS. It runs the game's own scripts.
  This repository builds it from its source at a pinned commit with two small patches, and for Android with a
  third that makes KiriKit's environment run there ([engine/](engine/)).
* **The mining kit** ([kit/](kit/)) is the one of
  [Oretsuba_iOS-Android-Mining](https://github.com/friedrich-de/Oretsuba_iOS-Android-Mining): dictionaries in
  [Yomitan](https://yomitan.wiki/dictionaries/)'s format, looking words up with their inflections undone, cards through
  an AnkiConnect or straight into AnkiMobile or AnkiDroid, and the dictionary popup's page.
* **Five scripts** run beside the game's own ([hook/](hook/)), and the game's archives are not changed.
  `fate_mining.tjs` knows the page as it stands: every character with its place, where each line ends, and which
  voice belongs to it. `fate_compat.tjs` gives the game's window a few members the patch's scripts read but only
  define in their high-resolution mode (without them the game stops in the prologue), where that mode runs
  the one member a film of this engine lacks for it, and draws the furigana a little higher, clear of the word.
  `fate_touch.tjs` finds the game's sliders for a finger. `fate_autosave.tjs` keeps the reader's place and
  `fate_choices.tjs` saves at every choice ([docs/AUTOSAVE.md](docs/AUTOSAVE.md)).
* **The app** ([app/](app/)) is the launcher, the game's screen and the layer between the three. The Android app
  ([android/](android/)) has its own launcher and game screen around the same layer.

## Supported devices

| Device | How | Lowest system |
|---|---|---|
| iPhone, iPad | Sideloading (Feather, AltStore, SideStore, Sideloadly or Xcode) | iOS / iPadOS 17 |
| Android phone, tablet | Install the APK | Android 8.0, 64-bit |

The sections below describe the iPhone and iPad app. The Android app has the same launcher, controls, auto save and
mining; what differs there (installing, where the game files go, AnkiDroid) is in [docs/ANDROID.md](docs/ANDROID.md).

## The game files

The folder of the installed game with the Ultimate Edition patch. The app uses these archives of it, 5 GB together:

`data.xp3` `patch.xp3` `bgimage.xp3` `fgimage.xp3` `image.xp3` `etc.xp3` `rule.xp3` `sound.xp3` `bgm.xp3`
`voice.xp3` `video.xp3`

and, when they are there, `patch_vita_ost.xp3` (the PS2 and Vita soundtracks), `patch_h.xp3` and `patch_hd.xp3`
(the patch's [high-resolution pictures](#high-resolution-pictures), 1.6 GB more). It leaves out the two English
archives (`patch_lang_english*.xp3`), because this is the Japanese game, the larger high-resolution sets
(`patch_hd_*.xp3`) and the newer opening films (`patch_op.xp3`), which the engine cannot show yet.

## Installing

GitHub builds the packages from the code of `main` after every change and publishes them as the release
[Latest build](../../releases/latest) ([the workflow](.github/workflows/build.yml)): the unsigned package for iPhone
and iPad, and `FateStayNight-Android.apk` ([docs/ANDROID.md](docs/ANDROID.md#installing)). Every published build
has a version of its own, 0.1.N, where N is the number of the build.

### A source for Feather, AltStore or SideStore

```text
https://github.com/friedrich-de/FateStayNight_iOS-Mining/releases/latest/download/source.json
```

Every published build writes that file anew, so it always points to the newest package. The package is unsigned;
the app that installs it signs it with your own certificate.

### Sideloading by hand

1. Download `FateStayNight-iOS-unsigned.ipa` from the [latest build](../../releases/latest).
2. Sign and install it with your own Apple account, for example with [Sideloadly](https://sideloadly.io/). An app
   signed with a free Apple ID has to be signed again after 7 days.
3. Before the first start, trust your developer certificate on the device under Settings › General › VPN & Device
   Management, and turn on Developer Mode if the system asks for it.

To update, install over the app with the same Apple ID; that keeps the game files, the saves and the dictionaries.

## Bringing the game files in

* **With a cable**: connect the device to a computer, open the device's files (on a Mac: select it in the Finder's
  sidebar, then the Files tab) and drag the game folder onto the app.
* **From the Files app**: save the game folder to Files first (on the device or in iCloud Drive), then press
  "Import a folder from Files…" in the launcher and choose that folder. Only the archives the app uses are
  copied; what is still in iCloud is fetched while it is copied.

Once the launcher says "Game files found", the game can be started.

## Controls

| Action | Touch | Mouse / keyboard |
|---|---|---|
| Advance / confirm | Tap | Left button, Enter |
| Menu / hide the text | Hold with one finger, or tap with two fingers | Right button |
| History (text log) | Swipe down | Wheel up |
| Skip | Hold with two fingers, for as long as both stay down | Hold Ctrl |

A finger that rests half a second opens the menu; skipping takes two fingers, so it does not happen by accident.
The launcher lists the same under "Controls".

The sliders of the game's settings, the volumes among them, follow a finger: a tap on a slider's bar puts the
knob there, and a finger that is pulled takes the knob along.

Game controllers work too: A confirms, B opens the menu, the right trigger skips, up and down on the D-pad scroll.

With [mining in the game](docs/MINING.md) turned on, a tap on a word of the text shows the dictionary. The game's
text fills the screen, so to read on, tap where no text stands, or use Enter, the wheel or a controller. While the
game's menu is open, a tap is the menu's and shows no dictionary.

## Auto save and continue

With the launcher's switch "Auto save and continue" on, as it is unless you turn it off, the game saves by itself at
every page you read and when you leave the app, without a sound, into a slot of its own that the game's menus do
not show. The next start goes on at the beginning of the page you were reading: the start button then reads
"Continue". Your own saves are not touched. [docs/AUTOSAVE.md](docs/AUTOSAVE.md) has the details.

## A save at every choice

With the launcher's switch "Save at every choice" on, as it is unless you turn it off, the game writes a save of
its own kind whenever it shows a choice, so you can go back to any choice of the story without having saved there.
These saves are on the game's Save and Load screens, on pages 6 to 15, with a note that begins "Auto:" and names
the answers. They only take places that are empty and never one of your saves; pages 1 to 5 stay yours alone.
[docs/AUTOSAVE.md](docs/AUTOSAVE.md#a-save-at-every-choice) has the details.

## High-resolution pictures

With the patch's `patch_hd.xp3` in the game folder, the launcher shows the switch "High-resolution pictures
(1280x960)", on unless you turn it off, and the game shows the patch's pictures of 1280x960 in place of its own of
800x600. Everything else stays as it is: the controls, the saves (one written with the switch on is read with it off,
and the other way round), auto save, and mining. The file is 1.6 GB; bring it in with the game folder, or add it
to the game folder later, in the Files app under "On My iPhone" in the app's folder, or with a cable.

## Mining

Set it up in the launcher under "Mining in the game": where your cards go (an AnkiConnect, or AnkiMobile on the same
device), the dictionaries, and where the sound of a word comes from. [docs/MINING.md](docs/MINING.md) says how, and
what a card gets.

## Building from source

On a Mac with Xcode, CMake, Ninja and Bison 3.8 or newer (`brew install cmake ninja bison xcodegen`):

```sh
engine/build.sh ios          # the engine: engine/Vendor/ShioriKrkr.xcframework
tools/apple/gen_project.sh   # app/FateStayNight.xcodeproj
tools/apple/package.sh       # build/packages/FateStayNight-iOS-unsigned.ipa
```

For Android, on Linux or a Mac with the Android SDK and NDK ([docs/ANDROID.md](docs/ANDROID.md#building-from-source)):

```sh
engine/build.sh android                           # the engine: engine/Vendor/android/<abi>/libShioriKrkr.so
(cd android && ./gradlew :app:assembleRelease)    # android/app/build/outputs/apk/release/app-release.apk
```

[docs/DEVELOPING.md](docs/DEVELOPING.md) has the checks, the test set-ups and how the parts fit.

## Licences

The app as a whole is under the [GNU General Public License, version 3 or later](LICENSE), as the dictionary popup's
page requires. KiriKit's files and the patch to them are under the MPL-2.0, the engine's core under the KiriKiri
licence, FFmpeg under the LGPL; [app/Resources/ThirdPartyNotices.txt](app/Resources/ThirdPartyNotices.txt) names every
part, and the app carries their licences.

Fate/stay night is © TYPE-MOON. This project is not affiliated with TYPE-MOON or with the makers of the Ultimate
Edition patch.
