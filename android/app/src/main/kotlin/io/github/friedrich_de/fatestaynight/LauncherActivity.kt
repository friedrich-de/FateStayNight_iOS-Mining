package io.github.friedrich_de.fatestaynight

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.res.Configuration
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.format.DateUtils
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.Switch
import android.widget.TextView
import java.io.File
import java.lang.ref.WeakReference
import kotlin.concurrent.thread

/**
 * The first screen: whether the game files are there, how to bring them onto
 * this device, the options that are set before the game starts, and the
 * mining setup.
 */
class LauncherActivity : Activity() {
    private lateinit var paths: GamePaths
    private val main = Handler(Looper.getMainLooper())

    private var gameFolder: File? = null
    /** Archives the game needs that the folder lacks. */
    private var missing: List<String> = emptyList()
    private var errorMessage: String? = null
    private var kitAsked = 0

    /**
     * The import of a game folder. It belongs to the app, not to this screen: the copy takes
     * minutes, and Android may make the screen anew meanwhile (Back and a new start, a
     * changed font size). Main thread.
     */
    private object Import {
        var running = false
        var name = ""
        var done = 0L
        /** The bytes in all; -1 while the folder is still being read. */
        var total = -1L
        /** How the last import ended, and whether it failed. */
        var result: String? = null
        var failed = false
        /** The screen that shows it now; let go of when that screen closes. */
        private var shownOn = WeakReference<LauncherActivity>(null)
        var screen: LauncherActivity?
            get() = shownOn.get()
            set(value) {
                shownOn = WeakReference(value)
            }
    }

    private lateinit var column: LinearLayout
    private lateinit var filesStatus: TextView
    private lateinit var filesDetail: TextView
    private lateinit var hdPictures: Switch
    private lateinit var hdMissing: TextView
    private lateinit var startButton: Button
    private lateinit var keepPlace: Switch
    private lateinit var keepPlaceSaved: TextView
    private lateinit var saveChoices: Switch
    private lateinit var importCard: View
    private lateinit var importTitle: TextView
    private lateinit var importButton: Button
    private lateinit var importProgress: ProgressBar
    private lateinit var importProgressText: TextView
    private lateinit var importResultText: TextView
    private lateinit var kitSummary: TextView
    private lateinit var errorText: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The icon, pressed while the app's task runs but was opened another way (the
        // installer's "Open", say): Android then puts a second launcher on top of the task,
        // over the game. The task is in front by now, and that is all the press asked for.
        if (!isTaskRoot && intent.action == Intent.ACTION_MAIN && intent.hasCategory(Intent.CATEGORY_LAUNCHER)) {
            finish()
            return
        }
        paths = GamePaths(this)
        Import.screen = this
        // What a copy left behind that the system cut short; not the folder a running copy fills.
        if (Import.running) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else FolderImport.removeLeftovers(paths.root)
        setContentView(R.layout.launcher)
        column = findViewById(R.id.column)
        filesStatus = findViewById(R.id.files_status)
        filesDetail = findViewById(R.id.files_detail)
        hdPictures = findViewById(R.id.hd_pictures)
        hdMissing = findViewById(R.id.hd_missing)
        startButton = findViewById(R.id.start)
        keepPlace = findViewById(R.id.keep_place)
        keepPlaceSaved = findViewById(R.id.keep_place_saved)
        saveChoices = findViewById(R.id.save_choices)
        importCard = findViewById(R.id.import_card)
        importTitle = findViewById(R.id.import_title)
        importButton = findViewById(R.id.import_folder)
        importProgress = findViewById(R.id.import_progress)
        importProgressText = findViewById(R.id.import_progress_text)
        importResultText = findViewById(R.id.import_result)
        kitSummary = findViewById(R.id.kit_summary)
        errorText = findViewById(R.id.error)

        findViewById<TextView>(R.id.import_by_cable).text =
            getString(R.string.import_by_cable, "Android/data/$packageName/files")
        startButton.setOnClickListener { startGame() }
        keepPlace.isChecked = paths.keepsPlace
        keepPlace.setOnCheckedChangeListener { _, checked ->
            paths.keepsPlace = checked
            show()
        }
        saveChoices.isChecked = paths.savesChoices
        saveChoices.setOnCheckedChangeListener { _, checked -> paths.savesChoices = checked }
        hdPictures.isChecked = paths.wantsHD
        hdPictures.setOnCheckedChangeListener { _, checked -> paths.wantsHD = checked }
        importButton.setOnClickListener {
            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), REQUEST_FOLDER)
        }
        findViewById<Button>(R.id.kit_set_up).setOnClickListener {
            startActivity(Intent(this, MiningSettingsActivity::class.java))
        }
        findViewById<Button>(R.id.check_again).setOnClickListener {
            errorMessage = null
            refresh()
        }
        findViewById<Button>(R.id.licences).setOnClickListener {
            // The notices of everything inside the app, the file the iPhone app carries too.
            val notices = assets.open("ThirdPartyNotices.txt").use { it.readBytes().toString(Charsets.UTF_8) }
            AlertDialog.Builder(this).setTitle(R.string.licences).setMessage(unwrapped(notices))
                .setPositiveButton(R.string.ok, null).show()
        }
        refresh()
        // For tests: "am start ... --ez autostart true" goes straight into the game. A build for
        // testing also takes the switch for the high-resolution pictures that way ("--ez hd
        // false"), for the passes over the game's scenes (tools/sweep/android_pass.py).
        if (savedInstanceState == null && intent.getBooleanExtra("autostart", false)) {
            if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 && intent.hasExtra("hd")) {
                paths.wantsHD = intent.getBooleanExtra("hd", true)
            }
            startGame()
        }
    }

    // The notices file is wrapped at 80 columns and a dialog is narrower, which
    // would break every line twice. Lines that were wrapped are joined again:
    // a long line of words that another line of the paragraph follows.
    private fun unwrapped(text: String): String {
        val lines = text.lines()
        val out = StringBuilder()
        for ((index, line) in lines.withIndex()) {
            out.append(line.trimEnd())
            val next = lines.getOrNull(index + 1)?.trim().orEmpty()
            val rule = next.isNotEmpty() && next.all { it == '-' || it == '=' }
            val wrapped = line.length >= 60 && ' ' in line.trim() && next.isNotEmpty() && !rule
            out.append(if (wrapped) ' ' else '\n')
        }
        return out.toString().trimEnd()
    }

    // The screen was turned or the window resized. The activity stays (an import
    // may be running), so the column takes its width for the new shape here.
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        val params = column.layoutParams
        params.width = resources.getDimensionPixelSize(R.dimen.column_width)
        column.layoutParams = params
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    override fun onDestroy() {
        super.onDestroy()
        if (Import.screen === this) Import.screen = null
    }

    private fun refresh() {
        gameFolder = paths.findGameFolder()
        missing = gameFolder?.let { GamePaths.missingArchives(it) } ?: emptyList()
        show()
        checkKit()
    }

    /** Mining in the game (docs/MINING.md): how things stand, in a line. */
    private fun checkKit() {
        val asked = ++kitAsked
        val cannot = if (!MiningKit.open(this)) MiningKit.problem
                     else MiningPopup.problem()?.let { getString(R.string.kit_old_web_view, it) }
        if (cannot != null) {
            kitSummary.text = cannot
            kitSummary.setTextColor(getColor(R.color.warning))
            return
        }
        val context = applicationContext
        MiningKit.work.execute {
            val (line, on) = MiningSettingsActivity.summary(context)
            // The app keeps the dictionaries up to date by itself. The kit knows whether that is wanted and due:
            // once a week, and never over a connection that is paid by the amount.
            MiningKit.callRaw("dict.update", """{"automatic":true}""")
            main.post {
                if (asked != kitAsked || isDestroyed) return@post
                kitSummary.text = line.ifEmpty { getString(R.string.kit_note) }
                kitSummary.setTextColor(getColor(if (on) R.color.good else R.color.secondary_text))
            }
        }
    }

    private val canStart: Boolean get() = gameFolder != null && missing.isEmpty()

    private fun show() {
        val folder = gameFolder
        when {
            folder == null -> {
                filesStatus.setText(R.string.files_missing)
                filesStatus.setTextColor(getColor(R.color.warning))
            }
            missing.isEmpty() -> {
                filesStatus.setText(R.string.files_found)
                filesStatus.setTextColor(getColor(R.color.good))
            }
            else -> {
                filesStatus.text = getString(R.string.files_incomplete, missing.joinToString(", "))
                filesStatus.setTextColor(getColor(R.color.warning))
            }
        }
        filesDetail.text = folder?.path ?: getString(R.string.files_missing_note)
        val hd = folder != null && GamePaths.hasHD(folder)
        hdPictures.visibility = if (hd) View.VISIBLE else View.GONE
        hdMissing.visibility = if (folder != null && !hd) View.VISIBLE else View.GONE

        startButton.visibility = if (canStart) View.VISIBLE else View.GONE
        startButton.setText(if (paths.keepsPlace && paths.hasAutosave) R.string.continue_game else R.string.start_game)
        startButton.isEnabled = !Import.running

        val saved = if (paths.hasAutosave) paths.autosave.lastModified() else 0L
        keepPlaceSaved.visibility = if (saved > 0) View.VISIBLE else View.GONE
        if (saved > 0) {
            keepPlaceSaved.text = getString(R.string.keep_place_saved, DateUtils.formatDateTime(
                this, saved, DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH or DateUtils.FORMAT_SHOW_TIME))
        }

        // Without a game the way to bring one in comes first; with one it is the last card.
        placeImportCard(last = folder != null)
        importTitle.setText(if (folder != null) R.string.manage_files else R.string.import_files)
        importButton.isEnabled = !Import.running
        importProgress.visibility = if (Import.running) View.VISIBLE else View.GONE
        importProgressText.visibility = if (Import.running) View.VISIBLE else View.GONE
        if (Import.running) showImportProgress()
        val result = Import.result
        importResultText.visibility = if (!Import.running && result != null) View.VISIBLE else View.GONE
        if (result != null) {
            importResultText.text = result
            importResultText.setTextColor(getColor(if (Import.failed) R.color.warning else R.color.good))
        }

        errorText.text = errorMessage
        errorText.visibility = if (errorMessage != null) View.VISIBLE else View.GONE
    }

    /** The import card right after the error line, or last, right before the licences. */
    private fun placeImportCard(last: Boolean) {
        val licences = findViewById<View>(R.id.licences)
        val wanted = if (last) column.indexOfChild(licences) - 1 else column.indexOfChild(errorText) + 1
        if (column.indexOfChild(importCard) == wanted) return
        column.removeView(importCard)
        column.addView(importCard, if (last) column.indexOfChild(licences) else column.indexOfChild(errorText) + 1)
    }

    private fun startGame() {
        val folder = gameFolder ?: return
        if (Import.running || !canStart) return
        errorMessage = null
        show()
        // (A check's driver, tools/sweep: the game screen takes it in a build for testing alone.)
        startActivityForResult(Intent(this, GameActivity::class.java).putExtra(GameActivity.GAME_FOLDER, folder.path)
                                   .putExtra(GameActivity.PROBE, intent.getStringExtra(GameActivity.PROBE)),
                               REQUEST_GAME)
    }

    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        super.onActivityResult(request, result, data)
        when (request) {
            REQUEST_GAME -> {
                errorMessage = data?.getStringExtra(GameActivity.ERROR)
                show()
            }
            REQUEST_FOLDER -> data?.data?.takeIf { result == RESULT_OK }?.let { confirmImport(it) }
        }
    }

    // ---------------------------------------------------------------- the game folder

    private fun confirmImport(tree: Uri) {
        val name = try {
            FolderImport.name(this, tree)
        } catch (e: Exception) {
            Import.result = getString(R.string.import_failed, e.localizedMessage ?: e.javaClass.simpleName)
            Import.failed = true
            show()
            return
        }
        if (!File(paths.root, name).exists()) {
            importFolder(tree, name)
            return
        }
        AlertDialog.Builder(this)
            .setMessage(getString(R.string.import_replace, name))
            .setNegativeButton(R.string.cancel, null)
            .setPositiveButton(R.string.replace) { _, _ -> importFolder(tree, name) }
            .show()
    }

    /** Copies the archives of the picked folder into the app's folder, away from the main thread. */
    private fun importFolder(tree: Uri, name: String) {
        if (Import.running) return
        Import.running = true
        Import.name = name
        Import.done = 0
        Import.total = -1
        Import.result = null
        Import.failed = false
        errorMessage = null
        // The copy takes minutes: keep the screen, and with it the app, awake.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        show()
        val context = applicationContext
        val root = paths.root
        val noGame = getString(R.string.import_no_game)
        thread(name = "import") {
            val failure = try {
                FolderImport.copy(context, tree, root, noGame) { done, total ->
                    main.post {
                        Import.done = done
                        Import.total = total
                        Import.screen?.showImportProgress()
                    }
                }
                null
            } catch (e: FolderImport.Failure) {
                e.message
            } catch (e: Exception) {
                context.getString(R.string.import_failed, e.localizedMessage ?: e.javaClass.simpleName)
            }
            main.post {
                Import.running = false
                Import.failed = failure != null
                Import.result = failure ?: context.getString(R.string.import_done, name)
                Import.screen?.let {
                    it.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    it.refresh()
                }
            }
        }
    }

    /** How far the running import is. Main thread. */
    private fun showImportProgress() {
        val total = Import.total
        importProgress.isIndeterminate = total < 0
        if (total < 0) {
            importProgressText.text = getString(R.string.import_reading, Import.name)
            return
        }
        importProgress.max = 1000
        importProgress.progress = if (total > 0) (Import.done * 1000 / total).toInt() else 0
        importProgressText.text = getString(R.string.import_progress, Import.name,
                                            FolderImport.megabytes(Import.done), FolderImport.megabytes(total))
    }

    private companion object {
        const val REQUEST_GAME = 1
        const val REQUEST_FOLDER = 2
    }
}
