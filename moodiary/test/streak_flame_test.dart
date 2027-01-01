import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/widgets/streak_flame.dart';

import 'laptop/support.dart';

void main() {
  bool lit(WidgetTester tester) =>
      tester.widget<StreakFlame>(find.byType(StreakFlame)).lit;

  for (final size in const [Size(375, 812), Size(1440, 900)]) {
    final name = size.width.round();
    testLaptop('logging today lights the flame once ($name)', (tester) async {
      await pumpApp(tester, size: size);
      expect(find.text('2-day streak'), findsOneWidget);
      expect(lit(tester), isFalse);

      // In the middle, clear of the glass header.
      await Scrollable.ensureVisible(
        tester.element(find.text('Good')),
        alignment: 0.5,
      );
      await settle(tester);
      moodLoggedToday = true; // What the server says from now on.
      addTearDown(() => moodLoggedToday = false);
      await tester.tap(find.text('Good'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('You showed up again today.'), findsOneWidget);
      expect(find.text('3-day streak'), findsNWidgets(2));
      expect(lit(tester), isTrue);

      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.text('You showed up again today.'), findsNothing);

      await tester.tap(find.text('Okay'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('You showed up again today.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testLaptop('a login on a day already logged shows it lit, without a pop-up', (
    tester,
  ) async {
    moodLoggedToday = true;
    addTearDown(() => moodLoggedToday = false);
    await pumpApp(tester, size: const Size(1440, 900));
    expect(find.text('3-day streak'), findsOneWidget);
    expect(lit(tester), isTrue);
    expect(find.text('50 points today'), findsOneWidget);
    expect(find.text('You showed up again today.'), findsNothing);
  });
}
