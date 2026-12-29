package com.robotoss.safe_keyboard_flutter

import android.app.Activity
import android.content.Context
import android.text.InputType
import android.view.KeyCharacterMap
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(shadows = [ShadowIme::class])
internal class SafeInputConnectionTest {
    private val listener = RecordingListener()
    private val editorInfo = EditorInfo()
    private lateinit var view: SafeInputView
    private lateinit var connection: InputConnection

    @Before
    fun setUp() {
        ShadowIme.calls.clear()
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val inputMethodManager =
            activity.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        view = SafeInputView(activity, inputMethodManager)
        view.listener = listener
        assertEquals(0, view.textLength)
        view.textLength = 3
        connection = view.onCreateInputConnection(editorInfo)
        view.textLength = 0
    }

    private fun press(keyCode: Int, metaState: Int = 0) =
        KeyEvent(0, 0, KeyEvent.ACTION_DOWN, keyCode, 0, metaState)

    @Test
    fun `asks the IME for a private password input`() {
        assertTrue(view.onCheckIsTextEditor())
        assertEquals(
            InputType.TYPE_CLASS_TEXT or
                InputType.TYPE_TEXT_VARIATION_PASSWORD or
                InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS,
            editorInfo.inputType,
        )
        assertEquals(
            EditorInfo.IME_ACTION_DONE or
                EditorInfo.IME_FLAG_NO_EXTRACT_UI or
                EditorInfo.IME_FLAG_NO_FULLSCREEN or
                EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING,
            editorInfo.imeOptions,
        )
        assertEquals(3, editorInfo.initialSelStart)
        assertEquals(3, editorInfo.initialSelEnd)
    }

    @Test
    fun `stays invisible for the system services`() {
        assertTrue(view.isFocusable)
        assertTrue(view.isFocusableInTouchMode)
        assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO, view.importantForAccessibility)
        assertEquals(View.IMPORTANT_FOR_AUTOFILL_NO, view.importantForAutofill)
        assertEquals(View.IMPORTANT_FOR_CONTENT_CAPTURE_NO, view.importantForContentCapture)
        assertFalse(view.defaultFocusHighlightEnabled)
    }

    @Test
    fun `tells the IME the new caret position`() {
        view.syncTextLength(4)
        assertEquals(4, view.textLength)
        connection.setComposingText("a", 1)
        view.syncTextLength(5)
        connection.setComposingText("abc", 1)
        view.syncTextLength(2)
        assertEquals(
            listOf("selection 4 4 -1 -1", "selection 5 5 4 5", "selection 2 2 -1 -1"),
            ShadowIme.calls,
        )
    }

    @Test
    fun `commits every character of the text`() {
        assertTrue(connection.commitText("Пa😀", 1))
        assertEquals("Пa😀", listener.text)
        assertEquals(3, view.textLength)
    }

    @Test
    fun `accepts a null text`() {
        assertTrue(connection.commitText(null, 1))
        assertTrue(connection.setComposingText(null, 1))
        assertEquals("", listener.text)
    }

    @Test
    fun `treats a line break as Enter`() {
        connection.commitText("a\nb", 1)
        assertEquals("ab", listener.text)
        assertEquals(1, listener.enterCount)
    }

    @Test
    fun `replaces the composing text`() {
        connection.commitText("x", 1)
        connection.setComposingText("a", 1)
        connection.setComposingText("a😀", 1)
        connection.setComposingText("ab", 1)
        assertEquals("xab", listener.text)
        assertEquals(3, view.textLength)

        connection.commitText("AB", 1)
        assertEquals("xAB", listener.text)
        assertEquals(3, view.textLength)

        connection.commitText("c", 1)
        assertEquals("xABc", listener.text)
    }

    @Test
    fun `keeps the composing text when it is finished`() {
        connection.setComposingText("ab", 1)
        assertTrue(connection.finishComposingText())
        connection.setComposingText("c", 1)
        assertEquals("abc", listener.text)
    }

    @Test
    fun `does not replace a deleted part of the composing text`() {
        connection.commitText("x", 1)
        connection.setComposingText("ab", 1)
        connection.deleteSurroundingText(1, 0)
        connection.setComposingText("c", 1)
        assertEquals("xc", listener.text)
    }

    @Test
    fun `forgets a composition that was deleted completely`() {
        connection.commitText("x", 1)
        connection.setComposingText("a", 1)
        connection.deleteSurroundingText(1, 0)
        connection.setComposingText("c", 1)
        assertEquals("xc", listener.text)
    }

    @Test
    fun `cancels a composition`() {
        connection.setComposingText("ab", 1)
        connection.commitText("", 1)
        assertEquals("", listener.text)
        assertEquals(0, view.textLength)
    }

    @Test
    fun `starts a new connection without a composition`() {
        connection.setComposingText("ab", 1)
        view.onCreateInputConnection(EditorInfo()).commitText("c", 1)
        assertEquals("abc", listener.text)
    }

    @Test
    fun `refuses to recompose the masked text`() {
        assertFalse(connection.setComposingRegion(0, 1))
    }

    @Test
    fun `deletes the requested number of characters`() {
        connection.commitText("abcd", 1)
        assertTrue(connection.deleteSurroundingText(2, 0))
        assertEquals("ab", listener.text)
        assertEquals(2, view.textLength)

        assertTrue(connection.deleteSurroundingTextInCodePoints(1, 0))
        assertEquals("a", listener.text)
    }

    @Test
    fun `ignores a deletion after the caret`() {
        connection.commitText("ab", 1)
        connection.deleteSurroundingText(0, 1)
        assertEquals("ab", listener.text)
    }

    @Test
    fun `lets one deletion through when the length lags behind`() {
        listener.text = "abc"
        view.textLength = 0
        connection.deleteSurroundingText(2, 0)
        assertEquals("ab", listener.text)
        assertEquals(0, view.textLength)
    }

    @Test
    fun `shows the IME only a mask`() {
        connection.commitText("abc", 1)
        assertEquals("•••", connection.getTextBeforeCursor(10, 0).toString())
        assertEquals("•", connection.getTextBeforeCursor(1, 0).toString())
        assertEquals("", connection.getTextBeforeCursor(-1, 0).toString())
        assertEquals("", connection.getTextAfterCursor(10, 0).toString())
        assertNull(connection.getSelectedText(0))
        assertNull(connection.getExtractedText(null, 0))
        assertEquals(0, connection.getCursorCapsMode(InputType.TYPE_TEXT_FLAG_CAP_SENTENCES))
        assertNull((connection as SafeInputConnection).editable)
    }

    @Test
    fun `submits on the editor action`() {
        assertTrue(connection.performEditorAction(EditorInfo.IME_ACTION_DONE))
        assertEquals(1, listener.enterCount)
    }

    @Test
    fun `handles key events of the IME once`() {
        assertTrue(connection.sendKeyEvent(press(KeyEvent.KEYCODE_A)))
        connection.sendKeyEvent(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_A))
        connection.sendKeyEvent(press(KeyEvent.KEYCODE_B, KeyEvent.META_SHIFT_ON))
        assertEquals("aB", listener.text)
        assertEquals(2, view.textLength)

        connection.sendKeyEvent(press(KeyEvent.KEYCODE_DEL))
        assertEquals("a", listener.text)

        connection.sendKeyEvent(press(KeyEvent.KEYCODE_ENTER))
        connection.sendKeyEvent(press(KeyEvent.KEYCODE_NUMPAD_ENTER))
        assertEquals(2, listener.enterCount)
    }

    @Test
    fun `leaves shortcuts and system keys alone`() {
        assertFalse(view.onKeyDown(KeyEvent.KEYCODE_BACK, press(KeyEvent.KEYCODE_BACK)))
        assertFalse(view.handleKeyDown(press(KeyEvent.KEYCODE_TAB)))
        assertFalse(view.handleKeyDown(press(KeyEvent.KEYCODE_V, KeyEvent.META_CTRL_ON)))
        assertFalse(view.handleKeyDown(press(KeyEvent.KEYCODE_V, KeyEvent.META_META_ON)))
        assertEquals("", listener.text)
    }

    @Test
    fun `handles hardware keys`() {
        assertTrue(view.onKeyDown(KeyEvent.KEYCODE_A, press(KeyEvent.KEYCODE_A)))
        assertEquals("a", listener.text)
        assertTrue(view.onKeyDown(KeyEvent.KEYCODE_DEL, press(KeyEvent.KEYCODE_DEL)))
        assertEquals("", listener.text)
    }

    @Test
    fun `combines a dead key with the next letter`() {
        fun key(unicode: Int) = object : KeyEvent(ACTION_DOWN, KEYCODE_UNKNOWN) {
            override fun getUnicodeChar(metaState: Int) = unicode
        }
        val acute = 0x00B4
        val expected = KeyEvent.getDeadChar(acute, 'e'.code)

        assertTrue(view.handleKeyDown(key(acute or KeyCharacterMap.COMBINING_ACCENT)))
        assertEquals("", listener.text)
        view.handleKeyDown(key('e'.code))
        view.handleKeyDown(key('e'.code))

        val first = if (expected != 0) expected else 'e'.code
        assertEquals(String(Character.toChars(first)) + "e", listener.text)
    }

    @Test
    fun `replaces only the accepted part of the composing text`() {
        connection.commitText("ab", 1)
        connection.setComposingText("cde", 1)
        // Flutter has rejected the last character because of the maximum length.
        listener.text = "abcd"
        view.syncTextLength(4)
        connection.setComposingText("x", 1)
        assertEquals("abx", listener.text)
        assertEquals(1, view.composingLength)
    }

    @Test
    fun `keeps the composing text while the reported length lags behind`() {
        connection.setComposingText("abc", 1)
        for (length in 1..3) view.syncTextLength(length)
        connection.setComposingText("x", 1)
        assertEquals("x", listener.text)
    }

    @Test
    fun `does not treat a hardware key as composing text`() {
        connection.setComposingText("a", 1)
        view.onKeyDown(KeyEvent.KEYCODE_B, press(KeyEvent.KEYCODE_B))
        connection.setComposingText("c", 1)
        assertEquals("abc", listener.text)
    }

    @Test
    fun `starts a composition anew after the previous one was deleted`() {
        connection.setComposingText("a", 1)
        connection.deleteSurroundingText(1, 0)
        view.insert("b")
        assertEquals(0, view.composingLength)
    }
}
