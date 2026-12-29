package com.robotoss.safe_keyboard_flutter

import android.app.Activity
import android.app.assist.AssistStructure
import android.text.InputType
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewStructure
import android.view.autofill.AutofillValue
import android.widget.FrameLayout
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertNull
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(shadows = [ShadowIme::class, ShadowAutofill::class])
internal class AutofillTest {
    private val engineId = 8L
    private val listener = RecordingListener()
    private val activity = Robolectric.buildActivity(Activity::class.java).setup().get()

    private val inputView: SafeInputView
        get() {
            val content = activity.findViewById<ViewGroup>(android.R.id.content)
            return (0 until content.childCount).map(content::getChildAt)
                .filterIsInstance<SafeInputView>().single()
        }

    @Before
    fun setUp() {
        SafeKeyboardBridge.attachActivity(engineId, activity)
        ShadowAutofill.calls.clear()
    }

    @After
    fun tearDown() = SafeKeyboardBridge.detachActivity(engineId)

    private fun show(fieldId: Long, isAutofillEnabled: Boolean) =
        SafeKeyboardBridge.show(engineId, fieldId, 0, isAutofillEnabled, listener)

    @Test
    fun `offers only the allowed fields to password managers`() {
        show(1, true)
        assertEquals(View.IMPORTANT_FOR_AUTOFILL_YES, inputView.importantForAutofill)
        assertContentEquals(arrayOf(View.AUTOFILL_HINT_PASSWORD), inputView.autofillHints)
        assertEquals(View.AUTOFILL_TYPE_TEXT, inputView.autofillType)

        show(2, false)
        assertEquals(View.IMPORTANT_FOR_AUTOFILL_NO, inputView.importantForAutofill)
        assertNull(inputView.autofillHints)
    }

    @Test
    fun `never tells the password`() {
        show(1, true)
        inputView.commit("secret")
        assertNull(inputView.autofillValue)
    }

    @Test
    fun `describes itself as a password field`() {
        show(1, true)
        fun <T> create(type: Class<T>, vararg arguments: Pair<Class<*>, Any>): T =
            type.getDeclaredConstructor(*arguments.map { it.first }.toTypedArray())
                .apply { isAccessible = true }
                .newInstance(*arguments.map { it.second }.toTypedArray())
        val node = create(AssistStructure.ViewNode::class.java)
        val structure = create(
            Class.forName("android.app.assist.AssistStructure\$ViewNodeBuilder"),
            AssistStructure::class.java to create(AssistStructure::class.java),
            AssistStructure.ViewNode::class.java to node,
            Boolean::class.javaPrimitiveType!! to false,
        ) as ViewStructure

        inputView.onProvideAutofillStructure(structure, 0)
        assertEquals(
            InputType.TYPE_TEXT_VARIATION_PASSWORD,
            node.inputType and InputType.TYPE_MASK_VARIATION,
        )
        assertNull(node.text)
    }

    @Test
    fun `replaces the text with the chosen password`() {
        listener.text = "old"
        show(1, true)
        inputView.syncTextLength(1)
        inputView.compose("x")

        inputView.autofill(AutofillValue.forText("я😀1"))
        assertEquals("я😀1", listener.text)
        assertEquals(3, inputView.textLength)
        assertEquals(0, inputView.composingLength)

        inputView.commit("2")
        assertEquals("я😀12", listener.text)
    }

    @Test
    fun `ignores an unsuitable value`() {
        show(1, true)
        inputView.autofill(AutofillValue.forText(""))
        inputView.autofill(AutofillValue.forToggle(true))
        assertEquals(0, listener.selectAllCount)
    }

    @Test
    fun `tells the password manager about another field in the same view`() {
        show(1, false)
        ShadowAutofill.calls.clear()
        show(2, true)
        assertEquals(listOf("exited", "entered"), ShadowAutofill.calls)

        ShadowAutofill.calls.clear()
        show(2, true)
        assertEquals(emptyList(), ShadowAutofill.calls)
        show(3, false)
        assertEquals(listOf("exited"), ShadowAutofill.calls)
    }

    @Test
    fun `hides the suggestions while typing`() {
        show(1, true)
        for (type in listOf<(SafeInputView) -> Unit>(
            { it.commit("a") },
            { it.compose("a") },
            { it.backspace(1) },
            { it.handleKeyDown(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_A)) },
        )) {
            ShadowAutofill.calls.clear()
            type(inputView)
            assertEquals(listOf("cancel"), ShadowAutofill.calls)
        }

        ShadowAutofill.calls.clear()
        inputView.autofill(AutofillValue.forText("a"))
        show(2, false)
        ShadowAutofill.calls.clear()
        inputView.commit("a")
        assertEquals(emptyList(), ShadowAutofill.calls)
    }

    @Test
    fun `does not interrupt the password manager that is filling the field in`() {
        show(1, true)
        ShadowAutofill.calls.clear()
        inputView.autofill(AutofillValue.forText("ab"))
        assertEquals(emptyList(), ShadowAutofill.calls)
    }

    @Test
    fun `follows the field`() {
        show(1, true)
        SafeKeyboardBridge.updateFrame(engineId, 2, 1, 1, 1, 1)
        SafeKeyboardBridge.updateFrame(engineId, 1, 10, 20, 300, 40)
        fun frame() = (inputView.layoutParams as FrameLayout.LayoutParams)
            .run { listOf(leftMargin, topMargin, width, height) }
        assertEquals(listOf(10, 20, 300, 40), frame())

        SafeKeyboardBridge.updateFrame(engineId, 2, 1, 2, 3, 4)
        assertEquals(listOf(10, 20, 300, 40), frame())

        // Negative sizes have a special meaning in Android.
        SafeKeyboardBridge.updateFrame(engineId, 1, -5, -6, 0, 0)
        assertEquals(listOf(-5, -6, 1, 1), frame())

        // Also in right-to-left languages.
        assertEquals(
            Gravity.TOP or Gravity.LEFT,
            (inputView.layoutParams as FrameLayout.LayoutParams).gravity,
        )
    }
}
