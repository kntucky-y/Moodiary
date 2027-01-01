import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/laptop/drafts.dart';
import 'package:moodiary/laptop/laptop_nav.dart';
import 'package:moodiary/screens/app_shell.dart';
import 'package:moodiary/screens/friends/friend_chat_screen.dart';
import 'package:moodiary/screens/onboarding/onboarding_screen.dart';
import 'package:moodiary/screens/settings/settings_screen.dart';
import 'package:moodiary/services/inbox.dart';
import 'package:moodiary/widgets/notification_bell.dart';
import 'package:moodiary/widgets/phone_bar.dart';

import 'laptop/support.dart';

const _phone = Size(375, 812);

final _bar = find.byType(PhoneBar);

MoodiaryTab get _tab => LaptopNav.instance.shell!.tab;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  // In the middle, clear of the glass header and the bar.
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.5);
  await tester.pump();
  await tester.tap(finder.first);
  await settle(tester);
}

Future<void> _go(WidgetTester tester, String label) =>
    _tap(tester, find.descendant(of: _bar, matching: find.text(label)));

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settle(tester);
}

/// Scrolls to the end and checks that the last thing there is above the bar.
Future<void> _expectEndAboveBar(WidgetTester tester, Finder last) async {
  final list = find.ancestor(of: last, matching: find.byType(Scrollable)).first;
  final position = tester.state<ScrollableState>(list).position;
  position.jumpTo(position.maxScrollExtent);
  await settle(tester);
  expect(
    tester.getRect(last).bottom,
    lessThanOrEqualTo(tester.getRect(_bar).top),
  );
}

void main() {
  tearDown(Drafts.clear);

  for (final brightness in Brightness.values) {
    for (final width in [320.0, 375.0]) {
      testLaptop('every page fits (${width.round()}, ${brightness.name})', (
        tester,
      ) async {
        mockLocation(tester);
        await pumpApp(tester, size: Size(width, 640), brightness: brightness);
        expect(find.textContaining(', Sam'), findsOneWidget);
        await _expectEndAboveBar(tester, find.text('Find support'));
        await _tap(tester, find.text('Find support'));
        expect(_tab, MoodiaryTab.resources);

        await _go(tester, 'Journal');
        expect(find.text('A quiet evening'), findsOneWidget);
        await _go(tester, 'Calendar');
        expect(_tab, MoodiaryTab.calendar);
        await _go(tester, 'Community');
        expect(find.text('Priya Nair'), findsOneWidget);
        await _tap(tester, find.text('Forums'));
        expect(find.text('Tiny habit'), findsOneWidget);
        // The half that was open last comes back.
        await _go(tester, 'Home');
        await _go(tester, 'Community');
        expect(_tab, MoodiaryTab.forums);

        await _go(tester, 'Profile');
        await _expectEndAboveBar(tester, find.text('Log out'));
        await _tap(tester, find.text('Settings'));
        await tester.scrollUntilVisible(
          find.text('Delete account'),
          200,
          scrollable: find
              .descendant(
                of: find.byType(SettingsScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await _expectEndAboveBar(tester, find.text('Delete account'));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testLaptop('the bar fits large text on a small phone', (tester) async {
    // The test font is about twice as wide as the real one.
    await pumpApp(
      tester,
      size: const Size(320, 640),
      textScale: 2,
      home: Align(
        alignment: Alignment.bottomCenter,
        child: PhoneBar(selected: MoodiaryTab.home, onSelected: (_) {}),
      ),
    );
    for (final label in ['Journal', 'Calendar', 'Community', 'Profile']) {
      final text = tester.getRect(
        find.descendant(of: _bar, matching: find.text(label)),
      );
      expect(text.left, greaterThanOrEqualTo(0));
      expect(text.right, lessThanOrEqualTo(320));
    }
    expect(tester.getSize(_bar).height, lessThan(80));
  });

  testLaptop('the bar says what is waiting', (tester) async {
    unreadMessages = 3;
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, size: _phone);
    expect(find.bySemanticsLabel('Community, 5 new'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Home')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(find.byTooltip('Notifications, 1 new'), findsOneWidget);
    semantics.dispose();
  });

  testLaptop('Back goes to the page a section belongs to', (tester) async {
    await pumpApp(tester, size: _phone);
    await _tap(tester, find.text('Find support'));
    await _back(tester);
    expect(_tab, MoodiaryTab.home);
    await _go(tester, 'Profile');
    await _tap(tester, find.text('Settings'));
    await _tap(tester, find.byTooltip('Back'));
    expect(_tab, MoodiaryTab.profile);
  });

  testLaptop('Log out is two taps from Home and asks first', (tester) async {
    await pumpApp(tester, size: _phone);
    await _go(tester, 'Profile');
    await _tap(tester, find.text('Log out'));
    expect(find.text('Log out?'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Log out'));
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(Inbox.instance.community, 0);
  });

  testLaptop('opening Settings sends nothing', (tester) async {
    await pumpApp(tester, size: _phone);
    await _go(tester, 'Profile');
    sent.clear();
    await _tap(tester, find.text('Settings'));
    expect(sent, isEmpty);
    await _tap(tester, find.text('Email me my week'));
    expect(sent.single, contains('/weekly-report'));
  });

  testLaptop('unsaved journal text survives, and Log out names it', (
    tester,
  ) async {
    await pumpApp(tester, size: _phone);
    LaptopNav.instance.shell!.writeEntry();
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Rain');
    await settle(tester);

    await _back(tester);
    await _tap(tester, find.text('Stay'));
    expect(find.text('Rain'), findsOneWidget);

    // Something else can open over it, such as a chat from a notification.
    LaptopNav.instance.open(MoodiaryTab.profile);
    await settle(tester);
    await _tap(tester, find.text('Log out'));
    expect(find.textContaining('your journal page'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    await _go(tester, 'Journal');
    expect(find.text('Rain'), findsOneWidget);

    await _back(tester);
    await _tap(tester, find.text('Discard'));
    expect(Drafts.journal, isNull);
    expect(_bar, findsOneWidget);
  });

  testLaptop('an entry is archived from inside', (tester) async {
    await pumpApp(tester, size: _phone);
    await _go(tester, 'Journal');
    expect(find.byTooltip('Archive entry'), findsNothing);
    await _tap(tester, find.text('A quiet evening'));
    await _tap(tester, find.byTooltip('Archive entry'));
    expect(sent.last, startsWith('DELETE /api/journal/j1'));
    expect(find.byTooltip('Archive entry'), findsNothing);
    expect(find.text('A quiet evening'), findsNothing);
    expect(_tab, MoodiaryTab.journal);

    // Undo still works from another page.
    await _go(tester, 'Calendar');
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(sent.last, startsWith('POST /api/journal/j1/recover'));
    expect(find.text('Entry restored.'), findsOneWidget);
    await _go(tester, 'Journal');
    expect(find.text('A quiet evening'), findsOneWidget);
  });

  testLaptop('a mood from Calendar shows on Profile', (tester) async {
    await pumpApp(tester, size: _phone);
    await _go(tester, 'Profile');
    expect(find.text('Excellent'), findsNothing);
    await _go(tester, 'Calendar');
    await _tap(tester, find.text('${DateTime.now().day}'));
    await _tap(tester, find.byTooltip('Excellent'));
    moodLoggedToday = true;
    addTearDown(() => moodLoggedToday = false);
    await _tap(tester, find.byTooltip('Save mood'));
    await settle(tester);
    await _go(tester, 'Profile');
    expect(find.text('Excellent'), findsOneWidget);
  });

  testLaptop('the buttons on a buddy do what they say', (tester) async {
    await pumpApp(tester, size: _phone);
    await _go(tester, 'Community');
    await _tap(tester, find.byTooltip('More for Priya Nair'));
    expect(find.text('Unfriend'), findsOneWidget);
    await _back(tester);
    unreadMessages = 1;
    await Inbox.instance.refresh();
    await _tap(tester, find.text('Priya Nair'));
    expect(find.byType(FriendChatScreen), findsOneWidget);
    expect(sent.last, contains('read-all {"friendshipId":"Priya"}'));
  });

  for (final (type, chat, opens) in [
    ('friend_message', 'Priya', 'Hello from Priya'),
    ('friend_accepted', 'Jordan', 'Hello from Jordan'),
    ('friend_message', 'Gone', 'You are not buddies anymore.'),
    ('friend_request', null, 'Priya Nair'),
    ('friend_removed', null, 'Priya Nair'),
  ]) {
    for (final size in [_phone, const Size(1440, 900)]) {
      testLaptop('$type ($chat) opens its place at ${size.width.round()}px', (
        tester,
      ) async {
        notification = {
          'type': type,
          'payload': {'title': 'The news', 'friendshipId': ?chat},
        };
        await pumpApp(tester, size: size);
        await _tap(tester, find.byType(NotificationBell));
        await _tap(tester, find.text('The news'));
        expect(_tab, MoodiaryTab.buddies);
        expect(find.text(opens), findsWidgets);
        expect(sent, contains(startsWith('POST /api/notifications/n1/read')));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
