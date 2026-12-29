package com.robotoss.safe_keyboard_flutter

import android.view.View
import android.view.autofill.AutofillManager
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements

/** Records what the password manager is told. */
@Implements(AutofillManager::class)
internal class ShadowAutofill {
    @Implementation
    fun notifyViewEntered(view: View) {
        calls += "entered"
    }

    @Implementation
    fun notifyViewExited(view: View) {
        calls += "exited"
    }

    @Implementation
    fun cancel() {
        calls += "cancel"
    }

    companion object {
        val calls = mutableListOf<String>()
    }
}
