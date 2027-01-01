import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/screens/auth/reset_password_screen.dart';
import 'package:moodiary/widgets/code_field.dart';

void main() {
  testWidgets('a code fills one box per digit and can be deleted', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: ResetPasswordScreen(initialEmail: 'sam@example.com'),
      ),
    );
    Finder digit(String value) =>
        find.descendant(of: find.byType(CodeField), matching: find.text(value));
    final input = find.descendant(
      of: find.byType(CodeField),
      matching: find.byType(TextField),
    );
    expect(
      tester.getSemantics(input),
      isSemantics(label: 'Code, 6 digits', isTextField: true),
    );

    await tester.enterText(input, '12 34x');
    await tester.pumpAndSettle();
    for (final value in ['1', '2', '3', '4']) {
      expect(digit(value), findsOneWidget);
    }
    expect(find.text('New password'), findsNothing);

    // Pasted with a space and one digit too many.
    await tester.enterText(input, '123 4567');
    await tester.pumpAndSettle();
    expect(digit('6'), findsOneWidget);
    expect(digit('7'), findsNothing);
    expect(find.text('New password'), findsOneWidget);

    await tester.tap(input);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pumpAndSettle();
    expect(digit('6'), findsNothing);
    expect(digit('5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
