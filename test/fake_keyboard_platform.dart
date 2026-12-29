import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter/src/platform/keyboard_platform.dart';

/// Records the calls and lets a test type into the active field.
class FakeKeyboardPlatform implements KeyboardPlatform {
  final List<String> calls = [];
  KeyboardClient? client;
  int? activeFieldId;

  /// The last frame, `null` while the active field cannot be filled in.
  Rect? autofillFrame;

  bool get isShown => activeFieldId != null;

  @override
  void show(
    int fieldId,
    int textLength,
    KeyboardClient client, {
    Rect? autofillFrame,
  }) {
    calls.add('show $textLength');
    this.autofillFrame = autofillFrame;
    activeFieldId = fieldId;
    this.client = client;
  }

  @override
  void updateTextLength(int fieldId, int textLength) =>
      calls.add('length $textLength');

  @override
  void updateAutofillFrame(int fieldId, Rect frame) {
    calls.add('frame');
    autofillFrame = frame;
  }

  @override
  void hide(int fieldId) {
    calls.add('hide');
    if (activeFieldId == fieldId) activeFieldId = null;
  }

  @override
  void release(int fieldId) {
    calls.add('release');
    if (activeFieldId == fieldId) activeFieldId = null;
  }
}

/// Installs a [FakeKeyboardPlatform] for the current test.
FakeKeyboardPlatform installFakePlatform() {
  final previous = KeyboardPlatform.instance;
  final fake = FakeKeyboardPlatform();
  KeyboardPlatform.instance = fake;
  addTearDown(() => KeyboardPlatform.instance = previous);
  return fake;
}
