import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/screens/journal/journal_screen.dart';

import 'support.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [1024.0, 1440.0]) {
      testLaptop('Home shows the day and the companion '
          '(${width.round()}, ${brightness.name})', (tester) async {
        await pumpApp(tester, size: Size(width, 900), brightness: brightness);
        for (final text in [
          'Terrible',
          'Excellent',
          'Drink water',
          '15 points',
          '0 of 3 done',
          'A quiet evening',
          'You kept going this week.',
          'Look at my week',
          'Dreamer',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        // Tasks and journal sit side by side only where both fit.
        final sameRow =
            tester.getTopLeft(find.text("Today's tasks")).dy ==
            tester.getTopLeft(find.text('Journal').last).dy;
        expect(sameRow, width >= 1280);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testLaptop('a day with only tasks has an empty face', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    expect(find.bySemanticsLabel(RegExp(r'day: Good$')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'day: no mood logged$')),
      findsNWidgets(6),
    );
  });

  testLaptop('an unsent message survives a change of layout', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    await tester.enterText(find.byType(TextField), 'Not sent yet');
    await resize(tester, const Size(800, 900));
    expect(find.text('Not sent yet'), findsNothing);
    await resize(tester, const Size(1440, 900));
    expect(find.text('Not sent yet'), findsOneWidget);
  });

  testLaptop('a task opens in a dialog and can be marked as done', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1440, 900));
    await tester.tap(find.text('Drink water'));
    await settle(tester);
    final window = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(Material),
    );
    expect(tester.getSize(window.first).width, lessThan(500));
    await tester.tap(find.text('Mark as done'));
    await settle(tester);
    expect(find.text('1 of 3 done'), findsOneWidget);
  });

  testLaptop('tasks finished on another device count here too', (tester) async {
    finishedToday.add({'title': 'Finished on my phone', 'points': 20});
    await pumpApp(tester, size: const Size(1440, 900));
    expect(find.text('Finished on my phone'), findsOneWidget);
    expect(find.text('1 of 3 done'), findsOneWidget);
    expect(find.text('20 points today'), findsOneWidget);

    await tester.tap(find.text('Drink water'));
    await settle(tester);
    await tester.tap(find.text('Mark as done'));
    await settle(tester);
    expect(find.text('2 of 3 done'), findsOneWidget);
    expect(find.text('30 points today'), findsOneWidget);

    await tester.tap(find.text('Finished on my phone'));
    await settle(tester);
    await tester.tap(find.text('Mark as not done'));
    await settle(tester);
    expect(find.text('1 of 3 done'), findsOneWidget);
    expect(find.text('10 points today'), findsOneWidget);
  });

  testLaptop('a task that fails to save is not shown as done', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    sendingFails = true;
    await tester.tap(find.text('Drink water'));
    await settle(tester);
    await tester.tap(find.text('Mark as done'));
    await settle(tester);
    expect(find.text('0 of 3 done'), findsOneWidget);
    expect(find.textContaining('Could not save the task'), findsOneWidget);
  });

  testLaptop('writing an entry opens a blank page in Journal', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    await tester.tap(find.byTooltip("Write today's entry"));
    await settle(tester);
    expect(find.byType(JournalScreen), findsOneWidget);
    expect(find.text('Write about your day'), findsOneWidget);
    expect(find.byTooltip('Save entry'), findsOneWidget);
  });

  testLaptop('a new person sees what to do next', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    expect(find.text('Write your first entry'), findsOneWidget);
    expect(find.textContaining('to unlock insights'), findsOneWidget);
    expect(find.text('Tell me a motivational quote.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, newPerson: true);
}
