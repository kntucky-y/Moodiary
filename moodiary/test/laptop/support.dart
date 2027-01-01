import 'dart:async';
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
import 'package:moodiary/utils/in_app_notifications.dart';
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

/// What was finished today, as saved on the server.
final List<Map<String, Object?>> finishedToday = [];

Map<String, Object?> _today() {
  final points = finishedToday.fold(0, (sum, t) => sum + (t['points']! as int));
  final moodScore = moodLoggedToday ? 50 : 0;
  return {
    'dateKey': dayKey(0),
    'moodLevel': moodLoggedToday ? 5 : null,
    'moodScore': moodScore,
    'taskScore': points,
    'completedTasks': finishedToday,
    'score': moodScore + points,
  };
}

Map<String, Object?> _saveTask(Map<String, dynamic> task) {
  finishedToday.removeWhere((t) => t['title'] == task['title']);
  if (task['done'] == true) {
    finishedToday.add({'title': task['title'], 'points': task['points']});
  }
  return _today();
}

const _friendRequest = {
  'type': 'friend_request',
  'payload': {'message': 'Mika wants to be your buddy'},
};

/// The one notification waiting on the server.
Map<String, Object?> notification = _friendRequest;

/// How many messages from buddies are unread.
int unreadMessages = 0;

/// Makes every message, comment and entry fail to send.
bool sendingFails = false;

/// Makes the server answer every request for data with an error.
bool loadingFails = false;

/// Makes the server refuse the login, as after a password change.
bool loginRefused = false;

/// Keeps the list of friends waiting until this completes.
Completer<void>? friendsHeld;

/// What the app sent, as "METHOD path body".
final List<String> sent = [];

Map<String, Object?> _post(String id, String title, {bool details = false}) => {
  'id': id,
  'title': title,
  'content': 'I leave my phone in the kitchen overnight.',
  'isAnonymous': true,
  'authorName': 'Anonymous',
  'likes': 1,
  'commentCount': 1,
  'createdAt': DateTime.now().toIso8601String(),
  if (details)
    'comments': [
      {'id': 'c1', 'text': 'Trying this tonight.', 'isAnonymous': true},
    ],
};

/// Answers the app's requests with a made-up person's data.
MockClient fakeServer() => MockClient((request) async {
  if (request.url.path == '/api/friends') await friendsHeld?.future;
  if (loginRefused) return http.Response('{}', 401);
  if (request.method != 'GET') {
    sent.add('${request.method} ${request.url.path} ${request.body}');
    if (sendingFails) return http.Response('{}', 500);
  } else if (loadingFails) {
    return http.Response('{}', 500);
  }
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
              if (moodLoggedToday || finishedToday.isNotEmpty) _today(),
            ],
    '/api/moods' => switch (jsonDecode(request.body)) {
      {'task': final Map<String, dynamic> task} => _saveTask(task),
      _ => {'moodScore': 50, 'score': 60},
    },
    '/api/resources' => {
      'analysisScope': 'day',
      'moodLinks': [
        {'title': 'A calm walk', 'url': 'https://example.com/walk'},
      ],
      'resources': [
        for (final (id, category) in [
          ('Sleep well', 'Wellness'),
          ('Breathe slowly', 'Mindfulness'),
        ])
          {
            'id': id,
            'title': id,
            'category': category,
            'description': 'A short read.',
            'url': 'https://example.com/$id',
            'featured': true,
          },
      ],
    },
    '/api/resources/clinics/nearby' => {
      'clinics': [
        for (final (index, name) in ['Harbor Clinic', 'Hill Clinic'].indexed)
          {
            'name': name,
            'address': '$name Street',
            'phone': '555-010$index',
            'website': 'https://example.com',
            'latitude': 14.6 + index / 100,
            'longitude': 121.0,
          },
      ],
    },
    '/api/notifications' => {
      'items': [
        {
          'id': 'n1',
          'isRead': false,
          ...notification,
          'createdAt': DateTime.now().toIso8601String(),
        },
      ],
      'unreadCount': 1,
      'unreadMessages': unreadMessages,
      'hasMore': false,
    },
    final path when path.startsWith('/api/users/profile/') => {
      'user': {
        'name': 'Sam',
        'email': 'sam@example.com',
        'bio': 'I like quiet mornings.',
        'createdAt': '2026-01-02T00:00:00.000Z',
      },
    },
    final path when path.endsWith('/blocked') => {
      'blockedUsers': [
        {'_id': 'b1', 'name': 'Blocked Person'},
      ],
    },
    '/api/friends' => {
      'friends': [
        if (!_newPerson)
          for (final name in ['Priya', 'Jordan'])
            {
              'id': name,
              'friend': {'id': 'user-$name', 'name': '$name Nair'},
              'currentMood': {'label': 'Bad', 'asset': 'assets/bad.png'},
              'lastMessage': {
                'text': 'Last words of $name',
                'createdAt': DateTime.now().toIso8601String(),
              },
            },
      ],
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
    '/api/forums' =>
      _newPerson
          ? <Object>[]
          : [_post('p1', 'Tiny habit'), _post('p2', 'Winding down')],
    '/api/forums/p1' => _post('p1', 'Tiny habit', details: true),
    '/api/forums/p2' => _post('p2', 'Winding down', details: true),
    '/api/journal' when request.method == 'POST' => {'_id': 'j2'},
    final path when path.endsWith('/messages') && request.method == 'POST' => {
      'id': 'm2',
      'text': (jsonDecode(request.body) as Map)['text'],
      'createdAt': DateTime.now().toIso8601String(),
      'sender': 'me',
    },
    final path when path.endsWith('/messages') => [
      {
        'id': 'm1',
        'text': 'Hello from ${path.split('/')[3]}',
        'createdAt': DateTime.now().toIso8601String(),
        'sender': 'them',
      },
    ],
    final path when path.startsWith('/api/chat/') => {'messages': <Object>[]},
    _ => <String, Object>{},
  };
  return http.Response(
    jsonEncode(body),
    request.method == 'POST' && request.url.path.endsWith('/messages')
        ? 201
        : 200,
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
  FlutterSecureStorage.setMockInitialValues({
    'auth_token': 'made-up',
    'user_id': 'me',
  });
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
  final navigatorKey = GlobalKey<NavigatorState>();
  InAppNotifications.instance.configure(navigatorKey);
  await tester.pumpWidget(
    ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.listenable,
      builder: (context, mode, _) => MaterialApp(
        navigatorKey: navigatorKey,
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

/// Puts the made-up person on the map.
void mockLocation(WidgetTester tester) =>
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async => switch (call.method) {
        'isLocationServiceEnabled' => true,
        'checkPermission' => 2,
        'getCurrentPosition' => {'latitude': 14.6, 'longitude': 121.0},
        _ => null,
      },
    );

/// Runs [body] with the made-up server.
void testLaptop(
  String name,
  Future<void> Function(WidgetTester tester) body, {
  bool newPerson = false,
}) {
  testWidgets(name, (tester) async {
    _mockDevice(tester);
    _newPerson = newPerson;
    sendingFails = false;
    loadingFails = false;
    loginRefused = false;
    friendsHeld = null;
    notification = _friendRequest;
    unreadMessages = 0;
    finishedToday.clear();
    sent.clear();
    await http.runWithClient(() => body(tester), fakeServer);
    // Close pages, and with them their timers.
    await tester.pumpWidget(const SizedBox.shrink());
    RealtimeNotifications.instance.disconnect();
    await tester.pump(const Duration(seconds: 5));
  });
}
