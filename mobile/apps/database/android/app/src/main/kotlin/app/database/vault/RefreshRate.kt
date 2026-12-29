package app.database.vault

import android.app.Activity
import android.os.Build
import android.util.Log
import android.view.Display
import android.view.Surface
import android.view.SurfaceHolder
import android.view.View
import android.view.ViewGroup
import android.view.Window
import io.flutter.embedding.android.FlutterSurfaceView
import kotlin.math.abs

/**
 * Asks the phone to show the app at 144 pictures a second, or as many as its screen can.
 *
 * It is a wish: the phone has the last word, for example when it saves its battery. Phones listen in
 * different places, so it is said to all of them: the window, the surface the app draws on, and what
 * Android 15 has for touches.
 */
class RefreshRate(private val activity: Activity) {
    companion object {
        const val WANTED = 144f

        /**
         * The slowest of [modes] that reaches [WANTED], or else the fastest. Only those with as many
         * pixels as [current], as the screen would go black for a moment otherwise.
         */
        fun choose(modes: List<Mode>, current: Mode): Mode {
            val fitting = modes.filter { it.width == current.width && it.height == current.height }
            // Screens say 143.99 or so.
            return fitting.filter { it.rate > WANTED - 1 }.minByOrNull { it.rate }
                ?: fitting.maxByOrNull { it.rate }
                ?: current
        }
    }

    data class Mode(val id: Int, val width: Int, val height: Int, val rate: Float) {
        constructor(mode: Display.Mode) :
            this(mode.modeId, mode.physicalWidth, mode.physicalHeight, mode.refreshRate)
    }

    private var rate = 0f
    private var surfaceView: FlutterSurfaceView? = null

    /** To be called whenever the app comes to the front: the settings of the screen may be new. */
    fun ask() {
        // Some phones refuse with an error. The app is fine at any rate.
        try {
            val display = display() ?: return
            val mode = choose(display.supportedModes.map(::Mode), Mode(display.mode))
            rate = mode.rate
            askWindow(mode)
            askSurface()
        } catch (e: RuntimeException) {
            Log.w("RefreshRate", "The phone keeps its own rate", e)
        }
    }

    @Suppress("DEPRECATION")
    private fun display(): Display? =
        if (Build.VERSION.SDK_INT >= 30) activity.display else activity.windowManager.defaultDisplay

    private fun askWindow(mode: Mode) {
        val window = activity.window
        val wishes = window.attributes
        if (wishes.preferredDisplayModeId != mode.id ||
            abs(wishes.preferredRefreshRate - mode.rate) > .01f
        ) {
            wishes.preferredDisplayModeId = mode.id
            wishes.preferredRefreshRate = mode.rate
            window.attributes = wishes
        }
        if (Build.VERSION.SDK_INT >= 35) askForTouches(window)
    }

    @androidx.annotation.RequiresApi(35)
    private fun askForTouches(window: Window) {
        window.setFrameRateBoostOnTouchEnabled(true)
        // Smooth before thrifty
        window.setFrameRatePowerSavingsBalanced(false)
    }

    private fun askSurface() {
        if (Build.VERSION.SDK_INT < 30) return
        val view = surfaceView?.takeIf { it.isAttachedToWindow }
            ?: find(activity.window.decorView) ?: return
        if (view !== surfaceView) {
            surfaceView?.holder?.removeCallback(onSurface)
            surfaceView = view
            // Each new surface has to be told again.
            view.holder.addCallback(onSurface)
        }
        tell(view.holder.surface)
    }

    private fun tell(surface: Surface?) {
        if (Build.VERSION.SDK_INT < 30 || surface?.isValid != true || rate <= 0) return
        try {
            surface.setFrameRate(rate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
        } catch (e: RuntimeException) {
            Log.w("RefreshRate", "The surface keeps its own rate", e)
        }
    }

    private val onSurface = object : SurfaceHolder.Callback {
        override fun surfaceCreated(holder: SurfaceHolder) = tell(holder.surface)

        override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

        override fun surfaceDestroyed(holder: SurfaceHolder) = Unit
    }

    private fun find(view: View): FlutterSurfaceView? = when (view) {
        is FlutterSurfaceView -> view
        is ViewGroup -> (0 until view.childCount).firstNotNullOfOrNull { find(view.getChildAt(it)) }
        else -> null
    }
}
