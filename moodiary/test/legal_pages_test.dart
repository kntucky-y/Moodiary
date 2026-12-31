import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/screens/legal/legal_screens.dart';

void main() {
  // The public pages repeat the in-app text, so a change to one must reach both.
  for (final (screen, file) in [
    (const PrivacyPolicyScreen(), 'web/privacy.html'),
    (const TermsOfServiceScreen(), 'web/terms.html'),
  ]) {
    testWidgets('$file matches the app', (tester) async {
      await tester.pumpWidget(MaterialApp(home: screen));
      final page = File(file)
          .readAsStringSync()
          .replaceAll(RegExp('<[^>]+>'), '')
          .replaceAll('&amp;', '&')
          .split('\n')
          .map((line) => line.trim())
          .toSet();
      final lines = tester
          .widgetList<Text>(find.byType(Text))
          .expand((text) => text.data!.split('\n'))
          .map((line) => line.replaceFirst('• ', ''));

      expect(lines.length, greaterThan(15));
      expect(lines.where((line) => !page.contains(line)), isEmpty);
    });
  }
}
