import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter_example/main.dart';

void main() {
  testWidgets('opens the login form from the home page', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(3));
  });
}
