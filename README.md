# Safe Keyboard Flutter

Secure text input for passwords and PINs in Flutter on Android and iOS.

With an ordinary `TextField`, many copies of the password end up in the memory of the app: Flutter sends the whole text to the native side after every change and stores it in strings, which cannot be erased. This plugin opens the system keyboard itself, keeps the password encrypted in memory that it wipes, and gives the text field only dots.

## How it works

```mermaid
flowchart LR
    IME[System keyboard] -- typed characters --> View[Native view<br/>no text buffer]
    View -- "characters (JNI on Android,<br/>channel on iOS)" --> Controller[SafeKeyboardEditingController]
    Controller -- "••••" --> Field[TextField]
    Controller <--> Secret[(Encrypted buffer<br/>wiped after use)]
    Controller -- "number of characters" --> View
    View -- "•••• or nothing" --> IME
```

|                            | `TextField`               | `SafeKeyboardFlutter` |
|----------------------------|---------------------------|-----------------------|
| Text on the native side    | Whole, after every change | One typed character   |
| Text in Dart               | Strings, cannot be wiped  | Encrypted, wiped      |
| What the keyboard can read | The whole text            | At most dots          |
| Copies found in memory¹    | iOS: 24, Android: 16      | 0                     |

¹ Full copies of an 11-character text right after typing it into the login and password fields of the example app: a debug build, a simulator and an emulator, writable memory. Even the first four characters of the password were not found.

> [!IMPORTANT]
> This makes the password much harder to find, not impossible. The key is in the memory of the same process, so an attacker who controls the device and studies the plugin can decrypt the text. The keyboard always knows which keys were pressed: iOS uses the system one here, while Android can only ask the chosen keyboard not to learn from the input. If that is not acceptable, as in many banking apps, draw a PIN pad in the app itself.

## Requirements

| Platform | Minimum version                |
|----------|--------------------------------|
| Flutter  | 3.47                           |
| Android  | 7.0 (API 24)                   |
| iOS      | 15, with Swift Package Manager |

On other platforms the field works as usual, with the default keyboard.

## Usage

```sh
flutter pub add safe_keyboard_flutter
```

```dart
class _PasswordFieldState extends State<PasswordField> {
  late final _controller = SafeKeyboardEditingController(
    textEditingController: TextEditingController(),
    focusNode: FocusNode(),
    onSubmitted: _logIn, // Enter or Done was pressed.
  );

  Future<void> _logIn() async {
    await _controller.useBytes((password) => api.logIn(password)); // UTF-8
    _controller.clear();
  }

  @override
  void dispose() {
    _controller.dispose(); // Also disposes the text controller and focus node.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeKeyboardFlutter(
      controller: _controller,
      child: TextField(
        controller: _controller.textEditingController,
        focusNode: _controller.focusNode,
        obscureText: _controller.isObscured,
      ),
    );
  }
}
```

The caret, selection, paste, `maxLength` and any `obscuringCharacter` work as in an ordinary text field. `onChanged` gets dots, one for each character.

`TextFormField` also needs `autofillHints: const []`, because its default value, `null`, turns the plugin off.

| Member             | Purpose                                                                   |
|--------------------|---------------------------------------------------------------------------|
| `useBytes`         | Gives the password as UTF-8 bytes, which are wiped afterwards. Preferred. |
| `text`             | The password as a string, which stays in memory until it is overwritten.  |
| `maskedText`       | Dots, one for each character.                                             |
| `isObscured`       | Set it to `false` to show the password. It is then stored in strings.     |
| `clear`, `dispose` | Wipe the password.                                                        |

A complete screen is in [example](example/lib/pages/login_page.dart).

### Password managers

Add a hint to the text field to let them fill the password in:

```dart
autofillHints: const [AutofillHints.password],
```

- The chosen password replaces the text of the field. The login is filled in separately, in its own field.
- Without the hint, Android does not show the field to password managers. iOS shows its key button above the keyboard of every secure field, and the hint only lets it suggest a password right away.
- Android and iOS deliver the password as a string, which stays in memory until it is overwritten.
- The app never tells the system what is typed, so new passwords are not offered for saving.
- For such suggestions iOS also needs [associated domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains).

### Limitations

- `inputFormatters` are not applied to typed text, except for the maximum length.
- The callbacks and the controller of the text field get dots. Take the password from `SafeKeyboardEditingController`.
- Backspace deletes one Unicode code point, so some emoji take several presses.
- A pasted password also stays in the clipboard.

## Migrating from 0.0.x

- Remove `keyboardType: TextInputType.none` from the text field.
- Read the password from `SafeKeyboardEditingController.text` or `useBytes`, not from the text field.

## Development

The Dart bindings of the Kotlin code are generated with [jnigen](https://pub.dev/packages/jnigen). After changing `SafeKeyboardBridge` or `SafeKeyboardListener`:

```sh
(cd example/android && ./gradlew :safe_keyboard_flutter:compileDebugKotlin)
dart run tool/jnigen.dart
```

Tests:

```sh
flutter test                                                               # Dart
(cd example/android && ./gradlew :safe_keyboard_flutter:testDebugUnitTest) # Kotlin
(cd example && flutter test integration_test -d DEVICE)                    # Android or iOS
```

The Swift tests are in the `RunnerTests` target of `example/ios/Runner.xcworkspace`.

`dart run tool/mutation_test.dart dart|android|ios UDID` breaks the code line by line and checks that the tests notice.

## Contributing

Issues and pull requests are welcome on [GitHub](https://github.com/robotoss/safe_keyboard_flutter/issues).

## License

BSD 3-Clause, see [LICENSE](LICENSE).
