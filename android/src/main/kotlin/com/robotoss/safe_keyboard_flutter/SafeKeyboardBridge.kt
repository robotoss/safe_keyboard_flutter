package com.robotoss.safe_keyboard_flutter

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.concurrent.ConcurrentHashMap

/**
 * Static entry points called from Dart through JNI.
 *
 * Every Flutter engine owns one [SafeKeyboardHost], looked up by engine id.
 */
object SafeKeyboardBridge {
    private const val TAG = "SafeKeyboard"

    private val hosts = ConcurrentHashMap<Long, SafeKeyboardHost>()

    @JvmStatic
    fun show(
        engineId: Long,
        fieldId: Long,
        textLength: Int,
        isAutofillEnabled: Boolean,
        listener: SafeKeyboardListener,
    ) = withHost(engineId) { it.show(fieldId, textLength, isAutofillEnabled, listener) }

    /** Moves the input view over the Flutter field, next to which Android shows suggestions. */
    @JvmStatic
    fun updateFrame(
        engineId: Long,
        fieldId: Long,
        left: Int,
        top: Int,
        width: Int,
        height: Int,
    ) = withHost(engineId) { it.updateFrame(fieldId, left, top, width, height) }

    @JvmStatic
    fun updateTextLength(engineId: Long, fieldId: Long, textLength: Int) =
        withHost(engineId) { it.updateTextLength(fieldId, textLength) }

    @JvmStatic
    fun hide(engineId: Long, fieldId: Long) = withHost(engineId) { it.hide(fieldId) }

    /** Drops the state left by a previous Dart isolate, for example after a hot restart. */
    @JvmStatic
    fun reset(engineId: Long) = withHost(engineId) { it.reset() }

    internal fun attachActivity(engineId: Long, activity: Activity) {
        hosts[engineId] = SafeKeyboardHost(activity)
    }

    internal fun detachActivity(engineId: Long) {
        hosts.remove(engineId)?.reset()
    }

    private fun withHost(engineId: Long, action: (SafeKeyboardHost) -> Unit) {
        val run = Runnable {
            val host = hosts[engineId]
            if (host != null) action(host) else Log.w(TAG, "No activity is attached")
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            run.run()
        } else {
            Handler(Looper.getMainLooper()).post(run)
        }
    }
}
