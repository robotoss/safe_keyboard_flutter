package com.robotoss.safe_keyboard_flutter

import android.os.IBinder
import android.view.View
import android.view.inputmethod.InputMethodManager
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowInputMethodManager

/** Records the requests to the soft keyboard. */
@Implements(InputMethodManager::class)
internal class ShadowIme : ShadowInputMethodManager() {
    @Implementation
    override fun showSoftInput(view: View, flags: Int): Boolean {
        calls += if (flags == 0) "show" else "show with flags $flags"
        return true
    }

    @Implementation
    override fun hideSoftInputFromWindow(windowToken: IBinder?, flags: Int): Boolean {
        calls += if (flags == 0) "hide" else "hide with flags $flags"
        return true
    }

    @Implementation
    override fun restartInput(view: View) {
        calls += "restart"
    }

    @Implementation
    fun updateSelection(
        view: View,
        selStart: Int,
        selEnd: Int,
        candidatesStart: Int,
        candidatesEnd: Int,
    ) {
        calls += "selection $selStart $selEnd $candidatesStart $candidatesEnd"
    }

    companion object {
        val calls = mutableListOf<String>()
    }
}
