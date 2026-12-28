import 'package:flutter/material.dart';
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

  Widget field(SafeKeyboardEditingController controller, {bool? readOnly}) =>
      SafeKeyboardFlutter(
        controller: controller,
        child: TextField(
          controller: controller.textEditingController,
          focusNode: controller.focusNode,
          readOnly: readOnly ?? SafeKeyboardFlutter.isSupported,
          showCursor: true,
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
    expect(find.text('SECRET!'), findsOneWidget);
    expect(tester.testTextInput.log.toString(), isNot(contains('SECRET')));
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
      app([
        field(first),
        TextField(focusNode: second.focusNode, readOnly: true),
      ]),
    );
    second.focusNode.requestFocus();
    await settle(tester);
    expect(platform.isShown, isFalse);

    await tester.pumpWidget(
      app([
        SafeKeyboardFlutter(controller: second, child: const SizedBox()),
        TextField(focusNode: second.focusNode, readOnly: true),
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

  testWidgets('warns about a field that is not readOnly', (tester) async {
    installFakePlatform();
    final messages = <String?>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message);
    try {
      final safe = createController();
      final unsafe = createController();
      await tester.pumpWidget(
        app([field(safe), field(unsafe, readOnly: false), const TextField()]),
      );

      safe.focusNode.requestFocus();
      await settle(tester);
      expect(messages, isEmpty);

      unsafe.focusNode.requestFocus();
      await settle(tester);
      expect(messages.single, contains('readOnly'));
    } finally {
      debugPrint = original;
    }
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
}
