package io.github.friedrich_de.fatestaynight

import android.view.Surface

/** What a running game asks of the screen that shows it. Texts are UTF-8. */
interface EngineHost {
    /**
     * A message box: kind 0 = OK, 1 = Yes / No. Called on the engine's thread, which waits
     * inside the game's frame until [Native.answerDialog] has been called, from another thread.
     */
    fun onDialog(text: ByteArray, kind: Int)

    /**
     * The game shows a modal window of its own: the engine's thread stays inside the game's
     * frame, and the engine calls this over and over until the window closes. The screen runs
     * one of its frames here: the input it holds, a step of the game, the picture.
     */
    fun modalFrame()
}

/**
 * The app's native libraries: the engine (libShioriKrkr.so, KiriKit) and the layer over it
 * with the mining kit (libfate.so, src/main/cpp). A session is one game. Texts and paths
 * cross as UTF-8 bytes, because JNI's own strings are not UTF-8 for every character.
 *
 * Everything but [newSession], [setSurface], [answerDialog] and the calls of the mining kit
 * that take no session belongs to the engine's thread.
 */
object Native {
    init {
        // The engine first: the layer needs it.
        System.loadLibrary("ShioriKrkr")
        System.loadLibrary("fate")
    }

    @JvmStatic external fun newSession(host: EngineHost): Long

    /**
     * Starts the game. [paths] are the game folder, the saves, the work folder, then the
     * scripts beside the game's own (compat, mining, touch), the font, the auto save's and
     * the save at every choice's script, each null when there is none. Null when the game
     * runs, otherwise the reason it does not.
     */
    @JvmStatic external fun boot(session: Long, paths: Array<ByteArray?>, autosaveLines: Int, resume: Boolean,
                                 hd: Boolean): ByteArray?

    /**
     * For checks (tools/sweep): the driver script in this folder is run in the game after
     * the app's own scripts. Right after [boot]; false when the folder has no driver.
     */
    @JvmStatic external fun probe(session: Long, folder: ByteArray): Boolean

    /** Ends the game; with the auto save on, it saves the reader's place first. */
    @JvmStatic external fun destroy(session: Long)

    /** One frame: 0 to go on, 1 when the game asked to quit, -1 on a fatal error ([lastError]). */
    @JvmStatic external fun frame(session: Long): Int

    @JvmStatic external fun lastError(session: Long): ByteArray

    /** The app left the screen or came back. Leaving saves the reader's place. */
    @JvmStatic external fun setPaused(session: Long, paused: Boolean)

    /**
     * The game's sound off at once, as the app leaves the screen. From the main thread: the
     * engine's thread may be waiting for a message box and come to [setPaused] only later,
     * which turns the sound on again when the app is back.
     */
    @JvmStatic external fun silence()

    /**
     * Asks the game to end, as its own exit does. For a screen that closes while the game
     * waits in a modal window of its own: that is what gets the engine's thread out of it.
     */
    @JvmStatic external fun requestQuit(session: Long)

    /** The surface the picture goes to, or null when it is gone. From the main thread. */
    @JvmStatic external fun setSurface(session: Long, surface: Surface?)

    /**
     * Draws the picture if it changed since the last call. Returns the picture's size,
     * width shl 16 or height (800x600, 1280x960 with the high-resolution pictures), 0
     * before the first picture.
     */
    @JvmStatic external fun present(session: Long): Int

    /** Input in the pixels of the game's picture; buttons 0 left, 1 right, 2 middle. */
    @JvmStatic external fun mouseMove(session: Long, x: Int, y: Int)

    @JvmStatic external fun mouseButton(session: Long, button: Int, down: Boolean)

    /** +120 = one notch away from the player. */
    @JvmStatic external fun mouseWheel(session: Long, delta: Int)

    /**
     * Whether a finger that came down at a place of the picture is on one of the game's
     * sliders or on a slider's bar. knob: where to press the mouse (x, y), and 1 when the
     * knob goes up and down, 0 when left and right.
     */
    @JvmStatic external fun touchKnob(session: Long, x: Int, y: Int, knob: IntArray): Boolean

    /** Windows virtual-key codes. */
    @JvmStatic external fun key(session: Long, vk: Int, down: Boolean)

    /** The answer to a message box (1 = OK / Yes, 0 = No), from the main thread. */
    @JvmStatic external fun answerDialog(session: Long, result: Int)

    // Mining in the game (docs/MINING.md). The app speaks to the kit through MiningKit.kt.

    /** Opens the app's one mining kit. 0 with the reason in error[0] when it cannot be opened. */
    @JvmStatic external fun kitOpen(folder: ByteArray, resources: ByteArray, error: Array<ByteArray?>): Long

    /** The kit's answer to a method, as JSON. Waits for it, which may take the network's time. */
    @JvmStatic external fun kitCall(kit: Long, method: ByteArray, params: ByteArray): ByteArray

    /** A file of the kit's for the popup's page, with its media type in type[0]. Null when there is none. */
    @JvmStatic external fun kitData(kit: Long, method: ByteArray, params: ByteArray, type: Array<ByteArray?>): ByteArray?

    /** Whether a tap on the text looks a word up. */
    @JvmStatic external fun kitDirect(kit: Long): Boolean

    /** Gives the game the kit, or takes it away with 0. */
    @JvmStatic external fun setKit(session: Long, kit: Long)

    /**
     * What a tap at a place of the game's picture is, into what[0]: 0 the game's,
     * 1 a word of the text, 2 the text box beside the words. For a word the
     * answer is the JSON the popup's page takes.
     */
    @JvmStatic external fun textTap(session: Long, x: Int, y: Int, what: IntArray): ByteArray?

    /** While the popup is open the game stands still. */
    @JvmStatic external fun setReadingHold(session: Long, hold: Boolean)

    /** From [KitHttp]: how far a request is. False when the kit has given the request up. */
    @JvmStatic external fun fetchStep(handle: Long, taken: Long, expected: Long): Boolean

    // Called by native code, from any of its threads.

    @JvmStatic
    fun kitFetch(method: ByteArray, url: ByteArray, headers: Array<ByteArray>, body: ByteArray?, timeoutMs: Int,
                 maxBytes: Long, toFile: ByteArray?, unmetered: Boolean, handle: Long): ByteArray =
        KitHttp.fetch(String(method, Charsets.UTF_8), String(url, Charsets.UTF_8), headers, body, timeoutMs, maxBytes,
                      toFile?.let { String(it, Charsets.UTF_8) }, unmetered, handle)

    /** 16-bit samples, [channels] in turn, as AAC in an MPEG-4 file; null when this device cannot. */
    @JvmStatic
    fun encodeVoice(samples: ByteArray, rate: Int, channels: Int): ByteArray? = VoiceEncoder.encode(samples, rate, channels)

    /** What the mining kit tells without having been asked. */
    @JvmStatic
    fun kitEvent(name: ByteArray, payload: ByteArray) =
        MiningKit.heard(String(name, Charsets.UTF_8), String(payload, Charsets.UTF_8))

    /** One request to AnkiDroid on this device (AnkiDroid.kt); request and answer are JSON. */
    @JvmStatic
    fun ankiDroid(method: ByteArray, json: ByteArray): ByteArray =
        AnkiDroid.request(String(method, Charsets.UTF_8), String(json, Charsets.UTF_8)).toByteArray(Charsets.UTF_8)
}
