package com.robotoss.safe_keyboard_flutter

import android.annotation.SuppressLint
import android.annotation.TargetApi
import android.content.Context
import android.os.Build
import android.text.InputType
import android.view.KeyCharacterMap
import android.view.KeyEvent
import android.view.View
import android.view.ViewStructure
import android.view.autofill.AutofillManager
import android.view.autofill.AutofillValue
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

    /** Number of Unicode code points before the caret. */
    var textLength = 0

    /** Position where the text that the IME is still composing starts. */
    private var composingStart = NOT_COMPOSING

    /** Code points of the text the IME is still composing. */
    val composingLength
        get() = if (composingStart == NOT_COMPOSING) 0 else maxOf(0, textLength - composingStart)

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
        finishComposition()
        outAttrs.inputType = INPUT_TYPE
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
        val isComposing = composingLength > 0
        inputMethodManager.updateSelection(
            this,
            length,
            length,
            if (isComposing) composingStart else -1,
            if (isComposing) length else -1,
        )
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
        hideSuggestions()
        discardComposition()
        insert(text)
    }

    fun compose(text: CharSequence) {
        hideSuggestions()
        discardComposition()
        composingStart = textLength
        insert(text)
    }

    fun finishComposition() {
        composingStart = NOT_COMPOSING
    }

    fun backspace(count: Int) {
        hideSuggestions()
        // The real length may briefly lag behind, so one deletion is always let through.
        repeat(count.coerceAtMost(maxOf(textLength, 1))) {
            textLength = maxOf(0, textLength - 1)
            listener?.onBackspace()
        }
        if (composingLength == 0) finishComposition()
    }

    fun enter() {
        listener?.onEnter()
    }

    private fun discardComposition() {
        val count = composingLength
        finishComposition()
        if (count == 0) return
        textLength -= count
        listener?.onDeleteCodePoints(count)
    }
    //endregion

    //region Autofill
    private val autofillManager
        @TargetApi(Build.VERSION_CODES.O)
        get() = context.getSystemService(AutofillManager::class.java)

    /** The system cannot do it itself, as it does not know that the text has changed. */
    private fun hideSuggestions() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            importantForAutofill == IMPORTANT_FOR_AUTOFILL_YES
        ) {
            autofillManager?.cancel()
        }
    }

    /** Lets password managers fill the field in. Off by default, as they get to know about it. */
    fun setAutofillEnabled(isEnabled: Boolean, isNewField: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = autofillManager
        val isReused = isNewField && isFocused
        if (isReused) manager?.notifyViewExited(this)
        importantForAutofill =
            if (isEnabled) IMPORTANT_FOR_AUTOFILL_YES else IMPORTANT_FOR_AUTOFILL_NO
        if (isEnabled) setAutofillHints(AUTOFILL_HINT_PASSWORD) else setAutofillHints()
        if (isReused && isEnabled) manager?.notifyViewEntered(this)
    }

    @TargetApi(Build.VERSION_CODES.O)
    override fun getAutofillType() = AUTOFILL_TYPE_TEXT

    // The value stays unknown to the system, so it does not offer to save the password.
    @TargetApi(Build.VERSION_CODES.O)
    override fun getAutofillValue(): AutofillValue? = null

    @TargetApi(Build.VERSION_CODES.O)
    override fun onProvideAutofillStructure(structure: ViewStructure, flags: Int) {
        super.onProvideAutofillStructure(structure, flags)
        structure.setInputType(INPUT_TYPE)
    }

    @TargetApi(Build.VERSION_CODES.O)
    override fun autofill(value: AutofillValue) {
        if (!value.isText || value.textValue.isEmpty()) return
        finishComposition()
        textLength = 0
        listener?.onSelectAll()
        insert(value.textValue)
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
        hideSuggestions()
        finishComposition()
        textLength++
        listener?.onInsert(if (combined != 0) combined else unicode)
        return true
    }
    //endregion

    private companion object {
        const val NOT_COMPOSING = Int.MAX_VALUE
        const val INPUT_TYPE = InputType.TYPE_CLASS_TEXT or
            InputType.TYPE_TEXT_VARIATION_PASSWORD or
            InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
    }
}
