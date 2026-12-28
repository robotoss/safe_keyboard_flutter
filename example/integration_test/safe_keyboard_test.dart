import 'package:flutter/material.dart';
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
}
