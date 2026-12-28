package com.robotoss.safe_keyboard_flutter

import android.text.Editable
import android.view.KeyEvent
import android.view.inputmethod.BaseInputConnection

/**
 * Passes IME commands to [view] without storing any text.
 *
 * The IME sees mask characters instead of the real text. It needs them to know that there is
 * something to delete.
 */
internal class SafeInputConnection(private val view: SafeInputView) :
    BaseInputConnection(view, false) {

    override fun getEditable(): Editable? = null

    override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean {
        view.commit(text ?: "")
        return true
    }

    override fun setComposingText(text: CharSequence?, newCursorPosition: Int): Boolean {
        view.compose(text ?: "")
        return true
    }

    override fun finishComposingText(): Boolean {
        view.finishComposition()
        return true
    }

    // Recomposing would insert the mask characters into the real text.
    override fun setComposingRegion(start: Int, end: Int) = false

    override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
        if (beforeLength > 0) view.backspace(beforeLength)
        return true
    }

    override fun deleteSurroundingTextInCodePoints(beforeLength: Int, afterLength: Int) =
        deleteSurroundingText(beforeLength, afterLength)

    override fun sendKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN) view.handleKeyDown(event)
        return true
    }

    override fun performEditorAction(actionCode: Int): Boolean {
        view.enter()
        return true
    }

    override fun getTextBeforeCursor(length: Int, flags: Int): CharSequence =
        MASK.repeat(length.coerceIn(0, view.textLength.coerceAtLeast(0)))

    override fun getTextAfterCursor(length: Int, flags: Int): CharSequence = ""

    override fun getSelectedText(flags: Int): CharSequence? = null

    override fun getCursorCapsMode(reqModes: Int) = 0

    private companion object {
        const val MASK = "\u2022"
    }
}
