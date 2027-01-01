import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moodiary/screens/auth/verify_email_screen.dart';

void main() {
  // AuthService keeps the first client it gets, so both runs share one.
  final requests = <Map<String, dynamic>>[];
  final client = MockClient((request) async {
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    requests.add({'path': request.url.path, ...body});
    if (request.url.path.endsWith('/register')) {
      return http.Response('{"signupId":"second"}', 202);
    }
    return body['code'] == '123456'
        ? http.Response('{"token":"t"}', 201)
        : http.Response('{"error":"That code is not right."}', 400);
  });

  for (final brightness in Brightness.values) {
    testWidgets('confirms the emailed code (${brightness.name})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      requests.clear();

      Map<String, dynamic>? result;
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push(
                    MaterialPageRoute<Map<String, dynamic>>(
                      builder: (_) => const VerifyEmailScreen(
                        signupId: 'first',
                        name: 'Ana',
                        email: 'ana@example.com',
                        password: 'long-enough',
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '000000');
        await tester.pump();
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
        expect(find.text('That code is not right.'), findsOneWidget);
        // Typing replaces the rejected code.
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.focusNode!.hasFocus, isTrue);
        expect(
          field.controller!.selection,
          const TextSelection(baseOffset: 0, extentOffset: 6),
        );

        await tester.pump(const Duration(seconds: 31));
        await tester.tap(find.text('Send a new code'));
        await tester.pump();
        await tester.pump();

        await tester.enterText(find.byType(TextField), '123456');
        await tester.pump();
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
      }, () => client);

      expect(result, {'token': 't'});
      expect(requests.last['signupId'], 'second');
      expect(tester.takeException(), isNull);
    });
  }
}
