import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/laptop/laptop_nav.dart';
import 'package:moodiary/main.dart';
import 'package:moodiary/screens/app_shell.dart';
import 'package:moodiary/screens/auth/login_screen.dart';
import 'package:moodiary/screens/friends/user_discovery_screen.dart';
import 'package:moodiary/screens/notifications/notifications_screen.dart';
import 'package:moodiary/services/session_store.dart';
import 'package:moodiary/widgets/page_note.dart';

import 'laptop/support.dart';

const _phone = Size(375, 812);
const _laptop = Size(1440, 900);

Future<void> _open(WidgetTester tester, MoodiaryTab tab) async {
  LaptopNav.instance.open(tab);
  await settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.maybeOf(
    tester.element(finder),
  )?.position.ensureVisible(tester.renderObject(finder), alignment: 0.5);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

void main() {
  for (final size in [const Size(320, 568), _phone, _laptop]) {
    final width = size.width.round();

    testLaptop('a failed load is not shown as empty ($width)', (tester) async {
      loadingFails = true;
      await pumpApp(tester, size: size);
      for (final (tab, what, item) in [
        (MoodiaryTab.journal, 'your entries', 'A quiet evening'),
        (MoodiaryTab.buddies, 'your buddies', 'Priya Nair'),
        (MoodiaryTab.forums, 'the forums', 'Tiny habit'),
      ]) {
        loadingFails = true;
        await _open(tester, tab);
        expect(
          find.text('Could not load $what. Check your connection.'),
          findsOneWidget,
        );
        expect(find.textContaining('No entries'), findsNothing);
        expect(find.textContaining('No buddies'), findsNothing);
        expect(find.textContaining('No posts'), findsNothing);

        loadingFails = false;
        await _tap(tester, find.text('Try again'));
        expect(find.byType(LoadFailed), findsNothing);
        expect(find.text(item), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    });

    for (final (name, page) in [
      ('your notifications', const NotificationsScreen()),
      ('suggestions', const UserDiscoveryScreen()),
    ]) {
      testLaptop('$name can be tried again ($width)', (tester) async {
        loadingFails = true;
        await pumpApp(tester, size: size, home: page);
        expect(find.textContaining('Could not load $name'), findsOneWidget);
        loadingFails = false;
        await _tap(tester, find.text('Try again'));
        expect(find.byType(LoadFailed), findsNothing);
      });
    }
  }

  testLaptop('a list that is already here stays when a refresh fails', (
    tester,
  ) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.forums);
    loadingFails = true;
    await _tap(tester, find.byTooltip('Refresh posts'));
    expect(find.text('Tiny habit'), findsOneWidget);
    expect(find.byType(LoadFailed), findsNothing);
  });

  testLaptop('a chat that could not load does not ask to say hi', (
    tester,
  ) async {
    await pumpApp(tester, size: _phone);
    await _open(tester, MoodiaryTab.buddies);
    loadingFails = true;
    await _tap(tester, find.text('Priya Nair'));
    expect(find.textContaining('Could not load this chat'), findsOneWidget);
    expect(find.textContaining('Say hi'), findsNothing);
    loadingFails = false;
    await _tap(tester, find.text('Try again'));
    expect(find.text('Hello from Priya'), findsOneWidget);
  });

  testLaptop('Calendar says when moods could not load', (tester) async {
    loadingFails = true;
    await pumpApp(tester, size: _phone);
    await _open(tester, MoodiaryTab.calendar);
    expect(find.text('Could not load your moods.'), findsOneWidget);
  });

  testLaptop('a request that could not be answered stays', (tester) async {
    await pumpApp(tester, size: _phone);
    await _open(tester, MoodiaryTab.buddies);
    sendingFails = true;
    await _tap(tester, find.byTooltip('Accept').first);
    expect(find.text('Could not accept this request.'), findsOneWidget);
    expect(find.text('Mika'), findsOneWidget);
  });

  testLaptop('Back leaves both archives on phones', (tester) async {
    await pumpApp(tester, size: _phone);
    for (final (tab, open, title) in [
      (MoodiaryTab.journal, 'Show archived entries', 'Archived entries'),
      (MoodiaryTab.forums, 'Show archived posts', 'Archived posts'),
    ]) {
      await _open(tester, tab);
      await _tap(tester, find.byTooltip(open));
      expect(find.text(title), findsOneWidget);
      await _tap(tester, find.byTooltip('Back'));
      expect(find.text(title), findsNothing);

      await _tap(tester, find.byTooltip(open));
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(title), findsNothing);
      expect(find.byTooltip(open), findsOneWidget);
    }
  });

  testLaptop('a new post is kept when its dialog closes', (tester) async {
    await pumpApp(tester, size: _phone);
    await _open(tester, MoodiaryTab.forums);
    await _tap(tester, find.byTooltip('New post'));
    FilledButton post() =>
        tester.widget(find.widgetWithText(FilledButton, 'Post'));
    expect(post().onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'Slow mornings');
    await tester.enterText(find.byType(TextField).last, 'Tea before phone.');
    await tester.pump();
    expect(post().onPressed, isNotNull);

    await tester.tapAt(const Offset(4, 4));
    await settle(tester);
    expect(find.text('Create a post'), findsNothing);
    await _tap(tester, find.byTooltip('New post'));
    expect(find.text('Slow mornings'), findsOneWidget);
    expect(find.text('Tea before phone.'), findsOneWidget);
  });

  testLaptop('a reset code needs a full email', (tester) async {
    await pumpApp(tester, size: _phone, home: const LoginScreen());
    await _tap(tester, find.text('Forgot password?'));
    await tester.enterText(find.byType(TextField).last, 'sam');
    await _tap(tester, find.text('Send code'));
    expect(find.text('Enter your full email.'), findsOneWidget);
    expect(sent, isEmpty);
  });

  for (final size in [_phone, _laptop]) {
    testLaptop('buttons are at least 44px (${size.width.round()})', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, size: size, textScale: 1);
      for (final tab in MoodiaryTab.values) {
        await _open(tester, tab);
        await expectLater(
          tester,
          meetsGuideline(iOSTapTargetGuideline),
          reason: tab.name,
        );
      }
      semantics.dispose();
    });
  }

  for (final refused in [true, false]) {
    testLaptop('only a refused login ends the session (refused: $refused)', (
      tester,
    ) async {
      loginRefused = refused;
      loadingFails = !refused;
      await pumpApp(tester, size: _phone, home: const StartupGate());
      expect(
        await SessionStore.instance.readToken(),
        refused ? null : 'made-up',
      );
    });
  }
}
