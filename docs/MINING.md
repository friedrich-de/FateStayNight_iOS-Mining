# Mining

The app makes Anki cards from what you read, inside the game: a tap on a word of the text shows a dictionary over
the game, and a button in it makes the card, with the sentence, its voice, a picture of the scene and the word's
sound. You set it up in the launcher: where your cards go, the dictionaries, and where the sound of a word comes from.

## Setting it up

In the launcher, under "Mining in the game", press **Set up…**.

1. **Anki.** **Send cards to** chooses where cards go: to an AnkiConnect, or straight into the Anki app on the
   same device (AnkiMobile on iPhone and iPad, AnkiDroid on Android), which [ANKI_APPS.md](ANKI_APPS.md) describes. For an AnkiConnect, enter its address and, if it
   asks for one, its key, then press Connect. That is the AnkiConnect add-on of Anki on your computer
   (`http://192.168.1.20:8765`; the add-on listens to its own computer only until its setting `webBindAddress` is
   `0.0.0.0`), or a server of your own that speaks AnkiConnect. The app is a client of it and nothing of Anki is in
   the app.
   * If the collection has the [Lapis](https://github.com/donkuri/lapis) note type, it is chosen together with the
     deck its newest card is in, and its fields are filled the way Lapis means them to be. There is nothing more to
     set.
   * Otherwise choose a deck and a note type, and under "What goes into the fields" what each field gets.
   * An address in the internet has to begin with `https://`. Plain `http://` is for a server in your own network,
     given by its IP address, a name without dots or one ending in `.local`; iOS then asks once for access to the
     local network.
2. **Dictionaries.** "Add Jitendex" downloads the newest release of [Jitendex](https://jitendex.org) (Japanese to
   English) from its makers and imports it. The other buttons do the same for
   [Kotonohate](https://github.com/friedrich-de/kotonohate) (言ノ果テ), once with its words explained in English and
   once in Japanese, and for JMnedict, the names of people and places. Any other dictionary in
   [Yomitan](https://yomitan.wiki/dictionaries/)'s format you import as the zip file it comes in: from the Files
   app, or by its address (`https://`). Dictionaries of words, of frequencies and of pitch accents
   all count. A word's meanings are shown in the order of the list, and a card gets the meaning of the first; Edit
   changes the order, and a swipe removes a dictionary. Importing a large dictionary takes a few seconds and can be
   stopped.
   * **They stay up to date.** A dictionary can say where its newest revision is told, as the four above do. Once
     a week, when the launcher opens, the app asks there and puts a newer revision in the place of the old one, in
     the same spot of the list and on or off as it was. It does so over Wi-Fi only, and only while words are looked
     up in the game. **Update now** asks at once over any connection and says what was updated and what could not be
     asked; **Keep them up to date** turns the weekly look off. A dictionary that says nothing of newer revisions,
     as many do not, stays as it is: import its newer zip yourself.
3. **Word audio** (optional). The address of an audio source as Yomitan takes a custom one, with `{term}` and
   `{reading}` where the word and its reading go. It may answer with a sound or with Yomitan's list of sounds. Check
   asks it for 食べる and keeps an address that answers.
4. Turn on **Look words up in the game**.

The launcher then says how things stand: "On: 2 dictionaries, cards go to the deck Mining." Looking words up works
without Anki; the button for a card then says what is missing.

## In the game

The game writes its text over the whole screen, a line at a time, and waits for you after each line.

* **A tap on a word** shows the dictionary for the longest word that starts at the character you tapped, with
  inflections undone (気付いた is found as 気付く). The word is marked in the text and the popup stands above or below
  it. With a mouse or trackpad a click does the same. Every line of the page that stands can be tapped, not only the
  newest.
* **+** makes the card. It turns into a mark when Anki has the word already. The loudspeaker plays the word; a long
  press on it lists the sounds the source has, and the one you choose is the one a card gets.
* A tap on another character of the same line looks that one up. Inside a meaning, a tap on a word looks that word
  up, and the popup's arrow goes back.
* **×**, a tap beside the popup, Escape or the controller's B closes it.
* **While the popup is open the game waits at its line**: no tap, key, wheel or controller button reaches the game.
  What moves on the screen keeps moving, and a voice that sounds goes on sounding.

Because the text answers to taps, **a tap on a character no longer reads on**. Tap anywhere else, between the lines
or beside them, or use Enter, the wheel or a controller. While a line is still appearing, a tap anywhere completes it
as before. In the history, in the game's menus and at a choice nothing is looked up.

## What a card gets

| Field of Lapis | |
| --- | --- |
| Expression, ExpressionReading, ExpressionFurigana | The word in its dictionary form, its reading, and both together (食[た]べる). |
| MainDefinition | Its meanings in your first dictionary. |
| SelectionText | What you had selected in the popup when you pressed +, if anything. |
| Sentence | The line the word stands in (from one click of yours to the next), with the word in bold. |
| SentenceAudio | The voice of that line, as AAC in an `.m4a` file, which every Anki plays. Empty for a line without a voice. |
| Picture | The screen as it was when you first tapped the line, with the text, as a JPEG. |
| ExpressionAudio | The sound of the word from the audio source. |
| Frequency, FreqSort, PitchPosition, PitchCategories | From your frequency and pitch dictionaries. |
| MiscInfo | The game's title. |

Cards get the tags you set (at first `vn-miner`). A word Anki has already in that deck is refused as a duplicate,
and the popup says so.

## Where it is kept

The settings and the dictionaries lie in the app's own folder (`Application Support/Mining`); the dictionaries stay
out of device backups, since they can be imported again. The AnkiConnect's key and the audio source's address, which
often holds a key, are kept in the device's Keychain and are not written into the settings. On Android they lie in
the app's private folder, and the key and the address are sealed with a key the device's Keystore holds
([ANDROID.md](ANDROID.md#mining)).

## For developers

Mining is three parts:

* **The mining kit** ([kit/](../kit)): portable C++ in `kit/src/dict` and `kit/src/mining`, a web page for the popup
  in `kit/resources/mining/page`, and what the kit asks of its system: the Apple side in `kit/apple` (HTTP, a voice
  as AAC, the link to AnkiMobile), the Android side in `kit/android` (the same three through the app's Kotlin
  classes, with AnkiDroid in AnkiMobile's place). It is the kit of
  [Oretsuba_iOS-Android-Mining](https://github.com/friedrich-de/Oretsuba_iOS-Android-Mining) (commit `9d2ba96`), whose
  `docs/MINING.md` lists its methods; what was changed here is the game's title on a card, the app's link scheme,
  the prefix of a card's file names, and the voice, which this game hands over as WAV. The folder
  `kit/resources/mining` is under the GNU General Public License, version 3 or later; its `SOURCES.md` and `LICENSE`
  say more.
* **The hook** ([hook/fate_mining.tjs](../hook/fate_mining.tjs)): TJS that the app runs in the game once the game's
  window object exists. The game's scripts draw each character with `MessageLayer.processCh`, wait for a click in
  `showLineBreak` and `showPageBreak`, and begin a voice with `VoicePlayer.playVoice`. The hook replaces these
  functions on the objects the game has made, calls the game's own inside, and keeps for each message layer the
  characters of its page with their places, where the clicks were and which voice began where.
  `global.__mine.tap(x, y)` and `global.__mine.state()` answer JSON.
* **The layer in the app** ([app/Sources/Native/fate_engine.mm](../app/Sources/Native/fate_engine.mm)): `ore_text_tap`
  asks the hook what a tap is. For a tap on a character it has the engine decode the line's voice
  (`shiorikrkr_decode_sound`, added to KiriKit by [engine/patches/kirikit.patch](../engine/patches/kirikit.patch)),
  takes the picture of the frame, hands both to the kit as the line, and gives the popup's page what it draws from:
  `{line, text, index, rects, sentence, speaker, box, screen}`, places in the pixels of the game's picture.

The checks are in [DEVELOPING.md](DEVELOPING.md).
