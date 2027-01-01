import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/screens/friends/friend_chat_screen.dart';
import 'package:moodiary/services/realtime_notifications.dart';
import 'package:moodiary/utils/in_app_notifications.dart';
import 'package:moodiary/widgets/folding.dart';

import 'laptop/support.dart';

const _phone = Size(375, 812);

void _message(String text, {String chat = 'Priya'}) =>
    RealtimeNotifications.instance.handleNotification({
      'type': 'friend_message',
      'friendshipId': chat,
      'text': text,
      'from': {'id': 'u-$chat', 'name': '$chat Nair'},
    });

void main() {
  tearDown(InAppNotifications.instance.clear);

  testLaptop('several messages from one person share a pop-up', (tester) async {
    await pumpApp(tester, size: _phone);
    for (final text in ['One', 'Two', 'Three']) {
      _message(text);
      await tester.pump();
    }
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    expect(find.text('3'), findsOneWidget);
    expect(InAppNotifications.instance.waiting.value, 3);

    await tester.tap(find.text('Three'));
    await settle(tester);
    expect(find.byType(FriendChatScreen), findsOneWidget);
    expect(InAppNotifications.instance.waiting.value, 0);

    // This chat is open now, so its messages need no pop-up.
    _message('Four');
    await tester.pump();
    expect(InAppNotifications.instance.waiting.value, 0);
  });

  testLaptop('news leaves by itself, and a problem stays until closed', (
    tester,
  ) async {
    await pumpApp(tester, size: _phone);
    var tries = 0;
    _message('Hello');
    showProblem('Could not save.', retry: () => tries++);
    await settle(tester);
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    expect(find.text('Hello'), findsNothing);
    expect(find.text('Could not save.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(tries, 1);
    expect(find.text('Could not save.'), findsNothing);
  });

  testLaptop('good news leaves after four seconds, or eight with Undo', (
    tester,
  ) async {
    await pumpApp(tester, size: _phone);
    for (final (undo, seconds) in [(null, 4), (() {}, 8)]) {
      showDone('Saved.', undo: undo);
      await tester.pump();
      await tester.pump(Duration(seconds: seconds - 1));
      expect(find.text('Saved.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.text('Saved.'), findsNothing);
    }
  });

  testLaptop('with a screen reader, Undo waits and can be closed', (
    tester,
  ) async {
    await pumpApp(tester, size: _phone);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          accessibleNavigation: true,
          disableAnimations: true,
        );
    await tester.pump();
    showDone('Saved.', undo: () {});
    await settle(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Saved.'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(find.text('Saved.'), findsNothing);

    showDone('Saved.');
    await settle(tester);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text('Saved.'), findsNothing);
  });

  testLaptop('clear takes every message away', (tester) async {
    await pumpApp(tester, size: _phone);
    _message('Hello');
    showProblem('Could not save.');
    await settle(tester);
    InAppNotifications.instance.clear();
    await settle(tester);
    expect(find.text('Hello'), findsNothing);
    expect(find.text('Could not save.'), findsNothing);
  });

  testWidgets('a removed item folds away, and comes back in its place', (
    tester,
  ) async {
    Future<void> show(List<String> items) => tester.pumpWidget(
      MaterialApp(
        home: ListView(
          children: [
            Folding(
              children: [
                for (final item in items)
                  SizedBox(key: ValueKey(item), height: 50, child: Text(item)),
              ],
            ),
          ],
        ),
      ),
    );
    double top(String item) => tester.getTopLeft(find.text(item)).dy;

    await show(['a', 'b', 'c']);
    await show(['a', 'c']);
    await tester.pump(const Duration(milliseconds: 80));
    expect(top('c'), allOf(greaterThan(50), lessThan(100)));

    // Back before it is gone.
    await show(['a', 'b', 'c']);
    await tester.pumpAndSettle();
    expect([top('a'), top('b'), top('c')], [0, 50, 100]);

    await show(['c']);
    await tester.pumpAndSettle();
    expect(find.text('b'), findsNothing);
    expect(top('c'), 0);
    await show(['a', 'b', 'c']);
    await tester.pumpAndSettle();
    expect([top('a'), top('b'), top('c')], [0, 50, 100]);
    expect(tester.takeException(), isNull);
  });
}
