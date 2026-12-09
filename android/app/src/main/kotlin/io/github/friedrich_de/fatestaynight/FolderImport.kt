package io.github.friedrich_de.fatestaynight

import android.content.Context
import android.net.Uri
import android.os.storage.StorageManager
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import java.io.File
import java.io.IOException
import java.util.UUID

/**
 * Copies the game's archives out of a folder the player picked with the
 * system's folder picker into the app's folder. Only what the app uses is
 * copied ([GamePaths.isUsed]): the whole patched game is 20 GB, the Japanese
 * game 5. The copy appears under the folder's name only once it is complete; a
 * folder of that name that was there before is replaced then, not earlier.
 */
internal object FolderImport {
    /** A failure the player can act on; the message is shown as it is. */
    class Failure(message: String) : IOException(message)

    private class Item(val id: String, val name: String, val size: Long)

    /** The picked folder's name, as it will be called in the app's folder. */
    fun name(context: Context, tree: Uri): String {
        val folder = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val name = context.contentResolver.query(folder, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
        // A name that begins with a dot would hide the folder from the search for the game.
        return safeName(name)?.trimStart('.')?.takeUnless { it.isEmpty() } ?: "Game"
    }

    /**
     * Copies the archives of [tree] into a folder of its name in [into], under
     * their names in small letters. [noGame] is the sentence for a folder
     * without data.xp3. [progress] gets the bytes copied and the bytes in all,
     * a few times a second, on the calling thread.
     */
    fun copy(context: Context, tree: Uri, into: File, noGame: String, progress: (done: Long, total: Long) -> Unit) {
        val name = name(context, tree)
        val items = archives(context, tree)
        if (items.none { it.name.equals("data.xp3", ignoreCase = true) }) throw Failure(noGame)
        val total = items.sumOf { it.size }
        // Leave some room beyond the files.
        val free = freeSpace(context, into)
        val target = File(into, name)
        if (free < total + (64L shl 20)) {
            // The copy in the app is replaced only once the new one is whole, so both need room.
            val both = if (target.exists()) " The folder $name that is in the app stays until the new copy is " +
                "complete, so there has to be room for both; or delete that folder first, with a file manager " +
                "or a computer." else ""
            throw Failure("Not enough free space: the game needs ${megabytes(total)}, ${megabytes(free)} are free.$both")
        }
        val staging = File(into, ".import-${UUID.randomUUID()}")
        try {
            staging.mkdirs()
            var done = 0L
            var told = 0L
            val buffer = ByteArray(1 shl 20)
            for (item in items) {
                val file = File(staging, item.name.lowercase())
                val source = DocumentsContract.buildDocumentUriUsingTree(tree, item.id)
                val input = context.contentResolver.openInputStream(source)
                    ?: throw Failure("${item.name} could not be opened.")
                input.use { stream ->
                    file.outputStream().use { out ->
                        while (true) {
                            val n = stream.read(buffer)
                            if (n < 0) break
                            out.write(buffer, 0, n)
                            done += n
                            val now = System.nanoTime()
                            if (now - told > 200_000_000L) {
                                told = now
                                progress(done, total)
                            }
                        }
                    }
                }
            }
            progress(done, total)
            // Out with the old copy only now that the new one is whole.
            val old = File(into, ".old-${UUID.randomUUID()}")
            val replaced = target.exists()
            if (replaced && !target.renameTo(old)) throw Failure("The folder $name in the app could not be replaced.")
            if (!staging.renameTo(target)) {
                if (replaced) old.renameTo(target)
                throw Failure("The copy could not be put in its place.")
            }
            if (replaced) old.deleteRecursively()
        } finally {
            if (staging.exists()) staging.deleteRecursively()
        }
    }

    /** Leftovers of a copy the system cut short (the app was closed while copying). */
    fun removeLeftovers(root: File) {
        root.listFiles { file -> file.isDirectory && (file.name.startsWith(".import-") || file.name.startsWith(".old-")) }
            ?.forEach { it.deleteRecursively() }
    }

    /** The files of the picked folder itself that the app uses. */
    private fun archives(context: Context, tree: Uri): List<Item> {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE,
                              Document.COLUMN_SIZE)
        val out = ArrayList<Item>()
        val names = HashSet<String>()
        context.contentResolver.query(children, columns, null, null, null)?.use { rows ->
            while (rows.moveToNext()) {
                val name = safeName(rows.getString(1)) ?: continue
                if (rows.getString(2) == Document.MIME_TYPE_DIR || !GamePaths.isUsed(name)) continue
                // Two files whose names differ in their letters' case alone would be one in the copy.
                if (!names.add(name.lowercase())) continue
                out += Item(rows.getString(0), name, if (rows.isNull(3)) 0L else rows.getLong(3))
            }
        } ?: throw Failure("The chosen folder could not be read.")
        return out.sortedBy { it.name.lowercase() }
    }

    /** What can be written to [folder], counting what the system would clear of its caches to make room. */
    private fun freeSpace(context: Context, folder: File): Long = try {
        val storage = context.getSystemService(StorageManager::class.java)
        storage.getAllocatableBytes(storage.getUuidForPath(folder))
    } catch (e: Exception) {
        @Suppress("UsableSpace")
        folder.usableSpace
    }

    /** A name that stays inside the folder it is put into, or null. */
    private fun safeName(name: String?): String? {
        val clean = name?.replace('/', '_')?.replace('\u0000', '_')?.trim() ?: return null
        return clean.takeUnless { it.isEmpty() || it == "." || it == ".." }
    }

    fun megabytes(bytes: Long): String =
        if (bytes >= 1L shl 30) "%.2f GB".format(bytes / (1L shl 30).toDouble()) else "${bytes shr 20} MB"
}
