import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter/safe_keyboard_flutter.dart';

import 'fake_keyboard_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeKeyboardPlatform platform;

  setUp(() => platform = installFakePlatform());

  SafeKeyboardEditingController create({
    String? text,
    TextEditingController? textEditingController,
    ValueChanged<String>? onSubmitted,
  }) {
    final controller = SafeKeyboardEditingController(
      text: text,
      textEditingController: textEditingController ?? TextEditingController(),
      focusNode: FocusNode(),
      onSubmitted: onSubmitted,
    );
    return controller;
  }

  void expectState(
    SafeKeyboardEditingController controller,
    String text,
    int caret,
  ) {
    expect(controller.text, text);
    expect(controller.selection, TextSelection.collapsed(offset: caret));
    expect(controller.textEditingController.value, controller.value);
  }

  group('initial value', () {
    test('comes from text, with the caret at the end', () {
      expectState(create(text: 'abc'), 'abc', 3);
    });

    test('is taken from the TextEditingController without text', () {
      for (final text in [null, '']) {
        final controller = create(
          text: text,
          textEditingController: TextEditingController(text: 'kept'),
        );
        expect(controller.text, 'kept');
      }
    });
  });

  group('insertText', () {
    test('appends when nothing has been selected yet', () {
      final controller = create(
        textEditingController: TextEditingController.fromValue(
          const TextEditingValue(text: 'ab'),
        ),
      )..insertText('c');
      expectState(controller, 'abc', 3);
    });

    test('inserts at the caret', () {
      final controller = create(text: 'ad')
        ..selection = const TextSelection.collapsed(offset: 1)
        ..insertText('bc');
      expectState(controller, 'abcd', 3);
    });

    test('replaces the selection, also a reversed one', () {
      final controller = create(text: 'abcd')
        ..selection = const TextSelection(baseOffset: 3, extentOffset: 1)
        ..insertText('X');
      expectState(controller, 'aXd', 2);
    });

    test('keeps characters outside ASCII and the BMP', () {
      final controller = create()
        ..insertText('п')
        ..insertText('é')
        ..insertText('😀');
      expectState(controller, 'пé😀', 4);
    });
  });

  group('deleteBackward', () {
    test('removes the character before the caret', () {
      final controller = create(text: 'abc')
        ..selection = const TextSelection.collapsed(offset: 2)
        ..deleteBackward();
      expectState(controller, 'ac', 1);
    });

    test('removes only the selection', () {
      final controller = create(text: 'abcd')
        ..selection = const TextSelection(baseOffset: 1, extentOffset: 3)
        ..deleteBackward();
      expectState(controller, 'ad', 1);
    });

    test('removes a whole emoji', () {
      final controller = create(text: 'a👨‍👩‍👧')..deleteBackward();
      expectState(controller, 'a', 1);
    });

    test('does nothing at the start', () {
      final controller = create(text: 'ab')
        ..selection = const TextSelection.collapsed(offset: 0)
        ..deleteBackward();
      expectState(controller, 'ab', 0);
    });
  });

  group('deleteCodePoints', () {
    test('counts code points, not code units', () {
      final controller = create(text: 'a😀bc')
        ..selection = const TextSelection.collapsed(offset: 4)
        ..deleteCodePoints(2);
      expectState(controller, 'ac', 1);
    });

    test('stops at the start', () {
      final controller = create(text: 'ab')..deleteCodePoints(5);
      expectState(controller, '', 0);
    });
  });

  group('value', () {
    test('follows the TextEditingController', () {
      final textEditingController = TextEditingController();
      final controller = create(textEditingController: textEditingController);
      var notifications = 0;
      controller.addListener(() => notifications++);

      textEditingController.text = 'pasted';

      expect(controller.text, 'pasted');
      expect(notifications, 1);
    });

    test('rejects a selection outside of the text', () {
      final controller = create(text: 'ab');
      expect(
        () => controller.selection = const TextSelection(
          baseOffset: 0,
          extentOffset: 3,
        ),
        throwsFlutterError,
      );
      controller.selection = const TextSelection.collapsed(offset: 2);
      expect(controller.selection.start, 2);
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 2,
      );
      expect(controller.selection.end, 2);
    });

    test('clear removes the text', () {
      expectState(create(text: 'ab')..clear(), '', 0);
    });
  });

  group('platform', () {
    test('gets only the number of characters before the caret', () {
      create(text: 'a😀b')
        ..showKeyboard()
        ..insertText('c')
        ..selection = const TextSelection.collapsed(offset: 1);
      expect(platform.calls, ['show 3', 'length 4', 'length 1']);
    });

    test('is not notified when the length stays the same', () {
      final controller = create(text: 'ab')..showKeyboard();
      controller.text = 'cd';
      expect(platform.calls, ['show 2']);
    });

    test('is notified when the length returns to the initial one', () {
      final controller = create(text: 'ab')..showKeyboard();
      controller
        ..text = 'abc'
        ..text = 'ab';
      expect(platform.calls, ['show 2', 'length 3', 'length 2']);
    });

    test('is notified only while the keyboard is requested', () {
      final controller = create(text: 'ab')
        ..text = 'abc'
        ..showKeyboard()
        ..hideKeyboard();
      controller.text = 'x';
      expect(platform.calls, ['show 3', 'hide']);
    });

    test('distinguishes the fields', () {
      create().showKeyboard();
      final first = platform.activeFieldId;
      create().showKeyboard();
      expect(platform.activeFieldId, isNot(first));
    });
  });

  test('submit reports the text', () {
    String? submitted;
    create(text: 'ab', onSubmitted: (text) => submitted = text).submit();
    expect(submitted, 'ab');
  });

  test('dispose wipes the text and releases everything', () {
    final textEditingController = TextEditingController();
    final controller = create(
      text: 'secret',
      textEditingController: textEditingController,
    )..showKeyboard();
    platform.calls.clear();

    controller.dispose();

    expect(platform.calls, ['release']);
    expect(controller.text, isEmpty);
    expect(textEditingController.text, isEmpty);
    expect(() => textEditingController.addListener(() {}), throwsFlutterError);
    expect(() => controller.focusNode.addListener(() {}), throwsFlutterError);
    expect(() => controller.addListener(() {}), throwsFlutterError);
  });
}
