package app.database.vault

import android.app.Activity
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Tells when Android's start screen no longer covers the app. It stays a little longer than it takes
 * the app to draw, and would hide the beginning of the opening animation.
 */
class StartScreen(private val activity: Activity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "app.database.vault/start_screen"

        /** Before Android 12 there is only a guess, from when the window gets the focus. */
        private const val USUAL_DELAY = 250L
    }

    private val main = Handler(Looper.getMainLooper())
    private var isGone = false
    private var waiting: MethodChannel.Result? = null

    fun watch() {
        if (Build.VERSION.SDK_INT >= 31) {
            activity.splashScreen.setOnExitAnimationListener { view ->
                // At once instead of fading, as the app begins with the same picture.
                view.remove()
                gone()
            }
        }
    }

    fun onFocus() {
        if (Build.VERSION.SDK_INT < 31 && !isGone) main.postDelayed(::gone, USUAL_DELAY)
    }

    private fun gone() {
        isGone = true
        waiting?.success(null)
        waiting = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when {
            call.method != "waitUntilGone" -> result.notImplemented()
            isGone -> result.success(null)
            else -> waiting = result
        }
    }
}
