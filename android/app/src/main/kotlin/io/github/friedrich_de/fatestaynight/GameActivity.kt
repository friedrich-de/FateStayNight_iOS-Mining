package io.github.friedrich_de.fatestaynight

import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.RectF
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.system.ErrnoException
import android.system.Os
import android.util.Log
import android.view.Choreographer
import android.view.Gravity
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.FrameLayout
import android.window.OnBackInvokedDispatcher
import java.io.File
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The game screen: the engine's picture (800x600, or 1280x960 with the patch's
 * high-resolution pictures), scaled to fit with black bars, and every kind of
 * input turned into the mouse and keyboard the game expects, as on the iPhone
 * (GameViewController.swift):
 *
 *   touch
 *     tap                 left click
 *     two-finger tap      right click (the game's menu / hides the text window)
 *     hold, one finger    the same right click, once the finger has rested half a second
 *     swipe down / up     mouse wheel (the backlog)
 *     hold, two fingers   Ctrl while both are held (skip): never by accident
 *     on a slider         a finger on a slider of the game's settings, or on its bar, is
 *                         the mouse pressed on the knob: the knob goes where the finger is
 *   back (button or gesture)   right click
 *   mouse or trackpad     move, left / right click and scroll as on a PC
 *   keyboard              Return, Space, Escape, arrows, Ctrl ...
 *   game controller       A = left click, B = right click, right trigger = skip,
 *                         d-pad up / down = wheel
 *
 * With mining in the game turned on (docs/MINING.md), a tap or a click on a
 * word of the text shows the dictionary popup instead; until the popup is
 * closed the game waits at its line and nothing here reaches it.
 *
 * The engine runs on a thread of its own, once per display frame, and every
 * call into it is made there: the input is handed to that thread as it comes,
 * and the gestures are told apart there ([Gestures]), where the game can be
 * asked about a finger at once. The one exception is the answer to a message
 * box: the engine's thread waits for it inside the game's frame. While the game
 * shows a modal window of its own, that thread stays inside the game's frame
 * too, and the engine calls [modalFrame] there, which does what the thread's
 * message loop does otherwise: the input, a step of the game, the picture.
 */
class GameActivity : Activity(), SurfaceHolder.Callback, EngineHost, Choreographer.FrameCallback {
    private val main = Handler(Looper.getMainLooper())
    private val engineThread = EngineThread()
    private lateinit var picture: PictureView
    private lateinit var frame: FrameLayout
    private var session = 0L
    /** The dictionary over the game; null when it is not shown in this game. Read by the engine's thread too. */
    @Volatile
    private var popup: MiningPopup? = null

    /** The size of the game's picture, which a place on the screen is counted in. Written by the engine's thread. */
    @Volatile
    private var pictureWidth = GAME_WIDTH
    @Volatile
    private var pictureHeight = GAME_HEIGHT

    /**
     * The kind of the message box the engine waits for (0 OK, 1 Yes / No), -1 when it waits for
     * none. Whoever takes it answers the box: the player, or the screen as it closes.
     */
    private val asking = AtomicInteger(-1)
    /** The screen is closing: a message box the game asks for from now on is answered at once. */
    @Volatile
    private var closing = false
    /** The message box on the screen (main thread). */
    private var dialog: AlertDialog? = null

    // Owned by the engine's thread.
    private var booted = false
    private var resumed = false
    private var framePosted = false
    private var stopped = false
    /** The game stands still for the popup, from the tap that opens it until it has closed. */
    private var reading = false
    private var holdingCtrl = false
    private val gestures = Gestures()

    // The game is played by touch, mouse, keys or a controller; a screen reader has nothing to press here.
    @SuppressLint("ClickableViewAccessibility")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val folder = intent.getStringExtra(GAME_FOLDER)
        if (folder == null) {
            finish()
            return
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= 28) {
            window.attributes.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        // 60 pictures a second are all the game makes: a screen that can go slower may.
        window.attributes = window.attributes.apply { preferredRefreshRate = 60f }
        // The picture stands in the middle of the whole screen, with a camera hole in
        // one of its black bars. From Android 15 on the content reaches from edge to
        // edge by itself; before that the system would keep it clear of the hole, which
        // moves the picture off the middle.
        if (Build.VERSION.SDK_INT in 30..34) {
            @Suppress("DEPRECATION")
            window.setDecorFitsSystemWindows(false)
        }
        picture = PictureView(this)
        picture.holder.setFixedSize(GAME_WIDTH, GAME_HEIGHT)
        picture.holder.setFormat(PixelFormat.RGBX_8888)
        picture.holder.addCallback(this)
        frame = FrameLayout(this)
        frame.setBackgroundColor(Color.BLACK)
        frame.addView(picture, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT,
                                                        FrameLayout.LayoutParams.MATCH_PARENT, Gravity.CENTER))
        frame.isFocusable = true
        frame.isFocusableInTouchMode = true
        frame.setOnTouchListener { _, event -> onTouch(event) }
        frame.setOnHoverListener { _, event -> onHover(event) }
        frame.setOnGenericMotionListener { _, event -> onGenericMotion(event) }
        installMining()
        setContentView(frame)
        frame.requestFocus()
        hideSystemBars()
        if (Build.VERSION.SDK_INT >= 33) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT) {
                back()
            }
        }

        // The game as the iPhone app starts it (EngineBridge.swift): the scripts beside the
        // game's own, copied out of the package, a font of the system, the player's switches.
        // The engine keeps files of the moment in the folder TMPDIR names: the app's cache.
        // It asks the system's language through SHIORIKRKR_LANGUAGE, as it asks iOS itself.
        try {
            Os.setenv("TMPDIR", cacheDir.path, true)
            Os.setenv("SHIORIKRKR_LANGUAGE", resources.configuration.locales[0].toLanguageTag(), true)
        } catch (e: ErrnoException) {
            Log.w(TAG, "TMPDIR: ${e.message}")
        }
        val paths = GamePaths(this)
        val scripts = paths.copyScripts()
        val keepsPlace = paths.keepsPlace
        val resume = keepsPlace && paths.hasAutosave
        val hd = paths.wantsHD
        val given = listOf<File?>(File(folder), paths.saves, paths.work, scripts[GamePaths.COMPAT_SCRIPT],
                                  scripts[GamePaths.MINING_SCRIPT], scripts[GamePaths.TOUCH_SCRIPT],
                                  GamePaths.fallbackFont(), scripts[GamePaths.AUTOSAVE_SCRIPT],
                                  if (paths.savesChoices) scripts[GamePaths.CHOICES_SCRIPT] else null)
        val names = given.map { it?.path?.toByteArray() }.toTypedArray()
        session = Native.newSession(this)
        engineThread.startAndWait()
        engineThread.handler.post {
            val failure = Native.boot(session, names, if (keepsPlace) GamePaths.AUTOSAVE_LINES else 0, resume, hd)
            if (failure == null) {
                booted = true
                probeFolder()?.let { Native.probe(session, it.toByteArray()) }
                // The engine learns of the kit: from now on it knows which character a tap hits.
                if (popup != null) Native.setKit(session, MiningKit.kit)
                if (resumed) postFrame()
            } else {
                stopped = true
                leave(String(failure, Charsets.UTF_8))
            }
        }
    }

    override fun onResume() {
        super.onResume()
        if (session == 0L) return
        onEngine {
            resumed = true
            if (booted && !stopped) {
                Native.setPaused(session, false)
                postFrame()
            }
        }
    }

    /**
     * Leaving the screen holds the game. That is also when the engine saves the
     * reader's place (the auto save), so wait a moment for it: the system may
     * stop the app right after. Not while the game waits for a message box's
     * answer: then it cannot save, and its thread is not free.
     */
    override fun onPause() {
        super.onPause()
        if (session == 0L) return
        popup?.stopSound()
        // At once, whatever the engine's thread is doing.
        Native.silence()
        val done = CountDownLatch(1)
        val posted = onEngine {
            resumed = false
            if (booted && !stopped) {
                gestures.reset()
                setCtrl(false)
                Native.setPaused(session, true)
            }
            done.countDown()
        }
        if (posted && asking.get() < 0) done.await(1500, TimeUnit.MILLISECONDS)
    }

    override fun onDestroy() {
        super.onDestroy()
        if (session == 0L) return
        closing = true
        main.removeCallbacksAndMessages(null)
        // A message box that is still open is answered (No, or OK), so that the engine's thread
        // gets out of the game's frame and can end the game.
        dialog?.dismiss()
        dialog = null
        val kind = asking.getAndSet(-1)
        if (kind >= 0) Native.answerDialog(session, closingAnswer(kind))
        popup?.destroy()
        popup = null
        picture.holder.removeCallback(this)
        Native.setSurface(session, null)
        val ending = session
        // Through the message loop, never inside a step of the game: under a modal window of
        // the game's (modalFrame) the game cannot end, and this waits until the window closes.
        engineThread.handler.post {
            stopped = true
            Native.destroy(ending)
            Looper.myLooper()?.quit()
        }
        // The engine saves the reader's place.
        engineThread.join(3000)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && session != 0L) hideSystemBars()
    }

    private fun hideSystemBars() {
        if (Build.VERSION.SDK_INT >= 30) {
            window.insetsController?.let {
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                it.hide(WindowInsets.Type.systemBars())
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility =
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        }
    }

    /** Back to the launcher, with the reason when the game did not end by itself. Any thread. */
    private fun leave(error: String?) {
        main.post {
            if (isFinishing) return@post
            setResult(RESULT_OK, Intent().putExtra(ERROR, error))
            finish()
        }
    }

    // ---------------------------------------------------------------- frames and the picture

    private fun postFrame() {
        if (framePosted || stopped) return
        framePosted = true
        Choreographer.getInstance().postFrameCallback(this)
    }

    private var lastStepNanos = 0L

    /**
     * Once per display frame, on the engine's thread. Nothing in the game needs more
     * than 60 steps a second: on a screen that refreshes 120 times a second, a frame
     * that comes sooner than 10 ms after the last step is left out.
     */
    override fun doFrame(frameTimeNanos: Long) {
        framePosted = false
        if (!booted || !resumed || stopped) return
        if (frameTimeNanos - lastStepNanos < MIN_STEP_NANOS) {
            postFrame()
            return
        }
        lastStepNanos = frameTimeNanos
        if (step()) postFrame()
    }

    /** A step of the game, and its picture. False once the game has ended. Engine's thread. */
    private fun step(): Boolean {
        val result = Native.frame(session)
        // The game may have ended inside this step, in the frames of a modal window.
        if (stopped) return false
        present()
        if (result != 0) {
            stopped = true
            leave(if (result < 0) String(Native.lastError(session), Charsets.UTF_8) else null)
            return false
        }
        return true
    }

    private var lastModalStep = 0L
    private var quitAsked = false

    /**
     * The game shows a modal window of its own (Window.showModal): the engine's thread is
     * inside the game's frame, and the engine calls this over and over until the window
     * closes. One frame, as the thread's message loop and [doFrame] make it otherwise, about
     * 60 a second: the input that came, the timers that are due, a step of the game, the
     * picture. On the iPhone the run loop the engine turns there does the same.
     */
    override fun modalFrame() {
        // The screen is closing under the game's window: the game is asked to end, which
        // closes the window, and the thread's message loop comes to the work that ends it.
        if (closing) {
            if (!quitAsked) {
                quitAsked = true
                Native.requestQuit(session)
            } else {
                SystemClock.sleep(MODAL_STEP_MS)
            }
            return
        }
        val wait = lastModalStep + MODAL_STEP_MS - SystemClock.uptimeMillis()
        if (wait > 0) SystemClock.sleep(wait)
        lastModalStep = SystemClock.uptimeMillis()
        runQueued()
        runTimers()
        if (booted && resumed && !stopped) step()
    }

    /** Draws the picture, and follows its size: the patch's high-resolution pictures are larger. Engine's thread. */
    private fun present() {
        val size = Native.present(session)
        if (size == 0) return
        val width = size ushr 16
        val height = size and 0xFFFF
        if (width == pictureWidth && height == pictureHeight) return
        pictureWidth = width
        pictureHeight = height
        main.post {
            picture.holder.setFixedSize(width, height)
            picture.requestLayout()
        }
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        Native.setSurface(session, holder.surface)
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        engine { present() }
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        Native.setSurface(session, null)
    }

    // ---------------------------------------------------------------- the engine's thread

    /**
     * Work handed to the engine's thread, in order: run by the thread's message loop, and by
     * [modalFrame] while the loop stands still under a modal window of the game's.
     */
    private val queued = ConcurrentLinkedQueue<Runnable>()
    private val drain = Runnable { runQueued() }

    /** Runs [work] on the engine's thread. False when the thread has ended. */
    private fun onEngine(work: Runnable): Boolean {
        queued.add(work)
        return engineThread.handler.post(drain)
    }

    private fun runQueued() {
        while (true) (queued.poll() ?: return).run()
    }

    /** Runs [block] on the engine's thread once the game is running. */
    private inline fun engine(crossinline block: () -> Unit) {
        onEngine { if (booted && !stopped) block() }
    }

    /** Work of the engine's thread for later (the holds, a click's release), with when it is due. Engine's thread. */
    private val timers = ArrayList<Pair<Long, Runnable>>()
    private val timersDue = Runnable { runTimers() }

    private fun later(delay: Long, work: Runnable) {
        timers.add(SystemClock.uptimeMillis() + delay to work)
        engineThread.handler.postDelayed(timersDue, delay)
    }

    private fun cancel(work: Runnable) {
        timers.removeAll { it.second === work }
    }

    private fun runTimers() {
        val now = SystemClock.uptimeMillis()
        val due = timers.filter { it.first <= now }
        if (due.isEmpty()) return
        timers.removeAll { it.first <= now }
        for ((_, work) in due) work.run()
    }

    // ---------------------------------------------------------------- message boxes asked for by the game

    /**
     * On the engine's thread, which waits inside the game's frame until the box is
     * answered: the box is shown on the main thread and answered from there.
     */
    override fun onDialog(text: ByteArray, kind: Int) {
        val message = String(text, Charsets.UTF_8)
        asking.set(kind)
        if (closing) {
            if (asking.getAndSet(-1) >= 0) Native.answerDialog(session, closingAnswer(kind))
            return
        }
        main.post {
            if (isFinishing || isDestroyed) return@post
            val answer = { result: Int ->
                dialog = null
                if (asking.getAndSet(-1) >= 0) Native.answerDialog(session, result)
                hideSystemBars()
            }
            val box = AlertDialog.Builder(this).setMessage(message).setCancelable(false)
            if (kind == 1) {
                box.setNegativeButton(R.string.no) { _, _ -> answer(0) }
                box.setPositiveButton(R.string.yes) { _, _ -> answer(1) }
            } else {
                box.setPositiveButton(R.string.ok) { _, _ -> answer(1) }
            }
            dialog = box.show()
        }
    }

    /** What a message box is answered with when the screen closes under it: No, or OK. */
    private fun closingAnswer(kind: Int) = if (kind == 1) 0 else 1

    // ---------------------------------------------------------------- mining in the game

    /**
     * Opens the mining kit and lays the dictionary's page over the picture,
     * when words are looked up and the device can show the page. The setting
     * is the launcher's, so it cannot change while the game is on the screen.
     */
    private fun installMining() {
        if (!MiningKit.open(this) || !MiningKit.direct || MiningPopup.problem() != null) return
        val made = MiningPopup(this) { popupClosed() }
        frame.addView(made.view, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT,
                                                          FrameLayout.LayoutParams.MATCH_PARENT))
        // The picture moved under the popup: its marks no longer lie on the words.
        picture.addOnLayoutChangeListener { _, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom ->
            if (left != oldLeft || top != oldTop || right != oldRight || bottom != oldBottom) closePopup()
        }
        popup = made
    }

    /**
     * On the engine's thread: asks the engine what a tap at a place of the
     * game's picture is. True when it is not the game's: it hit a word, which
     * the popup now shows, or the text box beside the words, where nothing
     * happens.
     */
    private fun lookUp(x: Int, y: Int): Boolean {
        if (popup == null) return false
        if (reading) return true
        val what = IntArray(1)
        val tap = Native.textTap(session, x, y, what)
        if (what[0] != 1 || tap == null) return what[0] != 0
        setCtrl(false)
        // From here on the game stands still, before another frame runs.
        reading = true
        Native.setReadingHold(session, true)
        val json = String(tap, Charsets.UTF_8)
        main.post {
            val shown = popup
            if (shown == null || isFinishing) {
                popupClosed()
                return@post
            }
            shown.show(json, RectF(picture.left.toFloat(), picture.top.toFloat(),
                                   picture.right.toFloat(), picture.bottom.toFloat()))
        }
        return true
    }

    /** Closes the dictionary when it is open. True when it was. Main thread. */
    private fun closePopup(): Boolean {
        val open = popup?.takeIf { it.isOpen } ?: return false
        open.close()
        return true
    }

    /** The dictionary was closed, by the page or by the app: the game goes on. */
    private fun popupClosed() {
        // Keys and the controller are the game's again, not the page's.
        frame.requestFocus()
        if (session != 0L) hideSystemBars()
        onEngine {
            reading = false
            if (booted && !stopped) Native.setReadingHold(session, false)
        }
    }

    // ---------------------------------------------------------------- what the engine's thread does with input

    /** A tap is a press now and a release 50 ms later, so the game sees both. Engine's thread. */
    private fun click(button: Int, x: Int, y: Int) {
        Native.mouseMove(session, x, y)
        pressAndRelease(button)
    }

    private fun pressAndRelease(button: Int) {
        Native.mouseButton(session, button, true)
        later(50) { if (booted && !stopped) Native.mouseButton(session, button, false) }
    }

    /** Ctrl, the game's skip, down or up. Engine's thread. */
    private fun setCtrl(down: Boolean) {
        if (down == holdingCtrl) return
        holdingCtrl = down
        Native.key(session, VK_CONTROL, down)
    }

    // ---------------------------------------------------------------- touch

    /** One finger as the engine's thread is told of it: in dp of the screen, and in pixels of the game's picture. */
    private class Finger(val id: Int, val x: Float, val y: Float, val gameX: Int, val gameY: Int)

    /** A place of the screen in pixels of the game's picture, clamped to the picture (Renderer.swift's gamePoint). */
    private fun gamePoint(x: Float, y: Float): Pair<Int, Int> {
        val width = pictureWidth
        val height = pictureHeight
        if (picture.width <= 0 || picture.height <= 0) return 0 to 0
        val gx = ((x - picture.left) / picture.width * width).coerceIn(0f, width - 1f)
        val gy = ((y - picture.top) / picture.height * height).coerceIn(0f, height - 1f)
        return gx.toInt() to gy.toInt()
    }

    private fun finger(event: MotionEvent, index: Int): Finger {
        val density = resources.displayMetrics.density
        val (gx, gy) = gamePoint(event.getX(index), event.getY(index))
        return Finger(event.getPointerId(index), event.getX(index) / density, event.getY(index) / density, gx, gy)
    }

    private fun onTouch(event: MotionEvent): Boolean {
        if (event.getToolType(0) == MotionEvent.TOOL_TYPE_MOUSE) return onMouse(event)
        val action = event.actionMasked
        val fingers = List(event.pointerCount) { finger(event, it) }
        val changed = event.getPointerId(event.actionIndex)
        val time = event.eventTime
        engine { gestures.touch(action, changed, fingers, time) }
        return true
    }

    /**
     * The touch gestures of the iPhone app (GameViewController.swift), told apart on the
     * engine's thread from the fingers as they come down, move and are lifted:
     *
     * - a tap: one finger, lifted within half a second, not moved: the left click, or the
     *   dictionary when it hit a word;
     * - a tap with two fingers: the right click, where they are;
     * - one finger held half a second: the right click, once;
     * - two fingers held half a second: Ctrl until one of them is lifted;
     * - one finger moved: the wheel, a notch for every 40 dp up or down;
     * - a finger that comes down alone on one of the game's sliders: the mouse, pressed on
     *   the slider's knob and moved with the finger along the slider until it is lifted.
     *   Nothing else happens while it is down.
     */
    private inner class Gestures {
        /** The fingers on the screen, where they are now, and where each came down. */
        private val down = LinkedHashMap<Int, Finger>()
        private val start = HashMap<Int, Finger>()
        /** The most fingers that were down at once in this touch. */
        private var most = 0
        /** A finger went farther than [SLOP_DP] from where it came down: no tap and no hold. */
        private var moved = false
        /** This touch is none of the game's any longer (it came down on the popup, or after a slider). */
        private var ignoring = true
        private var held = false
        private var twoFingers = 0L
        private var twoHeld = false
        private var skipping = false
        private var panning = -1
        private var panY = 0f
        private var wheel = 0f
        /** The finger on a slider, -1 when there is none, and where the mouse was pressed for it. */
        private var knob = -1
        private var knobX = 0
        private var knobY = 0
        private var knobVertical = false
        private val knobAnswer = IntArray(3)

        private val hold = Runnable { holdReached() }
        private val twoHold = Runnable { twoHoldReached() }

        fun touch(action: Int, changed: Int, fingers: List<Finger>, time: Long) {
            for (finger in fingers) down[finger.id] = finger
            when (action) {
                MotionEvent.ACTION_DOWN -> began(fingers.firstOrNull { it.id == changed } ?: return)
                MotionEvent.ACTION_POINTER_DOWN -> another(changed, time)
                MotionEvent.ACTION_MOVE -> moving()
                MotionEvent.ACTION_POINTER_UP -> lifted(changed)
                MotionEvent.ACTION_UP -> ended(changed, time)
                MotionEvent.ACTION_CANCEL -> cancelled()
            }
        }

        /** The app leaves the screen: whatever was begun is forgotten. */
        fun reset() {
            if (knob >= 0) Native.mouseButton(session, LEFT, false)
            if (skipping) setCtrl(false)
            clear()
        }

        private fun clear() {
            cancel(hold)
            cancel(twoHold)
            down.clear()
            start.clear()
            most = 0
            moved = false
            ignoring = true
            held = false
            twoHeld = false
            skipping = false
            panning = -1
            wheel = 0f
            knob = -1
        }

        private fun began(finger: Finger) {
            clear()
            down[finger.id] = finger
            start[finger.id] = finger
            most = 1
            // While the popup is open, nothing of the touch is the game's.
            ignoring = reading
            if (ignoring) return
            if (mouseButton < 0 && !holdingCtrl && Native.touchKnob(session, finger.gameX, finger.gameY, knobAnswer)) {
                // The mouse goes down on the knob and over to the finger, and the knob comes along.
                knob = finger.id
                knobX = knobAnswer[0]
                knobY = knobAnswer[1]
                knobVertical = knobAnswer[2] != 0
                Native.mouseMove(session, knobX, knobY)
                Native.mouseButton(session, LEFT, true)
                moveKnob(finger)
                return
            }
            later(HOLD_MS, hold)
        }

        private fun another(id: Int, time: Long) {
            down[id]?.let { start[id] = it }
            most = maxOf(most, down.size)
            if (ignoring || knob >= 0) return
            // One finger held is no longer what this is.
            cancel(hold)
            if (down.size == 2 && !moved && panning < 0) {
                twoFingers = time
                later(HOLD_MS, twoHold)
            } else {
                cancel(twoHold)
            }
        }

        private fun moving() {
            if (ignoring) return
            if (knob >= 0) {
                down[knob]?.let { moveKnob(it) }
                return
            }
            if (!moved && down.values.any { finger ->
                    val from = start[finger.id] ?: finger
                    hypot(finger.x - from.x, finger.y - from.y) > SLOP_DP
                }) {
                moved = true
                cancel(hold)
                if (!twoHeld) cancel(twoHold)
                // One finger alone, that was not held: the swipe begins.
                if (down.size == 1 && most == 1 && !held) {
                    panning = down.keys.first()
                    panY = start[panning]?.y ?: 0f
                    wheel = 0f
                }
            }
            val finger = down[panning] ?: return
            if (reading) return
            // Pulling down (the content follows the finger) = wheel up = the backlog.
            wheel += finger.y - panY
            panY = finger.y
            while (abs(wheel) >= NOTCH_DP) {
                Native.mouseWheel(session, if (wheel > 0) 120 else -120)
                wheel -= if (wheel > 0) NOTCH_DP else -NOTCH_DP
            }
        }

        private fun lifted(id: Int) {
            if (!ignoring && knob == id) {
                // The knob stays where the finger left it; the other fingers do nothing.
                releaseKnob(id)
                ignoring = true
            }
            down.remove(id)
            if (ignoring) return
            cancel(twoHold)
            if (skipping) {
                skipping = false
                setCtrl(false)
            }
            if (panning == id) panning = -1
        }

        private fun ended(id: Int, time: Long) {
            val last = down[id]
            if (ignoring || last == null) {
                clear()
                return
            }
            if (knob == id) {
                releaseKnob(id)
                clear()
                return
            }
            if (skipping) setCtrl(false)
            val tap = !moved && !held && most == 1
            val twoTap = !moved && !held && !twoHeld && most == 2 && time - twoFingers < HOLD_MS
            val places = start.values.toList()
            clear()
            if (reading) return
            if (tap) {
                if (!lookUp(last.gameX, last.gameY)) click(LEFT, last.gameX, last.gameY)
            } else if (twoTap) {
                // Where the two fingers were.
                click(RIGHT, places.sumOf { it.gameX } / places.size, places.sumOf { it.gameY } / places.size)
            }
        }

        private fun cancelled() {
            if (!ignoring && knob >= 0) releaseKnob(knob)
            if (skipping) setCtrl(false)
            clear()
        }

        /** One finger held: the right click, as two fingers tapping. Not when a second finger has come down. */
        private fun holdReached() {
            if (ignoring || reading || knob >= 0 || moved || down.size != 1 || most != 1 || holdingCtrl) return
            held = true
            val finger = down.values.first()
            click(RIGHT, finger.gameX, finger.gameY)
        }

        /** Two fingers held: Ctrl, which is the game's skip, until one of them is lifted. */
        private fun twoHoldReached() {
            if (ignoring || knob >= 0 || moved || down.size < 2) return
            twoHeld = true
            if (reading) return
            skipping = true
            setCtrl(true)
        }

        /** The mouse follows the finger along the slider's bar, and stays on the bar. */
        private fun moveKnob(finger: Finger) {
            if (knobVertical) Native.mouseMove(session, knobX, finger.gameY)
            else Native.mouseMove(session, finger.gameX, knobY)
        }

        private fun releaseKnob(id: Int) {
            down[id]?.let { moveKnob(it) }
            Native.mouseButton(session, LEFT, false)
            knob = -1
        }
    }

    // ---------------------------------------------------------------- mouse and trackpad: real presses

    /** Owned by the engine's thread: the mouse button the game was told is down, -1 for none. */
    private var mouseButton = -1
    /** Main thread: the button of the press under way, -1 for none. */
    private var pressed = -1

    private fun onMouse(event: MotionEvent): Boolean {
        val (x, y) = gamePoint(event.x, event.y)
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                val button = if (event.buttonState and MotionEvent.BUTTON_SECONDARY != 0) RIGHT
                             else if (event.buttonState and MotionEvent.BUTTON_TERTIARY != 0) MIDDLE
                             else LEFT
                pressed = button
                engine {
                    if (mouseButton >= 0 || reading) return@engine
                    // A click on a word of the text is the popup's, and the game hears nothing of it,
                    // not the release either.
                    if (button == LEFT && lookUp(x, y)) return@engine
                    Native.mouseMove(session, x, y)
                    Native.mouseButton(session, button, true)
                    mouseButton = button
                }
            }
            MotionEvent.ACTION_MOVE -> engine { if (mouseButton >= 0) Native.mouseMove(session, x, y) }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (pressed >= 0) {
                    pressed = -1
                    engine {
                        val button = mouseButton
                        if (button >= 0) {
                            mouseButton = -1
                            Native.mouseMove(session, x, y)
                            Native.mouseButton(session, button, false)
                        }
                    }
                }
            }
        }
        return true
    }

    private fun onHover(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_HOVER_MOVE) {
            val (x, y) = gamePoint(event.x, event.y)
            engine { if (!reading) Native.mouseMove(session, x, y) }
        }
        return true
    }

    private var hatY = 0f
    private var trigger = false

    /** The mouse wheel, and a game controller's d-pad and right trigger where they come as axes. */
    private fun onGenericMotion(event: MotionEvent): Boolean {
        if (event.isFromSource(InputDevice.SOURCE_CLASS_POINTER)) {
            if (event.actionMasked != MotionEvent.ACTION_SCROLL) return false
            val delta = (event.getAxisValue(MotionEvent.AXIS_VSCROLL) * 120).roundToInt()
            if (delta != 0) engine { if (!reading) Native.mouseWheel(session, delta) }
            return true
        }
        if (event.isFromSource(InputDevice.SOURCE_JOYSTICK) && event.actionMasked == MotionEvent.ACTION_MOVE) {
            val y = event.getAxisValue(MotionEvent.AXIS_HAT_Y)
            if (y != hatY) {
                hatY = y
                if (y < -0.5f) engine { if (!reading) Native.mouseWheel(session, 120) }
                if (y > 0.5f) engine { if (!reading) Native.mouseWheel(session, -120) }
            }
            val pulled = maxOf(event.getAxisValue(MotionEvent.AXIS_RTRIGGER), event.getAxisValue(MotionEvent.AXIS_GAS)) > 0.5f
            if (pulled != trigger) {
                trigger = pulled
                engine { setCtrl(pulled && !reading) }
            }
            return true
        }
        return false
    }

    // ---------------------------------------------------------------- keys, game controllers, back

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (session == 0L) return super.dispatchKeyEvent(event)
        val down = when (event.action) {
            KeyEvent.ACTION_DOWN -> true
            KeyEvent.ACTION_UP -> false
            else -> return super.dispatchKeyEvent(event)
        }
        if (popup?.isOpen == true) {
            // Escape and a controller's B close the dictionary, as they close the game's own
            // menus. No other key is the game's while it is open: the page may have them.
            return when (event.keyCode) {
                KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_BUTTON_B -> {
                    if (down && event.repeatCount == 0) closePopup()
                    true
                }
                else -> {
                    // A key that went down before the dictionary opened is let go for the game
                    // too, or the game would hold it (Ctrl: skipping) after the dictionary closed.
                    if (!down) release(event.keyCode)
                    super.dispatchKeyEvent(event)
                }
            }
        }
        val pad = event.isFromSource(InputDevice.SOURCE_GAMEPAD) || event.isFromSource(InputDevice.SOURCE_JOYSTICK)
        when (event.keyCode) {
            KeyEvent.KEYCODE_BUTTON_A -> button(LEFT, down, event)
            KeyEvent.KEYCODE_BUTTON_B -> button(RIGHT, down, event)
            KeyEvent.KEYCODE_BUTTON_R2 -> if (event.repeatCount == 0) engine { setCtrl(down && !reading) }
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN -> {
                if (!pad) return key(event, down)
                val delta = if (event.keyCode == KeyEvent.KEYCODE_DPAD_UP) 120 else -120
                if (down) engine { if (!reading) Native.mouseWheel(session, delta) }
            }
            else -> return key(event, down)
        }
        return true
    }

    /** A key or a controller's button was let go while the dictionary had the keys. */
    private fun release(code: Int) {
        when (code) {
            KeyEvent.KEYCODE_BUTTON_A -> engine { Native.mouseButton(session, LEFT, false) }
            KeyEvent.KEYCODE_BUTTON_R2 -> engine { setCtrl(false) }
            else -> virtualKey(code)?.let { vk ->
                engine { Native.key(session, vk, false) }
            }
        }
    }

    private fun button(button: Int, down: Boolean, event: KeyEvent) {
        if (event.repeatCount == 0) engine { Native.mouseButton(session, button, down) }
    }

    private fun key(event: KeyEvent, down: Boolean): Boolean {
        val vk = virtualKey(event.keyCode) ?: return super.dispatchKeyEvent(event)
        if (event.repeatCount == 0) engine { Native.key(session, vk, down) }
        return true
    }

    /**
     * Back: what closes the game's own menus closes the dictionary first; otherwise it
     * is the right button, which a player without a mouse has nowhere else.
     */
    private fun back() {
        if (closePopup()) return
        engine { if (!reading) pressAndRelease(RIGHT) }
    }

    /** Below Android 13 the back button comes here; from 13 on through the callback set in onCreate. */
    @Deprecated("Deprecated in Java")
    @SuppressLint("GestureBackNavigation")
    override fun onBackPressed() {
        if (session != 0L) back() else finish()
    }

    // ---------------------------------------------------------------- the pieces

    /** The game's view: as large as fits at the picture's shape, 4:3. */
    private inner class PictureView(context: Context) : SurfaceView(context) {
        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val width = MeasureSpec.getSize(widthMeasureSpec)
            val height = MeasureSpec.getSize(heightMeasureSpec)
            val gameWidth = pictureWidth.toFloat()
            val gameHeight = pictureHeight.toFloat()
            val scale = min(width / gameWidth, height / gameHeight)
            setMeasuredDimension((gameWidth * scale).roundToInt(), (gameHeight * scale).roundToInt())
        }
    }

    /** The engine's thread: a message loop with a deep stack, as the game's scripts may want. */
    private class EngineThread : Thread(null, null, "engine", 16L shl 20) {
        lateinit var handler: Handler
            private set
        private val ready = CountDownLatch(1)

        override fun run() {
            // The thread that makes every picture: the system should run it like one.
            Process.setThreadPriority(Process.THREAD_PRIORITY_DISPLAY)
            Looper.prepare()
            handler = Handler(Looper.myLooper()!!)
            ready.countDown()
            Looper.loop()
        }

        fun startAndWait() {
            start()
            ready.await()
        }
    }

    /**
     * For checks (tools/sweep, docs/DEVELOPING.md): the folder of a driver script that is run
     * in the game, named by the one who starts the screen. Only a build for testing takes it:
     * a published build runs nothing but its own scripts.
     */
    private fun probeFolder(): String? {
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) return null
        return intent.getStringExtra(PROBE)?.takeIf { it.isNotEmpty() }
    }

    companion object {
        const val GAME_FOLDER = "gameFolder"
        const val ERROR = "error"
        const val PROBE = "probe"
        private const val GAME_WIDTH = 800
        private const val GAME_HEIGHT = 600
        /** How long a finger rests before it is held (UILongPressGestureRecognizer's minimumPressDuration). */
        private const val HOLD_MS = 500L
        /** How far a finger may move and still tap or hold, as on the iPhone (10 points). */
        private const val SLOP_DP = 10f
        /** A wheel notch for every 40 dp a finger is pulled, as on the iPhone (40 points). */
        private const val NOTCH_DP = 40f
        private const val MIN_STEP_NANOS = 10_000_000L
        /** A frame under a modal window of the game's: 60 a second. */
        private const val MODAL_STEP_MS = 16L
        private const val TAG = "FateStayNight"
        private const val LEFT = 0
        private const val RIGHT = 1
        private const val MIDDLE = 2
        private const val VK_CONTROL = 0x11

        /** Windows virtual-key codes of the keys a player may press. */
        private fun virtualKey(code: Int): Int? = when (code) {
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_DPAD_CENTER -> 0x0D
            KeyEvent.KEYCODE_SPACE -> 0x20
            KeyEvent.KEYCODE_ESCAPE -> 0x1B
            KeyEvent.KEYCODE_TAB -> 0x09
            KeyEvent.KEYCODE_DEL -> 0x08
            KeyEvent.KEYCODE_DPAD_LEFT -> 0x25
            KeyEvent.KEYCODE_DPAD_UP -> 0x26
            KeyEvent.KEYCODE_DPAD_RIGHT -> 0x27
            KeyEvent.KEYCODE_DPAD_DOWN -> 0x28
            KeyEvent.KEYCODE_PAGE_UP -> 0x21
            KeyEvent.KEYCODE_PAGE_DOWN -> 0x22
            KeyEvent.KEYCODE_MOVE_HOME -> 0x24
            KeyEvent.KEYCODE_MOVE_END -> 0x23
            KeyEvent.KEYCODE_CTRL_LEFT, KeyEvent.KEYCODE_CTRL_RIGHT -> 0x11
            KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_SHIFT_RIGHT -> 0x10
            KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_ALT_RIGHT -> 0x12
            in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z -> 0x41 + (code - KeyEvent.KEYCODE_A)
            in KeyEvent.KEYCODE_0..KeyEvent.KEYCODE_9 -> 0x30 + (code - KeyEvent.KEYCODE_0)
            in KeyEvent.KEYCODE_F1..KeyEvent.KEYCODE_F12 -> 0x70 + (code - KeyEvent.KEYCODE_F1)
            else -> null
        }
    }
}
