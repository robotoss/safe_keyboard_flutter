import 'dart:ui';

import 'keyboard_platform_stub.dart'
    if (dart.library.io) 'keyboard_platform_io.dart';

/// Receives keyboard events for one field.
abstract interface class KeyboardClient {
  /// Inserts [text] at the caret, replacing the selection.
  void insertText(String text);

  /// Deletes the selection or one Unicode code point before the caret.
  void deleteBackward();

  /// Deletes [count] Unicode code points before the caret.
  void deleteCodePoints(int count);

  /// Selects the whole text, which the next input replaces.
  void selectAll();

  /// Handles the Enter / Done key.
  void submit();
}

/// Controls the native keyboard.
///
/// `fieldId` identifies the field, `textLength` is the number of Unicode
/// code points before the caret. The text itself never crosses this boundary
/// towards the native side.
abstract interface class KeyboardPlatform {
  /// The implementation for the current platform, `null` when unsupported.
  static KeyboardPlatform? instance = createKeyboardPlatform();

  /// Shows the keyboard and sends its events to [client].
  ///
  /// Password managers may fill the field in if [autofillFrame] is set. It is
  /// the position of the field in physical pixels.
  void show(
    int fieldId,
    int textLength,
    KeyboardClient client, {
    Rect? autofillFrame,
  });

  /// Moves the suggestions of the password manager together with the field.
  void updateAutofillFrame(int fieldId, Rect frame);

  /// Reports that the number of code points before the caret has changed.
  void updateTextLength(int fieldId, int textLength);

  /// Hides the keyboard if it still belongs to [fieldId].
  void hide(int fieldId);

  /// Hides the keyboard and frees the native resources of [fieldId].
  void release(int fieldId);
}
