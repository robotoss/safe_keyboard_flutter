import 'dart:ui';

import 'android_bindings.g.dart';
import 'keyboard_platform.dart';

/// Calls the Android side directly through JNI.
class AndroidKeyboardPlatform implements KeyboardPlatform {
  /// Drops the native state that a hot restart may have left behind.
  AndroidKeyboardPlatform() {
    SafeKeyboardBridge.reset(_engineId);
  }

  final int _engineId = PlatformDispatcher.instance.engineId!;
  final Map<int, SafeKeyboardListener> _listeners = {};

  @override
  void show(int fieldId, int textLength, KeyboardClient client) {
    final listener = _listeners[fieldId] ??= _createListener(client);
    SafeKeyboardBridge.show(_engineId, fieldId, textLength, listener);
  }

  @override
  void updateTextLength(int fieldId, int textLength) =>
      SafeKeyboardBridge.updateTextLength(_engineId, fieldId, textLength);

  @override
  void hide(int fieldId) => SafeKeyboardBridge.hide(_engineId, fieldId);

  @override
  void release(int fieldId) {
    final listener = _listeners.remove(fieldId);
    if (listener == null) return;
    hide(fieldId);
    listener.release();
  }

  // The IME calls the listener on the main thread, which also runs this
  // isolate. A blocking callback would wait for itself, so all are async.
  SafeKeyboardListener _createListener(KeyboardClient client) =>
      SafeKeyboardListener.implement(
        $SafeKeyboardListener(
          onInsert: (codePoint) =>
              client.insertText(String.fromCharCode(codePoint)),
          onInsert$async: true,
          onBackspace: client.deleteBackward,
          onBackspace$async: true,
          onDeleteCodePoints: client.deleteCodePoints,
          onDeleteCodePoints$async: true,
          onEnter: client.submit,
          onEnter$async: true,
        ),
      );
}
