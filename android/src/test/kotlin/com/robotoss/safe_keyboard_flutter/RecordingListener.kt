package com.robotoss.safe_keyboard_flutter

/** Applies the events to a plain string, like the Dart side does. */
internal class RecordingListener(var text: String = "") : SafeKeyboardListener {
    var enterCount = 0
    var selectAllCount = 0
    private var isAllSelected = false

    override fun onInsert(codePoint: Int) {
        if (isAllSelected) text = ""
        isAllSelected = false
        text += String(Character.toChars(codePoint))
    }

    override fun onBackspace() = onDeleteCodePoints(1)

    override fun onDeleteCodePoints(count: Int) {
        text = text.substring(0, text.offsetByCodePoints(text.length, -count))
    }

    override fun onSelectAll() {
        selectAllCount++
        isAllSelected = true
    }

    override fun onEnter() {
        enterCount++
    }
}
