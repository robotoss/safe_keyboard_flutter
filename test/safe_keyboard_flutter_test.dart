import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter/safe_keyboard_flutter.dart';
import 'package:safe_keyboard_flutter/src/platform/keyboard_platform.dart';

import 'fake_keyboard_platform.dart';

void main() {
  SafeKeyboardEditingController createController([String? text]) {
    final controller = SafeKeyboardEditingController(
      text: text,
      textEditingController: TextEditingController(),
      focusNode: FocusNode(),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  Widget field(
    SafeKeyboardEditingController controller, {
    bool readOnly = false,
    Key? key,
  }) => SafeKeyboardFlutter(
    key: key,
    controller: controller,
    child: TextField(
      controller: controller.textEditingController,
      focusNode: controller.focusNode,
      readOnly: readOnly,
      obscureText: controller.isObscured,
    ),
  );

  Widget app(List<Widget> children) => MaterialApp(
    home: Scaffold(body: Column(children: children)),
  );

  /// Runs the zero timer and the platform message round trip.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
  }

  testWidgets('never sends the text through the Flutter input channel', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final controller = createController('SECRET');
    await tester.pumpWidget(app([field(controller)]));

    await tester.tap(find.byType(TextField));
    await settle(tester);
    platform.client!.insertText('!');
    await settle(tester);

    expect(controller.text, 'SECRET!');
    expect(find.text('•••••••'), findsOneWidget);

    controller.isObscured = false;
    await tester.pumpWidget(app([field(controller)]));
    await tester.tap(find.byType(TextField));
    await settle(tester);
    expect(find.text('SECRET!'), findsOneWidget);
    expect(tester.testTextInput.log.map((call) => call.method).toSet(), {
      'TextInput.clearClient',
    });
  });

  testWidgets('submits the real text with any obscuring character', (
    tester,
  ) async {
    final platform = installFakePlatform();
    String? submitted;
    late final SafeKeyboardEditingController controller;
    controller = SafeKeyboardEditingController(
      textEditingController: TextEditingController(),
      focusNode: FocusNode(),
      onSubmitted: () => submitted = controller.text,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      app([
        SafeKeyboardFlutter(
          controller: controller,
          child: TextField(
            controller: controller.textEditingController,
            focusNode: controller.focusNode,
            obscureText: true,
            obscuringCharacter: '*',
          ),
        ),
      ]),
    );
    await tester.tap(find.byType(TextField));
    await settle(tester);

    for (final character in ['п', '*', '•', '1']) {
      platform.client!.insertText(character);
      await tester.pump();
    }
    final editable = tester.renderObject<RenderEditable>(
      find.byElementPredicate((e) => e.renderObject is RenderEditable).last,
    );
    expect(editable.text!.toPlainText(), '****');

    platform.client!.submit();
    await settle(tester);
    expect(submitted, 'п*•1');
  });

  /// Emulates the clipboard and returns the texts copied to it.
  List<String> installClipboard(WidgetTester tester, String text) {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.getData':
            return {'text': text};
          case 'Clipboard.hasStrings':
            return {'value': true};
          case 'Clipboard.setData':
            copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    return copied;
  }

  for (final isSupported in [true, false]) {
    testWidgets(
      'pastes from the menu of the field, supported: $isSupported',
      (tester) async {
        if (isSupported) installFakePlatform();
        installClipboard(tester, 'pasted\n');
        final controller = createController();
        // As on a real iPhone.
        tester.platformDispatcher.supportsShowingSystemContextMenu = true;
        addTearDown(
          tester.platformDispatcher.resetSupportsShowingSystemContextMenu,
        );
        await tester.pumpWidget(app([field(controller)]));

        await tester.longPress(find.byType(TextField));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Paste'));
        await tester.pumpAndSettle();

        expect(controller.text, 'pasted');
        expect(find.text('Paste'), findsNothing);
      },
      variant: TargetPlatformVariant({
        TargetPlatform.android,
        if (isSupported) TargetPlatform.iOS,
      }),
    );
  }

  testWidgets('pastes over the selected text', (tester) async {
    final platform = installFakePlatform();
    installClipboard(tester, 'XY');
    final controller = createController('abcd');
    await tester.pumpWidget(app([field(controller)]));

    await tester.longPress(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Cut'), findsNothing);
    controller.textEditingController.selection = const TextSelection(
      baseOffset: 1,
      extentOffset: 3,
    );
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(controller.text, 'aXYd');

    platform.client!.insertText('!');
    expect(controller.text, 'aXY!d');
  });

  testWidgets('hides the menu and follows the caret while typing', (
    tester,
  ) async {
    final platform = installFakePlatform();
    installClipboard(tester, 'x');
    final controller = createController('ab');
    await tester.pumpWidget(
      app([SizedBox(width: 100, child: field(controller))]),
    );
    await tester.longPress(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);

    platform.client!.insertText('c' * 50);
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsNothing);
    final position = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(EditableText),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(position.pixels, closeTo(position.maxScrollExtent, 2));

    controller.textEditingController.selection = const TextSelection.collapsed(
      offset: 1,
    );
    platform.client!.deleteBackward();
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(0, 1));
  });

  testWidgets('hides the menu after a single character', (tester) async {
    final platform = installFakePlatform();
    installClipboard(tester, 'x');
    await tester.pumpWidget(app([field(createController('ab'))]));
    await tester.longPress(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);

    platform.client!.insertText('c');
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsNothing);
  });

  testWidgets('keeps the menu while only the selection changes', (
    tester,
  ) async {
    installFakePlatform();
    installClipboard(tester, 'x');
    final controller = createController('abc');
    await tester.pumpWidget(app([field(controller)]));
    await tester.longPress(find.byType(TextField));
    await tester.pumpAndSettle();
    controller.textEditingController.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 1,
    );
    await tester.pumpAndSettle();
    expect(find.text('Paste'), findsOneWidget);
  });

  testWidgets('copies and cuts the real text only while it is visible', (
    tester,
  ) async {
    installFakePlatform();
    final copied = installClipboard(tester, '');
    final controller = createController('abcd')..isObscured = false;
    await tester.pumpWidget(app([field(controller)]));
    await tester.longPressAt(
      tester.getTopLeft(find.byType(EditableText)) + const Offset(5, 5),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cut'));
    await tester.pumpAndSettle();

    expect(copied, ['abcd']);
    expect(controller.text, isEmpty);
  });

  testWidgets(
    'leaves Backspace of an iOS hardware keyboard to the native view',
    (tester) async {
      installFakePlatform();
      installClipboard(tester, 'xy');
      final controller = createController('ab');
      await tester.pumpWidget(app([field(controller)]));
      controller.focusNode.requestFocus();
      await settle(tester);

      for (final modifier in [
        null,
        LogicalKeyboardKey.shiftLeft,
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.metaLeft,
      ]) {
        if (modifier != null) await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        if (modifier != null) await tester.sendKeyUpEvent(modifier);
      }
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      expect(controller.text, 'ab');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await settle(tester);
      expect(controller.text, 'axyb');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('gives the Flutter input back to an ordinary field', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final controller = createController('ab');
    final other = FocusNode();
    final text = TextEditingController();
    addTearDown(other.dispose);
    addTearDown(text.dispose);
    await tester.pumpWidget(
      app([field(controller), TextField(focusNode: other, controller: text)]),
    );

    for (var i = 0; i < 2; i++) {
      controller.focusNode.requestFocus();
      await settle(tester);
      expect(platform.isShown, isTrue);
      expect(tester.testTextInput.isVisible, isFalse);

      other.requestFocus();
      await settle(tester);
      expect(platform.isShown, isFalse);
      expect(tester.testTextInput.isVisible, isTrue);
      tester.testTextInput.enterText('typed $i');
      expect(text.text, 'typed $i');
      expect(controller.text, 'ab');
    }
  });

  testWidgets('gives the Flutter input back when it is removed', (
    tester,
  ) async {
    installFakePlatform();
    final controller = createController();
    await tester.pumpWidget(app([field(controller)]));
    controller.focusNode.requestFocus();
    await settle(tester);

    await tester.pumpWidget(app([const TextField(autofocus: true)]));
    await settle(tester);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('does not open the keyboard of a readOnly field', (tester) async {
    final platform = installFakePlatform();
    final controller = createController('ab');
    await tester.pumpWidget(app([field(controller, readOnly: true)]));
    await tester.tap(find.byType(TextField));
    await settle(tester);
    expect(controller.focusNode.hasFocus, isTrue);
    expect(platform.isShown, isFalse);
  });

  testWidgets('shows the keyboard only after Flutter released its own', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final controller = createController();
    final order = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      (call) async {
        order.add('${call.method}, shown: ${platform.isShown}');
        return null;
      },
    );
    await tester.pumpWidget(app([field(controller)]));

    controller.focusNode.requestFocus();
    await settle(tester);

    expect(order, ['TextInput.clearClient, shown: false']);
    expect(platform.calls, ['show 0']);
  });

  testWidgets('hides the keyboard when the field loses focus', (tester) async {
    final platform = installFakePlatform();
    final controller = createController();
    await tester.pumpWidget(app([field(controller)]));
    controller.focusNode.requestFocus();
    await settle(tester);

    platform.client!.submit();
    await settle(tester);

    expect(platform.isShown, isFalse);
    expect(controller.focusNode.hasFocus, isFalse);
  });

  testWidgets('does not show the keyboard if the focus is lost meanwhile', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final controller = createController();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.textInput,
      (call) async {
        controller.focusNode.unfocus();
        await null;
        return null;
      },
    );
    await tester.pumpWidget(app([field(controller)]));

    controller.focusNode.requestFocus();
    await settle(tester);

    expect(platform.calls, isNot(contains(startsWith('show'))));
  });

  testWidgets('hands the keyboard over to another secure field', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final first = createController();
    final second = createController();
    await tester.pumpWidget(app([field(first), field(second)]));

    first.focusNode.requestFocus();
    await settle(tester);
    second.focusNode.requestFocus();
    await settle(tester);

    expect(platform.isShown, isTrue);
    expect(platform.client, second);
    expect(platform.calls, ['show 0', 'show 0']);
  });

  testWidgets('hides the keyboard after another secure field is removed', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final first = createController();
    final second = createController();
    await tester.pumpWidget(app([field(second), field(first)]));
    second.focusNode.requestFocus();
    await settle(tester);

    await tester.pumpWidget(app([field(second)]));
    await settle(tester);
    expect(platform.isShown, isTrue);

    second.focusNode.unfocus();
    await settle(tester);
    expect(platform.isShown, isFalse);
  });

  testWidgets('brings back a dismissed keyboard on tap', (tester) async {
    final platform = installFakePlatform();
    final controller = createController();
    await tester.pumpWidget(app([field(controller)]));
    await tester.tap(find.byType(TextField));
    await settle(tester);
    platform.calls.clear();

    await tester.tap(find.byType(TextField));
    await settle(tester);

    expect(platform.calls, contains('show 0'));
  });

  testWidgets('hides the keyboard when the widget is removed', (tester) async {
    final platform = installFakePlatform();
    final controller = createController();
    await tester.pumpWidget(app([field(controller)]));
    controller.focusNode.requestFocus();
    await settle(tester);

    await tester.pumpWidget(const SizedBox());
    expect(platform.isShown, isFalse);

    // ignore: invalid_use_of_protected_member
    expect(controller.focusNode.hasListeners, isFalse);
    // ignore: invalid_use_of_protected_member
    expect(controller.hasListeners, isFalse);
  });

  testWidgets('switches to a new controller', (tester) async {
    final platform = installFakePlatform();
    final first = createController();
    final second = createController();
    await tester.pumpWidget(app([field(first)]));
    first.focusNode.requestFocus();
    await settle(tester);

    await tester.pumpWidget(app([field(second)]));
    await settle(tester);
    expect(platform.isShown, isFalse);

    // ignore: invalid_use_of_protected_member
    expect(first.hasListeners, isFalse);
    // ignore: invalid_use_of_protected_member
    expect(second.hasListeners, isTrue);

    second.focusNode.requestFocus();
    await settle(tester);
    expect(platform.client, second);

    platform.calls.clear();
    first.focusNode.notifyListeners();
    await settle(tester);
    expect(platform.calls, isEmpty);
  });

  testWidgets('shows the keyboard for a new controller that has focus', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final first = createController();
    final second = createController();
    await tester.pumpWidget(
      app([field(first), TextField(focusNode: second.focusNode)]),
    );
    second.focusNode.requestFocus();
    await settle(tester);
    expect(platform.isShown, isFalse);

    await tester.pumpWidget(
      app([
        SafeKeyboardFlutter(controller: second, child: const SizedBox()),
        TextField(focusNode: second.focusNode),
      ]),
    );
    await settle(tester);
    expect(platform.client, second);
  });

  testWidgets('keeps the keyboard when rebuilt with the same controller', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final controller = createController();
    await tester.pumpWidget(app([field(controller)]));
    controller.focusNode.requestFocus();
    await settle(tester);
    platform.calls.clear();

    await tester.pumpWidget(app([field(controller)]));
    await settle(tester);

    expect(platform.calls, isEmpty);
  });

  testWidgets('leaves the field alone on unsupported platforms', (
    tester,
  ) async {
    expect(KeyboardPlatform.instance, isNull);
    expect(SafeKeyboardFlutter.isSupported, isFalse);
    final controller = createController();
    await tester.pumpWidget(app([field(controller)]));

    await tester.enterText(find.byType(TextField), 'typed');
    await settle(tester);

    expect(controller.text, 'typed');
  });

  group('maxLength', () {
    Future<SafeKeyboardEditingController> pumpField(
      WidgetTester tester, {
      String? text,
      int? maxLength = 4,
      MaxLengthEnforcement? enforcement,
      List<TextInputFormatter>? inputFormatters,
      ValueChanged<String>? onChanged,
      bool isObscured = true,
    }) async {
      final controller = createController(text)..isObscured = isObscured;
      await tester.pumpWidget(
        app([
          SafeKeyboardFlutter(
            controller: controller,
            child: TextField(
              controller: controller.textEditingController,
              focusNode: controller.focusNode,
              obscureText: isObscured,
              maxLength: maxLength,
              maxLengthEnforcement: enforcement,
              inputFormatters: inputFormatters,
              onChanged: onChanged,
            ),
          ),
        ]),
      );
      await tester.tap(find.byType(TextField));
      await settle(tester);
      return controller;
    }

    testWidgets('limits typed text', (tester) async {
      final platform = installFakePlatform();
      final changes = <String>[];
      final controller = await pumpField(tester, onChanged: changes.add);
      for (final character in 'п😀cde'.characters) {
        platform.client!.insertText(character);
      }
      await tester.pump();

      expect(controller.text, 'п😀cd');
      expect(find.text('4/4'), findsOneWidget);
      expect(changes, ['•', '••', '•••', '••••']);
      // The native side has counted the rejected character.
      expect(platform.calls.skip(1), [
        'length 1',
        'length 2',
        'length 3',
        'length 4',
        'length 4',
      ]);

      platform.client!.deleteBackward();
      platform.client!.insertText('xyz');
      expect(controller.text, 'п😀cx');
    });

    testWidgets('keeps the text after the caret', (tester) async {
      final platform = installFakePlatform();
      final controller = await pumpField(tester, text: 'abcd');
      controller.textEditingController.selection = const TextSelection(
        baseOffset: 1,
        extentOffset: 3,
      );
      platform.client!.insertText('123');
      expect(controller.text, 'a12d');

      controller.textEditingController.selection =
          const TextSelection.collapsed(offset: 1);
      platform.client!.insertText('4');
      expect(controller.text, 'a12d');
      expect(controller.textEditingController.selection.end, 1);
    });

    testWidgets('leaves a longer text alone', (tester) async {
      final platform = installFakePlatform();
      final controller = await pumpField(tester, text: 'abcdef');
      platform.client!.insertText('g');
      expect(controller.text, 'abcdef');
      platform.client!.deleteBackward();
      expect(controller.text, 'abcde');
    });

    testWidgets('counts visible text as the user sees it', (tester) async {
      final platform = installFakePlatform();
      final controller = await pumpField(
        tester,
        text: 'ac',
        maxLength: 3,
        isObscured: false,
      );
      controller.textEditingController.selection =
          const TextSelection.collapsed(offset: 1);
      const family = '👨‍👩‍👧';
      platform.client!.insertText('${family}b');
      expect(controller.text, 'a${family}c');
      platform.client!.insertText('b');
      expect(controller.text, 'a${family}c');
    });

    for (final (name, maxLength, enforcement) in [
      ('is not set', null, null),
      ('is only counted', 2, MaxLengthEnforcement.none),
      ('is TextField.noMaxLength', TextField.noMaxLength, null),
    ]) {
      testWidgets('does not limit the text if it $name', (tester) async {
        final platform = installFakePlatform();
        final controller = await pumpField(
          tester,
          maxLength: maxLength,
          enforcement: enforcement,
        );
        platform.client!.insertText('abc');
        expect(controller.text, 'abc');
      });
    }

    testWidgets('can be set with a formatter, others are ignored', (
      tester,
    ) async {
      final platform = installFakePlatform();
      final controller = await pumpField(
        tester,
        maxLength: null,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(null),
          LengthLimitingTextInputFormatter(1),
        ],
      );
      platform.client!.insertText('ab');
      expect(controller.text, 'a');
    });

    testWidgets('limits pasted text', (tester) async {
      installFakePlatform();
      installClipboard(tester, '123456');
      final changes = <String>[];
      final controller = await pumpField(
        tester,
        text: 'a',
        onChanged: changes.add,
      );
      await tester.longPress(find.byType(TextField));
      await tester.pumpAndSettle();
      controller.textEditingController.selection =
          const TextSelection.collapsed(offset: 1);
      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();
      expect(controller.text, 'a123');
      expect(changes, ['••••']);
    });
  });

  testWidgets('onChanged hears only about the input of the user', (
    tester,
  ) async {
    final platform = installFakePlatform();
    final changes = <String>[];
    final controller = createController('ab');
    Widget build() => app([
      SafeKeyboardFlutter(
        controller: controller,
        child: TextFormField(
          controller: controller.textEditingController,
          focusNode: controller.focusNode,
          autofillHints: const [],
          onChanged: changes.add,
        ),
      ),
    ]);
    await tester.pumpWidget(build());
    await tester.tap(find.byType(TextFormField));
    await settle(tester);

    platform.client!.insertText('c');
    platform.client!.deleteCodePoints(1);
    platform.client!.deleteBackward();
    platform.client!.deleteBackward();
    expect(changes, ['•••', '••', '•', '']);
    platform.client!.deleteBackward();
    platform.client!.selectAll();
    controller
      ..text = 'new'
      ..clear();
    expect(changes, hasLength(4));

    controller.isObscured = false;
    platform.client!.insertText('d');
    expect(changes.last, 'd');
  });

  testWidgets('complains about a field without autofillHints', (tester) async {
    for (final isSupported in [true, false]) {
      if (isSupported) {
        installFakePlatform();
      } else {
        KeyboardPlatform.instance = null;
      }
      final controller = createController();
      await tester.pumpWidget(
        app([
          SafeKeyboardFlutter(
            key: UniqueKey(),
            controller: controller,
            child: TextFormField(
              controller: controller.textEditingController,
              focusNode: controller.focusNode,
            ),
          ),
        ]),
      );
      await tester.tap(find.byType(TextFormField));
      await settle(tester);
      expect(
        tester.takeException(),
        isSupported
            ? isFlutterError.having(
                (error) => error.message,
                'message',
                contains('autofillHints: const []'),
              )
            : isNull,
      );
    }
  });

  group('autofill', () {
    Widget passwordField(
      SafeKeyboardEditingController controller, {
      Iterable<String> hints = const [AutofillHints.password],
      double top = 0,
    }) => app([
      SizedBox(height: top),
      SafeKeyboardFlutter(
        controller: controller,
        child: TextField(
          controller: controller.textEditingController,
          focusNode: controller.focusNode,
          autofillHints: hints,
        ),
      ),
    ]);

    testWidgets('is off without the hint', (tester) async {
      final platform = installFakePlatform();
      final controller = createController();
      for (final hints in [
        <String>[],
        [AutofillHints.newPassword],
      ]) {
        await tester.pumpWidget(passwordField(controller, hints: hints));
        await tester.tap(find.byType(TextField));
        await settle(tester);
        expect(platform.isShown, isTrue);
        expect(platform.autofillFrame, isNull);
      }
      expect(platform.calls, isNot(contains('frame')));
    });

    testWidgets('knows where the field is', (tester) async {
      final platform = installFakePlatform();
      final controller = createController();
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      Rect frame() {
        final rect = tester.getRect(find.byType(EditableText));
        return Rect.fromLTRB(
          rect.left * 2,
          rect.top * 2,
          rect.right * 2,
          rect.bottom * 2,
        );
      }

      await tester.pumpWidget(passwordField(controller, top: 10));
      await tester.tap(find.byType(TextField));
      await settle(tester);
      expect(platform.isShown, isTrue);
      expect(platform.autofillFrame, frame());

      await tester.pump();
      platform.calls.clear();
      await tester.pump();
      expect(platform.calls, isEmpty);

      await tester.pumpWidget(passwordField(controller, top: 50));
      await tester.pump();
      expect(platform.calls, ['frame']);
      expect(platform.autofillFrame, frame());

      controller.hideKeyboard();
      platform.calls.clear();
      await tester.pumpWidget(passwordField(controller, top: 70));
      await tester.pump();
      expect(platform.calls, isEmpty);
    });

    testWidgets('does not outlive the field', (tester) async {
      final platform = installFakePlatform();
      final controller = createController();
      await tester.pumpWidget(passwordField(controller));
      await tester.tap(find.byType(TextField));
      await settle(tester);
      await tester.pumpWidget(const SizedBox());

      expect(controller.field, isNull);
      controller.showKeyboard();
      expect(platform.autofillFrame, isNull);
    });

    testWidgets('follows the controller to another widget', (tester) async {
      installFakePlatform();
      final first = createController();
      final second = createController();
      await tester.pumpWidget(app([field(first, key: UniqueKey())]));
      await tester.pumpWidget(app([field(first, key: UniqueKey())]));
      expect(first.field, isNotNull);

      const key = ValueKey('same');
      await tester.pumpWidget(app([field(first, key: key)]));
      await tester.pumpWidget(app([field(second, key: key)]));
      expect(first.field, isNull);
      expect(second.field, isNotNull);
    });
  });
}
