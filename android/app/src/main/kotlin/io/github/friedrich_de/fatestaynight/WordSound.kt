package io.github.friedrich_de.fatestaynight

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.util.Base64
import android.util.Log
import java.util.concurrent.Executors
import org.json.JSONException
import org.json.JSONObject

/**
 * The sound of a word in the dictionary popup (docs/MINING.md), played by the app
 * beside the game's own sound, which the engine plays: the page reads the sound file
 * and hands its samples over (popup.sound), so the web view never takes the device's
 * sound. One sound at a time; a new one or a stop ends the one before. The work is
 * done on a thread of its own, in the order it was asked for.
 */
internal class WordSound {
    private val worker = Executors.newSingleThreadExecutor { task -> Thread(task, "word-sound") }

    /** Owned by [worker]. */
    private var track: AudioTrack? = null

    /**
     * popup.sound: {rate, channels, frames, pcm} plays the samples (pcm: 16-bit, one or two
     * channels in turn, in base64), {} stops what plays. [done] hears null when that went
     * well, else a sentence for the player, on the sound's thread.
     */
    fun play(params: String, done: (String?) -> Unit) = run { done(playNow(params)) }

    fun stop() = run { stopNow() }

    /** No sound after this. */
    fun release() {
        run { stopNow() }
        worker.shutdown()
    }

    private fun run(work: () -> Unit) {
        if (!worker.isShutdown) worker.execute(work)
    }

    private fun stopNow() {
        val playing = track ?: return
        track = null
        try {
            playing.stop()
        } catch (e: IllegalStateException) {
            // It had not begun.
        }
        playing.release()
    }

    private fun playNow(params: String): String? {
        stopNow()
        val sound = try {
            JSONObject(params)
        } catch (e: JSONException) {
            return NOT_ONE
        }
        if (!sound.has("pcm")) return null
        val channels = sound.optInt("channels", 0)
        val rate = sound.optInt("rate", 0)
        if (channels !in 1..2 || rate !in 4000..192000) return NOT_ONE
        val samples = try {
            Base64.decode(sound.optString("pcm"), Base64.DEFAULT)
        } catch (e: IllegalArgumentException) {
            return NOT_ONE
        }
        if (samples.isEmpty() || samples.size % (2 * channels) != 0) return NOT_ONE
        return try {
            val made = AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build())
                .setAudioFormat(AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(rate)
                    .setChannelMask(if (channels == 1) AudioFormat.CHANNEL_OUT_MONO else AudioFormat.CHANNEL_OUT_STEREO)
                    .build())
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(samples.size)
                .build()
            if (made.write(samples, 0, samples.size) != samples.size) {
                made.release()
                return CANNOT
            }
            made.play()
            track = made
            null
        } catch (e: Exception) {
            Log.w("FateStayNight", "mining: a word's sound could not be played: $e")
            CANNOT
        }
    }

    private companion object {
        const val NOT_ONE = "The sound is not one."
        const val CANNOT = "The game could not play the sound."
    }
}
