import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter/safe_keyboard_flutter.dart';

void main() {
  test('initial text is copied to the TextEditingController', () {
    final controller = SafeKeyboardEditingController(
      text: 'abc',
      textEditingController: TextEditingController(),
      focusNode: FocusNode(),
    );
    addTearDown(controller.dispose);

    expect(controller.text, 'abc');
    expect(controller.textEditingController.text, 'abc');
  });
}
