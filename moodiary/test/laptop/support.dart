import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moodiary/laptop/laptop_frame.dart';
import 'package:moodiary/laptop/laptop_nav.dart';
import 'package:moodiary/screens/app_shell.dart';
import 'package:moodiary/services/realtime_notifications.dart';
import 'package:moodiary/services/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

String dayKey(int daysAgo) {
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day - daysAgo);
  return '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';
}

// The app keeps some clients between tests, so this is not a parameter.
bool _newPerson = false;

/// Adds a mood for today, as if logged on another device.
bool moodLoggedToday = false;

/// Answers the app's requests with a made-up person's data.
MockClient fakeServer() => MockClient((request) async {
  final body = switch (request.url.path) {
    '/api/moods' when request.method == 'GET' =>
      _newPerson
          ? <Object>[]
          : [
              {
                'dateKey': dayKey(2),
                'moodLevel': 4,
                'moodScore': 35,
                'score': 35,
              },
              {'dateKey': dayKey(1), 'taskScore': 10, 'score': 10},
              if (moodLoggedToday)
                {
                  'dateKey': dayKey(0),
                  'moodLevel': 5,
                  'moodScore': 50,
                  'score': 50,
                },
            ],
    '/api/friends' => {
      'friends': <Object>[],
      'pending': {
        'incoming': [
          if (!_newPerson)
            for (final name in ['Mika', 'Ana'])
              {
                'id': name,
                'friend': {'name': name},
              },
        ],
        'outgoing': <Object>[],
      },
    },
    '/api/ai/mood-insights' => {
      'last7': _newPerson
          ? List.filled(7, null)
          : [null, null, null, null, 8, null, null],
      'trendPercent': 0,
      'trendDirection': 'steady',
      'aiMessage': _newPerson ? '' : 'You kept going this week.',
      'boosters': <Object>[],
      'tasks': [
        for (final (title, points) in [
          ('Drink water', 10),
          ('Take a short walk outside', 15),
          ('Write one kind thing about yourself', 10),
        ])
          {
            'title': title,
            'description': 'A small step for today.',
            'points': points,
          },
      ],
    },
    '/api/journal' when request.method == 'GET' =>
      _newPerson
          ? <Object>[]
          : [
              {
                '_id': 'j1',
                'title': 'A quiet evening',
                'content': 'I read by the window and felt calm.',
                'tag': 'Calm',
                'createdAt': DateTime.now().toIso8601String(),
              },
            ],
    final path when path.startsWith('/api/chat/') => {'messages': <Object>[]},
    _ => <String, Object>{},
  };
  return http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
});

/// Shows [home] in the app's frame at [size], signed in unless told not to.
Future<void> pumpApp(
  WidgetTester tester, {
  required Size size,
  Brightness brightness = Brightness.light,
  Widget home = const MoodiaryShell(
    userName: 'Sam',
    companionId: 7,
    companionName: 'Dreamer',
  ),
  double textScale = 0.6,
}) async {
  laptopLayoutEnabled = true;
  addTearDown(() => laptopLayoutEnabled = false);
  SharedPreferences.setMockInitialValues({'user_name': 'Sam'});
  FlutterSecureStorage.setMockInitialValues({'auth_token': 'made-up'});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The test font is far wider than the real one.
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await ThemeController.instance.setMode(
    brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
  );
  await tester.pumpWidget(
    ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.listenable,
      builder: (context, mode, _) => MaterialApp(
        navigatorObservers: [LaptopNav.instance],
        themeMode: mode,
        darkTheme: ThemeData(brightness: Brightness.dark),
        builder: (context, child) => AppFrame(child: child),
        home: home,
      ),
    ),
  );
  await settle(tester);
}

/// Lets requests and short animations finish. Spinners never settle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await settle(tester);
}

/// Refuses every real connection, such as the live-updates socket.
class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (url, proxyHost, proxyPort) =>
            throw const SocketException('No network in tests');
}

/// Stands in for the parts of the phone the app talks to.
void _mockDevice(WidgetTester tester) {
  HttpOverrides.global = _NoNetwork();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  for (final (name, answer) in [
    ('dexterous.com/flutter/local_notifications', true),
    ('flutter_timezone', 'Asia/Manila'),
  ]) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel(name),
      (call) async => call.method.startsWith('cancel') ? null : answer,
    );
  }
}

/// Runs [body] with the made-up server.
void testLaptop(
  String name,
  Future<void> Function(WidgetTester tester) body, {
  bool newPerson = false,
}) {
  testWidgets(name, (tester) async {
    _mockDevice(tester);
    _newPerson = newPerson;
    // Settings' phone cards set off this debug-only note, today as well.
    final report = FlutterError.onError;
    FlutterError.onError = (details) {
      if ('${details.exception}'.startsWith('ListTile background')) return;
      report?.call(details);
    };
    try {
      await http.runWithClient(() => body(tester), fakeServer);
    } finally {
      FlutterError.onError = report;
    }
    // Close pages, and with them their timers.
    await tester.pumpWidget(const SizedBox.shrink());
    RealtimeNotifications.instance.disconnect();
    await tester.pump(const Duration(seconds: 5));
  });
}
