package com.robotoss.safe_keyboard_flutter

import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import android.text.InputType
import android.view.KeyCharacterMap
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager

/**
 * An invisible text editor without a text buffer.
 *
 * It forwards input to [listener] and only remembers how many characters precede the caret.
 */
@SuppressLint("ViewConstructor")
internal class SafeInputView(
    context: Context,
    private val inputMethodManager: InputMethodManager,
) : View(context) {
    var listener: SafeKeyboardListener? = null

    /** Number of user-perceived characters before the caret. */
    var textLength = 0

    /** Code points of the text the IME is still composing. */
    var composingLength = 0
        private set

    private var showWhenWindowFocused = false
    private var pendingAccent = 0

    init {
        // Makes the view focusable without the touch mode as well.
        isFocusableInTouchMode = true
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            importantForAutofill = IMPORTANT_FOR_AUTOFILL_NO
            defaultFocusHighlightEnabled = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            importantForContentCapture = IMPORTANT_FOR_CONTENT_CAPTURE_NO
        }
    }

    override fun onCheckIsTextEditor() = true

    override fun onCreateInputConnection(outAttrs: EditorInfo): InputConnection {
        composingLength = 0
        outAttrs.inputType = InputType.TYPE_CLASS_TEXT or
            InputType.TYPE_TEXT_VARIATION_PASSWORD or
            InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        outAttrs.imeOptions = EditorInfo.IME_ACTION_DONE or
            EditorInfo.IME_FLAG_NO_EXTRACT_UI or
            EditorInfo.IME_FLAG_NO_FULLSCREEN
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            outAttrs.imeOptions =
                outAttrs.imeOptions or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        }
        outAttrs.initialSelStart = textLength
        outAttrs.initialSelEnd = textLength
        return SafeInputConnection(this)
    }

    fun showKeyboard() {
        showWhenWindowFocused = !hasWindowFocus()
        if (!showWhenWindowFocused) inputMethodManager.showSoftInput(this, 0)
    }

    override fun onWindowFocusChanged(hasWindowFocus: Boolean) {
        super.onWindowFocusChanged(hasWindowFocus)
        if (hasWindowFocus && showWhenWindowFocused && isFocused) {
            // The IME accepts requests only after the window focus change is delivered.
            post { if (isFocused) showKeyboard() }
        }
    }

    /** Applies the length reported by Flutter, which owns the real text. */
    fun syncTextLength(length: Int) {
        textLength = length
        val composingStart = if (composingLength > 0) maxOf(0, length - composingLength) else -1
        val composingEnd = if (composingLength > 0) length else -1
        inputMethodManager.updateSelection(this, length, length, composingStart, composingEnd)
    }

    //region Input
    fun insert(text: CharSequence) {
        var index = 0
        while (index < text.length) {
            val codePoint = Character.codePointAt(text, index)
            index += Character.charCount(codePoint)
            if (codePoint == '\n'.code) {
                listener?.onEnter()
            } else {
                textLength++
                listener?.onInsert(codePoint)
            }
        }
    }

    fun commit(text: CharSequence) {
        discardComposition()
        insert(text)
    }

    fun compose(text: CharSequence) {
        discardComposition()
        insert(text)
        composingLength = Character.codePointCount(text, 0, text.length)
    }

    fun finishComposition() {
        composingLength = 0
    }

    fun backspace(count: Int) {
        // The real length may briefly lag behind, so one deletion is always let through.
        repeat(count.coerceAtMost(maxOf(textLength, 1))) {
            textLength = maxOf(0, textLength - 1)
            composingLength = maxOf(0, composingLength - 1)
            listener?.onBackspace()
        }
    }

    fun enter() {
        listener?.onEnter()
    }

    private fun discardComposition() {
        if (composingLength == 0) return
        textLength = maxOf(0, textLength - composingLength)
        listener?.onDeleteCodePoints(composingLength)
        composingLength = 0
    }
    //endregion

    //region Hardware keyboards and IMEs that send key events
    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean =
        handleKeyDown(event) || super.onKeyDown(keyCode, event)

    fun handleKeyDown(event: KeyEvent): Boolean {
        when (event.keyCode) {
            KeyEvent.KEYCODE_DEL -> backspace(1)
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> enter()
            else -> return insertFromKey(event)
        }
        return true
    }

    private fun insertFromKey(event: KeyEvent): Boolean {
        if (event.isCtrlPressed || event.isMetaPressed) return false
        val unicode = event.unicodeChar
        // Keys without a character report zero, which is a control character too.
        if (Character.isISOControl(unicode)) return false

        if (unicode and KeyCharacterMap.COMBINING_ACCENT != 0) {
            pendingAccent = unicode and KeyCharacterMap.COMBINING_ACCENT_MASK
            return true
        }
        // Zero when there is no accent or no such combination.
        val combined = KeyEvent.getDeadChar(pendingAccent, unicode)
        pendingAccent = 0
        textLength++
        listener?.onInsert(if (combined != 0) combined else unicode)
        return true
    }
    //endregion
}
