import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/laptop/laptop_menu.dart';
import 'package:moodiary/screens/calendar/calendar_screen.dart';
import 'package:moodiary/screens/home/home_screen.dart';
import 'package:moodiary/screens/journal/journal_screen.dart';
import 'package:moodiary/screens/onboarding/onboarding_screen.dart';
import 'package:moodiary/screens/profile/user_profile_screen.dart';
import 'package:moodiary/screens/resources/resources_screen.dart';
import 'package:moodiary/screens/settings/settings_screen.dart';
import 'package:moodiary/services/theme_controller.dart';

import 'support.dart';

void main() {
  final menu = find.byType(LaptopMenu);
  Finder item(String label) =>
      find.descendant(of: menu, matching: find.text(label));

  testLaptop('the menu starts at 1024px and the bottom bar goes', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1023, 768));
    expect(menu, findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.getSize(find.byType(HomeScreen)).width, lessThan(1000));

    await resize(tester, const Size(1024, 768));
    expect(tester.getSize(menu).width, 200);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.getSize(find.byType(HomeScreen)).width, 824);

    await resize(tester, const Size(1440, 900));
    expect(tester.getSize(menu).width, 232);
    expect(tester.takeException(), isNull);
  });

  testLaptop('every section opens beside the menu, and back returns', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1440, 900));
    for (final (label, page) in [
      ('Journal', JournalScreen),
      ('Calendar', CalendarScreen),
      ('Resources', ResourcesScreen),
      ('Settings', SettingsScreen),
      ('Sam', UserProfileScreen),
    ]) {
      await tester.tap(item(label));
      await settle(tester);
      expect(find.byType(page), findsOneWidget, reason: label);
      expect(menu, findsOneWidget, reason: label);
    }
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.tap(item('Home'));
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testLaptop('shows waiting requests and switches the theme', (tester) async {
    await pumpApp(tester, size: const Size(1440, 900));
    expect(item('2'), findsOneWidget);
    await tester.tap(item('Dark mode'));
    await settle(tester);
    expect(ThemeController.instance.mode, ThemeMode.dark);
    expect(item('Light mode'), findsOneWidget);
  });

  testLaptop('logging out asks first, then shows the welcome page', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1440, 900));
    await tester.tap(item('Settings'));
    await settle(tester);
    await tester.drag(
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(ListView),
      ),
      const Offset(0, -400),
    );
    await settle(tester);
    await tester.tap(find.text('Log out'));
    await settle(tester);

    // The menu waits while the question is open.
    await tester.tap(item('Home'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Log out?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await settle(tester);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(menu, findsNothing);
  });

  testLaptop('large text and short windows still fit', (tester) async {
    await pumpApp(tester, size: const Size(1024, 480), textScale: 1.2);
    expect(
      find.descendant(of: menu, matching: find.byType(Text)),
      findsWidgets,
    );
    await tester.ensureVisible(item('Sam'));
    expect(tester.getSize(menu).width, 200);
  });
}
