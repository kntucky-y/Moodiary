import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/laptop/drafts.dart';
import 'package:moodiary/laptop/laptop_nav.dart';
import 'package:moodiary/screens/app_shell.dart';
import 'package:moodiary/widgets/notification_bell.dart';

import 'support.dart';

const _laptop = Size(1440, 900);
const _phone = Size(375, 812);

Future<void> _open(WidgetTester tester, MoodiaryTab tab) async {
  LaptopNav.instance.open(tab);
  await settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  // In the middle, clear of the glass header and the bar.
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.5);
  await tester.pump();
  await tester.tap(finder.first);
  await settle(tester);
}

Future<void> _press(WidgetTester tester, String tooltip) =>
    _tap(tester, find.byTooltip(tooltip));

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

DateTime _day(int daysAgo) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - daysAgo);
}

/// The day in the month of faces, which opens that month first.
Future<Finder> _dayCell(WidgetTester tester, int daysAgo) async {
  final day = _day(daysAgo);
  if (day.month != DateTime.now().month &&
      find.text('${_months[day.month - 1]} ${day.year}').evaluate().isEmpty) {
    await _press(tester, 'Previous month');
  }
  return find.bySemanticsLabel(
    RegExp('${_months[day.month - 1]} ${day.day}, '),
  );
}

void main() {
  tearDown(Drafts.clear);

  for (final brightness in Brightness.values) {
    for (final width in [1024.0, 1440.0]) {
      testLaptop('the six pages fit (${width.round()}, ${brightness.name})', (
        tester,
      ) async {
        mockLocation(tester);
        await pumpApp(tester, size: Size(width, 900), brightness: brightness);
        for (final (tab, texts) in [
          (MoodiaryTab.calendar, ['No mood yet', 'Mood trend']),
          (MoodiaryTab.resources, ['A calm walk', 'Harbor Clinic']),
          (
            MoodiaryTab.profile,
            ['sam@example.com', 'No public forum posts yet.', 'Log out'],
          ),
          (MoodiaryTab.settings, ['Less motion', 'Delete account']),
        ]) {
          await _open(tester, tab);
          for (final text in texts) {
            expect(find.text(text), findsWidgets, reason: text);
          }
          expect(tester.takeException(), isNull);
        }
        for (final (row, text) in [
          ('Password and security', 'Current password'),
          ('Blocked and muted people', 'Blocked Person'),
          ('Delete account', 'Delete my account'),
        ]) {
          await _tap(tester, find.text(row));
          expect(find.text(text), findsOneWidget);
          await _press(tester, 'Back');
        }
        await _tap(tester, find.byType(NotificationBell));
        expect(find.text('Mika wants to be your buddy'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testLaptop('the month shows moods, and a score for a day with only tasks', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.calendar);
    final tasks = await _dayCell(tester, 1);
    expect(tester.getSemantics(tasks).label, endsWith('tasks only, score 10'));
    await _tap(tester, tasks);
    expect(find.text('No mood yet'), findsOneWidget);
    expect(find.textContaining('10 from tasks'), findsOneWidget);
    final mood = await _dayCell(tester, 2);
    expect(tester.getSemantics(mood).label, endsWith('Good, score 35'));
    await _tap(tester, mood);
    expect(find.text('Good'), findsOneWidget);
    semantics.dispose();
  });

  testLaptop('an unsaved mood asks before another day opens', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.calendar);
    await _tap(tester, await _dayCell(tester, 1));
    await _press(tester, 'Excellent');
    await _tap(tester, find.text('Exercise'));
    expect(Drafts.unsavedMood, isTrue);

    // Another section and back: nothing asks, nothing is lost.
    await _open(tester, MoodiaryTab.forums);
    await _open(tester, MoodiaryTab.calendar);
    expect(find.textContaining('Not saved yet'), findsOneWidget);

    await _tap(tester, await _dayCell(tester, 2));
    await _tap(tester, find.text('Stay'));
    expect(find.text('Excellent'), findsOneWidget);

    // A failed save keeps the day open.
    sendingFails = true;
    await _tap(tester, await _dayCell(tester, 2));
    await _tap(tester, find.text('Save'));
    expect(find.text('Excellent'), findsOneWidget);
    expect(Drafts.unsavedMood, isTrue);
    expect(
      tester.getSemantics(await _dayCell(tester, 1)).label,
      endsWith('tasks only, score 10'),
    );

    sendingFails = false;
    await _press(tester, 'Save mood');
    expect(sent.last, contains('"moodLevel":5,"activities":["Exercise"]'));
    expect(Drafts.unsavedMood, isFalse);
    await _tap(tester, await _dayCell(tester, 2));
    expect(find.text('Stay'), findsNothing);
    expect(find.text('Good'), findsOneWidget);
    semantics.dispose();
  });

  testLaptop('resizing moves an unsaved mood into the sheet and back', (
    tester,
  ) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.calendar);
    await _press(tester, 'Bad');
    await resize(tester, _phone);
    expect(find.byType(BottomSheet), findsOneWidget);
    await _tap(tester, find.text('Rest'));
    await resize(tester, _laptop);
    expect(find.byType(BottomSheet), findsNothing);
    expect(Drafts.mood!.chosen.$1, 2);
    expect(Drafts.mood!.activities, {'Rest'});
    expect(tester.takeException(), isNull);
  });

  testLaptop('closing the sheet on a phone drops the mood', (tester) async {
    await pumpApp(tester, size: _phone);
    await _open(tester, MoodiaryTab.calendar);
    await _tap(tester, find.text('${DateTime.now().day}'));
    await _press(tester, 'Okay');
    expect(Drafts.unsavedMood, isTrue);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(Drafts.mood, isNull);
    await _tap(tester, find.text('${DateTime.now().day}'));
    await _press(tester, 'Okay');
    await _press(tester, 'Save mood');
    expect(sent.last, contains('"moodLevel":3'));
  });

  testLaptop('logging out says what is not saved', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.calendar);
    await _press(tester, 'Bad');
    await _open(tester, MoodiaryTab.profile);
    await _tap(tester, find.text('Log out'));
    expect(find.textContaining('Not saved yet: your mood.'), findsOneWidget);
  });

  testLaptop('clinic details open beside the map', (tester) async {
    mockLocation(tester);
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.resources);
    expect(find.text('Harbor Clinic Street'), findsOneWidget);
    await _tap(tester, find.text('Hill Clinic'));
    expect(find.text('Hill Clinic Street'), findsOneWidget);
    expect(find.text('Harbor Clinic Street'), findsNothing);
    await _press(tester, 'Call');
    expect(find.text('Call Hill Clinic'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    await resize(tester, _phone);
    await resize(tester, _laptop);
    expect(tester.takeException(), isNull);
  });

  testLaptop('a canceled profile edit brings back the saved text', (
    tester,
  ) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.profile);
    await _press(tester, 'Edit profile');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Other');
    await _press(tester, 'Cancel');
    await _press(tester, 'Edit profile');
    expect(find.widgetWithText(TextField, 'Sam'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Bio'), 'New words');
    await _press(tester, 'Save changes');
    expect(sent.last, contains('New words'));
  });

  testLaptop('notifications can be read and deleted with icons', (
    tester,
  ) async {
    await pumpApp(tester, size: _laptop);
    await _tap(tester, find.byType(NotificationBell));
    await _press(tester, 'Mark as read');
    expect(sent.last, contains('POST /api/notifications/n1/read'));
    await _press(tester, 'Delete');
    expect(sent.last, contains('DELETE /api/notifications/n1'));
  });

  testLaptop('blocked people can be unblocked with an icon', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.settings);
    await _tap(tester, find.text('Blocked and muted people'));
    await _press(tester, 'Unblock Blocked Person');
    expect(sent.last, contains('/unblock'));
  });
}
