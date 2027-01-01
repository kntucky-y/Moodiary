import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/utils/transitions.dart';

void main() {
  testWidgets('tappable cards answer to Tab and Enter', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TapScale(onTap: () => taps++, child: const Text('Card')),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    Actions.invoke(
      tester.element(find.text('Card')),
      const ButtonActivateIntent(),
    );
    await tester.tap(find.text('Card'));
    await tester.pumpAndSettle();
    expect(taps, 3);
  });
}
