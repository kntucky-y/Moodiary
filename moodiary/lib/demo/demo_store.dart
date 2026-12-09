import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'demo_seed.dart';

typedef Json = Map<String, dynamic>;

/// Collections the demo database holds, mirroring the Mongo models.
abstract final class Col {
  static const users = 'users';
  static const moods = 'moods';
  static const journals = 'journals';
  static const posts = 'posts';
  static const friendRequests = 'friendRequests';
  static const friendships = 'friendships';
  static const friendMessages = 'friendMessages';
  static const chatStates = 'chatStates';
  static const notifications = 'notifications';
  static const mbtiAttempts = 'mbtiAttempts';
  static const chatHistories = 'chatHistories';
  static const moodInsights = 'moodInsights';
  static const userReports = 'userReports';

  static const all = [
    users,
    moods,
    journals,
    posts,
    friendRequests,
    friendships,
    friendMessages,
    chatStates,
    notifications,
    mbtiAttempts,
    chatHistories,
    moodInsights,
    userReports,
  ];
}

final Random _random = Random();
int _idCounter = _random.nextInt(0xFFFFFF);

/// A 24-hex id shaped like a Mongo ObjectId, so the client sees the same
/// id format it got from the real API.
String newObjectId({DateTime? at, Random? random}) {
  final rng = random ?? _random;
  final seconds = (at ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  final buffer = StringBuffer(seconds.toRadixString(16).padLeft(8, '0'));
  for (var i = 0; i < 5; i++) {
    buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  _idCounter = (_idCounter + 1) & 0xFFFFFF;
  buffer.write(_idCounter.toRadixString(16).padLeft(6, '0'));
  return buffer.toString();
}

/// ISO-8601 in UTC with millisecond precision, matching how Express
/// serialises a JS Date.
String isoDate(DateTime value) {
  final utc = value.toUtc();
  final truncated = DateTime.utc(
    utc.year,
    utc.month,
    utc.day,
    utc.hour,
    utc.minute,
    utc.second,
    utc.millisecond,
  );
  return truncated.toIso8601String();
}

String isoNow() => isoDate(DateTime.now());

String dateKeyOf(DateTime value) {
  final y = value.year.toString().padLeft(4, '0');
  final m = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime? parseDateKey(String? key) {
  if (key == null) return null;
  final parts = key.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

DateTime? parseIso(Object? value) {
  if (value is! String) return null;
  return DateTime.tryParse(value);
}

/// In-memory database for the demo, saved to the visitor's browser storage
/// so their changes survive a reload. Each visitor gets a private copy.
class DemoStore {
  DemoStore._(this._data);

  static const _prefsKey = 'moodiary_demo_db_v1';
  static const _schemaVersion = 1;

  Json _data;
  Timer? _saveTimer;

  static Future<DemoStore> open() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    Json? data;
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Json && decoded['version'] == _schemaVersion) {
          data = decoded;
        }
      } catch (_) {
        // A corrupt copy is replaced with a fresh seed below.
      }
    }
    final store = DemoStore._(data ?? buildDemoSeed());
    store._normalize();
    store._rollForward();
    store.save();
    return store;
  }

  /// Throws the visitor's changes away and starts again from the seed.
  Future<void> reset() async {
    _data = buildDemoSeed();
    _normalize();
    await _flush();
  }

  List<Json> col(String name) => _data[name] as List<Json>;

  Json? findById(String name, String? id) {
    if (id == null) return null;
    for (final doc in col(name)) {
      if (doc['_id'] == id) return doc;
    }
    return null;
  }

  Json? findOne(String name, bool Function(Json doc) test) {
    for (final doc in col(name)) {
      if (test(doc)) return doc;
    }
    return null;
  }

  Iterable<Json> where(String name, bool Function(Json doc) test) =>
      col(name).where(test);

  void insert(String name, Json doc) => col(name).add(doc);

  void removeWhere(String name, bool Function(Json doc) test) =>
      col(name).removeWhere(test);

  /// Saves shortly after the last change so a burst of writes costs one
  /// storage write.
  void save() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), _flush);
  }

  Future<void> _flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_data));
    } catch (_) {
      // Storage can be full (large avatars) or blocked (private mode). The
      // demo keeps working in memory for the rest of the visit.
    }
  }

  /// jsonDecode hands back `List<dynamic>`; collections are re-typed once so
  /// the handlers can treat every document as a Json map.
  void _normalize() {
    for (final name in Col.all) {
      final raw = _data[name];
      _data[name] = raw is List
          ? raw.whereType<Map<String, dynamic>>().toList()
          : <Json>[];
    }
  }

  /// The seed is written relative to the day it was created. When a visitor
  /// returns days later, every date moves forward by the same gap so streaks,
  /// trends and "yesterday" still read as current.
  void _rollForward() {
    final anchor = parseDateKey(_data['anchorDateKey'] as String?);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (anchor == null) {
      _data['anchorDateKey'] = dateKeyOf(today);
      return;
    }
    final gapDays = today.difference(anchor).inHours ~/ 24;
    if (gapDays <= 0) return;
    for (final name in Col.all) {
      _data[name] = (_data[name] as List<Json>)
          .map((doc) => _shift(doc, gapDays) as Json)
          .toList();
    }
    // Cached insights describe the old dates, so they are rebuilt on demand.
    col(Col.moodInsights).clear();
    _data['anchorDateKey'] = dateKeyOf(today);
  }

  static final _isoPattern = RegExp(r'^\d{4}-\d{2}-\d{2}T');
  static final _dateKeyPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  Object? _shift(Object? value, int days) {
    if (value is Map<String, dynamic>) {
      return value.map<String, dynamic>(
        (key, inner) => MapEntry(key, _shift(inner, days)),
      );
    }
    if (value is List) {
      return value.map((inner) => _shift(inner, days)).toList();
    }
    if (value is String) {
      if (_isoPattern.hasMatch(value)) {
        final parsed = DateTime.tryParse(value);
        if (parsed != null) return isoDate(parsed.add(Duration(days: days)));
      } else if (_dateKeyPattern.hasMatch(value)) {
        final parsed = parseDateKey(value);
        if (parsed != null) {
          return dateKeyOf(
            DateTime(parsed.year, parsed.month, parsed.day + days),
          );
        }
      }
    }
    return value;
  }
}
