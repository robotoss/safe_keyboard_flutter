import 'keyboard_platform.dart';

/// Used where `dart:ffi` is missing, that is on the web.
KeyboardPlatform? createKeyboardPlatform() => null;
