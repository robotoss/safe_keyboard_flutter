## [0.2.0] - 2026-12-29

### Added

- `maxLength` of the text field limits typed text.
- `onChanged` of the text field is called for typed text, with dots.
- Password managers can fill the field in if its `autofillHints` contain `AutofillHints.password`.
- An error in debug mode if `autofillHints` are `null`, as in `TextFormField` by default. The plugin did not work in such fields, without any notice.

### Fixed

- On iOS, a password from the password manager replaces the whole text, not only the text before the caret.
- The keyboard knows the right position of the caret after a selection was replaced.

## [0.1.0] - 2026-12-29

### Breaking changes

- Requires Flutter 3.47.
- The text field must not use `keyboardType: TextInputType.none` any more.
- `textEditingController` contains dots while `isObscured` is set. The password is in `SafeKeyboardEditingController.text` and `useBytes`.
- `SafeKeyboardEditingController` is a `ChangeNotifier` instead of a `ValueNotifier`: `value` is replaced with `text`.
- The generated keyboard API is no longer exported, and `SafeKeyboardEditingController.platformId` is removed.

### Added

- iOS support, with Swift Package Manager.
- The password is stored encrypted outside of the Dart heap and is wiped after use.
- `SafeKeyboardEditingController`: `onSubmitted`, `useBytes`, `isObscured`, `maskedText` and `length`.
- Selection and paste from the menu of the text field.
- `SafeKeyboardFlutter.isSupported`.

### Changed

- The native side has no text buffer. It passes on the typed characters and only knows how many of them precede the caret.
- Flutter no longer sends the text of the field to the native side.
- On Android, Dart and Kotlin call each other over JNI instead of platform channels.

### Fixed

- Text is inserted and deleted at the caret, not always at the end.
- Emoji are no longer cut in half.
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
