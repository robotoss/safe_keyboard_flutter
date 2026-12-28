# Safe Keyboard Flutter

Secure text input for passwords and PINs in Flutter on Android and iOS.

With an ordinary `TextField`, Flutter keeps a copy of the whole text on the native side and sends it again after every change. These copies stay in memory until the system happens to reuse it. This plugin opens the system keyboard itself and passes on only the typed characters: the native side never holds the whole password.

> [!IMPORTANT]
> The plugin makes it harder to find a password in a memory dump, but it cannot rule it out: the text still lives in Dart memory, and Dart strings cannot be wiped. It also does not protect a rooted device or replace a PIN pad drawn by the app itself.

## How it works

```mermaid
flowchart LR
    IME[System keyboard] -- typed characters --> View[Native view<br/>no text buffer]
    View -- "characters (JNI on Android,<br/>channel on iOS)" --> Controller[SafeKeyboardEditingController]
    Controller --> Field[TextField<br/>readOnly]
    Controller -- "number of characters" --> View
    View -- "mask (••••) or nothing" --> IME
```

|                                    | `TextField` | `SafeKeyboardFlutter`       |
|------------------------------------|-------------|-----------------------------|
| Full text on the native side       | Yes         | No, only its length         |
| Keyboard can read the entered text | Yes         | No, at most it sees a mask  |

The keyboard itself always knows which keys were pressed. iOS always uses the system one for secure input. On Android the user may have any keyboard, and the plugin can only ask it not to learn from the input.

## Requirements

| Platform | Minimum version |
|----------|-----------------|
| Flutter  | 3.47            |
| Android  | 7.0 (API 24)    |
| iOS      | 15, with Swift Package Manager |

On other platforms the field works as usual, with the default keyboard.

## Usage

```sh
flutter pub add safe_keyboard_flutter
```

```dart
class _PasswordFieldState extends State<PasswordField> {
  final _controller = SafeKeyboardEditingController(
    textEditingController: TextEditingController(),
    focusNode: FocusNode(),
    onSubmitted: (password) { /* Enter or Done was pressed */ },
  );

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
        readOnly: SafeKeyboardFlutter.isSupported, // Required.
        showCursor: true,
        obscureText: true,
      ),
    );
  }
}
```

`readOnly` is what stops Flutter from sending the text to the native side. `TextInputType.none` is not enough: it only hides the keyboard.

Read the password from `_controller.text`, and call `_controller.clear()` as soon as you no longer need it.

A complete screen is in [example](example/lib/pages/login_page.dart).

### Limitations

- `inputFormatters`, `maxLength` and `onChanged` of the text field are not applied to the secure input. Listen to the controller instead.
- The user cannot paste into the field, because it is read-only.

## Migrating from 0.0.x

Replace `keyboardType: TextInputType.none` with `readOnly: SafeKeyboardFlutter.isSupported` and `showCursor: true`.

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
