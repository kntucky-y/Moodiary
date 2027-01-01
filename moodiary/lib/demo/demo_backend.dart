import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'demo_ai.dart';
import 'demo_clinics.dart';
import 'demo_config.dart';
import 'demo_groq.dart';
import 'demo_mbti.dart';
import 'demo_realtime.dart';
import 'demo_seed.dart';
import 'demo_store.dart';

/// An error the handlers raise to answer with `{error: message}`, the same
/// body the Express routes sent.
class DemoHttpError implements Exception {
  const DemoHttpError(this.status, this.message);

  final int status;
  final String message;
}

class _Reply {
  const _Reply(this.status, this.body);

  final int status;
  final Object? body;
}

class DemoRequest {
  DemoRequest({
    required this.method,
    required this.path,
    required this.query,
    required this.body,
    required this.authHeader,
  });

  final String method;
  final String path;
  final Map<String, String> query;
  final Json body;
  final String? authHeader;
  Map<String, String> params = const {};
  String? userId;

  String param(String name) => params[name] ?? '';
}

typedef _Handler = FutureOr<Object?> Function(DemoRequest req);

class _Route {
  _Route(
    this.method,
    String pattern,
    this.handler, {
    this.auth = true,
    this.slow = false,
  }) : _names = [],
       _regex = RegExp('');

  final String method;
  final _Handler handler;
  final bool auth;

  /// AI routes answer a little slower, so the "thinking" states are visible.
  final bool slow;
  final List<String> _names;
  RegExp _regex;

  void compile(String pattern) {
    final source = pattern.replaceAllMapped(RegExp(r':(\w+)'), (m) {
      _names.add(m[1]!);
      return '([^/]+)';
    });
    _regex = RegExp('^$source\$');
  }

  Map<String, String>? match(String method, String path) {
    if (method != this.method) return null;
    final m = _regex.firstMatch(path);
    if (m == null) return null;
    return {
      for (var i = 0; i < _names.length; i++)
        _names[i]: Uri.decodeComponent(m[i + 1]!),
    };
  }
}

/// Sends `/api/*` requests for the demo host to the in-browser backend and
/// everything else (fonts, map tiles, OpenStreetMap lookups) to the network.
class DemoClient extends http.BaseClient {
  DemoClient(this._backend, this._network);

  final DemoBackend _backend;
  final http.Client _network;

  static final String _apiHost = Uri.parse(kDemoApiBaseUrl).host;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.host == _apiHost) return _backend.handle(request);
    return _network.send(request);
  }

  // The http package closes a client after each top-level call; the shared
  // network client must outlive those, so closing is a no-op here.
  @override
  void close() {}
}

class DemoBackend {
  DemoBackend._(this._store, this._network, String aiProxyUrl)
    : _ai = DemoGroq(_network, baseUrl: aiProxyUrl) {
    _registerRoutes();
  }

  static DemoBackend? _instance;

  static DemoBackend get instance {
    final backend = _instance;
    if (backend == null) {
      throw StateError('DemoBackend.init must run before the app starts');
    }
    return backend;
  }

  /// [network] must be a client created outside the demo zone, so it talks
  /// to the real network.
  static Future<DemoBackend> init({
    required http.Client network,
    String aiProxyUrl = kAiProxyUrl,
  }) async {
    return _instance ??= DemoBackend._(
      await DemoStore.open(),
      network,
      aiProxyUrl,
    );
  }

  /// Lets tests start from a fresh backend.
  static void debugClear() => _instance = null;

  final DemoStore _store;
  final http.Client _network;
  final DemoGroq _ai;
  final Random _rng = Random();
  final List<_Route> _routes = [];
  final Map<String, Timer> _botReplyTimers = {};

  /// The account the last authenticated request came from. Realtime events
  /// are only pushed to the app for this user, like a socket's user room.
  String? _sessionUserId;

  Future<void> reset() async {
    for (final timer in _botReplyTimers.values) {
      timer.cancel();
    }
    _botReplyTimers.clear();
    await _store.reset();
  }

  // ── Plumbing ─────────────────────────────────────────────────────────

  Future<http.StreamedResponse> handle(http.BaseRequest request) async {
    final bytes = await request.finalize().toBytes();
    Json body = {};
    if (bytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is Json) body = decoded;
      } catch (_) {
        // Non-JSON bodies are treated as empty, as express.json() did.
      }
    }
    final req = DemoRequest(
      method: request.method.toUpperCase(),
      path: request.url.path,
      query: request.url.queryParameters,
      body: body,
      authHeader:
          request.headers['Authorization'] ?? request.headers['authorization'],
    );

    final reply = await _dispatch(req);
    final encoded = utf8.encode(jsonEncode(reply.body));
    return http.StreamedResponse(
      Stream.value(encoded),
      reply.status,
      contentLength: encoded.length,
      request: request,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  Future<_Reply> _dispatch(DemoRequest req) async {
    for (final route in _routes) {
      final params = route.match(req.method, req.path);
      if (params == null) continue;
      req.params = params;
      // Short delays keep loading states honest without making the demo
      // feel slow. AI routes that reach Groq already take real time.
      final slow = route.slow && !_ai.enabled;
      await Future<void>.delayed(
        Duration(
          milliseconds: slow ? 650 + _rng.nextInt(600) : 90 + _rng.nextInt(180),
        ),
      );
      try {
        req.userId = _userFromToken(req.authHeader);
        if (route.auth && req.userId == null) {
          throw DemoHttpError(
            401,
            req.authHeader == null
                ? 'No token provided'
                : 'Invalid or expired token',
          );
        }
        if (req.userId != null) _sessionUserId = req.userId;
        final result = await route.handler(req);
        _store.save();
        return result is _Reply ? result : _Reply(200, result);
      } on DemoHttpError catch (error) {
        return _Reply(error.status, {'error': error.message});
      } catch (_) {
        return const _Reply(500, {
          'error': 'Something went wrong in the demo backend',
        });
      }
    }
    return const _Reply(404, {'error': 'Not found'});
  }

  void _on(
    String method,
    String pattern,
    _Handler handler, {
    bool auth = true,
    bool slow = false,
  }) {
    _routes.add(
      _Route(method, pattern, handler, auth: auth, slow: slow)
        ..compile(pattern),
    );
  }

  String _signToken(String userId) {
    String encode(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final issuedAt = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return [
      encode({'alg': 'HS256', 'typ': 'JWT'}),
      encode({
        'userId': userId,
        'iat': issuedAt,
        'exp': issuedAt + 7 * 24 * 3600,
      }),
      'demo-signature',
    ].join('.');
  }

  String? _userFromToken(String? header) {
    if (header == null || !header.startsWith('Bearer ')) return null;
    final parts = header.substring(7).split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final userId = payload is Json ? payload['userId']?.toString() : null;
      return _store.findById(Col.users, userId) == null ? null : userId;
    } catch (_) {
      return null;
    }
  }

  // ── Shared helpers ───────────────────────────────────────────────────

  Json _user(String? id) {
    final user = _store.findById(Col.users, id);
    if (user == null) throw const DemoHttpError(404, 'User not found');
    return user;
  }

  void _ensureOwnUser(DemoRequest req) {
    if (req.userId != req.param('id')) {
      throw const DemoHttpError(403, 'Unauthorized');
    }
  }

  bool _isObjectId(String value) =>
      RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(value);

  int _intQuery(DemoRequest req, String key, int fallback, int min, int max) =>
      (int.tryParse(req.query[key] ?? '') ?? fallback).clamp(min, max);

  List<String> _ids(Json doc, String key) =>
      (doc[key] as List? ?? const []).map((e) => e.toString()).toList();

  String _str(Object? value) => value == null ? '' : value.toString();

  /// Port of the API's normalizeSnippet: one line, clipped with "...".
  String _snippet(Object? value, int maxLen) {
    final clean = _str(value).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= maxLen) return clean;
    return '${clean.substring(0, maxLen - 3)}...';
  }

  String _isoDay(Object? iso) {
    final value = _str(iso);
    return value.length >= 10 ? value.substring(0, 10) : 'recent';
  }

  List<Json> _recentJournals(String? userId, int count) =>
      (_store
              .where(
                Col.journals,
                (j) => j['userId'] == userId && j['isArchived'] != true,
              )
              .toList()
            ..sort(
              (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
            ))
          .take(count)
          .toList();

  Json _touch(Json doc) {
    doc['updatedAt'] = isoNow();
    return doc;
  }

  Json _sanitizeAuthUser(Json user) => {
    'id': user['_id'],
    'name': user['name'],
    'email': user['email'],
    'avatarUrl': user['avatarUrl'],
    'provider': user['provider'],
    'mbtiLatestType': user['mbtiLatestType'],
    'mbtiLastTestedAt': user['mbtiLastTestedAt'],
    'mbtiAttemptsCount': user['mbtiAttemptsCount'] ?? 0,
  };

  Json _sanitizeUser(Json user) => {
    'id': user['_id'],
    'name': user['name'],
    'email': user['email'],
    'avatarUrl': user['avatarUrl'],
    'bio': user['bio'],
    'provider': user['provider'],
    'isProfilePublic': user['isProfilePublic'] == true,
    'createdAt': user['createdAt'],
    'mbtiLatestType': user['mbtiLatestType'],
    'mbtiLastTestedAt': user['mbtiLastTestedAt'],
    'mbtiAttemptsCount': user['mbtiAttemptsCount'] ?? 0,
  };

  Json _publicCard(Json user) => {
    'id': user['_id'],
    'name': user['name'],
    'avatarUrl': user['avatarUrl'],
    'bio': user['bio'],
  };

  Json _populated(Json user) => {
    '_id': user['_id'],
    'name': user['name'],
    'avatarUrl': user['avatarUrl'],
  };

  Json _authResponse(Json user) => {
    'token': _signToken(user['_id'] as String),
    'user': _sanitizeAuthUser(user),
  };

  Json? _latestMood(String userId) {
    final logs =
        _store
            .where(
              Col.moods,
              (m) => m['userId'] == userId && m['moodLevel'] != null,
            )
            .toList()
          ..sort((a, b) {
            final byKey = _str(b['dateKey']).compareTo(_str(a['dateKey']));
            return byKey != 0
                ? byKey
                : _str(b['createdAt']).compareTo(_str(a['createdAt']));
          });
    return logs.isEmpty ? null : logs.first;
  }

  Json? _formatCurrentMood(Json? log) {
    if (log == null) return null;
    final level = ((log['moodLevel'] as num?)?.toInt() ?? 3).clamp(1, 5);
    return {
      'level': level,
      'label': moodLabels[level - 1],
      'asset': moodAssets[level - 1],
      'dateKey': log['dateKey'],
    };
  }

  void _notify(List<String> recipients, Json payload) {
    final now = isoNow();
    for (final recipient in recipients.toSet()) {
      // Only the signed-in visitor ever reads notifications, so the sample
      // users' inboxes are not stored.
      if (recipient != _sessionUserId) continue;
      _store.insert(Col.notifications, {
        '_id': newObjectId(),
        'recipient': recipient,
        'type': payload['type'] ?? 'generic',
        'payload': payload,
        'isRead': false,
        'readAt': null,
        'createdAt': now,
        'updatedAt': now,
        '__v': 0,
      });
      DemoRealtime.instance.pushNotification(payload);
    }
    _store.save();
  }

  // ── Routes ───────────────────────────────────────────────────────────

  void _registerRoutes() {
    _on(
      'GET',
      '/api/health',
      (_) => {'status': 'ok', 'mode': 'demo'},
      auth: false,
    );

    // Auth
    _on('POST', '/api/auth/register', _register, auth: false);
    _on('POST', '/api/auth/login', _login, auth: false);
    _on('POST', '/api/auth/forgot-password', _forgotPassword, auth: false);
    _on('POST', '/api/auth/reset-password', _resetPassword, auth: false);
    _on('POST', '/api/auth/push-token', (_) => {'status': 'registered'});
    _on('DELETE', '/api/auth/push-token', (_) => {'status': 'removed'});

    // Moods
    _on('GET', '/api/moods', _listMoods);
    _on('POST', '/api/moods', _upsertMood);

    // Journal
    _on('GET', '/api/journal', _listJournal);
    _on('POST', '/api/journal', _createJournal);
    _on('PUT', '/api/journal/:id', _updateJournal);
    _on('DELETE', '/api/journal/:id/permanent', _purgeJournal);
    _on('DELETE', '/api/journal/:id', _archiveJournal);
    _on('POST', '/api/journal/:id/recover', _recoverJournal);

    // Companion chat
    _on('GET', '/api/chat/:companionName', _chatHistory);
    _on('POST', '/api/chat', _chat, slow: true);

    // AI
    _on('GET', '/api/ai/mood-insights', _moodInsights, slow: true);
    _on('POST', '/api/ai/analyze-day', _analyzeDay, slow: true);

    // Forums
    _on('GET', '/api/forums', _listPosts);
    _on('POST', '/api/forums', _createPost);
    _on('GET', '/api/forums/:id', _getPost);
    _on('POST', '/api/forums/:id/like', _likePost);
    _on('POST', '/api/forums/:id/comments', _commentPost);
    _on('POST', '/api/forums/:id/report', _reportPost);
    _on('POST', '/api/forums/:id/recover', _recoverPost);
    _on('DELETE', '/api/forums/:id/permanent', _purgePost);
    _on('DELETE', '/api/forums/:id', _archivePost);

    // Friends
    _on('GET', '/api/friends', _listFriends);
    _on('POST', '/api/friends/request', _friendRequest);
    _on('POST', '/api/friends/:id/accept', _acceptRequest);
    _on('POST', '/api/friends/:id/reject', _rejectRequest);
    _on('GET', '/api/friends/:id/messages/search', _searchMessages);
    _on('GET', '/api/friends/:id/messages', _listMessages);
    _on('POST', '/api/friends/:id/messages/clear', _clearMessages);
    _on('POST', '/api/friends/:id/messages', _sendMessage);
    _on('DELETE', '/api/friends/:id/messages/:messageId', _deleteMessage);
    _on('POST', '/api/friends/:id/messages/:messageId/unsend', _unsendMessage);
    _on('POST', '/api/friends/:id/partner/request', _partnerRequest);
    _on('POST', '/api/friends/:id/partner/accept', _partnerAccept);
    _on('POST', '/api/friends/:id/partner/decline', _partnerDecline);
    _on('POST', '/api/friends/:id/partner/remove', _partnerRemove);
    _on('DELETE', '/api/friends/:id', _unfriend);

    // Notifications
    _on('GET', '/api/notifications', _listNotifications);
    _on('POST', '/api/notifications/read-all', _readAllNotifications);
    _on('POST', '/api/notifications/:id/read', _readNotification);
    _on('DELETE', '/api/notifications/:id', _deleteNotification);

    // Users
    _on('GET', '/api/users/profile/:id', _profile, auth: false);
    _on('GET', '/api/users/search/query', _searchUsers);
    _on('GET', '/api/users/search/suggested', _suggestedUsers);
    _on('POST', '/api/users/:id/report', _reportUser);
    _on('POST', '/api/users/:id/mbti/submit', _submitMbti);
    _on('GET', '/api/users/:id/mbti/history', _mbtiHistory);
    _on('POST', '/api/users/:id/block', _blockUser);
    _on('POST', '/api/users/:id/unblock', _unblockUser);
    _on(
      'GET',
      '/api/users/:id/blocked',
      (req) => _populatedList(req, 'blockedUsers'),
    );
    _on('POST', '/api/users/:id/mute', _muteUser);
    _on('POST', '/api/users/:id/unmute', _unmuteUser);
    _on(
      'GET',
      '/api/users/:id/muted',
      (req) => _populatedList(req, 'mutedUsers'),
    );
    _on('POST', '/api/users/:id/weekly-report', _weeklyReport);
    _on('PATCH', '/api/users/:id', _updateProfile);
    _on('DELETE', '/api/users/:id', _deleteAccount);

    // Resources
    _on(
      'GET',
      '/api/resources/categories/list',
      (_) => {'categories': _resourceCategories},
      auth: false,
    );
    _on('GET', '/api/resources/clinics/nearby', _clinics, auth: false);
    _on('GET', '/api/resources', _resources, auth: false, slow: true);
  }

  // ── Auth ─────────────────────────────────────────────────────────────

  // The demo never stores passwords: visitors may type a real one by habit,
  // and nothing here needs it. Length rules still apply so forms behave as
  // they did against the API.

  Object _register(DemoRequest req) {
    final name = _str(req.body['name']).trim();
    final email = _str(req.body['email']).trim().toLowerCase();
    final password = _str(req.body['password']);
    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      throw const DemoHttpError(400, 'All fields are required');
    }
    if (password.trim().length < 8) {
      throw const DemoHttpError(
        400,
        'Password must be at least 8 characters long',
      );
    }
    if (_store.findOne(Col.users, (u) => u['email'] == email) != null) {
      throw const DemoHttpError(409, 'Email already in use');
    }
    final now = isoNow();
    final user = <String, dynamic>{
      '_id': newObjectId(),
      'name': name,
      'email': email,
      'provider': 'local',
      'avatarUrl': '',
      'bio': '',
      'isProfilePublic': false,
      'mbtiLatestType': null,
      'mbtiLatestScores': null,
      'mbtiLastTestedAt': null,
      'mbtiAttemptsCount': 0,
      'blockedUsers': <String>[],
      'mutedUsers': <String>[],
      'pushTokens': <String>[],
      'createdAt': now,
      'updatedAt': now,
      '__v': 0,
    };
    _store.insert(Col.users, user);
    return _Reply(201, _authResponse(user));
  }

  Future<Object> _login(DemoRequest req) async {
    final email = _str(req.body['email']).trim().toLowerCase();
    final password = _str(req.body['password']);
    if (email.isEmpty || password.isEmpty) {
      throw const DemoHttpError(400, 'Email and password are required');
    }
    var user = _store.findOne(Col.users, (u) => u['email'] == email);
    if (user == null && email == kDemoEmail) {
      // The demo account was deleted from the account screen; bring the
      // whole sample world back so "Explore the demo" always works.
      await reset();
      user = _store.findOne(Col.users, (u) => u['email'] == email);
    }
    if (user == null) {
      throw const DemoHttpError(401, 'Invalid email or password');
    }
    return _authResponse(user);
  }

  Object _forgotPassword(DemoRequest req) {
    final email = _str(req.body['email']).trim().toLowerCase();
    if (email.isEmpty) throw const DemoHttpError(400, 'Email is required');
    final user = _store.findOne(Col.users, (u) => u['email'] == email);
    if (user == null) {
      return {'message': 'If that email exists, a reset code has been sent'};
    }
    final code = (100000 + _rng.nextInt(900000)).toString();
    user['resetCode'] = code;
    user['resetCodeExpires'] = isoDate(
      DateTime.now().add(const Duration(minutes: 10)),
    );
    // There is no inbox in the demo, so the code is shown instead of emailed.
    return {'message': 'Demo mode sends no email. Your reset code is $code'};
  }

  Object _resetPassword(DemoRequest req) {
    final password = _str(req.body['password']);
    if (password.isEmpty) {
      throw const DemoHttpError(400, 'New password is required');
    }
    if (password.trim().length < 8) {
      throw const DemoHttpError(
        400,
        'Password must be at least 8 characters long',
      );
    }
    final code = _str(req.body['code'] ?? req.body['token']).trim();
    if (code.isEmpty) throw const DemoHttpError(400, 'Reset code is required');
    final email = _str(req.body['email']).trim().toLowerCase();
    final now = DateTime.now();
    final user = _store.findOne(Col.users, (u) {
      final expires = parseIso(u['resetCodeExpires']);
      return u['resetCode'] == code &&
          expires != null &&
          expires.isAfter(now) &&
          (email.isEmpty || u['email'] == email);
    });
    if (user == null) {
      throw const DemoHttpError(400, 'Reset code is invalid or expired');
    }
    user
      ..remove('resetCode')
      ..remove('resetCodeExpires');
    _touch(user);
    return _authResponse(user);
  }

  // ── Moods ────────────────────────────────────────────────────────────

  Object _listMoods(DemoRequest req) {
    final logs =
        _store.where(Col.moods, (m) => m['userId'] == req.userId).toList()
          ..sort((a, b) => _str(a['dateKey']).compareTo(_str(b['dateKey'])));
    return logs;
  }

  Object _upsertMood(DemoRequest req) {
    final dateKey = _str(req.body['dateKey']);
    if (dateKey.isEmpty) throw const DemoHttpError(400, 'dateKey is required');
    final existing = _store.findOne(
      Col.moods,
      (m) => m['userId'] == req.userId && m['dateKey'] == dateKey,
    );
    T pick<T>(String key, T fallback) {
      final value = req.body[key];
      if (value != null && value is T) return value;
      final current = existing?[key];
      return current is T ? current : fallback;
    }

    final moodLevel = pick<num?>('moodLevel', null)?.toInt();
    final activities = pick<List<dynamic>>(
      'activities',
      const [],
    ).map((e) => e.toString()).toList();
    final activityScore = pick<num>('activityScore', 0).toInt();
    var taskScore = pick<num>('taskScore', 0).toInt();
    final completedTasks = [
      ...(existing?['completedTasks'] as List? ?? const []).whereType<Json>(),
    ];
    final task = req.body['task'];
    if (task is Map) {
      final saved = completedTasks
          .where((t) => t['title'] == task['title'])
          .firstOrNull;
      if (task['done'] == true && saved == null) {
        completedTasks.add({'title': task['title'], 'points': task['points']});
        taskScore += (task['points'] as num).toInt();
      } else if (task['done'] == false && saved != null) {
        completedTasks.remove(saved);
        taskScore -= (saved['points'] as num).toInt();
      }
    }
    final now = isoNow();
    final log = buildMoodLog(
      id: (existing?['_id'] as String?) ?? newObjectId(),
      userId: req.userId!,
      dateKey: dateKey,
      moodLevel: moodLevel?.clamp(1, 5),
      activities: activities,
      activityScore: activityScore,
      taskScore: taskScore,
      completedTasks: completedTasks,
      createdAt: (existing?['createdAt'] as String?) ?? now,
      updatedAt: now,
    );
    if (existing != null) {
      existing
        ..clear()
        ..addAll(log);
      return existing;
    }
    _store.insert(Col.moods, log);
    return log;
  }

  // ── Journal ──────────────────────────────────────────────────────────

  Json _ownJournal(DemoRequest req, {required bool archived}) {
    final entry = _store.findOne(
      Col.journals,
      (j) =>
          j['_id'] == req.param('id') &&
          j['userId'] == req.userId &&
          (j['isArchived'] == true) == archived,
    );
    if (entry == null) throw const DemoHttpError(404, 'Entry not found');
    return entry;
  }

  Object _listJournal(DemoRequest req) {
    final archived = req.query['archived'] == 'true';
    return _store
        .where(
          Col.journals,
          (j) =>
              j['userId'] == req.userId &&
              (j['isArchived'] == true) == archived,
        )
        .toList()
      ..sort((a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])));
  }

  Object _createJournal(DemoRequest req) {
    final title = _str(req.body['title']).trim();
    final content = _str(req.body['content']);
    if (title.isEmpty || content.isEmpty) {
      throw const DemoHttpError(400, 'title and content are required');
    }
    final now = isoNow();
    final tag = _str(req.body['tag']);
    final entry = <String, dynamic>{
      '_id': newObjectId(),
      'userId': req.userId,
      'title': title,
      'content': content,
      'tag': tag.isEmpty ? 'okay' : tag,
      'isArchived': false,
      'archivedAt': null,
      'createdAt': now,
      'updatedAt': now,
      '__v': 0,
    };
    _store.insert(Col.journals, entry);
    return _Reply(201, entry);
  }

  Object _updateJournal(DemoRequest req) {
    final entry = _ownJournal(req, archived: false);
    for (final key in ['title', 'content', 'tag']) {
      if (req.body[key] != null) {
        entry[key] = key == 'title'
            ? _str(req.body[key]).trim()
            : _str(req.body[key]);
      }
    }
    return _touch(entry);
  }

  Object _archiveJournal(DemoRequest req) {
    final entry = _ownJournal(req, archived: false)
      ..['isArchived'] = true
      ..['archivedAt'] = isoNow();
    return {'success': true, 'entry': _touch(entry)};
  }

  Object _recoverJournal(DemoRequest req) {
    final entry = _ownJournal(req, archived: true)
      ..['isArchived'] = false
      ..['archivedAt'] = null;
    return {'success': true, 'entry': _touch(entry)};
  }

  Object _purgeJournal(DemoRequest req) {
    final entry = _ownJournal(req, archived: true);
    _store.removeWhere(Col.journals, (j) => identical(j, entry));
    return {'success': true};
  }

  // ── Companion chat ───────────────────────────────────────────────────

  Json? _chatRecord(String? userId, String companionName) => _store.findOne(
    Col.chatHistories,
    (c) => c['userId'] == userId && c['companionName'] == companionName,
  );

  Object _chatHistory(DemoRequest req) {
    final record = _chatRecord(req.userId, req.param('companionName'));
    return {'messages': record?['messages'] ?? const []};
  }

  Future<Object> _chat(DemoRequest req) async {
    final message = _str(req.body['message']);
    if (message.isEmpty) throw const DemoHttpError(400, 'Message is required');
    final companionName = _str(req.body['companionName']);
    final user = _user(req.userId);
    final history =
        (_chatRecord(req.userId, companionName)?['messages'] as List? ??
                const [])
            .whereType<Json>()
            .toList();
    final reply =
        crisisReplyFor(message) ??
        await _ai.chat(
          companionName: companionName,
          message: message,
          history: history,
        ) ??
        companionReply(
          companionName: companionName,
          message: message,
          history: history,
          context: DemoAiContext(
            firstName: _str(user['name']).split(' ').first,
            todayMoodLevel:
                (_store.findOne(
                          Col.moods,
                          (m) =>
                              m['userId'] == req.userId &&
                              m['dateKey'] == dateKeyOf(DateTime.now()),
                        )?['moodLevel']
                        as num?)
                    ?.toInt(),
          ),
        );

    // Looked up again: the record may have been created while Groq answered.
    var record = _chatRecord(req.userId, companionName);

    final now = isoNow();
    if (record == null) {
      record = <String, dynamic>{
        '_id': newObjectId(),
        'userId': req.userId,
        'companionName': companionName,
        'messages': <Json>[],
        'createdAt': now,
        'updatedAt': now,
        '__v': 0,
      };
      _store.insert(Col.chatHistories, record);
    }
    (record['messages'] as List)
      ..add({'role': 'user', 'text': message})
      ..add({'role': 'model', 'text': reply});
    _touch(record);
    return {'reply': reply};
  }

  // ── AI insights ──────────────────────────────────────────────────────

  List<String> _recentDateKeys(int days) {
    final now = DateTime.now();
    return [
      for (var i = days - 1; i >= 0; i--)
        dateKeyOf(DateTime(now.year, now.month, now.day - i)),
    ];
  }

  int? _moodIndex(Json? log) {
    if (log == null) return null;
    final level = (log['moodLevel'] as num?)?.toDouble() ?? 0;
    final activityScore = (log['activityScore'] as num?)?.toDouble() ?? 0;
    if (level <= 0) return null;
    return (level * 2 + (activityScore / 2).round()).round().clamp(1, 10);
  }

  double? _average(Iterable<int?> values) {
    final valid = values.whereType<int>().toList();
    if (valid.isEmpty) return null;
    return valid.reduce((a, b) => a + b) / valid.length;
  }

  static const _fallbackInsightMessage =
      'I see your recent mood pattern. What has been helping you feel even a little better lately?';

  static const _defaultBoosters = [
    {'activity': 'Exercise', 'reason': 'Movement often lifts mood quickly.'},
    {
      'activity': 'Journaling',
      'reason': 'Writing it out can ease mental load.',
    },
    {'activity': 'Good Sleep', 'reason': 'Rest helps stabilize mood swings.'},
  ];

  List<Json> _boosters(List<Json> logs, double? baseline) {
    if (logs.isEmpty || baseline == null) return _defaultBoosters;
    final stats = <String, (double, int)>{};
    for (final log in logs) {
      final index = _moodIndex(log);
      if (index == null) continue;
      for (final activity in (log['activities'] as List? ?? const [])) {
        final key = activity.toString();
        final (total, count) = stats[key] ?? (0.0, 0);
        stats[key] = (total + index, count + 1);
      }
    }
    final ranked =
        stats.entries
            .map((e) => (e.key, e.value.$1 / e.value.$2 - baseline))
            .where((e) => e.$2 > 0.2)
            .toList()
          ..sort((a, b) => b.$2.compareTo(a.$2));
    if (ranked.isEmpty) return _defaultBoosters;
    return [
      for (final (activity, _) in ranked.take(3))
        {
          'activity': activity,
          'reason':
              'Your mood tends to run higher on ${activity.toLowerCase()} days.',
        },
    ];
  }

  Future<Object> _moodInsights(DemoRequest req) async {
    final now = DateTime.now();
    final userLogs = _store
        .where(Col.moods, (m) => m['userId'] == req.userId)
        .toList();
    userLogs.sort((a, b) {
      final byUpdated = _str(b['updatedAt']).compareTo(_str(a['updatedAt']));
      return byUpdated != 0
          ? byUpdated
          : _str(b['dateKey']).compareTo(_str(a['dateKey']));
    });
    final latest = userLogs.isEmpty ? null : userLogs.first;
    final lastMoodDateKey = latest?['dateKey'];
    final lastMoodUpdatedAt = latest?['updatedAt'];

    final cached = _store.findOne(
      Col.moodInsights,
      (i) => i['userId'] == req.userId,
    );
    final cachedPayload = cached?['payload'] as Json?;
    final expires = parseIso(cached?['expiresAt']);
    if (cachedPayload != null &&
        expires != null &&
        expires.isAfter(now) &&
        cached!['lastMoodDateKey'] == lastMoodDateKey &&
        cached['lastMoodUpdatedAt'] == lastMoodUpdatedAt &&
        cachedPayload['tasks'] != null) {
      return {...cachedPayload, 'cachedAt': cached['createdAt']};
    }

    final keys = _recentDateKeys(14);
    final byKey = {
      for (final log in userLogs.where((l) => keys.contains(l['dateKey'])))
        log['dateKey']: log,
    };
    final last7 = keys.sublist(7).map((k) => _moodIndex(byKey[k])).toList();
    final prev7 = keys.sublist(0, 7).map((k) => _moodIndex(byKey[k])).toList();
    final lastAvg = _average(last7);
    final prevAvg = _average(prev7);
    final baseline = _average([...last7, ...prev7]);

    var percent = 0;
    var direction = 'steady';
    if (lastAvg != null && prevAvg != null && prevAvg > 0) {
      percent = ((lastAvg - prevAvg) / prevAvg * 100).round();
      final delta = lastAvg - prevAvg;
      direction = delta >= 0.2
          ? 'improving'
          : delta <= -0.2
          ? 'declining'
          : 'steady';
    }

    final windowLogs = byKey.values.toList();
    final activityCounts = <String, int>{};
    for (final log in windowLogs) {
      for (final a in (log['activities'] as List? ?? const [])) {
        activityCounts[a.toString()] = (activityCounts[a.toString()] ?? 0) + 1;
      }
    }
    final activities =
        (activityCounts.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .take(6)
            .map((e) => e.key)
            .toList();
    final journals = _recentJournals(req.userId, 3);
    final boosters = _boosters(windowLogs, baseline);
    // Same prompt inputs as the API: trend label and dated journal snippets.
    final groq = await _ai.insights(
      last7: last7,
      trendLabel: '$direction${percent != 0 ? ' ${percent.abs()}%' : ''}',
      activities: activities,
      journalSnippets: [
        for (final j in journals)
          '${_isoDay(j['createdAt'])} [${_str(j['tag']).isEmpty ? 'okay' : j['tag']}] '
              '${_snippet(j['title'], 60).isEmpty ? 'Untitled' : _snippet(j['title'], 60)} '
              '— ${_snippet(j['content'], 180)}',
      ],
    );
    final bundle =
        groq ??
        moodInsightsBundle(
          last7: last7,
          trendDirection: direction,
          trendPercent: percent.abs(),
          activities: activities,
          boosters: boosters,
          journalTags: journals.map((j) => _str(j['tag'])).toList(),
          dateKey: dateKeyOf(now),
        );
    final aiMessage = _snippet(bundle['aiMessage'], 400);

    final payload = <String, dynamic>{
      'last7': last7,
      'trendPercent': percent,
      'trendDirection': direction,
      'aiMessage': aiMessage.isEmpty ? _fallbackInsightMessage : aiMessage,
      'tasks': bundle['tasks'],
      'boosters': boosters,
      'lastMoodDateKey': lastMoodDateKey,
      'lastMoodUpdatedAt': lastMoodUpdatedAt,
      'generatedAt': isoDate(now),
      'aiProvider': groq != null ? 'groq' : 'fallback',
      'analysis': cachedPayload?['analysis'],
    };
    _saveInsight(req.userId!, (doc) {
      doc
        ..['payload'] = payload
        ..['lastMoodDateKey'] = lastMoodDateKey
        ..['lastMoodUpdatedAt'] = lastMoodUpdatedAt;
    });
    return payload;
  }

  void _saveInsight(String userId, void Function(Json doc) update) {
    var doc = _store.findOne(Col.moodInsights, (i) => i['userId'] == userId);
    final now = DateTime.now();
    if (doc == null) {
      doc = <String, dynamic>{
        '_id': newObjectId(),
        'userId': userId,
        'payload': <String, dynamic>{},
        'lastMoodDateKey': null,
        'lastMoodUpdatedAt': null,
        'createdAt': isoDate(now),
      };
      _store.insert(Col.moodInsights, doc);
    }
    update(doc);
    doc
      ..['expiresAt'] = isoDate(now.add(const Duration(hours: 24)))
      ..['updatedAt'] = isoDate(now);
  }

  static const _analysisLinks = [
    {
      'title': 'Coping with Stress',
      'url': 'https://www.cdc.gov/mental-health/living-with/index.html',
    },
    {
      'title': 'Anxiety Disorders Overview',
      'url': 'https://www.nimh.nih.gov/health/topics/anxiety-disorders',
    },
    {
      'title': 'Depression Basics',
      'url': 'https://www.nimh.nih.gov/health/topics/depression',
    },
    {
      'title': 'Grounding Techniques',
      'url': 'https://www.healthline.com/health/grounding-techniques',
    },
    {
      'title': 'Sleep Hygiene',
      'url': 'https://www.sleepfoundation.org/sleep-hygiene',
    },
    {
      'title': 'Mindfulness Exercises',
      'url': 'https://www.mindful.org/mindfulness-how-to-do-it/',
    },
    {
      'title': 'Self-Compassion Break',
      'url': 'https://ggia.berkeley.edu/practice/self_compassion_break',
    },
  ];

  List<Json> _pickLinks(String detectedMood) {
    final mood = detectedMood.toLowerCase();
    final preferred = <Json>[];
    void add(String title) {
      final link = _analysisLinks.firstWhere((l) => l['title'] == title);
      if (!preferred.any((p) => p['url'] == link['url'])) {
        preferred.add(Map.of(link));
      }
    }

    if (RegExp('anx|worry|panic|stress').hasMatch(mood)) {
      add('Anxiety Disorders Overview');
      add('Grounding Techniques');
      add('Coping with Stress');
    } else if (RegExp('sad|depress|low|empty').hasMatch(mood)) {
      add('Depression Basics');
      add('Self-Compassion Break');
      add('Coping with Stress');
    } else {
      add('Mindfulness Exercises');
      add('Sleep Hygiene');
      add('Coping with Stress');
    }
    for (final link in _analysisLinks) {
      if (preferred.length >= 5) break;
      add(link['title']!);
    }
    return preferred.take(5).toList();
  }

  Future<Object> _analyzeDay(DemoRequest req) async {
    final scope = _str(req.body['scope'] ?? 'day').toLowerCase();
    if (scope != 'day' && scope != 'week') {
      throw const DemoHttpError(400, 'Invalid scope.');
    }
    var history = (req.body['moodHistory'] as List? ?? const [])
        .whereType<Json>()
        .toList();
    if (history.isEmpty) {
      final keys = _recentDateKeys(scope == 'day' ? 1 : 7);
      history = _store
          .where(
            Col.moods,
            (m) => m['userId'] == req.userId && keys.contains(m['dateKey']),
          )
          .toList();
    }
    final groq = await _ai.analyze(scope: scope, moodHistory: history);
    final detectedMood =
        groq?['detectedMood'] as String? ?? detectMood(history);
    final analysis = <String, dynamic>{
      'scope': scope,
      'detectedMood': detectedMood,
      'links': groq?['links'] ?? _pickLinks(detectedMood),
      'generatedAt': isoNow(),
    };
    _saveInsight(
      req.userId!,
      (doc) => (doc['payload'] as Json)['analysis'] = analysis,
    );
    return analysis;
  }

  // ── Forums ───────────────────────────────────────────────────────────

  Set<String> get _publicUserIds => _store
      .where(Col.users, (u) => u['isProfilePublic'] == true)
      .map((u) => u['_id'] as String)
      .toSet();

  bool _canExpose(
    String authorId,
    bool anonymous,
    String? viewerId,
    Set<String> publicIds,
  ) {
    if (anonymous) return false;
    return authorId == viewerId || publicIds.contains(authorId);
  }

  Json _serializePost(
    Json post,
    String? viewerId, {
    bool includeComments = true,
  }) {
    final publicIds = _publicUserIds;
    final likedBy = _ids(post, 'likedBy');
    final authorId = _str(post['userId']);
    final anonymous = post['isAnonymous'] == true;
    final visible = _canExpose(authorId, anonymous, viewerId, publicIds);
    final comments = (post['comments'] as List? ?? const [])
        .whereType<Json>()
        .toList();
    final avatar = _str(post['authorAvatarUrl']);
    return {
      'id': post['_id'],
      'title': post['title'],
      'content': post['content'],
      'isAnonymous': anonymous,
      'authorId': visible ? authorId : null,
      'authorName': anonymous ? 'Anonymous' : post['authorName'],
      'authorAvatarUrl': visible && avatar.isNotEmpty ? avatar : null,
      'companionId': post['companionId'] ?? 1,
      'likes': likedBy.length,
      'isMine': authorId == viewerId,
      'likedByMe': likedBy.contains(viewerId),
      'createdAt': post['createdAt'],
      'commentCount': comments.length,
      'comments': includeComments
          ? [
              for (final c in comments)
                () {
                  final commenterId = _str(c['userId']);
                  final commentAnon = c['isAnonymous'] == true;
                  final show = _canExpose(
                    commenterId,
                    commentAnon,
                    viewerId,
                    publicIds,
                  );
                  final commentAvatar = _str(c['authorAvatarUrl']);
                  return {
                    'id': c['_id'],
                    'text': c['text'],
                    'moodAsset': c['moodAsset'] ?? 'assets/okay.png',
                    'isAnonymous': commentAnon,
                    'authorId': show ? commenterId : null,
                    'authorName': commentAnon ? 'Anonymous' : c['authorName'],
                    'authorAvatarUrl': show && commentAvatar.isNotEmpty
                        ? commentAvatar
                        : null,
                    'createdAt': c['createdAt'],
                  };
                }(),
            ]
          : const [],
    };
  }

  Json _post(String id) {
    final post = _store.findById(Col.posts, id);
    if (post == null) throw const DemoHttpError(404, 'Post not found');
    return post;
  }

  Json _ownPost(DemoRequest req, {required bool archived}) {
    final post = _store.findOne(
      Col.posts,
      (p) =>
          p['_id'] == req.param('id') &&
          p['userId'] == req.userId &&
          (p['isArchived'] == true) == archived,
    );
    if (post == null) throw const DemoHttpError(404, 'Post not found');
    return post;
  }

  Object _listPosts(DemoRequest req) {
    final archived = req.query['archived'] == 'true';
    final posts =
        _store
            .where(
              Col.posts,
              (p) => archived
                  ? p['isArchived'] == true && p['userId'] == req.userId
                  : p['isArchived'] != true,
            )
            .toList()
          ..sort(
            (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
          );
    return posts
        .take(60)
        .map((p) => _serializePost(p, req.userId, includeComments: false))
        .toList();
  }

  Object _getPost(DemoRequest req) {
    final post = _post(req.param('id'));
    if (post['isArchived'] == true && post['userId'] != req.userId) {
      throw const DemoHttpError(404, 'Post not found');
    }
    return _serializePost(post, req.userId);
  }

  Object _createPost(DemoRequest req) {
    final title = _str(req.body['title']).trim();
    final content = _str(req.body['content']).trim();
    if (title.isEmpty || content.isEmpty) {
      throw const DemoHttpError(400, 'title and content are required');
    }
    final user = _user(req.userId);
    final companionId = req.body['companionId'];
    final now = isoNow();
    final post = <String, dynamic>{
      '_id': newObjectId(),
      'userId': req.userId,
      'authorName': user['name'],
      'authorAvatarUrl': user['avatarUrl'] ?? '',
      'companionId': companionId is int && companionId > 0 ? companionId : 1,
      'title': title.length > 120 ? title.substring(0, 120) : title,
      'content': content.length > 2000 ? content.substring(0, 2000) : content,
      'isAnonymous': req.body['isAnonymous'] != false,
      'likedBy': <String>[],
      'comments': <Json>[],
      'reports': <Json>[],
      'isArchived': false,
      'archivedAt': null,
      'createdAt': now,
      'updatedAt': now,
      '__v': 0,
    };
    _store.insert(Col.posts, post);
    _scheduleCommunityResponse(post['_id'] as String, req.userId!);
    return _Reply(201, _serializePost(post, req.userId));
  }

  Object _likePost(DemoRequest req) {
    final post = _post(req.param('id'));
    if (post['isArchived'] == true) {
      throw const DemoHttpError(400, 'Cannot like an archived post');
    }
    final likedBy = _ids(post, 'likedBy');
    final liked = likedBy.remove(req.userId);
    if (!liked) likedBy.add(req.userId!);
    post['likedBy'] = likedBy;
    _touch(post);
    return {'likes': likedBy.length, 'likedByMe': !liked};
  }

  Object _commentPost(DemoRequest req) {
    final text = _str(req.body['text']).trim();
    if (text.isEmpty) throw const DemoHttpError(400, 'text is required');
    final post = _post(req.param('id'));
    if (post['isArchived'] == true) {
      throw const DemoHttpError(400, 'Cannot comment on an archived post');
    }
    final user = _user(req.userId);
    final moodAsset = _str(req.body['moodAsset']);
    final now = isoNow();
    (post['comments'] as List).add({
      '_id': newObjectId(),
      'userId': req.userId,
      'authorName': user['name'],
      'authorAvatarUrl': user['avatarUrl'] ?? '',
      'isAnonymous': req.body['isAnonymous'] != false,
      'text': text.length > 500 ? text.substring(0, 500) : text,
      'moodAsset': moodAsset.startsWith('assets/')
          ? moodAsset
          : 'assets/okay.png',
      'createdAt': now,
      'updatedAt': now,
    });
    _touch(post);
    return _Reply(201, _serializePost(post, req.userId));
  }

  Object _reportPost(DemoRequest req) {
    final reason = _str(req.body['reason']).trim();
    if (reason.isEmpty) throw const DemoHttpError(400, 'reason is required');
    final post = _post(req.param('id'));
    if (post['isArchived'] == true) {
      throw const DemoHttpError(400, 'Cannot report an archived post');
    }
    final reports = (post['reports'] as List).whereType<Json>().toList();
    reports.removeWhere((r) => r['reporterId'] == req.userId);
    reports.add({
      '_id': newObjectId(),
      'reporterId': req.userId,
      'reason': reason,
      'details': _str(req.body['details']).trim(),
      'createdAt': isoNow(),
    });
    post['reports'] = reports;
    return {'success': true};
  }

  Object _archivePost(DemoRequest req) {
    _touch(
      _ownPost(req, archived: false)
        ..['isArchived'] = true
        ..['archivedAt'] = isoNow(),
    );
    return {'success': true};
  }

  Object _recoverPost(DemoRequest req) {
    _touch(
      _ownPost(req, archived: true)
        ..['isArchived'] = false
        ..['archivedAt'] = null,
    );
    return {'success': true};
  }

  Object _purgePost(DemoRequest req) {
    final post = _ownPost(req, archived: true);
    _store.removeWhere(Col.posts, (p) => identical(p, post));
    return {'success': true};
  }

  /// A new post gets a few likes and a kind reply from the sample community
  /// over the next half minute, so the forum feels lived in.
  void _scheduleCommunityResponse(String postId, String authorId) {
    final others =
        _store
            .where(
              Col.users,
              (u) => u['_id'] != authorId && u['email'] != kDemoEmail,
            )
            .toList()
          ..shuffle(_rng);
    const replies = [
      (
        'Thank you for sharing this. You are not alone in it.',
        'assets/love.png',
      ),
      ('This really resonates with me. Sending good vibes.', 'assets/good.png'),
      ('Proud of you for putting this into words.', 'assets/excellent.png'),
      ('Same here. Small steps still count.', 'assets/okay.png'),
    ];
    for (var i = 0; i < min(3, others.length); i++) {
      final liker = others[i]['_id'] as String;
      Timer(Duration(seconds: 4 + i * 5 + _rng.nextInt(4)), () {
        final post = _store.findById(Col.posts, postId);
        if (post == null || post['isArchived'] == true) return;
        final likedBy = _ids(post, 'likedBy');
        if (!likedBy.contains(liker)) post['likedBy'] = [...likedBy, liker];
        _store.save();
      });
    }
    if (others.isEmpty) return;
    final commenter = others.first;
    final (text, asset) = replies[_rng.nextInt(replies.length)];
    Timer(Duration(seconds: 9 + _rng.nextInt(6)), () {
      final post = _store.findById(Col.posts, postId);
      if (post == null || post['isArchived'] == true) return;
      final now = isoNow();
      (post['comments'] as List).add({
        '_id': newObjectId(),
        'userId': commenter['_id'],
        'authorName': commenter['name'],
        'authorAvatarUrl': commenter['avatarUrl'] ?? '',
        'isAnonymous': false,
        'text': text,
        'moodAsset': asset,
        'createdAt': now,
        'updatedAt': now,
      });
      _store.save();
    });
  }

  // ── Friends ──────────────────────────────────────────────────────────

  bool _isActive(Json friendship) =>
      (friendship['status'] ?? 'active') == 'active';

  String _counterpartId(Json friendship, String? viewerId) => _ids(
    friendship,
    'members',
  ).firstWhere((id) => id != viewerId, orElse: () => '');

  Json _relationshipFor(Json friendship, String? viewerId) {
    if (friendship['relationshipRole'] == 'partner') {
      return {'role': 'partner', 'partnerStatus': 'partner'};
    }
    final requestedBy = friendship['partnerRequestBy']?.toString();
    if (requestedBy == null) return {'role': 'friend', 'partnerStatus': 'none'};
    return {
      'role': 'friend',
      'partnerStatus': requestedBy == viewerId
          ? 'pendingOutgoing'
          : 'pendingIncoming',
    };
  }

  Json _friendCard(Json? user) => {
    'id': user?['_id'] ?? '',
    'name': user?['name'] ?? 'Friend',
    'avatarUrl': user?['avatarUrl'] ?? '',
  };

  Json _formatFriendship(Json friendship, String? viewerId) {
    final friendId = _counterpartId(friendship, viewerId);
    final friend = _store.findById(Col.users, friendId);
    final last = friendship['lastMessage'] as Json?;
    return {
      'id': friendship['_id'],
      'friend': _friendCard(friend),
      'relationship': _relationshipFor(friendship, viewerId),
      'currentMood': friend == null
          ? null
          : _formatCurrentMood(_latestMood(friendId)),
      'lastMessage': last == null
          ? null
          : {'text': last['text'] ?? '', 'createdAt': last['createdAt']},
    };
  }

  Json _formatRequest(Json request, {required bool incoming}) => {
    'id': request['_id'],
    'friend': _friendCard(
      _store.findById(
        Col.users,
        _str(incoming ? request['requester'] : request['recipient']),
      ),
    ),
  };

  Json _friendshipAccess(DemoRequest req, {bool requireActive = true}) {
    final id = req.param('id');
    if (!_isObjectId(id)) {
      throw const DemoHttpError(400, 'Invalid friendship id');
    }
    final friendship = _store.findById(Col.friendships, id);
    if (friendship == null) {
      throw const DemoHttpError(404, 'Friendship not found');
    }
    if (!_ids(friendship, 'members').contains(req.userId)) {
      throw const DemoHttpError(403, 'You are not part of this friendship');
    }
    if (requireActive && !_isActive(friendship)) {
      throw const DemoHttpError(403, 'This friendship is not active');
    }
    return friendship;
  }

  Json? _friendshipBetween(String a, String b) =>
      _store.findOne(Col.friendships, (f) {
        final members = _ids(f, 'members');
        return members.contains(a) && members.contains(b);
      });

  Json _upsertFriendship(String a, String b) {
    var friendship = _friendshipBetween(a, b);
    final now = isoNow();
    if (friendship == null) {
      friendship = <String, dynamic>{
        '_id': newObjectId(),
        'members': [a, b],
        'pairKey': ([a, b]..sort()).join(':'),
        'status': 'active',
        'endedAt': null,
        'lastMessage': null,
        'relationshipRole': 'friend',
        'partnerRequestBy': null,
        'createdAt': now,
        'updatedAt': now,
        '__v': 0,
      };
      _store.insert(Col.friendships, friendship);
    } else if (!_isActive(friendship)) {
      friendship
        ..['status'] = 'active'
        ..['endedAt'] = null;
      _touch(friendship);
    }
    return friendship;
  }

  Object _listFriends(DemoRequest req) {
    final viewer = _user(req.userId);
    final viewerBlocked = _ids(viewer, 'blockedUsers').toSet();
    final friendships =
        _store
            .where(
              Col.friendships,
              (f) => _ids(f, 'members').contains(req.userId) && _isActive(f),
            )
            .where((f) {
              final otherId = _counterpartId(f, req.userId);
              final other = _store.findById(Col.users, otherId);
              if (other == null) return false;
              return !viewerBlocked.contains(otherId) &&
                  !_ids(other, 'blockedUsers').contains(req.userId);
            })
            .toList()
          ..sort(
            (a, b) => _str(b['updatedAt']).compareTo(_str(a['updatedAt'])),
          );
    final pending = _store.where(
      Col.friendRequests,
      (r) => r['status'] == 'pending',
    );
    return {
      'friends': friendships
          .map((f) => _formatFriendship(f, req.userId))
          .toList(),
      'pending': {
        'incoming': pending
            .where((r) => r['recipient'] == req.userId)
            .map((r) => _formatRequest(r, incoming: true))
            .toList(),
        'outgoing': pending
            .where((r) => r['requester'] == req.userId)
            .map((r) => _formatRequest(r, incoming: false))
            .toList(),
      },
    };
  }

  Object _friendRequest(DemoRequest req) {
    final email = _str(req.body['email']).trim().toLowerCase();
    final userId = _str(req.body['userId']);
    if (userId.isEmpty ? email.isEmpty : !_isObjectId(userId)) {
      throw const DemoHttpError(400, 'Choose a user or enter an email');
    }
    final me = req.userId!;
    final recipient = userId.isEmpty
        ? _store.findOne(Col.users, (u) => u['email'] == email)
        : _store.findById(Col.users, userId);
    if (recipient == null ||
        _ids(_user(req.userId), 'blockedUsers').contains(recipient['_id'])) {
      throw DemoHttpError(
        404,
        userId.isEmpty ? 'No user found with that email' : 'User not found',
      );
    }
    final recipientId = recipient['_id'] as String;
    if (recipientId == me) {
      throw const DemoHttpError(400, 'You cannot add yourself');
    }
    final existing = _friendshipBetween(me, recipientId);
    if (existing != null && _isActive(existing)) {
      throw const DemoHttpError(409, 'You are already friends');
    }
    final incoming = _store.findOne(
      Col.friendRequests,
      (r) =>
          r['requester'] == recipientId &&
          r['recipient'] == me &&
          r['status'] == 'pending',
    );
    if (incoming != null) {
      incoming['status'] = 'accepted';
      final friendship = _upsertFriendship(me, recipientId);
      return _Reply(201, {
        'friendship': _formatFriendship(friendship, me),
        'autoAccepted': true,
      });
    }
    final outgoing = _store.findOne(
      Col.friendRequests,
      (r) =>
          r['requester'] == me &&
          r['recipient'] == recipientId &&
          r['status'] == 'pending',
    );
    if (outgoing != null) {
      return {'request': _formatRequest(outgoing, incoming: false)};
    }

    final now = isoNow();
    final request = <String, dynamic>{
      '_id': newObjectId(),
      'requester': me,
      'recipient': recipientId,
      'status': 'pending',
      'createdAt': now,
      'updatedAt': now,
      '__v': 0,
    };
    _store.insert(Col.friendRequests, request);
    _scheduleRequestAcceptance(request['_id'] as String);
    return _Reply(201, {'request': _formatRequest(request, incoming: false)});
  }

  /// Sample users accept new friend requests after a few seconds, so the
  /// visitor sees the whole flow, notification included.
  void _scheduleRequestAcceptance(String requestId) {
    Timer(Duration(seconds: 5 + _rng.nextInt(4)), () {
      final request = _store.findById(Col.friendRequests, requestId);
      if (request == null || request['status'] != 'pending') return;
      final requesterId = _str(request['requester']);
      final recipient = _store.findById(Col.users, _str(request['recipient']));
      if (recipient == null) return;
      if (_ids(recipient, 'blockedUsers').contains(requesterId)) return;
      request['status'] = 'accepted';
      final friendship = _upsertFriendship(
        requesterId,
        recipient['_id'] as String,
      );
      _notify(
        [requesterId],
        {
          'type': 'friend_accepted',
          'friendshipId': friendship['_id'],
          'title': 'Friend request accepted',
          'message': '${recipient['name']} accepted your friend request',
          'from': {'id': recipient['_id'], 'name': recipient['name']},
        },
      );
    });
  }

  Json _pendingRequest(DemoRequest req) {
    final id = req.param('id');
    if (!_isObjectId(id)) throw const DemoHttpError(400, 'Invalid request id');
    final request = _store.findById(Col.friendRequests, id);
    if (request == null) throw const DemoHttpError(404, 'Request not found');
    return request;
  }

  /// An answered or cancelled request is no longer news.
  void _readRequestNews(Json request) {
    for (final news in _store.where(
      Col.notifications,
      (n) =>
          n['recipient'] == request['recipient'] &&
          n['type'] == 'friend_request' &&
          ((n['payload'] as Map?)?['from'] as Map?)?['id'] ==
              request['requester'] &&
          n['isRead'] != true,
    )) {
      news
        ..['isRead'] = true
        ..['readAt'] = isoNow();
    }
  }

  Object _acceptRequest(DemoRequest req) {
    final request = _pendingRequest(req);
    if (request['status'] != 'pending') {
      throw const DemoHttpError(404, 'Request not found');
    }
    if (request['recipient'] != req.userId) {
      throw const DemoHttpError(403, 'You cannot accept this request');
    }
    request['status'] = 'accepted';
    _readRequestNews(request);
    final a = _str(request['requester']);
    final b = _str(request['recipient']);
    final friendship = _upsertFriendship(a, b);
    _store.removeWhere(
      Col.friendRequests,
      (r) =>
          r['status'] == 'pending' &&
          ((r['requester'] == a && r['recipient'] == b) ||
              (r['requester'] == b && r['recipient'] == a)),
    );
    return {'friend': _formatFriendship(friendship, req.userId)};
  }

  Object _rejectRequest(DemoRequest req) {
    final request = _pendingRequest(req);
    if (request['recipient'] != req.userId &&
        request['requester'] != req.userId) {
      throw const DemoHttpError(403, 'You cannot update this request');
    }
    _store.removeWhere(Col.friendRequests, (r) => identical(r, request));
    _readRequestNews(request);
    return {'status': 'removed'};
  }

  DateTime? _clearedAt(String friendshipId, String? userId) => parseIso(
    _store.findOne(
      Col.chatStates,
      (s) => s['friendship'] == friendshipId && s['user'] == userId,
    )?['clearedAt'],
  );

  Iterable<Json> _visibleMessages(String friendshipId, String? userId) {
    final clearedAt = _clearedAt(friendshipId, userId);
    return _store.where(Col.friendMessages, (m) {
      if (m['friendship'] != friendshipId) return false;
      if (_ids(m, 'deletedFor').contains(userId)) return false;
      if (clearedAt != null) {
        final created = parseIso(m['createdAt']);
        if (created == null || !created.isAfter(clearedAt)) return false;
      }
      return true;
    });
  }

  Json _formatMessage(Json message) {
    final unsent = message['unsentAt'] != null;
    return {
      'id': message['_id'],
      'text': unsent ? '' : _str(message['text']),
      'unsentAt': message['unsentAt'],
      'unsentBy': message['unsentBy'],
      'sender': message['sender'],
      'createdAt': message['createdAt'],
    };
  }

  Object _listMessages(DemoRequest req) {
    final friendship = _friendshipAccess(req);
    return (_visibleMessages(friendship['_id'] as String, req.userId).toList()
          ..sort(
            (a, b) => _str(a['createdAt']).compareTo(_str(b['createdAt'])),
          ))
        .map(_formatMessage)
        .toList();
  }

  bool _mutedBetween(String a, String b) {
    final userA = _store.findById(Col.users, a);
    final userB = _store.findById(Col.users, b);
    return (userA != null && _ids(userA, 'mutedUsers').contains(b)) ||
        (userB != null && _ids(userB, 'mutedUsers').contains(a));
  }

  bool _canDeliver(String senderId, String recipientId) {
    final recipient = _store.findById(Col.users, recipientId);
    if (recipient == null) return false;
    return !_ids(recipient, 'blockedUsers').contains(senderId) &&
        !_ids(recipient, 'mutedUsers').contains(senderId);
  }

  /// Saves a message and fans it out like the API: room event, then a
  /// `friend_message` notification for the other member.
  Json _postMessage(Json friendship, String senderId, String text) {
    final now = isoNow();
    final message = <String, dynamic>{
      '_id': newObjectId(),
      'friendship': friendship['_id'],
      'sender': senderId,
      'text': text,
      'unsentAt': null,
      'unsentBy': null,
      'deletedFor': <String>[],
      'createdAt': now,
      'updatedAt': now,
      '__v': 0,
    };
    _store.insert(Col.friendMessages, message);
    friendship['lastMessage'] = {
      'text': text,
      'sender': senderId,
      'createdAt': now,
    };
    _touch(friendship);
    final payload = {
      ..._formatMessage(message),
      'friendshipId': friendship['_id'],
    };
    DemoRealtime.instance.emitRoom('friends:message', payload);

    final recipientId = _counterpartId(friendship, senderId);
    if (recipientId.isNotEmpty && _canDeliver(senderId, recipientId)) {
      final sender = _store.findById(Col.users, senderId);
      _notify(
        [recipientId],
        {
          'type': 'friend_message',
          'friendshipId': friendship['_id'],
          'messageId': message['_id'],
          'text': text,
          'from': {'id': senderId, 'name': sender?['name'] ?? 'Friend'},
          'createdAt': now,
        },
      );
    }
    _store.save();
    return payload;
  }

  Object _sendMessage(DemoRequest req) {
    final text = _str(req.body['text']).trim();
    if (text.isEmpty) {
      throw const DemoHttpError(400, 'Message text is required');
    }
    if (text.length > 1000) {
      throw const DemoHttpError(
        413,
        'Message is too long (max 1000 characters)',
      );
    }
    final friendship = _friendshipAccess(req);
    final friendId = _counterpartId(friendship, req.userId);
    if (friendId.isNotEmpty && _mutedBetween(req.userId!, friendId)) {
      throw const DemoHttpError(403, 'Chat is muted between you and this user');
    }
    final payload = _postMessage(friendship, req.userId!, text);
    _scheduleFriendReply(
      friendship['_id'] as String,
      friendId,
      req.userId!,
      text,
    );
    return _Reply(201, payload);
  }

  /// The sample friend "reads" the latest message, types for a moment and
  /// answers. A burst of messages gets one reply, sent after the last one.
  void _scheduleFriendReply(
    String friendshipId,
    String friendId,
    String userId,
    String lastText,
  ) {
    final friend = _store.findById(Col.users, friendId);
    if (friend == null) return;
    _botReplyTimers[friendshipId]?.cancel();
    _botReplyTimers[friendshipId] = Timer(
      Duration(milliseconds: 1400 + _rng.nextInt(900)),
      () {
        void typing(bool value) => DemoRealtime.instance.emitRoom(
          'friends:typing',
          {'friendshipId': friendshipId, 'userId': friendId, 'isTyping': value},
        );
        typing(true);
        _botReplyTimers[friendshipId] = Timer(
          Duration(milliseconds: 1600 + _rng.nextInt(1400)),
          () {
            _botReplyTimers.remove(friendshipId);
            final friendship = _store.findById(Col.friendships, friendshipId);
            typing(false);
            if (friendship == null || !_isActive(friendship)) return;
            if (_mutedBetween(userId, friendId) ||
                !_canDeliver(userId, friendId)) {
              return;
            }
            final turn = _store
                .where(
                  Col.friendMessages,
                  (m) => m['friendship'] == friendshipId,
                )
                .length;
            final reply = friendReply(
              friendName: _str(friend['name']),
              message: lastText,
              turn: turn,
            );
            _postMessage(friendship, friendId, reply);
          },
        );
      },
    );
  }

  Json _ownMessage(DemoRequest req, Json friendship) {
    final message = _store.findOne(
      Col.friendMessages,
      (m) =>
          m['_id'] == req.param('messageId') &&
          m['friendship'] == friendship['_id'],
    );
    if (message == null) throw const DemoHttpError(404, 'Message not found');
    return message;
  }

  Object _deleteMessage(DemoRequest req) {
    final message = _ownMessage(req, _friendshipAccess(req));
    final deletedFor = _ids(message, 'deletedFor');
    if (!deletedFor.contains(req.userId)) {
      message['deletedFor'] = [...deletedFor, req.userId];
    }
    return {'status': 'deleted_for_me'};
  }

  Object _unsendMessage(DemoRequest req) {
    final friendship = _friendshipAccess(req);
    final message = _ownMessage(req, friendship);
    if (message['sender'] != req.userId) {
      throw const DemoHttpError(403, 'You can only unsend your messages');
    }
    if (message['unsentAt'] != null) {
      return {'status': 'already_unsent', 'message': _formatMessage(message)};
    }
    message
      ..['text'] = ''
      ..['unsentAt'] = isoNow()
      ..['unsentBy'] = req.userId;
    _touch(message);
    final last = friendship['lastMessage'] as Json?;
    if (last != null &&
        last['createdAt'] == message['createdAt'] &&
        last['sender'] == message['sender']) {
      last['text'] = 'Message unsent';
    }
    final payload = {
      ..._formatMessage(message),
      'friendshipId': friendship['_id'],
    };
    DemoRealtime.instance.emitRoom('friends:message:update', payload);
    return {'status': 'unsent', 'message': payload};
  }

  Object _clearMessages(DemoRequest req) {
    final friendship = _friendshipAccess(req);
    final state = _store.findOne(
      Col.chatStates,
      (s) => s['friendship'] == friendship['_id'] && s['user'] == req.userId,
    );
    final now = isoNow();
    if (state != null) {
      state['clearedAt'] = now;
    } else {
      _store.insert(Col.chatStates, {
        '_id': newObjectId(),
        'friendship': friendship['_id'],
        'user': req.userId,
        'clearedAt': now,
      });
    }
    return {'status': 'cleared'};
  }

  Object _searchMessages(DemoRequest req) {
    final query = _str(req.query['q']).trim();
    if (query.isEmpty) throw const DemoHttpError(400, 'Query is required');
    final friendship = _friendshipAccess(req);
    final limit = _intQuery(req, 'limit', 20, 1, 50);
    // Approximates Mongo's $text search: whole-word, case-insensitive, ranked
    // by how many query words a message contains.
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1)
        .toList();
    final scored = <(Json, int)>[];
    for (final message in _visibleMessages(
      friendship['_id'] as String,
      req.userId,
    )) {
      if (message['unsentAt'] != null) continue;
      final text = _str(message['text']).toLowerCase();
      final hits = words
          .where((w) => RegExp('\\b${RegExp.escape(w)}').hasMatch(text))
          .length;
      if (hits > 0) scored.add((message, hits));
    }
    scored.sort((a, b) {
      final byHits = b.$2.compareTo(a.$2);
      return byHits != 0
          ? byHits
          : _str(b.$1['createdAt']).compareTo(_str(a.$1['createdAt']));
    });
    return {
      'query': query,
      'results': scored.take(limit).map((e) => _formatMessage(e.$1)).toList(),
    };
  }

  void _endFriendship(Json friendship, {String? targetUserId}) {
    friendship
      ..['status'] = 'archived'
      ..['endedAt'] = isoNow();
    _touch(friendship);
    _botReplyTimers.remove(friendship['_id'])?.cancel();
    DemoRealtime.instance.emitRoom('friends:removed', {
      'friendshipId': friendship['_id'],
    });
    _notify(_ids(friendship, 'members'), {
      'type': 'friend_removed',
      'friendshipId': friendship['_id'],
      'targetUserId': ?targetUserId,
      'message': 'Friendship ended',
      'at': isoNow(),
    });
  }

  Object _unfriend(DemoRequest req) {
    _endFriendship(_friendshipAccess(req));
    return {'status': 'unfriended'};
  }

  Json _partnerReply(Json friendship, String? viewerId, String message) => {
    'friendshipId': friendship['_id'],
    'relationship': _relationshipFor(friendship, viewerId),
    'message': message,
  };

  Object _partnerRequest(DemoRequest req) {
    final friendship = _friendshipAccess(req);
    if (friendship['relationshipRole'] == 'partner') {
      throw const DemoHttpError(400, 'You are already partners');
    }
    final requestedBy = friendship['partnerRequestBy']?.toString();
    if (requestedBy == req.userId) {
      throw const DemoHttpError(400, 'Partner request already sent');
    }
    if (requestedBy != null) {
      throw const DemoHttpError(
        409,
        'There is already an incoming partner request from this friend',
      );
    }
    friendship
      ..['relationshipRole'] = 'friend'
      ..['partnerRequestBy'] = req.userId;
    _touch(friendship);
    _schedulePartnerAcceptance(friendship['_id'] as String, req.userId!);
    return _partnerReply(friendship, req.userId, 'Partner request sent');
  }

  void _schedulePartnerAcceptance(String friendshipId, String requesterId) {
    Timer(Duration(seconds: 5 + _rng.nextInt(4)), () {
      final friendship = _store.findById(Col.friendships, friendshipId);
      if (friendship == null || !_isActive(friendship)) return;
      if (friendship['partnerRequestBy'] != requesterId) return;
      final partner = _store.findById(
        Col.users,
        _counterpartId(friendship, requesterId),
      );
      friendship
        ..['relationshipRole'] = 'partner'
        ..['partnerRequestBy'] = null;
      _touch(friendship);
      _notify(
        [requesterId],
        {
          'type': 'partner_update',
          'title': 'Partner request accepted',
          'message':
              '${partner?['name'] ?? 'Your friend'} accepted your partner request',
          'friendshipId': friendshipId,
        },
      );
    });
  }

  Object _partnerAccept(DemoRequest req) {
    final friendship = _friendshipAccess(req);
    final requestedBy = friendship['partnerRequestBy']?.toString();
    if (requestedBy == null) {
      throw const DemoHttpError(404, 'No partner request to accept');
    }
    if (requestedBy == req.userId) {
      throw const DemoHttpError(400, 'You cannot accept your own request');
    }
    friendship
      ..['relationshipRole'] = 'partner'
      ..['partnerRequestBy'] = null;
    _touch(friendship);
    return _partnerReply(friendship, req.userId, 'You are now partners');
  }

  Object _partnerDecline(DemoRequest req) {
    final friendship = _friendshipAccess(req);
    final requestedBy = friendship['partnerRequestBy']?.toString();
    if (requestedBy == null) {
      throw const DemoHttpError(404, 'No partner request to decline');
    }
    if (requestedBy == req.userId) {
      throw const DemoHttpError(400, 'Use cancel request instead');
    }
    friendship
      ..['partnerRequestBy'] = null
      ..['relationshipRole'] = 'friend';
    _touch(friendship);
    return _partnerReply(friendship, req.userId, 'Partner request declined');
  }

  Object _partnerRemove(DemoRequest req) {
    final friendship = _friendshipAccess(req)
      ..['relationshipRole'] = 'friend'
      ..['partnerRequestBy'] = null;
    _touch(friendship);
    return _partnerReply(friendship, req.userId, 'Relationship set to friend');
  }

  // ── Notifications ────────────────────────────────────────────────────

  Json _serializeNotification(Json doc) => {
    'id': doc['_id'],
    'type': doc['type'],
    'payload': doc['payload'] ?? const {},
    'isRead': doc['isRead'] == true,
    'readAt': doc['readAt'],
    'createdAt': doc['createdAt'],
  };

  Object _listNotifications(DemoRequest req) {
    final limit = _intQuery(req, 'limit', 20, 1, 50);
    final offset = max(0, int.tryParse(req.query['offset'] ?? '') ?? 0);
    final unreadOnly = _str(req.query['unread']).toLowerCase() == 'true';
    final mine = _store
        .where(Col.notifications, (n) => n['recipient'] == req.userId)
        .toList();
    final filtered =
        mine.where((n) => !unreadOnly || n['isRead'] != true).toList()..sort(
          (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
        );
    final page = filtered.skip(offset).take(limit).toList();
    return {
      'items': page.map(_serializeNotification).toList(),
      'total': filtered.length,
      'unreadCount': mine.where((n) => n['isRead'] != true).length,
      'unreadMessages': mine
          .where((n) => n['isRead'] != true && n['type'] == 'friend_message')
          .length,
      'limit': limit,
      'offset': offset,
      'hasMore': offset + page.length < filtered.length,
    };
  }

  Json _ownNotification(DemoRequest req) {
    final id = req.param('id');
    if (!_isObjectId(id)) {
      throw const DemoHttpError(400, 'Invalid notification id');
    }
    final doc = _store.findOne(
      Col.notifications,
      (n) => n['_id'] == id && n['recipient'] == req.userId,
    );
    if (doc == null) throw const DemoHttpError(404, 'Notification not found');
    return doc;
  }

  Object _readNotification(DemoRequest req) {
    final doc = _ownNotification(req)
      ..['isRead'] = true
      ..['readAt'] = isoNow();
    return {'item': _serializeNotification(_touch(doc))};
  }

  Object _readAllNotifications(DemoRequest req) {
    final friendshipId = req.body['friendshipId'];
    if (friendshipId != null && !_isObjectId(_str(friendshipId))) {
      throw const DemoHttpError(400, 'Invalid friendship id');
    }
    bool inChat(Json n) =>
        n['type'] == 'friend_message' &&
        (n['payload'] as Map?)?['friendshipId'] == friendshipId;
    var updated = 0;
    final now = isoNow();
    for (final doc in _store.where(
      Col.notifications,
      (n) =>
          n['recipient'] == req.userId &&
          n['isRead'] != true &&
          (friendshipId == null || inChat(n)),
    )) {
      doc
        ..['isRead'] = true
        ..['readAt'] = now;
      updated++;
    }
    return {'updated': updated};
  }

  Object _deleteNotification(DemoRequest req) {
    final doc = _ownNotification(req);
    _store.removeWhere(Col.notifications, (n) => identical(n, doc));
    return {'status': 'deleted'};
  }

  // ── Users ────────────────────────────────────────────────────────────

  bool _hasProgress(Json entry) {
    final level = entry['moodLevel'];
    if (level is num && level >= 1 && level <= 5) return true;
    for (final key in ['taskScore', 'activityScore', 'score']) {
      final value = entry[key];
      if (value is num && value > 0) return true;
    }
    return (entry['activities'] as List? ?? const []).isNotEmpty;
  }

  int _currentStreak(List<Json> logs) {
    final keys = logs
        .where(_hasProgress)
        .map((l) => _str(l['dateKey']))
        .where((k) => k.isNotEmpty)
        .toSet();
    if (keys.isEmpty) return 0;
    final sorted = keys.toList()..sort((a, b) => b.compareTo(a));
    final latest = parseDateKey(sorted.first);
    if (latest == null) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (today.difference(latest).inHours ~/ 24 > 1) return 0;
    var streak = 1;
    var cursor = latest;
    while (true) {
      final prev = DateTime(cursor.year, cursor.month, cursor.day - 1);
      if (!keys.contains(dateKeyOf(prev))) break;
      streak++;
      cursor = prev;
    }
    return streak;
  }

  Object _profile(DemoRequest req) {
    final id = req.param('id');
    if (!_isObjectId(id)) throw const DemoHttpError(400, 'Invalid user ID');
    final user = _store.findById(Col.users, id);
    if (user == null) throw const DemoHttpError(404, 'User not found');
    if (user['isProfilePublic'] != true && req.userId != id) {
      throw const DemoHttpError(403, 'This profile is private.');
    }
    final logs = _store.where(Col.moods, (m) => m['userId'] == id).toList()
      ..sort((a, b) => _str(b['dateKey']).compareTo(_str(a['dateKey'])));
    final partnerShip = _store.findOne(
      Col.friendships,
      (f) =>
          _ids(f, 'members').contains(id) &&
          f['relationshipRole'] == 'partner' &&
          _isActive(f),
    );
    final partner = partnerShip == null
        ? null
        : _store.findById(Col.users, _counterpartId(partnerShip, id));
    final publicPosts =
        _store
            .where(
              Col.posts,
              (p) =>
                  p['userId'] == id &&
                  p['isArchived'] != true &&
                  p['isAnonymous'] != true,
            )
            .toList()
          ..sort(
            (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
          );
    return {
      'user': _sanitizeUser(user)
        ..removeWhere((key, _) => key == 'email' && req.userId != id),
      'currentMood': _formatCurrentMood(_latestMood(id)),
      'currentStreak': _currentStreak(logs.take(60).toList()),
      'partner': partner == null
          ? null
          : {
              'id': partner['_id'],
              'name': partner['name'] ?? 'Partner',
              'avatarUrl': partner['avatarUrl'] ?? '',
            },
      'publicPosts': publicPosts
          .take(6)
          .map(
            (p) => {
              'id': p['_id'],
              'title': p['title'],
              'content': p['content'],
              'isAnonymous': p['isAnonymous'] == true,
              'createdAt': p['createdAt'],
              'companionId': p['companionId'] ?? 1,
            },
          )
          .toList(),
    };
  }

  Object _searchUsers(DemoRequest req) {
    final query = _str(req.query['query']).trim().toLowerCase();
    final limit = _intQuery(req, 'limit', 20, 1, 30);
    final offset = max(0, int.tryParse(req.query['offset'] ?? '') ?? 0);
    final excludeBlocked =
        _str(req.query['excludeBlocked'] ?? 'true').toLowerCase() != 'false';
    if (query.length < 2) {
      throw const DemoHttpError(400, 'Query must be at least 2 characters');
    }
    final me = _user(req.userId);
    final hidden = {..._ids(me, 'blockedUsers'), ..._ids(me, 'mutedUsers')};
    final matches =
        _store
            .where(
              Col.users,
              (u) =>
                  u['_id'] != req.userId &&
                  (_str(u['name']).toLowerCase().contains(query) ||
                      _str(u['email']).toLowerCase() == query),
            )
            .toList()
          ..sort(
            (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
          );
    final results = matches
        .skip(offset)
        .take(limit)
        .where((u) => !excludeBlocked || !hidden.contains(u['_id']))
        .map(_publicCard)
        .toList();
    return {
      'results': results,
      'total': matches.length,
      'offset': offset,
      'limit': limit,
      'hasMore': offset + results.length < matches.length,
    };
  }

  Object _suggestedUsers(DemoRequest req) {
    final limit = _intQuery(req, 'limit', 10, 1, 20);
    final me = _user(req.userId);
    final excluded = <String>{
      req.userId!,
      ..._ids(me, 'blockedUsers'),
      ..._ids(me, 'mutedUsers'),
    };
    for (final f in _store.where(
      Col.friendships,
      (f) => _ids(f, 'members').contains(req.userId) && _isActive(f),
    )) {
      excluded.addAll(_ids(f, 'members'));
    }
    for (final r in _store.where(
      Col.friendRequests,
      (r) =>
          r['status'] == 'pending' &&
          (r['requester'] == req.userId || r['recipient'] == req.userId),
    )) {
      excluded
        ..add(_str(r['requester']))
        ..add(_str(r['recipient']));
    }
    final candidates =
        _store.where(Col.users, (u) => !excluded.contains(u['_id'])).toList()
          ..sort(
            (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
          );
    return {'results': candidates.take(limit).map(_publicCard).toList()};
  }

  Object _reportUser(DemoRequest req) {
    final targetId = req.param('id');
    final reason = _str(req.body['reason']).trim();
    if (!_isObjectId(targetId)) {
      throw const DemoHttpError(400, 'Invalid user ID');
    }
    if (reason.isEmpty) throw const DemoHttpError(400, 'Reason is required');
    if (targetId == req.userId) {
      throw const DemoHttpError(400, 'Cannot report yourself');
    }
    _user(targetId);
    _store.insert(Col.userReports, {
      '_id': newObjectId(),
      'reporterId': req.userId,
      'targetUserId': targetId,
      'reason': reason.length > 100 ? reason.substring(0, 100) : reason,
      'details': _str(req.body['details']).trim(),
      'createdAt': isoNow(),
    });
    return {'message': 'Report submitted successfully'};
  }

  Object _submitMbti(DemoRequest req) {
    _ensureOwnUser(req);
    final answers = req.body['answers'];
    final error = validateMbtiAnswers(answers);
    if (error != null) throw DemoHttpError(400, error);
    final values = (answers as List).cast<int>();
    final result = scoreMbti(values);
    final user = _user(req.userId);
    final now = isoNow();
    _store.insert(Col.mbtiAttempts, {
      '_id': newObjectId(),
      'userId': req.userId,
      'mbtiType': result.type,
      'answers': values,
      'scores': result.scores,
      'schemaVersion': 1,
      'createdAt': now,
      'updatedAt': now,
      '__v': 0,
    });
    final attempts = ((user['mbtiAttemptsCount'] as num?)?.toInt() ?? 0) + 1;
    user
      ..['mbtiLatestType'] = result.type
      ..['mbtiLatestScores'] = result.scores
      ..['mbtiLastTestedAt'] = now
      ..['mbtiAttemptsCount'] = attempts;
    _touch(user);
    return {
      'result': {
        'type': result.type,
        'scores': result.scores,
        'suggestedCompanionIds': result.suggestedCompanionIds,
        'suggestedCompanions': result.suggestedCompanions,
      },
      'attemptsCount': attempts,
      'testedAt': now,
    };
  }

  Object _mbtiHistory(DemoRequest req) {
    _ensureOwnUser(req);
    final limit = _intQuery(req, 'limit', 10, 1, 50);
    final offset = max(0, int.tryParse(req.query['offset'] ?? '') ?? 0);
    final all =
        _store
            .where(Col.mbtiAttempts, (a) => a['userId'] == req.userId)
            .toList()
          ..sort(
            (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
          );
    final page = all.skip(offset).take(limit).toList();
    return {
      'items': page
          .map(
            (a) => {
              'id': a['_id'],
              'mbtiType': a['mbtiType'],
              'scores': a['scores'],
              'createdAt': a['createdAt'],
            },
          )
          .toList(),
      'total': all.length,
      'limit': limit,
      'offset': offset,
      'hasMore': offset + page.length < all.length,
    };
  }

  Object _updateProfile(DemoRequest req) {
    _ensureOwnUser(req);
    final user = _user(req.userId);
    final body = req.body;
    final email = _str(body['email']).trim().toLowerCase();
    final currentPassword = _str(body['currentPassword']);
    if (email.isNotEmpty && email != user['email']) {
      if (currentPassword.isEmpty) {
        throw const DemoHttpError(
          400,
          'Current password required to change email',
        );
      }
      if (_store.findOne(Col.users, (u) => u['email'] == email) != null) {
        throw const DemoHttpError(409, 'Email already in use');
      }
      user['email'] = email;
    }
    final name = _str(body['name']).trim();
    if (name.isNotEmpty) user['name'] = name;
    if (body.containsKey('bio')) {
      final bio = body['bio'] is String ? (body['bio'] as String).trim() : '';
      user['bio'] = bio.length > 500 ? bio.substring(0, 500) : bio;
    }
    if (body.containsKey('isProfilePublic')) {
      final value = body['isProfilePublic'];
      if (value is! bool) {
        throw const DemoHttpError(400, 'isProfilePublic must be a boolean');
      }
      user['isProfilePublic'] = value;
    }
    final avatarUrl = _str(body['avatarUrl']).trim();
    if (avatarUrl.isNotEmpty) user['avatarUrl'] = avatarUrl;
    final mbti = body['mbtiLatestType'];
    if (mbti != null) {
      if (!mbtiTypes.contains(mbti)) {
        throw const DemoHttpError(400, 'Invalid MBTI type');
      }
      user
        ..['mbtiLatestType'] = mbti
        ..['mbtiLastTestedAt'] = isoNow();
    }
    final newPassword = _str(body['newPassword']);
    if (newPassword.isNotEmpty) {
      if (currentPassword.isEmpty) {
        throw const DemoHttpError(
          400,
          'Current password required to change password',
        );
      }
      if (newPassword.trim().length < 8) {
        throw const DemoHttpError(
          400,
          'Password must be at least 8 characters long',
        );
      }
    }
    _touch(user);
    return {'user': _sanitizeUser(user)};
  }

  Object _deleteAccount(DemoRequest req) {
    _ensureOwnUser(req);
    if (_str(req.body['password']).isEmpty) {
      throw const DemoHttpError(400, 'Password required to delete account');
    }
    final id = req.userId!;
    _user(id);
    _store
      ..removeWhere(Col.moods, (d) => d['userId'] == id)
      ..removeWhere(Col.posts, (d) => d['userId'] == id)
      ..removeWhere(Col.mbtiAttempts, (d) => d['userId'] == id)
      ..removeWhere(Col.journals, (d) => d['userId'] == id)
      ..removeWhere(Col.notifications, (d) => d['recipient'] == id)
      ..removeWhere(Col.friendships, (d) => _ids(d, 'members').contains(id))
      ..removeWhere(
        Col.friendRequests,
        (d) => d['requester'] == id || d['recipient'] == id,
      )
      ..removeWhere(Col.friendMessages, (d) => d['sender'] == id)
      ..removeWhere(Col.chatStates, (d) => d['user'] == id)
      ..removeWhere(Col.chatHistories, (d) => d['userId'] == id)
      ..removeWhere(Col.moodInsights, (d) => d['userId'] == id)
      ..removeWhere(Col.users, (d) => d['_id'] == id);
    for (final user in _store.col(Col.users)) {
      user['blockedUsers'] = _ids(user, 'blockedUsers')..remove(id);
      user['mutedUsers'] = _ids(user, 'mutedUsers')..remove(id);
    }
    return {'message': 'Account deleted successfully'};
  }

  String _targetUserId(DemoRequest req) {
    final target = _str(req.body['targetUserId']);
    if (target.isEmpty) {
      throw const DemoHttpError(400, 'Target user ID is required');
    }
    return target;
  }

  Object _blockUser(DemoRequest req) {
    _ensureOwnUser(req);
    final target = _targetUserId(req);
    if (target == req.userId) {
      throw const DemoHttpError(400, 'Cannot block yourself');
    }
    if (!_isObjectId(target)) throw const DemoHttpError(400, 'Invalid user ID');
    final user = _user(req.userId);
    final blocked = _ids(user, 'blockedUsers');
    if (blocked.contains(target)) {
      throw const DemoHttpError(400, 'User already blocked');
    }
    user['blockedUsers'] = [...blocked, target];
    final friendship = _friendshipBetween(req.userId!, target);
    if (friendship != null && _isActive(friendship)) {
      _endFriendship(friendship, targetUserId: target);
    }
    _store.removeWhere(
      Col.friendRequests,
      (r) =>
          r['status'] == 'pending' &&
          ((r['requester'] == req.userId && r['recipient'] == target) ||
              (r['requester'] == target && r['recipient'] == req.userId)),
    );
    _touch(user);
    return {'message': 'User blocked successfully'};
  }

  Object _unblockUser(DemoRequest req) {
    _ensureOwnUser(req);
    final target = _targetUserId(req);
    final user = _user(req.userId);
    user['blockedUsers'] = _ids(user, 'blockedUsers')..remove(target);
    _touch(user);
    return {'message': 'User unblocked successfully'};
  }

  Object _muteUser(DemoRequest req) {
    _ensureOwnUser(req);
    final target = _targetUserId(req);
    if (target == req.userId) {
      throw const DemoHttpError(400, 'Cannot mute yourself');
    }
    if (!_isObjectId(target)) throw const DemoHttpError(400, 'Invalid user ID');
    final friendship = _friendshipBetween(req.userId!, target);
    if (friendship == null || !_isActive(friendship)) {
      throw const DemoHttpError(
        400,
        'You can only mute users you are friends with',
      );
    }
    final user = _user(req.userId);
    final muted = _ids(user, 'mutedUsers');
    if (muted.contains(target)) {
      throw const DemoHttpError(400, 'User already muted');
    }
    user['mutedUsers'] = [...muted, target];
    _touch(user);
    return {'message': 'User muted successfully'};
  }

  Object _unmuteUser(DemoRequest req) {
    _ensureOwnUser(req);
    final target = _targetUserId(req);
    final user = _user(req.userId);
    user['mutedUsers'] = _ids(user, 'mutedUsers')..remove(target);
    _touch(user);
    return {'message': 'User unmuted successfully'};
  }

  Object _populatedList(DemoRequest req, String key) {
    _ensureOwnUser(req);
    final user = _user(req.userId);
    final people = _ids(user, key)
        .map((id) => _store.findById(Col.users, id))
        .whereType<Json>()
        .map(_populated)
        .toList();
    return {key: people};
  }

  Object _weeklyReport(DemoRequest req) {
    _ensureOwnUser(req);
    return {
      'message': 'Demo mode sends no email, so no weekly report went out.',
    };
  }

  // ── Resources ────────────────────────────────────────────────────────

  static const _resourceCategories = [
    'Mental Health',
    'Mindfulness',
    'Wellness',
    'Social',
  ];

  static const _resourceCatalog = <Json>[
    {
      'id': 'anxiety_mayo',
      'title': 'Understanding Anxiety',
      'description':
          'A comprehensive guide to recognizing and managing anxiety symptoms in daily life.',
      'category': 'Mental Health',
      'url':
          'https://www.mayoclinic.org/diseases-conditions/anxiety-disorders/symptoms-causes/syc-20350961',
      'icon': 'anxiety',
      'tags': ['anxiety', 'worry', 'stress', 'panic', 'overthinking'],
    },
    {
      'id': 'meditation_headspace',
      'title': 'Meditation Basics',
      'description':
          'Learn foundational meditation techniques to reduce stress and improve focus.',
      'category': 'Mindfulness',
      'url': 'https://www.headspace.com/work/meditation-for-beginners',
      'icon': 'meditation',
      'tags': ['mindfulness', 'stress', 'focus', 'calm', 'breathing'],
    },
    {
      'id': 'sleep_foundation',
      'title': 'Sleep Hygiene Tips',
      'description':
          'Improve your sleep quality with proven sleep hygiene practices and bedtime routines.',
      'category': 'Wellness',
      'url': 'https://www.sleepfoundation.org/sleep-hygiene',
      'icon': 'sleep',
      'tags': ['sleep', 'fatigue', 'tired', 'routine', 'rest'],
    },
    {
      'id': 'depression_samhsa',
      'title': 'Coping with Depression',
      'description':
          'Strategies and support options for difficult low-mood periods and mental health help-seeking.',
      'category': 'Mental Health',
      'url': 'https://www.samhsa.gov/find-help/national-helpline',
      'icon': 'depression',
      'tags': ['sad', 'depression', 'low mood', 'helpline', 'support'],
    },
    {
      'id': 'breathing_verywellmind',
      'title': 'Breathing Exercises',
      'description':
          'Step-by-step breathing techniques to calm your mind and reduce racing thoughts.',
      'category': 'Mindfulness',
      'url':
          'https://www.verywellmind.com/breathing-exercises-for-anxiety-3144786',
      'icon': 'breathing',
      'tags': ['breathing', 'anxiety', 'panic', 'calm', 'stress'],
    },
    {
      'id': 'exercise_mental_health_foundation',
      'title': 'Exercise and Mental Health',
      'description':
          'How regular physical activity can support mood, stress relief, and emotional well-being.',
      'category': 'Wellness',
      'url':
          'https://www.mentalhealth.org/our-work/mental-health-movement/exercise',
      'icon': 'exercise',
      'tags': ['exercise', 'movement', 'energy', 'mood', 'stress'],
    },
    {
      'id': 'nutrition_psychiatry',
      'title': 'Nutrition for Mood',
      'description':
          'Discover foods and nutrients that support emotional health and brain function.',
      'category': 'Wellness',
      'url':
          'https://www.psychiatry.org/patients-families/what-is-mental-illness/eating-disorders-and-mental-health',
      'icon': 'nutrition',
      'tags': ['nutrition', 'food', 'mood', 'wellness', 'energy'],
    },
    {
      'id': 'social_connection_apa',
      'title': 'Social Connection Matters',
      'description':
          'The importance of maintaining healthy relationships and social bonds for mental health.',
      'category': 'Social',
      'url': 'https://www.apa.org/science/about/psa/social-connection',
      'icon': 'social',
      'tags': ['lonely', 'social', 'friends', 'support', 'connection'],
    },
    {
      'id': 'grounding_healthline',
      'title': 'Grounding Techniques',
      'description':
          'Practical grounding methods for moments when emotions feel intense or hard to manage.',
      'category': 'Mindfulness',
      'url': 'https://www.healthline.com/health/grounding-techniques',
      'icon': 'breathing',
      'tags': ['grounding', 'overwhelmed', 'panic', 'stress', 'anxiety'],
    },
    {
      'id': 'anger_apa',
      'title': 'Controlling Anger Before It Controls You',
      'description':
          'Healthy ways to understand anger signals and respond without escalating the moment.',
      'category': 'Mental Health',
      'url': 'https://www.apa.org/topics/anger/control',
      'icon': 'anxiety',
      'tags': ['anger', 'irritated', 'mad', 'conflict', 'stress'],
    },
    {
      'id': 'self_compassion_berkeley',
      'title': 'Self-Compassion Break',
      'description':
          'A short guided practice for responding to yourself with more patience and care.',
      'category': 'Mindfulness',
      'url': 'https://ggia.berkeley.edu/practice/self_compassion_break',
      'icon': 'meditation',
      'tags': ['self compassion', 'shame', 'sad', 'stress', 'kindness'],
    },
    {
      'id': 'stress_cdc',
      'title': 'Coping with Stress',
      'description':
          'Simple, practical actions for handling stress and knowing when to seek extra support.',
      'category': 'Mental Health',
      'url': 'https://www.cdc.gov/mental-health/living-with/index.html',
      'icon': 'anxiety',
      'tags': ['stress', 'overwhelmed', 'support', 'coping', 'mental health'],
    },
  ];

  /// Port of the API's buildUserResourceContext.
  Json? _resourceContext(String? userId) {
    if (userId == null) return null;
    final logs =
        (_store.where(Col.moods, (m) => m['userId'] == userId).toList()..sort(
              (a, b) => _str(b['dateKey']).compareTo(_str(a['dateKey'])),
            ))
            .take(14)
            .toList();
    final journals = _recentJournals(userId, 4);
    if (logs.isEmpty && journals.isEmpty) return null;
    final indexes = logs.map(_moodIndex).whereType<int>().toList();
    final counts = <String, int>{};
    for (final log in logs) {
      for (final a in (log['activities'] as List? ?? const [])) {
        final key = a.toString().trim();
        if (key.isNotEmpty) counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    return {
      'avgMood': indexes.isEmpty
          ? null
          : double.parse(
              (indexes.reduce((a, b) => a + b) / indexes.length)
                  .toStringAsFixed(1),
            ),
      'recentMoodIndexes': logs
          .take(7)
          .map(_moodIndex)
          .toList()
          .reversed
          .toList(),
      'activities':
          (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
              .take(6)
              .map((e) => e.key)
              .toList(),
      'journalSnippets': [
        for (final j in journals)
          '${_isoDay(j['createdAt'])} [${_str(j['tag']).isEmpty ? 'okay' : j['tag']}] '
              '${_snippet(j['title'], 50).isEmpty ? 'Untitled' : _snippet(j['title'], 50)}: '
              '${_snippet(j['content'], 140)}',
      ],
    };
  }

  /// Port of the API's fallbackPersonalize: tag matches against recent
  /// activities and journal notes, nudged by the average mood.
  List<Json> _scoreResources(Json? context) {
    int score(Json resource) {
      if (context == null) return 0;
      final haystack = [
        ...(context['activities'] as List),
        ...(context['journalSnippets'] as List),
      ].join(' ').toLowerCase();
      final tags = (resource['tags'] as List).cast<String>();
      var total =
          tags.where((t) => haystack.contains(t.toLowerCase())).length * 3;
      final avg = context['avgMood'] as double?;
      if (avg != null &&
          avg <= 4 &&
          tags.any(
            const {'sad', 'depression', 'support', 'self compassion'}.contains,
          )) {
        total += 2;
      }
      if (avg != null &&
          avg >= 7 &&
          tags.any(const {'exercise', 'social', 'wellness'}.contains)) {
        total += 1;
      }
      return total;
    }

    final ranked = _resourceCatalog.map((r) => (r, score(r))).toList()
      ..sort((a, b) {
        final byScore = b.$2.compareTo(a.$2);
        return byScore != 0
            ? byScore
            : _str(a.$1['title']).compareTo(_str(b.$1['title']));
      });
    return [
      for (var i = 0; i < ranked.length; i++)
        {
          ...ranked[i].$1,
          'recommendationReason': context != null
              ? 'Suggested from your recent mood and journal patterns.'
              : 'A reliable guide from Moodiary resources.',
          'featured': i < 3,
        },
    ];
  }

  Future<Object> _resources(DemoRequest req) async {
    final userId = req.userId;
    final context = _resourceContext(userId);
    final fallback = _scoreResources(context);
    final recommendations = context == null
        ? null
        : await _ai.rankResources(context);

    // Port of applyRecommendations: the model's picks first, in its order,
    // then the rest of the catalog by the fallback score.
    final List<Json> ordered;
    if (recommendations == null) {
      ordered = fallback;
    } else {
      final byId = {for (final r in _resourceCatalog) r['id']: r};
      final used = <Object?>{};
      ordered = [];
      for (final rec in recommendations) {
        final resource = byId[rec['id']];
        if (resource == null || !used.add(resource['id'])) continue;
        final reason = _snippet(rec['reason'], 90);
        ordered.add({
          ...resource,
          'featured': ordered.length < 3,
          'recommendationReason': reason.isEmpty
              ? 'Suggested from your recent mood patterns.'
              : reason,
        });
      }
      for (final resource in fallback) {
        if (!used.contains(resource['id'])) {
          ordered.add({...resource, 'featured': false});
        }
      }
    }
    final personalized = [
      for (final resource in ordered) {...resource}..remove('tags'),
    ];

    var moodLinks = <Json>[];
    String? analysisScope;
    if (userId != null) {
      final insight = _store.findOne(
        Col.moodInsights,
        (i) => i['userId'] == userId,
      );
      final analysis = (insight?['payload'] as Json?)?['analysis'] as Json?;
      if (analysis != null && analysis['links'] is List) {
        moodLinks = (analysis['links'] as List).whereType<Json>().toList();
        analysisScope = analysis['scope'] as String?;
      }
    }

    final category = req.query['category'];
    final filtered = category == null
        ? personalized
        : personalized
              .where(
                (r) =>
                    _str(r['category']).toLowerCase() == category.toLowerCase(),
              )
              .toList();
    return {
      'resources': filtered,
      'total': filtered.length,
      'personalized': context != null,
      'aiProvider': recommendations != null ? 'groq' : 'fallback',
      'generatedAt': isoNow(),
      'moodLinks': moodLinks,
      'analysisScope': analysisScope,
    };
  }

  Future<Object> _clinics(DemoRequest req) async {
    try {
      return await nearbyClinics(
        _network,
        lat: req.query['lat'],
        lng: req.query['lng'],
        radius: req.query['radius'],
        limit: req.query['limit'],
      );
    } on ArgumentError catch (error) {
      throw DemoHttpError(
        400,
        error.message?.toString() ?? 'Unable to fetch nearby clinics',
      );
    }
  }
}
