import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/screens/auth/reset_password_screen.dart';
import 'package:moodiary/screens/auth/verify_email_screen.dart';
import 'package:moodiary/screens/onboarding/onboarding_screen.dart';

import 'support.dart';

void main() {
  const notice = 'Moodiary is a student project, not a medical service.';
  final email = find.byType(TextField).first;

  for (final brightness in Brightness.values) {
    for (final size in const [Size(1024, 600), Size(1440, 900)]) {
      testLaptop('starts on Log in, without slides '
          '(${size.width.round()}, ${brightness.name})', (tester) async {
        await pumpApp(
          tester,
          size: size,
          brightness: brightness,
          home: const OnboardingScreen(),
        );
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Next'), findsNothing);
        expect(find.text(notice), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testLaptop('switching forms and resizing keep what was typed', (
    tester,
  ) async {
    await pumpApp(
      tester,
      size: const Size(1440, 900),
      home: const OnboardingScreen(),
    );
    await tester.enterText(email, 'sam@example.com');
    await tester.tap(find.text('Sign up'));
    await settle(tester);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('sam@example.com'), findsOneWidget);

    await resize(tester, const Size(375, 812));
    expect(find.text('sam@example.com'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_ios), findsNothing);
    await resize(tester, const Size(1440, 900));
    expect(find.text('sam@example.com'), findsOneWidget);
  });

  testLaptop('an empty form says what is missing', (tester) async {
    await pumpApp(
      tester,
      size: const Size(1440, 900),
      home: const OnboardingScreen(),
    );
    await tester.tap(find.text('Log in'));
    await settle(tester);
    expect(find.text('Enter your email and password.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testLaptop('the email code and password reset use the same page', (
    tester,
  ) async {
    for (final (page, title) in [
      (
        const VerifyEmailScreen(
          signupId: 'made-up',
          name: 'Sam',
          email: 'sam@example.com',
          password: 'made-up-password',
        ),
        'Confirm your email',
      ),
      (
        const ResetPasswordScreen(initialEmail: 'sam@example.com'),
        'Reset password',
      ),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpApp(tester, size: const Size(1024, 700), home: page);
      expect(find.text(title), findsOneWidget);
      expect(find.text(notice), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
