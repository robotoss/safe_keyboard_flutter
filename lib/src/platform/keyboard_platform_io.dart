import 'dart:io';

import 'android_keyboard_platform.dart';
import 'ios_keyboard_platform.dart';
import 'keyboard_platform.dart';

/// Picks the implementation for the current platform.
///
/// Checks the real operating system, not `defaultTargetPlatform`, because the
/// native code is missing in widget tests.
KeyboardPlatform? createKeyboardPlatform() {
  if (Platform.isAndroid) return AndroidKeyboardPlatform();
  if (Platform.isIOS) return IosKeyboardPlatform();
  return null;
}
