package com.robotoss.safe_keyboard_flutter

import android.app.Activity
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.InputMethodManager
import android.widget.FrameLayout
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Drives the plugin through the entry points that Dart calls. */
@RunWith(RobolectricTestRunner::class)
@Config(shadows = [ShadowIme::class])
internal class SafeKeyboardHostTest {
    private val engineId = 7L
    private val controller = Robolectric.buildActivity(Activity::class.java)
    private val activity get() = controller.get()
    private lateinit var flutterView: View

    private val content get() = activity.findViewById<ViewGroup>(android.R.id.content)

    private val inputView: SafeInputView?
        get() = (0 until content.childCount).map(content::getChildAt)
            .filterIsInstance<SafeInputView>().singleOrNull()

    @Before
    fun setUp() {
        ShadowIme.calls.clear()
        controller.setup().windowFocusChanged(true)
        flutterView = FrameLayout(activity).apply { isFocusableInTouchMode = true }
        activity.setContentView(flutterView)
        flutterView.requestFocus()
        SafeKeyboardBridge.attachActivity(engineId, activity)
    }

    @After
    fun tearDown() = SafeKeyboardBridge.detachActivity(engineId)

    private fun show(fieldId: Long, listener: SafeKeyboardListener = RecordingListener()) =
        SafeKeyboardBridge.show(engineId, fieldId, 2, false, listener)

    @Test
    fun `shows the keyboard for the field`() {
        val listener = RecordingListener()
        show(1, listener)

        val view = assertNotNull(inputView)
        assertTrue(view.isFocused)
        assertEquals(1, view.layoutParams.width)
        assertEquals(1, view.layoutParams.height)
        assertEquals(2, view.textLength)
        assertEquals(listOf("show"), ShadowIme.calls)
        view.commit("a")
        assertEquals("a", listener.text)
    }

    @Test
    fun `reuses one view for all fields`() {
        val first = RecordingListener()
        val second = RecordingListener()
        show(1, first)
        val view = inputView
        show(2, second)

        assertEquals(view, inputView)
        inputView!!.commit("a")
        assertEquals("", first.text)
        assertEquals("a", second.text)
    }

    @Test
    fun `only the active field can hide the keyboard`() {
        show(1)
        show(2)

        SafeKeyboardBridge.hide(engineId, 1)
        assertNotNull(inputView)

        SafeKeyboardBridge.hide(engineId, 2)
        assertNull(inputView)
        assertEquals(listOf("show", "restart", "show", "hide"), ShadowIme.calls)
        assertTrue(flutterView.isFocused)
    }

    @Test
    fun `drops the listener with the view`() {
        show(1)
        val view = inputView!!
        SafeKeyboardBridge.hide(engineId, 1)
        assertNull(view.listener)
    }

    @Test
    fun `does not take the keyboard from another view`() {
        show(1)
        val other = FrameLayout(activity).apply { isFocusableInTouchMode = true }
        content.addView(other, 1, 1)
        other.requestFocus()

        SafeKeyboardBridge.hide(engineId, 1)

        assertTrue(other.isFocused)
        assertNull(inputView)
        assertEquals(listOf("show"), ShadowIme.calls)
    }

    @Test
    fun `returns the focus to the view that had it`() {
        val second = FrameLayout(activity).apply { isFocusableInTouchMode = true }
        content.addView(second, 1, 1)
        second.requestFocus()
        // Robolectric does not track the focus of the activity.
        shadowOf(activity).setCurrentFocus(second)
        show(1)
        SafeKeyboardBridge.hide(engineId, 1)
        assertTrue(second.isFocused)
    }

    @Test
    fun `only the active field updates the length`() {
        show(1)
        SafeKeyboardBridge.updateTextLength(engineId, 2, 9)
        assertEquals(2, inputView!!.textLength)
        SafeKeyboardBridge.updateTextLength(engineId, 1, 5)
        assertEquals(5, inputView!!.textLength)
    }

    @Test
    fun `brings back a dismissed keyboard without restarting the input`() {
        show(1)
        show(1)
        assertEquals(listOf("show", "show"), ShadowIme.calls)
    }

    @Test
    fun `waits until the window has focus`() {
        controller.windowFocusChanged(false)
        show(1)
        assertEquals(emptyList(), ShadowIme.calls)

        controller.windowFocusChanged(true)
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("show"), ShadowIme.calls)

        // The user may have closed the keyboard before leaving the window.
        controller.windowFocusChanged(false)
        controller.windowFocusChanged(true)
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("show"), ShadowIme.calls)
    }

    @Test
    fun `does not show the keyboard until it is asked to`() {
        val inputMethodManager = activity.getSystemService(InputMethodManager::class.java)
        val view = SafeInputView(activity, inputMethodManager)
        content.addView(view, 1, 1)
        view.requestFocus()
        controller.windowFocusChanged(false)
        controller.windowFocusChanged(true)
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(view.isFocused)
        assertEquals(emptyList(), ShadowIme.calls)
    }

    @Test
    fun `does not show the keyboard for a view that lost focus`() {
        controller.windowFocusChanged(false)
        show(1)
        inputView!!.onWindowFocusChanged(true)
        flutterView.requestFocus()
        controller.windowFocusChanged(true)
        assertEquals(emptyList(), ShadowIme.calls)
    }

    @Test
    fun `reset and detach remove the view`() {
        show(1)
        SafeKeyboardBridge.reset(engineId)
        assertNull(inputView)

        show(1)
        assertTrue(assertNotNull(inputView).isFocused)
        SafeKeyboardBridge.detachActivity(engineId)
        assertNull(inputView)
    }

    @Test
    fun `keeps the engines apart`() {
        show(1)
        SafeKeyboardBridge.hide(engineId + 1, 1)
        assertNotNull(inputView)
    }

    @Test
    fun `moves calls from other threads to the main thread`() {
        Thread { show(1) }.apply { start() }.join()
        assertNull(inputView)
        shadowOf(Looper.getMainLooper()).idle()
        assertNotNull(inputView)
    }
}
