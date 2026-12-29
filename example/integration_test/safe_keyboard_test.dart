import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:safe_keyboard_flutter/safe_keyboard_flutter.dart';
import 'package:safe_keyboard_flutter_example/pages/login_page.dart';

/// Needs a device or an emulator with the on-screen keyboard enabled.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const login = Key('login');
  const password = Key('password');
  const pin = Key('pin');

  bool isKeyboardVisible(WidgetTester tester) =>
      tester.view.viewInsets.bottom > 0;

  Future<void> waitForKeyboard(WidgetTester tester, bool isVisible) async {
    final stopwatch = Stopwatch()..start();
    while (isKeyboardVisible(tester) != isVisible) {
      if (stopwatch.elapsed > const Duration(seconds: 10)) {
        fail('The keyboard has not become ${isVisible ? 'visible' : 'hidden'}');
      }
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Catches a late message that would revert the state.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(isKeyboardVisible(tester), isVisible);
  }

  SafeKeyboardEditingController controllerOf(WidgetTester tester, Key key) =>
      tester
          .widget<SafeKeyboardFlutter>(
            find.ancestor(
              of: find.byKey(key),
              matching: find.byType(SafeKeyboardFlutter),
            ),
          )
          .controller;

  Future<void> tap(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
  }

  testWidgets('is supported', (tester) async {
    expect(SafeKeyboardFlutter.isSupported, isTrue);
  });

  testWidgets('follows the focus between all kinds of fields', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));

    await tap(tester, password);
    await waitForKeyboard(tester, true);
    await tap(tester, pin);
    await waitForKeyboard(tester, true);
    await tap(tester, login);
    await waitForKeyboard(tester, true);
    await tap(tester, password);
    await waitForKeyboard(tester, true);

    controllerOf(tester, password).submit();
    await waitForKeyboard(tester, false);
    expect(find.text('Submitted'), findsOneWidget);
  });

  testWidgets('returns after the keyboard was hidden', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tap(tester, password);
    await waitForKeyboard(tester, true);

    controllerOf(tester, password).hideKeyboard();
    await waitForKeyboard(tester, false);
    await tap(tester, password);
    await waitForKeyboard(tester, true);
  });

  testWidgets('hides the keyboard with the page', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tap(tester, pin);
    await waitForKeyboard(tester, true);

    await tester.pumpWidget(const SizedBox());
    await waitForKeyboard(tester, false);
  });

  /// The position of the caret before the character at [offset].
  Offset caretPosition(WidgetTester tester, Key key, int offset) {
    final editable = tester
        .state<EditableTextState>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(EditableText),
          ),
        )
        .renderEditable;
    final caret = editable.getLocalRectForCaret(TextPosition(offset: offset));
    return editable.localToGlobal(caret.center);
  }

  testWidgets('edits at the caret set by a tap', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    final controller = controllerOf(tester, password)..text = 'a😀cdef';
    await tester.pump();
    await tap(tester, password);
    await waitForKeyboard(tester, true);

    // iOS moves the caret only to the edge of a word, so it is set directly.
    if (defaultTargetPlatform == TargetPlatform.android) {
      await tester.tapAt(caretPosition(tester, password, 3));
      await tester.pumpAndSettle();
    } else {
      controller.textEditingController.selection =
          const TextSelection.collapsed(offset: 3);
    }
    expect(controller.textEditingController.selection.end, 3);

    controller.insertText('X');
    controller.insertText('Y');
    expect(controller.text, 'a😀cXYdef');
    controller
      ..deleteBackward()
      ..deleteBackward()
      ..deleteBackward();
    expect(controller.text, 'a😀def');
    expect(controller.textEditingController.text, '•••••');
    expect(controller.textEditingController.selection.end, 2);
  });

  testWidgets('selects, pastes and keeps the keyboard', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    final controller = controllerOf(tester, password)..text = 'old';
    await tester.pump();
    await tap(tester, password);
    await waitForKeyboard(tester, true);
    // Not earlier: Android may refuse to show any keyboard at the moment when
    // it opens its own clipboard window.
    await Clipboard.setData(const ClipboardData(text: 'Пa😀'));

    // Into the empty field.
    controller.clear();
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(password));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(controller.text, 'Пa😀');
    expect(controller.textEditingController.text, '•••');

    // Over a selected part.
    await tester.longPressAt(caretPosition(tester, password, 1));
    await tester.pumpAndSettle();
    controller.textEditingController.selection = const TextSelection(
      baseOffset: 1,
      extentOffset: 2,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(controller.text, 'ППa😀😀');
    expect(isKeyboardVisible(tester), isTrue);

    controller.textEditingController.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 5,
    );
    controller.insertText('n');
    expect(controller.text, 'n');
  });

  testWidgets('shows and hides the text without losing it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    final controller = controllerOf(tester, password)..text = 'Se😀';
    await tester.pump();
    await tap(tester, password);
    await waitForKeyboard(tester, true);

    await tester.tap(find.byIcon(Icons.visibility_off));
    await tester.pumpAndSettle();
    expect(controller.textEditingController.text, 'Se😀');
    controller.insertText('!');
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    expect(controller.textEditingController.text, '••••');
    expect(controller.text, 'Se😀!');
    expect(isKeyboardVisible(tester), isTrue);
  });

  testWidgets('limits the length and reports every change', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tap(tester, pin);
    await waitForKeyboard(tester, true);
    final controller = controllerOf(tester, pin);
    for (var i = 0; i < 10; i++) {
      controller.insertText('$i');
    }
    await tester.pump();
    expect(controller.text, '01234567');
    expect(find.text('Typed: 8'), findsOneWidget);
    expect(find.text('8/8'), findsOneWidget);

    controller.deleteBackward();
    await tester.pump();
    expect(find.text('Typed: 7'), findsOneWidget);
    expect(isKeyboardVisible(tester), isTrue);
  });
}
