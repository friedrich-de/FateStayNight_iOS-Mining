# Cards straight into the Anki app

The game's dictionary popup makes Anki cards. Where they go is a choice in the mining settings, **Send cards to**:

| Send cards to | |
| --- | --- |
| AnkiConnect | An Anki with the AnkiConnect add-on, reached over the network: on a computer or a server. |
| AnkiMobile | The Anki app on the same iPhone or iPad. |
| AnkiDroid | The Anki app on the same Android device. |

The choice offers only what the device has: AnkiMobile on iPhone and iPad, AnkiDroid on Android, AnkiConnect
everywhere. The deck, the note type and the fields are chosen in the same settings, whichever it is. They are kept
once, not for each place: after changing where cards go, look at the deck and the note type again.

## AnkiMobile (iPhone, iPad)

1. Install [AnkiMobile](https://apps.apple.com/app/ankimobile-flashcards/id373493387) and open it once.
2. In the launcher, under "Mining in the game", press **Set up…** and set **Send cards to** to AnkiMobile.
3. Press **Fetch decks and note types from AnkiMobile**. AnkiMobile comes to the front for a moment and the game
   comes back. iOS then asks whether the app may paste from AnkiMobile: allow it. That is how AnkiMobile hands
   its lists over. (Settings › Fate/stay night › Paste from Other Apps › Allow stops the question for good.)
4. Choose the deck, the note type and what goes into which field. The
   [Lapis](https://github.com/donkuri/lapis) note type is taken by itself, with its fields filled, and its
   picture and sounds have fields of their own. The deck is left to you unless there is only one besides Default:
   AnkiMobile cannot be asked where its cards are.

From then on the + in the popup hands the card to AnkiMobile: AnkiMobile comes to the front, adds the note, and
the game comes back and says "AnkiMobile added the card."

AnkiMobile can be reached only by links, which is why it works differently from an AnkiConnect:

* **Every card switches to AnkiMobile and back.** There is no way to add a note to it in the background.
* **A picture and a sound each need a field of their own.** AnkiMobile fetches a file only for a field that holds
  nothing else. With a field that holds the sentence and the picture, the sentence arrives and the picture does
  not; the popup then says what the card went without.
* **No "already in Anki" mark.** AnkiMobile cannot be asked what it holds. When it refuses a word it has already,
  it stays in front with its own message. Go back to the game; the popup then says that AnkiMobile did not
  confirm the card.
* **Cards go to the profile that is open in AnkiMobile.**
* **After adding a deck or a note type in AnkiMobile, fetch the lists again.** A card of a note type AnkiMobile
  did not name is not sent; the popup says so.

## AnkiDroid (Android)

1. Install [AnkiDroid](https://play.google.com/store/apps/details?id=com.ichi2.anki), open it once and go
   through its first screens, so that it has its decks.
2. In the launcher, under "Mining in the game", press **Set up…** and set **Send cards to** to AnkiDroid. Android
   asks whether Fate/stay night may read and write AnkiDroid's cards: allow it.
3. Choose the deck, the note type and what goes into which field. With the
   [Lapis](https://github.com/donkuri/lapis) note type there is nothing to choose: it is taken together with the
   deck its newest card is in.

AnkiDroid is asked directly, so the game stays in front: the + adds the card at once, words AnkiDroid has already
are marked, and a second card of the same word is refused. Pictures and sounds go into AnkiDroid's media folder
and may share a field with text.

* **If the answer to Android's question was no,** the settings say so and their button asks again. After a
  second no Android stops asking; the button then opens the system's settings for Fate/stay night, where it is
  under Permissions, Additional permissions, "Read and write to the AnkiDroid database": Allow.
* **A deck or a note type added in AnkiDroid** is in the lists when you come back to the settings; **Fetch decks
  and note types again** asks at once.
* **A deck or a note type that was chosen for an AnkiConnect** stays chosen when AnkiDroid has one of the same
  name. Otherwise the settings name what AnkiDroid does not have: choose one of its own.

## For developers

The code is the mining kit's, in `kit/src/mining/`: `anki_app.h` and `anki_app.cpp` (the links to AnkiMobile, the
server that hands a card's files over, the way back), `anki_app_target.h` and `anki_app_target.cpp`
(`AnkiMobileTarget`, which fits the app to the kit's `CardTarget`). The Apple side is `kit/apple/apple_anki.mm`: it
opens links, keeps the app running while AnkiMobile fetches the files, and reads AnkiMobile's answer from the
clipboard. The app's own link scheme is `fsnmining` (`app/Resources/Info.plist`); the links the app is opened with
go to `ore_app_opened_with`.

The Android side is `kit/android/android_kit_host.cpp`, which goes through `Native.ankiDroid`
(`android/app/src/main/cpp/jni_bridge.cpp`) to `AnkiDroid.kt`; that speaks to AnkiDroid's content provider, and
`AnkiMediaProvider.kt` hands a card's files over. The kit's `AnkiDroidTarget` fits it to `CardTarget`.

`build/kit/anki_app_test` and `build/kit/anki_target_test kit` check all of it against a made-up AnkiMobile and a
made-up AnkiDroid, without an Anki app and without game files. In this app the handover has not been tried with the
real AnkiMobile or the real AnkiDroid yet ([VALIDATION.md](VALIDATION.md)); it was in the Oretsuba port the kit and
the Android screens come from.
