import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter/safe_keyboard_flutter.dart';
import 'package:safe_keyboard_flutter/src/platform/keyboard_platform.dart';

import 'fake_keyboard_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeKeyboardPlatform platform;

  setUp(() => platform = installFakePlatform());

  SafeKeyboardEditingController create({
    String? text,
    TextEditingController? textEditingController,
    VoidCallback? onSubmitted,
  }) => SafeKeyboardEditingController(
    text: text,
    textEditingController: textEditingController ?? TextEditingController(),
    focusNode: FocusNode(),
    onSubmitted: onSubmitted,
  );

  void select(SafeKeyboardEditingController controller, int start, [int? end]) {
    controller.textEditingController.selection = TextSelection(
      baseOffset: start,
      extentOffset: end ?? start,
    );
  }

  /// Checks the text, and that the field contains only dots.
  void expectState(
    SafeKeyboardEditingController controller,
    String text,
    int caret,
  ) {
    final dots = '•' * text.runes.length;
    expect(controller.text, text);
    expect(controller.length, dots.length);
    expect(controller.maskedText, dots);
    expect(
      controller.textEditingController.value,
      TextEditingValue(
        text: dots,
        selection: TextSelection.collapsed(offset: caret),
      ),
    );
  }

  group('initial text', () {
    test('comes from text, with the caret at the end', () {
      expectState(create(text: 'abc'), 'abc', 3);
    });

    test('is taken from the TextEditingController without text', () {
      for (final text in [null, '']) {
        final controller = create(
          text: text,
          textEditingController: TextEditingController(text: 'kept'),
        );
        expectState(controller, 'kept', 4);
      }
    });
  });

  group('insertText', () {
    test('collects the typed characters', () {
      final controller = create();
      for (final character in ['п', 'é', '😀', '•', '*', ' ']) {
        controller.insertText(character);
      }
      expectState(controller, 'пé😀•* ', 6);
    });

    test('appends when nothing has been selected yet', () {
      final controller = create(text: 'ab');
      controller.textEditingController.selection =
          const TextSelection.collapsed(offset: -1);
      expectState(controller..insertText('c'), 'abc', 3);
    });

    test('inserts at the caret', () {
      final controller = create(text: '😀d');
      select(controller, 1);
      expectState(controller..insertText('bc'), '😀bcd', 3);
    });

    test('replaces the selection, also a reversed one', () {
      final controller = create(text: 'abcd');
      select(controller, 3, 1);
      expectState(controller..insertText('X'), 'aXd', 2);
    });
  });

  group('deleteBackward', () {
    test('removes the character before the caret', () {
      final controller = create(text: 'a😀c');
      select(controller, 2);
      expectState(controller..deleteBackward(), 'ac', 1);
    });

    test('removes only the selection', () {
      final controller = create(text: 'abcd');
      select(controller, 1, 3);
      expectState(controller..deleteBackward(), 'ad', 1);
    });

    test('does nothing at the start', () {
      final controller = create(text: 'ab');
      select(controller, 0);
      expectState(controller..deleteBackward(), 'ab', 0);
    });
  });

  group('deleteCodePoints', () {
    test('counts code points before the caret', () {
      final controller = create(text: 'a😀bc');
      select(controller, 3);
      expectState(controller..deleteCodePoints(2), 'ac', 1);
    });

    test('stops at the start', () {
      expectState(create(text: 'ab')..deleteCodePoints(5), '', 0);
    });
  });

  test('selectAll lets the next input replace everything', () {
    final controller = create(text: 'a😀c');
    select(controller, 1);
    controller
      ..selectAll()
      ..insertText('x')
      ..insertText('y');
    expectState(controller, 'xy', 2);

    controller
      ..isObscured = false
      ..text = '😀😀'
      ..selectAll()
      ..insertText('z');
    expect(controller.text, 'z');
  });

  test('text and clear replace everything', () {
    final controller = create(text: 'ab')..text = 'xyz';
    expectState(controller, 'xyz', 3);
    expectState(controller..clear(), '', 0);
  });

  group('listeners', () {
    late SafeKeyboardEditingController controller;
    late int notifications;

    setUp(() {
      controller = create(text: 'ab');
      notifications = 0;
      controller.addListener(() => notifications++);
    });

    test('hear about every change once', () {
      controller.insertText('c');
      expect(notifications, 1);
      select(controller, 1);
      expect(notifications, 2);
    });

    test('hear about another text of the same length', () {
      controller.text = 'cd';
      expect(notifications, 1);
    });
  });

  group('text assigned to the field', () {
    test('becomes the text', () {
      final controller = create(text: 'ab');
      controller.textEditingController.text = 'new😀';
      expectState(controller, 'new😀', 4);
      controller.textEditingController.clear();
      expectState(controller, '', 0);
    });

    test('may be appended to the dots', () {
      final controller = create(text: 'abc');
      controller.textEditingController.text += 'xy';
      expectState(controller, 'abcxy', 5);
    });

    test('is dropped when the dots were typed', () {
      // (text, caret)
      for (final (text, caret) in [('••••', 4), ('x•••', 2), ('••••••', 0)]) {
        final controller = create(text: 'abc');
        controller.textEditingController.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: caret),
        );
        expectState(controller, 'abc', 3);
      }
    });
  });

  group('an edit made by Flutter', () {
    // (start and end of the selection, new field text, caret, real text, caret)
    for (final (name, start, end, text, caret, expected, expectedCaret) in [
      ('pastes at the caret', 1, 1, '•xy••', 3, 'axybc', 3),
      ('pastes at the start', 0, 0, 'xy•••', 2, 'xyabc', 2),
      ('pastes at the end', 3, 3, '•••xy', 5, 'abcxy', 5),
      ('pastes over a selection', 1, 2, '•😀•', 3, 'a😀c', 2),
      ('pastes over everything', 0, 3, 'xy', 2, 'xy', 2),
      ('cuts a selection', 0, 2, '•', 0, 'c', 0),
      ('deletes the character before', 2, 2, '••', 1, 'ac', 1),
      ('deletes the word before', 2, 2, '•', 0, 'c', 0),
      ('deletes the character after', 1, 1, '••', 1, 'ac', 1),
      ('deletes everything', 0, 3, '', 0, '', 0),
    ]) {
      test(name, () {
        final controller = create(text: 'abc')..showKeyboard();
        select(controller, start, end);
        platform.calls.clear();
        controller.textEditingController.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: caret),
        );
        expectState(controller, expected, expectedCaret);
        if (expectedCaret != end) {
          expect(platform.calls, ['length $expectedCaret']);
        }
      });
    }
  });

  group('isObscured', () {
    test('switches between the dots and the text', () {
      final controller = create(text: 'a😀b');
      expect(controller.isObscured, isTrue);
      select(controller, 2);

      controller.isObscured = false;
      expect(controller.isObscured, isFalse);
      expect(controller.maskedText, '•••');
      expect(
        controller.textEditingController.value,
        const TextEditingValue(
          text: 'a😀b',
          selection: TextSelection.collapsed(offset: 3),
        ),
      );

      controller.isObscured = true;
      expectState(controller, 'a😀b', 2);
    });

    test('keeps the editing correct while the text is visible', () {
      final controller = create(text: '😀b')..isObscured = false;
      select(controller, 2);
      controller
        ..insertText('😎')
        ..insertText('•');
      expect(controller.textEditingController.text, '😀😎•b');
      controller.deleteBackward();
      expectState(controller..isObscured = true, '😀😎b', 2);
    });

    test('does nothing without a change', () {
      final controller = create(text: 'ab');
      select(controller, 0, 1);
      controller.isObscured = true;
      expect(controller.textEditingController.selection.end, 1);
    });
  });

  group('useBytes', () {
    test('gives UTF-8 and wipes it', () {
      final controller = create(text: 'пa😀');
      late Uint8List leaked;
      final result = controller.useBytes((bytes) {
        leaked = bytes;
        return utf8.decode(bytes);
      });
      expect(result, 'пa😀');
      expect(leaked, hasLength(7));
      expect(leaked, everyElement(0));
      expectState(controller, 'пa😀', 3);
    });

    test('wipes after an error', () {
      late Uint8List leaked;
      expect(
        () => create(text: 'ab').useBytes<void>((bytes) {
          leaked = bytes;
          throw StateError('');
        }),
        throwsStateError,
      );
      expect(leaked, [0, 0]);
    });

    test('waits for a future', () async {
      for (final fails in [false, true]) {
        final completer = Completer<int>();
        late Uint8List leaked;
        final result = create(text: 'ab').useBytes((bytes) {
          leaked = bytes;
          return completer.future;
        });
        await pumpEventQueue();
        expect(leaked, utf8.encode('ab'));

        if (fails) {
          completer.completeError(StateError(''));
          await expectLater(result, throwsStateError);
        } else {
          completer.complete(1);
          expect(await result, 1);
        }
        await pumpEventQueue();
        expect(leaked, [0, 0]);
      }
    });
  });

  group('platform', () {
    test('gets only the number of code points before the caret', () {
      final controller = create(text: 'a😀b')
        ..showKeyboard()
        ..insertText('c');
      select(controller, 1);
      expect(platform.calls, ['show 3', 'length 4', 'length 1']);
    });

    test('gets the real length after every input', () {
      // The native side counts on its own and does not know the selection.
      final controller = create(text: 'abc')..showKeyboard();
      select(controller, 1, 3);
      platform.calls.clear();
      controller
        ..insertText('xy')
        ..deleteBackward();
      select(controller, 0);
      controller
        ..deleteBackward()
        ..deleteCodePoints(2);
      expect(platform.calls, [
        'length 3',
        'length 2',
        'length 0',
        'length 0',
        'length 0',
      ]);
    });

    test('hears nothing about the input of a hidden keyboard', () {
      create(text: 'abc')
        ..insertText('d')
        ..deleteBackward();
      expect(platform.calls, isEmpty);
    });

    test('is not notified when the length stays the same', () {
      create(text: 'ab')
        ..showKeyboard()
        ..text = 'cd'
        ..isObscured = false;
      expect(platform.calls, ['show 2']);
    });

    test('is notified when the length returns to the initial one', () {
      create(text: 'ab')
        ..showKeyboard()
        ..text = 'abc'
        ..text = 'ab';
      expect(platform.calls, ['show 2', 'length 3', 'length 2']);
    });

    test('is notified only while the keyboard is requested', () {
      create(text: 'ab')
        ..text = 'abc'
        ..showKeyboard()
        ..hideKeyboard()
        ..text = 'x';
      expect(platform.calls, ['show 3', 'hide']);
    });

    test('distinguishes the fields', () {
      create().showKeyboard();
      final first = platform.activeFieldId;
      create().showKeyboard();
      expect(platform.activeFieldId, isNot(first));
    });
  });

  test('leaves the text in the field on unsupported platforms', () {
    KeyboardPlatform.instance = null;
    final controller = create(text: 'ab');
    expect(controller.textEditingController.text, 'ab');
    controller.textEditingController.text = 'a•';
    expect(controller.text, 'a•');
    expect(controller.isObscured, isTrue);
  });

  test('submit happens while the text is still there', () {
    String? submitted;
    late SafeKeyboardEditingController controller;
    controller = create(onSubmitted: () => submitted = controller.text);
    controller
      ..insertText('a')
      ..insertText('b')
      ..submit();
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
