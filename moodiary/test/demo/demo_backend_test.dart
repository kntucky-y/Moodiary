import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moodiary/demo/demo_backend.dart';
import 'package:moodiary/demo/demo_config.dart';
import 'package:moodiary/demo/demo_realtime.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, dynamic>;

class Api {
  Api(this.client);

  final http.Client client;
  String? token;

  Future<(int, Object?)> call(
    String method,
    String path, {
    Object? body,
  }) async {
    final request = http.Request(method, Uri.parse('$kDemoApiBaseUrl$path'))
      ..headers['Content-Type'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(await client.send(request));
    return (response.statusCode, jsonDecode(response.body));
  }

  Future<Object?> _ok(
    String method,
    String path,
    Object? body,
    int status,
  ) async {
    final (code, json) = await call(method, path, body: body);
    expect(code, status, reason: '$method $path -> $json');
    return json;
  }

  /// A JSON object response with the expected status.
  Future<Json> ok(
    String method,
    String path, {
    Object? body,
    int status = 200,
  }) async => (await _ok(method, path, body, status))! as Json;

  /// A JSON array response of objects.
  Future<List<Json>> list(String method, String path) async =>
      ((await _ok(method, path, null, 200))! as List).cast<Json>();

  Future<String> login() async {
    final json = await ok(
      'POST',
      '/api/auth/login',
      body: {'email': kDemoEmail, 'password': 'x'},
    );
    token = json['token'] as String;
    return (json['user'] as Json)['id'] as String;
  }
}

/// A fresh backend on an empty store. [network] stands in for the internet.
Future<Api> freshApi({
  required http.Client network,
  String aiProxyUrl = '',
}) async {
  SharedPreferences.setMockInitialValues({});
  DemoBackend.debugClear();
  final backend = await DemoBackend.init(
    network: network,
    aiProxyUrl: aiProxyUrl,
  );
  return Api(DemoClient(backend, network));
}

Json obj(Object? value) => value! as Json;
List<Json> items(Object? value) => (value! as List).cast<Json>();

final offline = MockClient((_) async => http.Response('offline', 503));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('with the on-device AI fallback', () {
    late Api api;
    late String me;

    setUpAll(() async {
      api = await freshApi(network: offline);
      me = await api.login();
    });

    test('auth mirrors the API', () async {
      final anon = Api(api.client);
      expect((await anon.call('GET', '/api/moods')).$1, 401);
      expect(
        (await anon.call(
          'POST',
          '/api/auth/login',
          body: {'email': 'nobody@example.com', 'password': 'x'},
        )).$1,
        401,
      );
      expect(
        (await anon.call(
          'POST',
          '/api/auth/register',
          body: {'name': 'Sam', 'email': 's@example.com', 'password': 'short'},
        )).$1,
        400,
      );
      final created = await anon.ok(
        'POST',
        '/api/auth/register',
        body: {
          'name': 'Sam',
          'email': 's@example.com',
          'password': 'long-enough',
        },
        status: 201,
      );
      expect((created['token'] as String).split('.'), hasLength(3));
      expect(
        (await anon.call(
          'POST',
          '/api/auth/register',
          body: {
            'name': 'Sam',
            'email': 's@example.com',
            'password': 'long-enough',
          },
        )).$1,
        409,
      );
    });

    test('mood upsert keeps the API scoring', () async {
      final logs = await api.list('GET', '/api/moods');
      expect(logs, isNotEmpty);
      final keys = logs.map((l) => l['dateKey'] as String).toList();
      expect(keys, [...keys]..sort());

      final saved = await api.ok(
        'POST',
        '/api/moods',
        body: {
          'dateKey': '2026-01-15',
          'moodLevel': 4,
          'activities': ['Exercise'],
          'activityScore': 6,
        },
      );
      expect(saved['moodLevelScore'], 35);
      expect(saved['moodScore'], 41);
      final updated = await api.ok(
        'POST',
        '/api/moods',
        body: {'dateKey': '2026-01-15', 'taskScore': 10},
      );
      expect(updated['_id'], saved['_id']);
      expect(updated['activities'], ['Exercise']);
      expect(updated['score'], 51);
    });

    test('a day with only finished tasks has no mood', () async {
      final day = await api.ok(
        'POST',
        '/api/moods',
        body: {'dateKey': '2026-01-16', 'taskScore': 10},
      );
      expect(day['moodLevel'], isNull);
      expect(day['moodLevelScore'], 0);
      expect(day['score'], 10);
      final withMood = await api.ok(
        'POST',
        '/api/moods',
        body: {'dateKey': '2026-01-16', 'moodLevel': 4},
      );
      expect(withMood['score'], 45);
    });

    test('a finished task counts once and can be undone', () async {
      Future<Map<String, dynamic>> save({required bool done}) => api.ok(
        'POST',
        '/api/moods',
        body: {
          'dateKey': '2026-01-17',
          'task': {'title': 'Walk', 'points': 10, 'done': done},
        },
      );
      await save(done: true);
      final twice = await save(done: true);
      expect(twice['score'], 10);
      expect(twice['completedTasks'], [
        {'title': 'Walk', 'points': 10},
      ]);
      final undone = await save(done: false);
      expect(undone['score'], 0);
      expect(undone['completedTasks'], isEmpty);
    });

    test('mood insights compute a trend, tasks and a cache', () async {
      final first = await api.ok('GET', '/api/ai/mood-insights');
      expect(first['last7'], hasLength(7));
      expect(first['tasks'], isNotEmpty);
      expect(first['aiMessage'], isNotEmpty);
      expect(first['aiProvider'], 'fallback');
      expect([
        'improving',
        'declining',
        'steady',
      ], contains(first['trendDirection']));
      final cached = await api.ok('GET', '/api/ai/mood-insights');
      expect(cached['cachedAt'], isNotNull);
    });

    test(
      'companion chat replies, saves history and guards crisis messages',
      () async {
        final reply = await api.ok(
          'POST',
          '/api/chat',
          body: {'companionName': 'Zen', 'message': 'Work was stressful today'},
        );
        expect((reply['reply'] as String).length, inInclusiveRange(1, 230));
        final history = await api.ok('GET', '/api/chat/Zen');
        expect(history['messages'], hasLength(2));
        final crisis = await api.ok(
          'POST',
          '/api/chat',
          body: {'companionName': 'Zen', 'message': 'I want to kill myself'},
        );
        expect(crisis['reply'], contains('crisis line'));
      },
    );

    test('journal create, edit, archive, recover and purge', () async {
      final entry = await api.ok(
        'POST',
        '/api/journal',
        body: {'title': 'Test', 'content': 'Body'},
        status: 201,
      );
      expect(entry['tag'], 'okay');
      final id = entry['_id'];
      expect(
        (await api.ok('PUT', '/api/journal/$id', body: {'tag': 'good'}))['tag'],
        'good',
      );
      await api.ok('DELETE', '/api/journal/$id');
      final archived = await api.list('GET', '/api/journal?archived=true');
      expect(archived.map((e) => e['_id']), contains(id));
      await api.ok('POST', '/api/journal/$id/recover');
      await api.ok('DELETE', '/api/journal/$id');
      await api.ok('DELETE', '/api/journal/$id/permanent');
      expect((await api.call('POST', '/api/journal/$id/recover')).$1, 404);
    });

    test('forums post, like, comment, report and archive', () async {
      final list = await api.list('GET', '/api/forums');
      expect(list, isNotEmpty);
      expect(list.every((p) => items(p['comments']).isEmpty), isTrue);

      final post = await api.ok(
        'POST',
        '/api/forums',
        body: {'title': 'Hi', 'content': 'First post'},
        status: 201,
      );
      expect(post['authorName'], 'Anonymous');
      expect(post['isMine'], isTrue);
      final id = post['id'];
      expect(await api.ok('POST', '/api/forums/$id/like'), {
        'likes': 1,
        'likedByMe': true,
      });
      expect(await api.ok('POST', '/api/forums/$id/like'), {
        'likes': 0,
        'likedByMe': false,
      });
      final commented = await api.ok(
        'POST',
        '/api/forums/$id/comments',
        body: {'text': 'Thanks'},
        status: 201,
      );
      expect(commented['commentCount'], 1);
      await api.ok('POST', '/api/forums/$id/report', body: {'reason': 'spam'});
      await api.ok('DELETE', '/api/forums/$id');
      final after = await api.list('GET', '/api/forums');
      expect(after.map((p) => p['id']), isNot(contains(id)));
      await api.ok('POST', '/api/forums/$id/recover');
    });

    test('friends, requests and a sample friend who replies', () async {
      final friends = await api.ok('GET', '/api/friends');
      final list = items(friends['friends']);
      expect(list, isNotEmpty);
      expect(list.first['currentMood'], isNotNull);
      final incoming = items(obj(friends['pending'])['incoming']);
      expect(incoming, isNotEmpty);
      final accepted = await api.ok(
        'POST',
        '/api/friends/${incoming.first['id']}/accept',
      );
      expect(obj(obj(accepted['friend'])['friend'])['name'], 'Leo Park');

      final friendshipId = list.first['id'] as String;
      final friendId = obj(list.first['friend'])['id'] as String;
      final reply = DemoRealtime.instance.roomEvents
          .firstWhere(
            (e) =>
                e.event == 'friends:message' && e.payload['sender'] == friendId,
          )
          .timeout(const Duration(seconds: 10));
      final sent = await api.ok(
        'POST',
        '/api/friends/$friendshipId/messages',
        body: {'text': 'How was your day?'},
        status: 201,
      );
      expect(sent['friendshipId'], friendshipId);
      expect((await reply).payload['text'], isNotEmpty);

      final unsent = await api.ok(
        'POST',
        '/api/friends/$friendshipId/messages/${sent['id']}/unsend',
      );
      expect(unsent['status'], 'unsent');
      final search = await api.ok(
        'GET',
        '/api/friends/$friendshipId/messages/search?q=day',
      );
      expect(
        items(search['results']).map((m) => m['id']),
        isNot(contains(sent['id'])),
      );
    });

    test('other people never show an email, and requests use the ID', () async {
      final part = await api.ok(
        'GET',
        '/api/users/search/query?query=@example',
      );
      expect(part['results'], isEmpty);
      final suggested = items(
        (await api.ok('GET', '/api/users/search/suggested'))['results'],
      );
      expect(suggested, isNotEmpty);
      expect(jsonEncode(suggested), isNot(contains('@')));
      expect(
        jsonEncode(await api.ok('GET', '/api/friends')),
        isNot(contains('@example')),
      );
      final sent = await api.ok(
        'POST',
        '/api/friends/request',
        body: {'userId': suggested.first['id']},
        status: 201,
      );
      expect(obj(obj(sent['request'])['friend'])['id'], suggested.first['id']);
    });

    test('notifications list and mark read', () async {
      final page = await api.ok('GET', '/api/notifications');
      expect(page['items'], isNotEmpty);
      final messages = page['unreadMessages'] as int;
      expect(messages, greaterThan(0));
      final unread = items(page['items']).firstWhere(
        (n) => n['isRead'] == false && n['type'] == 'friend_message',
      );
      await api.ok(
        'POST',
        '/api/notifications/read-all',
        body: {'friendshipId': obj(unread['payload'])['friendshipId']},
      );
      final after = await api.ok('GET', '/api/notifications');
      expect(after['unreadMessages'], lessThan(messages));
      await api.ok('POST', '/api/notifications/read-all');
      expect((await api.ok('GET', '/api/notifications'))['unreadCount'], 0);
    });

    test('profiles, search and MBTI', () async {
      final own = await api.ok('GET', '/api/users/profile/$me');
      expect(obj(own['user'])['name'], 'Alex Rivera');
      expect(own['currentStreak'], greaterThan(0));

      final noor = items(
        (await api.ok('GET', '/api/users/search/query?query=noor'))['results'],
      ).single;
      expect(
        (await api.call('GET', '/api/users/profile/${noor['id']}')).$1,
        403,
      );

      final mbti = await api.ok(
        'POST',
        '/api/users/$me/mbti/submit',
        body: {'answers': List.filled(30, 3)},
      );
      expect(obj(mbti['result'])['type'], hasLength(4));
      expect((await api.ok('GET', '/api/users/$me/mbti/history'))['total'], 3);
      expect(
        (await api.call(
          'POST',
          '/api/users/$me/mbti/submit',
          body: {
            'answers': [1],
          },
        )).$1,
        400,
      );
    });

    test('resources and mood analysis personalize offline', () async {
      final resources = await api.ok('GET', '/api/resources');
      expect(resources['personalized'], isTrue);
      expect(resources['aiProvider'], 'fallback');
      expect(resources['resources'], hasLength(12));
      expect(
        items(resources['resources']).every((r) => !r.containsKey('tags')),
        isTrue,
      );

      final analysis = await api.ok(
        'POST',
        '/api/ai/analyze-day',
        body: {'scope': 'week'},
      );
      expect(analysis['detectedMood'], isNotEmpty);
      expect(analysis['links'], hasLength(5));
      final withLinks = await api.ok('GET', '/api/resources');
      expect(withLinks['analysisScope'], 'week');
    });
  });

  group('with the Groq proxy', () {
    late Api api;
    late List<(String, Json)> proxyCalls;
    var failProxy = false;

    setUp(() async {
      proxyCalls = [];
      failProxy = false;
      final network = MockClient((request) async {
        expect(request.url.toString(), startsWith('https://proxy.test/'));
        final body = jsonDecode(request.body) as Json;
        proxyCalls.add((request.url.path, body));
        if (failProxy) return http.Response('{"error":"busy"}', 429);
        final reply = switch (request.url.path) {
          '/chat' => {'reply': 'Groq says hi.'},
          '/insights' => {
            'aiMessage': 'Nice upward trend.',
            'tasks': [
              {
                'title': 'Walk',
                'description': 'Ten minutes outside.',
                'points': 10,
              },
            ],
          },
          '/analyze' => {
            'detectedMood': 'calm',
            'links': [
              for (final n in [1, 2, 3])
                {'title': 'Link $n', 'url': 'https://example.org/$n'},
            ],
          },
          '/resources' => {
            'recommendations': [
              {'id': 'sleep_foundation', 'reason': 'Rest up.'},
            ],
          },
          _ => throw StateError('unexpected ${request.url}'),
        };
        return http.Response(
          jsonEncode(reply),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      api = await freshApi(network: network, aiProxyUrl: 'https://proxy.test');
      await api.login();
    });

    test('chat sends the saved history and uses the model reply', () async {
      await api.ok(
        'POST',
        '/api/chat',
        body: {'companionName': 'Dreamer', 'message': 'Hello'},
      );
      final (path, body) = proxyCalls.single;
      expect(path, '/chat');
      expect(body['companionName'], 'Dreamer');
      expect(body['history'], isNotEmpty);
      final history = await api.ok('GET', '/api/chat/Dreamer');
      expect(items(history['messages']).last['text'], 'Groq says hi.');
    });

    test('crisis messages never reach the model', () async {
      final reply = await api.ok(
        'POST',
        '/api/chat',
        body: {'companionName': 'Zen', 'message': 'I want to end my life'},
      );
      expect(reply['reply'], contains('crisis line'));
      expect(proxyCalls, isEmpty);
    });

    test('insights, analysis and resources come from Groq', () async {
      final insights = await api.ok('GET', '/api/ai/mood-insights');
      expect(insights['aiProvider'], 'groq');
      expect(insights['aiMessage'], 'Nice upward trend.');
      expect(proxyCalls.single.$2['last7'], hasLength(7));

      final analysis = await api.ok(
        'POST',
        '/api/ai/analyze-day',
        body: {'scope': 'day'},
      );
      expect(analysis['detectedMood'], 'calm');

      final resources = await api.ok('GET', '/api/resources');
      expect(resources['aiProvider'], 'groq');
      final first = items(resources['resources']).first;
      expect(first['id'], 'sleep_foundation');
      expect(first['recommendationReason'], 'Rest up.');
      expect(resources['moodLinks'], hasLength(3));
    });

    test('a failing proxy falls back without an error', () async {
      failProxy = true;
      final reply = await api.ok(
        'POST',
        '/api/chat',
        body: {'companionName': 'Zen', 'message': 'Hello'},
      );
      expect(reply['reply'], isNotEmpty);
      expect(
        (await api.ok('GET', '/api/ai/mood-insights'))['aiProvider'],
        'fallback',
      );
      expect((await api.ok('GET', '/api/resources'))['aiProvider'], 'fallback');
    });
  });
}
