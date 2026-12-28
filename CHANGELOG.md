## [0.1.0] - 2026-12-28

### Breaking changes

- Requires Flutter 3.47.
- The text field must be `readOnly: SafeKeyboardFlutter.isSupported` with `showCursor: true` instead of `keyboardType: TextInputType.none`. With the old setup Flutter still sent the whole text to the native side.
- The generated keyboard API is no longer exported, and `SafeKeyboardEditingController.platformId` is removed.

### Added

- iOS support, with Swift Package Manager.
- `SafeKeyboardEditingController.onSubmitted`, called on Enter / Done.
- `SafeKeyboardFlutter.isSupported`.

### Changed

- The native side has no text buffer. It passes on the typed characters and only knows how many of them precede the caret.
- On Android, Dart and Kotlin call each other over JNI instead of platform channels.

### Fixed

- Text is inserted and deleted at the caret, not always at the end.
- Emoji and combined letters are deleted whole.
- The keyboard opens again after it was dismissed with Back.
- The keyboard no longer disappears when the focus moves between secure and ordinary fields.

## [0.0.3] - 2025-03-20
- Improve README style

## [0.0.1] - 2025-03-20
### 🎉 Initial Release

- First stable version of **SafeKeyboardFlutter**.
- Implements a secure keyboard input system for Android.
- Introduces `SafeKeyboardEditingController` for managing secure text input.
- Provides `SafeKeyboardFlutter` widget for seamless integration.
- Supports handling of `insert`, `backspace`, and `space` actions.
