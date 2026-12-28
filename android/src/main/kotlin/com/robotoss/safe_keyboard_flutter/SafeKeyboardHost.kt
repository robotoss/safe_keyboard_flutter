package com.robotoss.safe_keyboard_flutter

import android.app.Activity
import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.InputMethodManager

/** Connects the focused Flutter field with the soft keyboard of a single [activity]. */
internal class SafeKeyboardHost(private val activity: Activity) {
    private var view: SafeInputView? = null
    private var activeFieldId: Long? = null
    private var previousFocus: View? = null

    private val inputMethodManager =
        activity.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager

    fun show(fieldId: Long, textLength: Int, listener: SafeKeyboardListener) {
        val inputView = view ?: attachView()
        val fieldChanged = activeFieldId != fieldId

        activeFieldId = fieldId
        inputView.listener = listener
        inputView.textLength = textLength

        if (!inputView.isFocused) {
            previousFocus = activity.currentFocus
            inputView.requestFocus()
        } else if (fieldChanged) {
            inputMethodManager.restartInput(inputView)
        }
        inputView.showKeyboard()
    }

    fun updateTextLength(fieldId: Long, textLength: Int) {
        if (activeFieldId == fieldId) view?.syncTextLength(textLength)
    }

    /** Hides the keyboard only if [fieldId] still owns it. */
    fun hide(fieldId: Long) {
        if (activeFieldId == fieldId) reset()
    }

    fun reset() {
        val inputView = view ?: return
        view = null
        activeFieldId = null
        inputView.listener = null

        // When the view has already lost focus the keyboard belongs to someone else.
        if (inputView.isFocused) {
            inputMethodManager.hideSoftInputFromWindow(inputView.windowToken, 0)
            previousFocus?.takeIf { it.isAttachedToWindow }?.requestFocus()
        }
        previousFocus = null
        (inputView.parent as? ViewGroup)?.removeView(inputView)
    }

    private fun attachView(): SafeInputView =
        SafeInputView(activity, inputMethodManager).also {
            view = it
            // A zero-sized view cannot take focus.
            activity.addContentView(it, ViewGroup.LayoutParams(1, 1))
        }
}
