package io.github.friedrich_de.fatestaynight

import android.content.Context
import java.io.File

/**
 * Where the app finds the player's game files and keeps its own.
 *
 * The game folder (the installed game's folder with data.xp3 and the other
 * archives) is in the app's folder on the shared storage, Android/data/<this
 * app>/files, which a computer connected with a cable can open: copied there
 * with a cable or by the launcher's import. The saves, the folder the game is
 * laid out in for the engine and the scripts beside the game's own are in the
 * app's private folder, as the iPhone app keeps them in Application Support.
 */
internal class GamePaths(context: Context) {
    private val app = context.applicationContext
    private val preferences = app.getSharedPreferences("launcher", Context.MODE_PRIVATE)

    /**
     * The folder the game folder is brought into. Where no shared storage is mounted, a
     * folder of the app's own; never one that holds the work folder, whose links look like
     * a game folder.
     */
    val root: File = app.getExternalFilesDir(null) ?: File(app.filesDir, "Imported").apply { mkdirs() }

    /** Saves and the game's settings. */
    val saves: File
        get() = File(app.filesDir, "Saves").apply { mkdirs() }

    /** The folder the engine is given: links to the archives, the saves and the scripts. Made anew at every start. */
    val work: File
        get() = File(app.filesDir, "Game")

    /**
     * Auto save and continue (docs/AUTOSAVE.md): the player's switch, on unless
     * turned off, and the save itself, which the game writes into a slot of its own.
     */
    var keepsPlace: Boolean
        get() = preferences.getBoolean(KEEPS_PLACE, true)
        set(value) = preferences.edit().putBoolean(KEEPS_PLACE, value).apply()

    val autosave: File
        get() = File(saves, "data1200.ksd")

    val hasAutosave: Boolean
        get() = autosave.isFile

    /** A save at every choice (docs/AUTOSAVE.md): the player's switch, on unless turned off. */
    var savesChoices: Boolean
        get() = preferences.getBoolean(SAVES_CHOICES, true)
        set(value) = preferences.edit().putBoolean(SAVES_CHOICES, value).apply()

    /** The patch's high-resolution pictures, when the game folder has them: on unless turned off. */
    var wantsHD: Boolean
        get() = preferences.getBoolean(HD_PICTURES, true)
        set(value) = preferences.edit().putBoolean(HD_PICTURES, value).apply()

    /** The folder holding data.xp3, searched a few levels deep. */
    fun findGameFolder(): File? = search(root, 3)

    private fun search(dir: File, depth: Int): File? {
        val items = dir.listFiles() ?: return null
        if (items.any { it.name.equals(DATA_ARCHIVE, ignoreCase = true) }) return dir
        if (depth == 0) return null
        for (item in items.sortedBy { it.name }) {
            if (item.isDirectory && !item.name.startsWith(".")) search(item, depth - 1)?.let { return it }
        }
        return null
    }

    /**
     * The scripts the app runs beside the game's own (hook/), copied out of the package
     * anew at every start of the game, so that an update of the app brings its own. By
     * their names; a script that could not be copied is not there.
     */
    fun copyScripts(): Map<String, File> {
        val folder = File(app.filesDir, "hook")
        folder.deleteRecursively()
        folder.mkdirs()
        val copied = HashMap<String, File>()
        for (name in SCRIPTS) {
            val file = File(folder, name)
            try {
                app.assets.open("hook/$name").use { from -> file.outputStream().use { from.copyTo(it) } }
                copied[name] = file
            } catch (e: Exception) {
                file.delete()
            }
        }
        return copied
    }

    companion object {
        /** How many lines are read between two auto saves: 1, every page is saved. */
        const val AUTOSAVE_LINES = 1

        const val COMPAT_SCRIPT = "fate_compat.tjs"
        const val MINING_SCRIPT = "fate_mining.tjs"
        const val TOUCH_SCRIPT = "fate_touch.tjs"
        const val AUTOSAVE_SCRIPT = "fate_autosave.tjs"
        const val CHOICES_SCRIPT = "fate_choices.tjs"
        private val SCRIPTS = listOf(COMPAT_SCRIPT, MINING_SCRIPT, TOUCH_SCRIPT, AUTOSAVE_SCRIPT, CHOICES_SCRIPT)

        private const val DATA_ARCHIVE = "data.xp3"
        private const val KEEPS_PLACE = "keepsPlace"
        private const val SAVES_CHOICES = "choiceSaves"
        private const val HD_PICTURES = "hdPictures"

        /** The archives the Japanese game is made of. Without one of them the game does not run. */
        val NEEDED_ARCHIVES = listOf("data", "patch", "bgimage", "fgimage", "image", "etc", "rule", "sound", "bgm",
                                     "voice", "video").map { "$it.xp3" }

        /** The patch's first set of high-resolution pictures (1280x960), 1.6 GB. */
        const val HD_ARCHIVE = "patch_hd.xp3"

        /**
         * Whether a file of the game folder is one the app uses: the archives,
         * without the two English ones (this is the Japanese game), without the
         * larger sets of high-resolution pictures, and without the newer opening
         * films, which the engine cannot show yet.
         */
        fun isUsed(name: String): Boolean {
            val lower = name.lowercase()
            if (!lower.endsWith(".xp3")) return false
            if (lower.startsWith("patch_hd")) return lower == HD_ARCHIVE
            return !lower.startsWith("patch_lang_") && lower != "patch_op.xp3"
        }

        /** The needed archives a game folder lacks. */
        fun missingArchives(folder: File): List<String> {
            val there = names(folder)
            return NEEDED_ARCHIVES.filter { it !in there }
        }

        /** Whether a game folder has the high-resolution pictures. */
        fun hasHD(folder: File): Boolean = HD_ARCHIVE in names(folder)

        private fun names(folder: File): Set<String> = folder.list()?.map { it.lowercase() }?.toSet() ?: emptySet()

        /**
         * A Japanese font of the system, for text the game draws without one of its own
         * (the game brings its fonts in its archives). Null when the device has none of them.
         */
        fun fallbackFont(): File? = listOf("/system/fonts/NotoSansCJK-Regular.ttc", "/system/fonts/NotoSansJP-Regular.otf",
                                           "/system/fonts/DroidSansFallback.ttf")
            .map { File(it) }.firstOrNull { it.isFile && it.canRead() }
    }
}
