package com.robotoss.safe_keyboard_flutter

/**
 * Receives keyboard events. Implemented in Dart through JNIgen.
 *
 * Text is delivered one Unicode code point at a time, so no `String` with user input is ever
 * allocated on the Java heap by the plugin.
 */
interface SafeKeyboardListener {
    fun onInsert(codePoint: Int)

    /** Deletes the selection or the character before the caret. */
    fun onBackspace()

    /** Deletes exactly [count] code points before the caret (IME composition updates). */
    fun onDeleteCodePoints(count: Int)

    /** Selects the whole text, which the next insertion replaces. */
    fun onSelectAll()

    fun onEnter()
}
