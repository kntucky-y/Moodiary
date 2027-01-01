import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/laptop/drafts.dart';
import 'package:moodiary/laptop/laptop_nav.dart';
import 'package:moodiary/screens/app_shell.dart';
import 'package:moodiary/screens/friends/friend_chat_screen.dart';
import 'package:moodiary/utils/in_app_notifications.dart';

import 'support.dart';

const _laptop = Size(1440, 900);
const _phone = Size(375, 812);

Future<void> _open(WidgetTester tester, MoodiaryTab tab) async {
  LaptopNav.instance.open(tab);
  await settle(tester);
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).first);
  await settle(tester);
}

Future<void> _press(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await settle(tester);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settle(tester);
}

/// The field whose hint is [hint].
Finder _field(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
);

String _text(WidgetTester tester, String hint) =>
    tester.widget<TextField>(_field(hint)).controller!.text;

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [1024.0, 1440.0]) {
      testLaptop('the three sections open an item beside the list '
          '(${width.round()}, ${brightness.name})', (tester) async {
        await pumpApp(tester, size: Size(width, 900), brightness: brightness);
        for (final (tab, hint, item, opened) in [
          (
            MoodiaryTab.buddies,
            'Choose a buddy to start chatting',
            'Priya Nair',
            find.text('Hello from Priya'),
          ),
          (
            MoodiaryTab.forums,
            'Choose a post to read it',
            'Tiny habit',
            find.text('Trying this tonight.'),
          ),
          (
            MoodiaryTab.journal,
            'Choose an entry, or start a new one',
            'A quiet evening',
            find.byTooltip('Save entry'),
          ),
        ]) {
          await _open(tester, tab);
          expect(find.text(hint), findsOneWidget);
          await _tap(tester, item);
          expect(opened, findsOneWidget);
          expect(find.text(hint), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testLaptop('new people see what to do in each section', newPerson: true, (
    tester,
  ) async {
    await pumpApp(tester, size: _laptop);
    for (final (tab, text) in [
      (MoodiaryTab.buddies, 'No buddies yet. Find friends to start a chat.'),
      (MoodiaryTab.forums, 'No posts yet. Share the first one.'),
      (
        MoodiaryTab.journal,
        'No entries yet. Start with a few words about today.',
      ),
    ]) {
      await _open(tester, tab);
      expect(find.text(text), findsOneWidget);
    }
  });

  testLaptop('unsent messages stay with their buddy', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.buddies);
    const hint = 'Send some support';
    await _tap(tester, 'Priya Nair');
    await tester.enterText(_field(hint), 'For Priya');
    await _tap(tester, 'Jordan Nair');
    expect(_text(tester, hint), isEmpty);
    await _tap(tester, 'Priya Nair');
    expect(_text(tester, hint), 'For Priya');

    sendingFails = true;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.tap(_field(hint));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(sent.last, contains('/Priya/messages'));
    expect(_text(tester, hint), 'For Priya');

    sendingFails = false;
    await _press(tester, 'Send');
    expect(_text(tester, hint), isEmpty);
    expect(Drafts.texts, isEmpty);
  });

  testLaptop('a message notice leaves the page usable', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    LaptopNav.instance.open(MoodiaryTab.journal);
    await settle(tester);
    InAppNotifications.instance.show(title: 'Priya wrote', message: 'Hi');
    await settle(tester);
    final notice = tester.getRect(find.text('Priya wrote'));
    expect(notice.left, greaterThan(1000));
    await tester.tap(find.byTooltip('New entry'));
    await settle(tester);
    expect(find.text('Write about your day'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
  });

  testLaptop('only the chat on screen counts as being read', (tester) async {
    final nav = LaptopNav.instance..openBuddyId = 'Priya';
    await pumpApp(tester, size: const Size(1440, 900));
    nav.open(MoodiaryTab.buddies);
    await settle(tester);
    expect(nav.isReading('Priya'), isFalse);
    await _tap(tester, 'Priya Nair');
    expect(nav.isReading('Priya'), isTrue);
    expect(nav.isReading('Jordan'), isFalse);
    nav.open(MoodiaryTab.journal);
    await settle(tester);
    expect(nav.isReading('Priya'), isFalse);
    nav.open(MoodiaryTab.buddies);
    await resize(tester, const Size(800, 900));
    expect(nav.isReading('Priya'), isFalse);
  });

  testLaptop('resizing keeps one live chat and its text', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.buddies);
    await _tap(tester, 'Priya Nair');
    await tester.enterText(_field('Send some support'), 'Half a thought');

    final chats = find.byType(FriendChatScreen, skipOffstage: false);
    await resize(tester, _phone);
    expect(chats, findsOneWidget);
    expect(_text(tester, 'Send some support...'), 'Half a thought');

    await resize(tester, _laptop);
    expect(chats, findsOneWidget);
    expect(_text(tester, 'Send some support'), 'Half a thought');
    expect(tester.takeException(), isNull);
  });

  testLaptop('on phones a closed chat stays closed', (tester) async {
    await pumpApp(tester, size: _phone);
    await _open(tester, MoodiaryTab.buddies);
    await _tap(tester, 'Priya Nair');
    await _tap(tester, 'Chat');
    final chats = find.byType(FriendChatScreen, skipOffstage: false);
    expect(chats, findsOneWidget);
    await _back(tester);
    expect(chats, findsNothing);
    await resize(tester, _laptop);
    expect(chats, findsNothing);
  });

  testLaptop('Back closes the open item, then leaves the section', (
    tester,
  ) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.forums);
    await _tap(tester, 'Tiny habit');
    await _back(tester);
    expect(find.text('Choose a post to read it'), findsOneWidget);
    await _back(tester);
    expect(LaptopNav.instance.shell!.tab, MoodiaryTab.home);
  });

  testLaptop('a comment that fails to send is kept', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.forums);
    await _tap(tester, 'Tiny habit');
    sendingFails = true;
    await tester.enterText(_field('Add a kind comment'), 'Well done');
    await _press(tester, 'Comment');
    expect(sent.last, contains('Well done'));
    expect(_text(tester, 'Add a kind comment'), 'Well done');
  });

  testLaptop('icon buttons say what they do', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.forums);
    await _tap(tester, 'Tiny habit');
    final like = tester.getSemantics(find.byTooltip('Like')).getSemanticsData();
    expect(like.tooltip, 'Like');
    expect(like.label, '1');
    expect(like.flagsCollection.isButton, isTrue);
    semantics.dispose();
  });

  testLaptop('refreshing keeps the comments of the open post', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.forums);
    await _tap(tester, 'Tiny habit');
    await tester.tap(find.byTooltip('Refresh posts'));
    await settle(tester);
    expect(find.text('Trying this tonight.'), findsOneWidget);
  });

  testLaptop('another section can open a post', (tester) async {
    await pumpApp(tester, size: _laptop);
    LaptopNav.instance.openPost('p2');
    await settle(tester);
    expect(find.text('Trying this tonight.'), findsOneWidget);
    expect(find.text('Winding down'), findsNWidgets(2));
  });

  testLaptop('an unsaved page asks before another entry opens', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.journal);
    await _press(tester, 'New entry');
    await tester.enterText(_field('Title'), 'Today');
    await tester.enterText(_field('Write about your day'), 'It rained.');
    await settle(tester);
    expect(find.text('Not saved yet'), findsOneWidget);
    expect(Drafts.unsavedJournal, isTrue);

    await _tap(tester, 'A quiet evening');
    await _tap(tester, 'Stay');
    expect(_text(tester, 'Title'), 'Today');

    // Another section and back: nothing asks, nothing is lost.
    await _open(tester, MoodiaryTab.forums);
    await _open(tester, MoodiaryTab.journal);
    expect(_text(tester, 'Write about your day'), 'It rained.');

    await _tap(tester, 'A quiet evening');
    await _tap(tester, 'Save');
    expect(sent.last, contains('It rained.'));
    expect(_text(tester, 'Title'), 'A quiet evening');
    expect(Drafts.unsavedJournal, isFalse);

    await tester.enterText(_field('Title'), 'Changed');
    await _press(tester, 'New entry');
    await _tap(tester, 'Discard');
    expect(_text(tester, 'Title'), isEmpty);
  });

  testLaptop('a page that fails to save stays open and unsaved', (
    tester,
  ) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.journal);
    await _press(tester, 'New entry');
    await tester.enterText(_field('Title'), 'Today');
    await tester.enterText(_field('Write about your day'), 'It rained.');
    sendingFails = true;
    await _tap(tester, 'A quiet evening');
    await _tap(tester, 'Save');
    expect(_text(tester, 'Title'), 'Today');
    expect(Drafts.unsavedJournal, isTrue);
  });

  testLaptop('resizing keeps the open page and its text', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.journal);
    await _press(tester, 'New entry');
    await tester.enterText(_field('Title'), 'Today');
    await resize(tester, _phone);
    expect(_text(tester, 'Title...'), 'Today');
    await resize(tester, _laptop);
    expect(_text(tester, 'Title'), 'Today');
    expect(tester.takeException(), isNull);
  });

  testLaptop('unsent text is gone once the app closes', (tester) async {
    await pumpApp(tester, size: _laptop);
    await _open(tester, MoodiaryTab.journal);
    await _press(tester, 'New entry');
    await tester.enterText(_field('Title'), 'Private');
    Drafts.texts['buddy-1'] = 'Private';
    await tester.pumpWidget(const SizedBox.shrink());
    expect(Drafts.journal, isNull);
    expect(Drafts.texts, isEmpty);
  });
}
