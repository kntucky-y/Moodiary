import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/realtime_notifications.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/streak_utils.dart';
import '../../widgets/backdrop.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/notification_bell.dart';
import '../../widgets/phone_header.dart';
import '../../widgets/streak_flame.dart';
import '../app_shell.dart';

part 'home_laptop.dart';

const _moods = [
  _Mood('Terrible', 'assets/terrible.png'),
  _Mood('Bad', 'assets/bad.png'),
  _Mood('Okay', 'assets/okay.png'),
  _Mood('Good', 'assets/good.png'),
  _Mood('Excellent', 'assets/excellent.png'),
];

// Must match calendar_screen.dart _moodLevelPoints
const _homeMoodLevelPoints = [5, 10, 20, 35, 50];

const _kAiInsightsCacheKey = 'home_ai_insights_cache';
const _kAiInsightsCacheTsKey = 'home_ai_insights_cache_ts';
const _kAiAnalysisCacheKey = 'home_ai_analysis_cache';
const _kAiAnalysisCacheTsKey = 'home_ai_analysis_cache_ts';
const _kJournalPreviewCacheKey = 'home_journal_preview_cache';
const _kJournalPreviewCacheTsKey = 'home_journal_preview_cache_ts';
const _kAiTasksCacheKey = 'tasks_ai_payload';
const _kAiInsightsCacheTtl = Duration(hours: 24);
const _kAiAnalysisCacheTtl = Duration(hours: 24);
const _kJournalPreviewCacheTtl = Duration(hours: 6);

class _MoodTask {
  final String id;
  final String title;
  final String description;
  final int points;

  const _MoodTask({
    required this.id,
    required this.title,
    required this.description,
    required this.points,
  });
}

/// Fallback pool of universally helpful mood-lifting tasks.
/// Used when the AI backend returns no tasks (new user, insufficient data, error).
const _kFallbackTaskPool = [
  _MoodTask(
    id: 'fallback_walk',
    title: 'Take a 10-Minute Walk',
    description: 'A short walk can boost your mood and clear your mind.',
    points: 10,
  ),
  _MoodTask(
    id: 'fallback_water',
    title: 'Drink a Glass of Water',
    description: 'Stay hydrated — it helps your energy and focus.',
    points: 5,
  ),
  _MoodTask(
    id: 'fallback_breathe',
    title: 'Deep Breathing Exercise',
    description: 'Take 5 slow, deep breaths to calm your nervous system.',
    points: 10,
  ),
  _MoodTask(
    id: 'fallback_gratitude',
    title: 'Write 3 Things You\'re Grateful For',
    description: 'Gratitude journaling is proven to improve well-being.',
    points: 10,
  ),
  _MoodTask(
    id: 'fallback_stretch',
    title: 'Do a Quick Stretch',
    description:
        'Stretch for 5 minutes to relieve tension and improve circulation.',
    points: 10,
  ),
  _MoodTask(
    id: 'fallback_music',
    title: 'Listen to Your Favorite Song',
    description:
        'Music can instantly lift your spirits — put on a feel-good track.',
    points: 5,
  ),
  _MoodTask(
    id: 'fallback_tidy',
    title: 'Tidy Up Your Space',
    description:
        'A clean environment can reduce stress and boost productivity.',
    points: 10,
  ),
  _MoodTask(
    id: 'fallback_connect',
    title: 'Reach Out to a Friend',
    description: 'Send a kind message to someone you care about.',
    points: 10,
  ),
  _MoodTask(
    id: 'fallback_snack',
    title: 'Have a Healthy Snack',
    description: 'Fuel your body with something nutritious and delicious.',
    points: 5,
  ),
  _MoodTask(
    id: 'fallback_journal',
    title: 'Write in Your Journal',
    description: 'Spend a few minutes writing about your day or feelings.',
    points: 15,
  ),
];

class _Mood {
  final String label;
  final String asset;
  const _Mood(this.label, this.asset);
}

class _BoosterSuggestion {
  final String activity;
  final String reason;
  const _BoosterSuggestion({required this.activity, required this.reason});

  factory _BoosterSuggestion.fromJson(Map<String, dynamic> j) {
    return _BoosterSuggestion(
      activity: (j['activity'] ?? '').toString(),
      reason: (j['reason'] ?? '').toString(),
    );
  }
}

class _MoodInsights {
  final List<int?> last7;
  final int trendPercent;
  final String trendDirection;
  final String aiMessage;
  final List<_BoosterSuggestion> boosters;
  final DateTime? generatedAt;

  const _MoodInsights({
    required this.last7,
    required this.trendPercent,
    required this.trendDirection,
    required this.aiMessage,
    required this.boosters,
    required this.generatedAt,
  });

  factory _MoodInsights.fromJson(Map<String, dynamic> j) {
    final rawLast7 = (j['last7'] as List<dynamic>? ?? const []);
    final last7 = rawLast7
        .map((v) => v is num ? v.toInt() : null)
        .toList(growable: false);
    final boosters = (j['boosters'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(_BoosterSuggestion.fromJson)
        .toList();
    final generated = j['generatedAt']?.toString();
    return _MoodInsights(
      last7: last7,
      trendPercent: (j['trendPercent'] as num?)?.toInt() ?? 0,
      trendDirection: (j['trendDirection'] ?? 'steady').toString(),
      aiMessage: (j['aiMessage'] ?? '').toString(),
      boosters: boosters,
      generatedAt: generated != null && generated.isNotEmpty
          ? DateTime.tryParse(generated)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'last7': last7,
    'trendPercent': trendPercent,
    'trendDirection': trendDirection,
    'aiMessage': aiMessage,
    'boosters': boosters
        .map((b) => {'activity': b.activity, 'reason': b.reason})
        .toList(),
    'generatedAt': generatedAt?.toIso8601String(),
  };
}

class _AnalysisLink {
  final String title;
  final String url;

  const _AnalysisLink({required this.title, required this.url});

  factory _AnalysisLink.fromJson(Map<String, dynamic> j) {
    return _AnalysisLink(
      title: (j['title'] ?? '').toString(),
      url: (j['url'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'title': title, 'url': url};
}

class _MoodAnalysis {
  final String detectedMood;
  final String scope;
  final List<_AnalysisLink> links;
  final DateTime? generatedAt;

  const _MoodAnalysis({
    required this.detectedMood,
    required this.scope,
    required this.links,
    required this.generatedAt,
  });

  factory _MoodAnalysis.fromJson(Map<String, dynamic> j) {
    final links = (j['links'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(_AnalysisLink.fromJson)
        .toList();
    final generated = j['generatedAt']?.toString();
    return _MoodAnalysis(
      detectedMood: (j['detectedMood'] ?? '').toString(),
      scope: (j['scope'] ?? 'day').toString(),
      links: links,
      generatedAt: generated != null && generated.isNotEmpty
          ? DateTime.tryParse(generated)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'detectedMood': detectedMood,
    'scope': scope,
    'links': links.map((link) => link.toJson()).toList(),
    'generatedAt': generatedAt?.toIso8601String(),
  };
}

class _JournalPreview {
  final String title;
  final String content;
  final String tag;
  final DateTime createdAt;

  const _JournalPreview({
    required this.title,
    required this.content,
    required this.tag,
    required this.createdAt,
  });

  factory _JournalPreview.fromJson(Map<String, dynamic> j) {
    return _JournalPreview(
      title: (j['title'] ?? '').toString(),
      content: (j['content'] ?? '').toString(),
      tag: (j['tag'] ?? 'okay').toString(),
      createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'content': content,
    'tag': tag,
    'createdAt': createdAt.toIso8601String(),
  };
}

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

class _MiniMoodDay {
  final String label;
  final String name;
  final int? score;
  final int? moodLevel;
  const _MiniMoodDay({
    required this.label,
    required this.name,
    required this.score,
    required this.moodLevel,
  });
}

class HomeScreen extends StatefulWidget {
  final String userName;
  final int companionId;
  final String companionName;

  const HomeScreen({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  int? _selectedMood;

  List<_MoodTask> _todayTasks = [];
  List<bool> _completedStates = [false, false, false];
  // Today's finished tasks, as saved on the server.
  List<_MoodTask> _finishedTasks = [];
  bool _tasksLoading = true; // true until AI tasks arrive or fallback used
  int _taskPoints = 0; // points from task completions only
  int _todayActivityScore = 0; // activity score from calendar log (today)
  int _moodScore = 0; // combined: taskPoints + moodLevelScore + activityScore
  int _streakCount = 0;
  bool _streakLit = false;

  _MoodInsights? _insights;
  bool _insightsLoading = true;
  String? _insightsError;

  _MoodAnalysis? _analysis;
  bool _analysisLoading = false;
  String? _analysisError;

  _JournalPreview? _journalPreview;
  bool _journalLoading = true;
  String? _journalError;

  List<_MiniMoodDay> _miniCalendarDays = const [];

  late final AnimationController _entranceCtrl;

  // Held here so an unsent message outlives a change of layout.
  final TextEditingController _chatInput = TextEditingController();
  bool _chatSheetOpen = false;
  bool _wasVisible = true;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _loadTodayTasks();
    _loadAiInsights();
    _loadMoodAnalysis();
    _loadJournalPreview();
    _loadMiniCalendarFromCache();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = Visibility.of(context);
    final laptop = LaptopScope.of(context);
    if (visible && !_wasVisible) _refreshOnReturn();
    _wasVisible = visible;
    if (laptop && _chatSheetOpen) {
      // The panel beside the day replaces the sheet.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _chatSheetOpen) Navigator.of(context).pop();
      });
    }
  }

  /// Picks up what changed in Calendar and Journal.
  Future<void> _refreshOnReturn() async {
    String moods() => _miniCalendarDays.map((day) => day.score).join(',');
    final before = moods();
    final wasLit = _streakLit;
    unawaited(_fetchJournalPreview());
    await _loadMiniCalendarFromCache();
    if (!mounted || moods() == before) return;
    await _loadTodayTasks();
    _celebrateIfLit(wasLit);
    if (mounted) await _fetchAiInsights();
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _chatInput.dispose();
    super.dispose();
  }

  String _dateKey() {
    return _toDateKey(DateTime.now());
  }

  String _toDateKey(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  bool _looksLikeGoalText(String value) {
    final lower = value.toLowerCase();
    if (lower.contains('daily goal') || lower.contains('weekly goal')) {
      return true;
    }
    if (lower.contains('streak')) return true;
    return RegExp(r'\breach\s+\d+').hasMatch(lower);
  }

  List<_MoodTask> _decodeAiTasks(List<dynamic>? raw) {
    if (raw == null) return [];
    final tasks = <_MoodTask>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final title = (map['title'] ?? '').toString().trim();
      final description = (map['description'] ?? '').toString().trim();
      final points = (map['points'] as num?)?.toInt() ?? 10;
      if (title.isEmpty || description.isEmpty) continue;
      if (_looksLikeGoalText(title) || _looksLikeGoalText(description)) {
        continue;
      }
      tasks.add(
        _MoodTask(
          id: title.toLowerCase().replaceAll(' ', '_'),
          title: title,
          description: description,
          points: points.clamp(5, 20),
        ),
      );
    }
    return tasks;
  }

  bool _tasksMatch(List<_MoodTask> a, List<_MoodTask> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].title != b[i].title || a[i].points != b[i].points) {
        return false;
      }
    }
    return true;
  }

  /// Returns 3 deterministic fallback tasks for today (seeded by date).
  List<_MoodTask> _fallbackTasks() {
    final seed = _dateKey().hashCode;
    final pool = List<_MoodTask>.from(_kFallbackTaskPool);
    pool.shuffle(math.Random(seed));
    return pool.take(3).toList();
  }

  /// Keeps what was finished today on the list when it gets new tasks.
  List<_MoodTask> _withFinished(List<_MoodTask> tasks) {
    final list = [...tasks];
    for (final done in _finishedTasks) {
      if (list.any((task) => task.title == done.title)) continue;
      final open = list.lastIndexWhere((task) => !_isFinished(task));
      open < 0 ? list.add(done) : list[open] = done;
    }
    return list;
  }

  bool _isFinished(_MoodTask task) =>
      _finishedTasks.any((done) => done.title == task.title);

  void _showTasks(List<_MoodTask> tasks) {
    _todayTasks = _withFinished(tasks);
    _completedStates = _todayTasks.map(_isFinished).toList();
    _tasksLoading = false;
  }

  Future<void> _applyAiTasks(List<_MoodTask> tasks) async {
    if (tasks.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kAiTasksCacheKey,
      jsonEncode(
        tasks
            .map(
              (t) => {
                'title': t.title,
                'description': t.description,
                'points': t.points,
              },
            )
            .toList(),
      ),
    );

    if (!mounted) return;
    setState(() => _showTasks(tasks));
  }

  Future<void> _refreshAfterMoodUpdate() async {
    await _loadMiniCalendarFromCache();
    await _fetchAiInsights();
  }

  /// Loads today's tasks from cache. If AI tasks are cached, use them.
  /// Otherwise, keep _tasksLoading=true so the UI shows a loading indicator
  /// until _loadAiInsights / _fetchAiInsights provides AI tasks.
  Future<void> _loadTodayTasks() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _dateKey();
    List<_MoodTask> tasks = [];
    final rawTasks = prefs.getString(_kAiTasksCacheKey);
    if (rawTasks != null) {
      try {
        final decoded = jsonDecode(rawTasks) as List<dynamic>;
        tasks = _decodeAiTasks(decoded);
      } catch (_) {}
    }

    // If no cached AI tasks, use fallback mood-lifting tasks immediately.
    if (tasks.isEmpty) {
      tasks = _fallbackTasks();
    }

    var taskPoints = 0;
    var finished = <_MoodTask>[];
    // Read today's scores and finished tasks from the shared calendar cache
    int moodActivityScore = 0;
    int activityScore = 0;
    int? cachedMoodLevel;
    final cached = prefs.getString('mood_logs_cache');
    if (cached != null) {
      try {
        final data = jsonDecode(cached) as List<dynamic>;
        final entry =
            data.firstWhere(
                  (d) => d is Map<String, dynamic> && d['dateKey'] == today,
                  orElse: () => null,
                )
                as Map<String, dynamic>?;
        if (entry != null) {
          moodActivityScore = (entry['moodScore'] ?? 0) as int;
          activityScore = (entry['activityScore'] ?? 0) as int;
          taskPoints = (entry['taskScore'] ?? 0) as int;
          finished = [
            for (final task
                in (entry['completedTasks'] as List? ?? const [])
                    .whereType<Map<String, dynamic>>())
              _MoodTask(
                id: '${task['title']}',
                title: '${task['title']}',
                description: '',
                points: (task['points'] as num).toInt(),
              ),
          ];
          final ml = entry['moodLevel'];
          if (ml != null && (ml as int) >= 1 && ml <= 5) cachedMoodLevel = ml;
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _finishedTasks = finished;
        _showTasks(tasks);
        _taskPoints = taskPoints;
        _todayActivityScore = activityScore;
        _moodScore = taskPoints + moodActivityScore;
        // Pre-select mood icon if today's log already has one
        if (cachedMoodLevel != null) _selectedMood = cachedMoodLevel - 1;
        todayMood.value = _selectedMood;
      });
      await _refreshStreak();
      if (_entranceCtrl.isDismissed) unawaited(_entranceCtrl.forward());
    }
  }

  Future<void> _loadAiInsights() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAiInsightsCacheKey);
    final ts = prefs.getInt(_kAiInsightsCacheTsKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final cachedTasks = _decodeAiTasks(decoded['tasks'] as List<dynamic>?);
        if (cachedTasks.isNotEmpty &&
            !_tasksMatch(_todayTasks, _withFinished(cachedTasks))) {
          await _applyAiTasks(cachedTasks);
        }
        if (mounted) {
          setState(() {
            _insights = _MoodInsights.fromJson(decoded);
            _insightsLoading = false;
          });
        }
      } catch (_) {}
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isFresh =
        ts != null && nowMs - ts < _kAiInsightsCacheTtl.inMilliseconds;
    if (isFresh) {
      // Ensure tasks are never empty — apply fallback if needed
      if (_todayTasks.isEmpty && mounted) {
        await _applyAiTasks(_fallbackTasks());
      }
      return;
    }
    await _fetchAiInsights();
  }

  Future<void> _fetchAiInsights() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await SessionStore.instance.readToken();
    if (token == null) {
      if (_todayTasks.isEmpty) {
        await _applyAiTasks(_fallbackTasks());
      }
      if (mounted) {
        setState(() {
          _insightsLoading = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _insightsLoading = true;
        _insightsError = null;
      });
    }

    try {
      final payload = await AuthService.instance.getMoodInsights(
        authToken: token,
      );
      final insights = _MoodInsights.fromJson(payload);
      await prefs.setString(_kAiInsightsCacheKey, jsonEncode(payload));
      await prefs.setInt(
        _kAiInsightsCacheTsKey,
        DateTime.now().millisecondsSinceEpoch,
      );

      final aiTasks = _decodeAiTasks(payload['tasks'] as List<dynamic>?);
      // Use AI tasks if available, otherwise fall back to mood-lifting defaults
      final tasksToApply = aiTasks.isNotEmpty ? aiTasks : _fallbackTasks();
      await _applyAiTasks(tasksToApply);
      if (!mounted) return;
      setState(() {
        _insights = insights;
        _insightsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      // On error, ensure tasks are never empty — apply fallback if needed
      if (_todayTasks.isEmpty) {
        await _applyAiTasks(_fallbackTasks());
      }
      setState(() {
        _insightsError = e.toString();
        _insightsLoading = false;
      });
    }
  }

  Future<void> _loadMoodAnalysis() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kAiAnalysisCacheKey);
    final ts = prefs.getInt(_kAiAnalysisCacheTsKey);
    if (mounted) {
      setState(() {
        _analysisError = null;
      });
    }
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            _analysis = _MoodAnalysis.fromJson(decoded);
            _analysisLoading = false;
          });
        }
      } catch (_) {}
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isFresh =
        ts != null && nowMs - ts < _kAiAnalysisCacheTtl.inMilliseconds;
    if (!isFresh && mounted) {
      setState(() {
        _analysisLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> _decodeMoodLogsCache(String? raw) {
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return [];
    }
  }

  List<Map<String, dynamic>> _buildMoodHistory(
    String scope,
    List<Map<String, dynamic>> entries,
  ) {
    final now = DateTime.now();
    final keys = <String>[];
    final days = scope == 'day' ? 1 : 7;
    for (int i = days - 1; i >= 0; i -= 1) {
      keys.add(_toDateKey(now.subtract(Duration(days: i))));
    }

    final byKey = <String, Map<String, dynamic>>{};
    for (final entry in entries) {
      final key = entry['dateKey']?.toString();
      if (key != null) byKey[key] = entry;
    }

    final history = <Map<String, dynamic>>[];
    for (final key in keys) {
      final entry = byKey[key];
      if (entry == null) continue;
      history.add({
        'dateKey': key,
        'moodLevel': entry['moodLevel'],
        'activityScore': entry['activityScore'],
        'moodScore': entry['moodScore'],
        'taskScore': entry['taskScore'],
        'score': entry['score'],
        'activities': entry['activities'],
      });
    }
    return history;
  }

  Future<void> _fetchMoodAnalysis(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    final token = await SessionStore.instance.readToken();
    if (token == null) {
      if (mounted) {
        setState(() {
          _analysisError = 'Please log in to analyze your mood.';
          _analysisLoading = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _analysisLoading = true;
        _analysisError = null;
      });
    }

    try {
      final cachedLogs = _decodeMoodLogsCache(
        prefs.getString('mood_logs_cache'),
      );
      final moodHistory = _buildMoodHistory(scope, cachedLogs);
      final payload = await AuthService.instance.analyzeMood(
        authToken: token,
        scope: scope,
        moodHistory: moodHistory,
      );
      final analysis = _MoodAnalysis.fromJson(payload);
      await prefs.setString(
        _kAiAnalysisCacheKey,
        jsonEncode(analysis.toJson()),
      );
      await prefs.setInt(
        _kAiAnalysisCacheTsKey,
        DateTime.now().millisecondsSinceEpoch,
      );
      if (!mounted) return;
      setState(() {
        _analysis = analysis;
        _analysisLoading = false;
      });
      RealtimeNotifications.instance.emitLocal({
        'type': 'mood_analysis_updated',
        'scope': scope,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analysisError = e.toString();
        _analysisLoading = false;
      });
    }
  }

  Future<void> _loadJournalPreview() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kJournalPreviewCacheKey);
    final ts = prefs.getInt(_kJournalPreviewCacheTsKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            _journalPreview = _JournalPreview.fromJson(decoded);
            _journalLoading = false;
          });
        }
      } catch (_) {}
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isFresh =
        ts != null && nowMs - ts < _kJournalPreviewCacheTtl.inMilliseconds;
    if (isFresh) return;
    await _fetchJournalPreview();
  }

  Future<void> _fetchJournalPreview() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await SessionStore.instance.readToken();
    if (token == null) {
      if (mounted) setState(() => _journalLoading = false);
      return;
    }

    if (mounted) {
      setState(() {
        _journalLoading = true;
        _journalError = null;
      });
    }

    try {
      final entries = await AuthService.instance.getMyJournalEntries(
        authToken: token,
      );
      if (entries.isEmpty) {
        if (mounted) setState(() => _journalLoading = false);
        return;
      }
      final preview = _JournalPreview.fromJson(entries.first);
      await prefs.setString(
        _kJournalPreviewCacheKey,
        jsonEncode(preview.toJson()),
      );
      await prefs.setInt(
        _kJournalPreviewCacheTsKey,
        DateTime.now().millisecondsSinceEpoch,
      );
      if (!mounted) return;
      setState(() {
        _journalPreview = preview;
        _journalLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _journalError = e.toString();
        _journalLoading = false;
      });
    }
  }

  Future<void> _loadMiniCalendarFromCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('mood_logs_cache');
    if (raw == null) {
      if (mounted) setState(() => _miniCalendarDays = _buildMiniCalendar([]));
      await _fetchMiniCalendarFromBackend();
      return;
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final entries = decoded.whereType<Map<String, dynamic>>().toList(
        growable: false,
      );
      if (mounted) {
        setState(() => _miniCalendarDays = _buildMiniCalendar(entries));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _miniCalendarDays = _buildMiniCalendar([]));
      }
    }
    await _fetchMiniCalendarFromBackend();
  }

  Future<void> _fetchMiniCalendarFromBackend() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await SessionStore.instance.readToken();
    if (token == null) return;
    try {
      final resp = await http.get(
        Uri.parse('$kBackendBaseUrl/api/moods'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        await prefs.setString('mood_logs_cache', resp.body);
        final decoded = jsonDecode(resp.body) as List<dynamic>;
        final entries = decoded.whereType<Map<String, dynamic>>().toList(
          growable: false,
        );
        if (mounted) {
          setState(() => _miniCalendarDays = _buildMiniCalendar(entries));
          // After a login, or a change on another device, the streak and
          // today's mood and tasks are only known now.
          await _loadTodayTasks();
        }
      }
    } catch (_) {
      // Keep existing cache on failures.
    }
  }

  List<_MiniMoodDay> _buildMiniCalendar(List<Map<String, dynamic>> entries) {
    final map = <String, Map<String, dynamic>>{};
    for (final entry in entries) {
      final key = entry['dateKey']?.toString();
      if (key != null) map[key] = entry;
    }

    final now = DateTime.now();
    final days = <_MiniMoodDay>[];
    for (int i = 6; i >= 0; i--) {
      final date = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: i));
      final key = _toDateKey(date);
      final entry = map[key];
      final rawScore = entry?['score'] ?? entry?['moodScore'];
      final score = rawScore is num ? rawScore.round() : null;
      days.add(
        _MiniMoodDay(
          label: _weekdayLabel(date.weekday),
          name: _weekdayNames[date.weekday - 1],
          score: score,
          moodLevel: (entry?['moodLevel'] as num?)?.toInt(),
        ),
      );
    }
    return days;
  }

  String _weekdayLabel(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'M';
      case DateTime.tuesday:
        return 'T';
      case DateTime.wednesday:
        return 'W';
      case DateTime.thursday:
        return 'T';
      case DateTime.friday:
        return 'F';
      case DateTime.saturday:
        return 'S';
      default:
        return 'S';
    }
  }

  Future<void> _refreshStreak({bool showFeedback = false}) async {
    final previous = _streakCount;
    final wasLit = _streakLit;
    final prefs = await SharedPreferences.getInstance();
    final streak = await StreakUtils.refreshFromMoodCache(prefs);
    if (!mounted) return;
    setState(() {
      _streakCount = streak;
      _streakLit = streak > 0 && StreakUtils.keptToday(prefs);
    });

    if (!showFeedback || !mounted) return;
    if (previous > 0 && streak == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Streak reset. Log your mood daily to keep it going.'),
        ),
      );
      return;
    }
    _celebrateIfLit(wasLit);
  }

  void _celebrateIfLit(bool wasLit) {
    if (wasLit || !_streakLit || !mounted) return;
    unawaited(showStreakCelebration(context, _streakCount));
  }

  /// Puts the saved day back into the cache shared with Calendar and Profile.
  Future<void> _cacheDay(Map<String, dynamic> day) async {
    final prefs = await SharedPreferences.getInstance();
    var days = <dynamic>[];
    try {
      days = jsonDecode(prefs.getString('mood_logs_cache') ?? '[]') as List;
    } catch (_) {}
    days
      ..removeWhere((d) => d is Map && d['dateKey'] == day['dateKey'])
      ..add(day);
    await prefs.setString('mood_logs_cache', jsonEncode(days));
  }

  /// Called when user taps a mood icon on the home screen.
  /// Saves moodLevel to DB (backend computes moodLevelScore) and updates cache
  /// so the calendar pre-selects the same mood for today.
  Future<void> _selectMood(int index) async {
    final moodLevelScore = _homeMoodLevelPoints[index];
    final newMoodScore = moodLevelScore + _todayActivityScore;
    setState(() {
      _selectedMood = index;
      todayMood.value = index;
      _moodScore = _taskPoints + newMoodScore;
    });
    final today = _dateKey();
    final prefs = await SharedPreferences.getInstance();
    // Update (or create) today's entry in the shared cache
    final rawCache = prefs.getString('mood_logs_cache');
    List<dynamic> cacheData = [];
    if (rawCache != null) {
      try {
        cacheData = jsonDecode(rawCache);
      } catch (_) {}
    }
    final idx = cacheData.indexWhere(
      (d) => d is Map<String, dynamic> && d['dateKey'] == today,
    );
    if (idx >= 0) {
      final cacheEntry = cacheData[idx] as Map<String, dynamic>;
      cacheEntry['moodLevel'] = index + 1;
      cacheEntry['moodScore'] = newMoodScore;
      cacheEntry['score'] = _taskPoints + newMoodScore;
    } else {
      cacheData.add({
        'dateKey': today,
        'moodLevel': index + 1,
        'activities': <String>[],
        'activityScore': 0,
        'moodScore': moodLevelScore,
        'score': _taskPoints + moodLevelScore,
      });
    }
    await prefs.setString('mood_logs_cache', jsonEncode(cacheData));
    await prefs.remove(_kAiInsightsCacheKey);
    await prefs.remove(_kAiInsightsCacheTsKey);
    await prefs.remove(_kAiAnalysisCacheKey);
    await prefs.remove(_kAiAnalysisCacheTsKey);
    await _refreshStreak(showFeedback: true);
    // Sync to DB — server auto-computes moodLevelScore and merges with existing data
    final token = await SessionStore.instance.readToken();
    if (token == null) return;
    try {
      await http.post(
        Uri.parse('$kBackendBaseUrl/api/moods'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'dateKey': today, 'moodLevel': index + 1}),
      );
    } catch (_) {}
    await _refreshAfterMoodUpdate();
  }

  Future<void> _completeTask(int index) => _setTaskDone(index, true);

  Future<void> _undoTask(int index) => _setTaskDone(index, false);

  Future<void> _setTaskDone(int index, bool done) async {
    if (_completedStates[index] == done) return;
    final task = _todayTasks[index];
    setState(() => _completedStates[index] = done);
    final day = await _saveTask(task, done);
    if (day == null) {
      if (!mounted) return;
      // The list may have changed while this was being saved.
      setState(() => _showTasks(_todayTasks));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save the task. Please try again.'),
        ),
      );
      return;
    }
    await _cacheDay(day);
    if (!mounted) return;
    await _refreshStreak(showFeedback: true);
    if (mounted) await _loadTodayTasks();
  }

  /// The day as the server saved it, or null when that failed.
  Future<Map<String, dynamic>?> _saveTask(_MoodTask task, bool done) async {
    final token = await SessionStore.instance.readToken();
    if (token == null) return null;
    try {
      final resp = await http.post(
        Uri.parse('$kBackendBaseUrl/api/moods'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'dateKey': _dateKey(),
          'task': {'title': task.title, 'points': task.points, 'done': done},
        }),
      );
      if (resp.statusCode != 200) return null;
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  String get _companionAsset => 'assets/doodle${widget.companionId}.png';

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _showTaskDetail(int index) {
    if (_todayTasks.isEmpty) return;
    final task = _todayTasks[index];
    final isCompleted = _completedStates[index];
    showGlassDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(task.title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Text(
            [
              if (task.description.isNotEmpty) task.description,
              '${task.points} points',
            ].join('\n\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              isCompleted ? _undoTask(index) : _completeTask(index);
            },
            child: Text(isCompleted ? 'Mark as not done' : 'Mark as done'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCompanionChat() async {
    _chatSheetOpen = true;
    await showGlassSheet<void>(
      context: context,
      builder: (_) => _CompanionChat(
        companionName: widget.companionName,
        companionAsset: _companionAsset,
        input: _chatInput,
      ),
    );
    _chatSheetOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    if (LaptopScope.of(context)) return _HomeLaptop(home: this);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PhoneHeader(
        title: '$_greeting, ${widget.userName.split(' ').first}',
        subtitle: MaterialLocalizations.of(
          context,
        ).formatFullDate(DateTime.now()),
        actions: const [NotificationBell()],
      ),
      body: Builder(
        builder: (context) => SingleChildScrollView(
          padding: phonePagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Reveal(
                id: 'home-mood',
                child: _MoodCheckIn(home: this, withScore: true),
              ),
              Reveal(
                id: 'home-tasks',
                child: _TasksCard(home: this),
              ),
              _HomeLink(
                leading: Drawing(asset: _companionAsset, size: 48, ink: true),
                title: 'Talk with ${widget.companionName}',
                subtitle: 'Here whenever you need',
                onTap: _showCompanionChat,
              ),
              Reveal(
                id: 'home-week',
                child: _WeekCard(home: this),
              ),
              _HomeLink(
                leading: Icon(
                  Icons.volunteer_activism_outlined,
                  color: context.mdPrimaryText,
                ),
                title: 'Find support',
                subtitle: 'Articles, and clinics near you',
                onTap: () => LaptopNav.instance.open(MoodiaryTab.resources),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row that opens something else.
class _HomeLink extends StatelessWidget {
  const _HomeLink({
    required this.leading,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GlassContainer(
    padding: EdgeInsets.zero,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: SizedBox.square(dimension: 48, child: Center(child: leading)),
      title: Text(title, style: _cardTitle(context)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Icon(Icons.chevron_right_rounded, color: context.mdMutedText),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.mdRadiusLg),
      ),
      onTap: onTap,
    ),
  );
}

String _trendText(_MoodInsights? insights) {
  if (insights == null) return 'Log a few moods to unlock insights.';
  final count = insights.last7.where((v) => v != null).length;
  if (count < 3) return 'Log a few more moods to unlock insights.';
  final direction = insights.trendDirection;
  final percent = insights.trendPercent.abs();
  if (direction == 'steady' || percent == 0) {
    return 'Your mood is steady this week.';
  }
  final label = direction == 'improving' ? 'improving' : 'declining';
  return 'Your mood is $label $percent% this week.';
}

String _analysisReflection(_MoodAnalysis analysis) {
  final mood = analysis.detectedMood.trim();
  final scope = analysis.scope == 'week' ? 'this week' : 'today';
  if (mood.isEmpty) {
    return 'Clinical summary for $scope is available. Review resources for evidence-based support.';
  }
  return 'Clinical summary for $scope: mood state is $mood. Review resources for evidence-based support.';
}

String _scoreMessage(int score) {
  if (score >= 100) return 'You\'re having an amazing day!';
  if (score >= 70) return 'Keep up the great energy!';
  if (score >= 40) return 'Solid day, well done!';
  if (score >= 20) return 'You\'re making progress!';
  if (score > 0) return 'Small steps still count!';
  if (score < 0) return 'Take it easy — it\'s okay.';
  return 'Log a mood or complete a task!';
}

// ─── Companion Chat ──────────────────────────────────────────────────────────
class _ChatMessage {
  final String text;
  final bool isUser;
  _ChatMessage({required this.text, required this.isUser});
}

class _CompanionChat extends StatefulWidget {
  final String companionName;
  final String companionAsset;
  final TextEditingController input;

  /// A panel beside the day, instead of a sheet above it.
  final bool docked;
  const _CompanionChat({
    required this.companionName,
    required this.companionAsset,
    required this.input,
    this.docked = false,
  });

  @override
  State<_CompanionChat> createState() => _CompanionChatState();
}

class _CompanionChatState extends State<_CompanionChat> {
  final List<_ChatMessage> _messages = [];
  TextEditingController get _input => widget.input;
  final ScrollController _scroll = ScrollController();
  bool _loading = false;
  String? _token;

  static const _kBaseUrl = kBackendBaseUrl;

  static const _prompts = [
    'Tell me a motivational quote.',
    'What should I do today?',
    'I am feeling anxious.',
    'Help me calm down.',
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (!mounted) return;
    _token = await SessionStore.instance.readToken();
    await _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (!mounted) return;
    if (_token == null) {
      _addCompanion(
        'Hi! I\'m ${widget.companionName}. How are you feeling today?',
      );
      return;
    }
    try {
      final response = await http.get(
        Uri.parse(
          '$_kBaseUrl/api/chat/${Uri.encodeComponent(widget.companionName)}',
        ),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (!mounted) return;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final msgs = data['messages'] as List<dynamic>? ?? [];
      if (msgs.isEmpty) {
        _addCompanion(
          'Hi! I\'m ${widget.companionName}. How are you feeling today?',
        );
      } else {
        setState(() {
          for (final m in msgs.whereType<Map<String, dynamic>>()) {
            _messages.add(
              _ChatMessage(
                text: m['text'] as String,
                isUser: m['role'] == 'user',
              ),
            );
          }
        });
        _scrollDown();
      }
    } catch (_) {
      _addCompanion(
        'Hi! I\'m ${widget.companionName}. How are you feeling today?',
      );
    }
  }

  void _addCompanion(String text) {
    if (!mounted) return;
    setState(() => _messages.add(_ChatMessage(text: text, isUser: false)));
    _scrollDown();
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send(String text) async {
    final msg = text.trim();
    if (msg.isEmpty || _loading) return;
    _input.clear();
    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage(text: msg, isUser: true));
      _loading = true;
    });
    _scrollDown();

    try {
      final response = await http.post(
        Uri.parse('$_kBaseUrl/api/chat'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'companionName': widget.companionName,
          'message': msg,
        }),
      );
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final reply =
          data['reply'] as String? ??
          data['error'] as String? ??
          'Something went wrong.';
      _addCompanion(reply);
    } catch (_) {
      _addCompanion('Oops, I lost connection. Try again?');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ChatPanel(chat: this);
  }
}

class _TypingBubble extends StatefulWidget {
  final String companionAsset;
  const _TypingBubble({required this.companionAsset});
  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bubbleBg = context.mdSoftSurface;
    final dotColor = context.mdMutedText;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: bubbleBg,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            return AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) {
                final offset = ((_ctrl.value - i * 0.2) % 1.0);
                final dy = offset < 0.5
                    ? -4.0 * (offset / 0.5)
                    : -4.0 * (1 - (offset - 0.5) / 0.5);
                return Transform.translate(
                  offset: Offset(0, dy),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ),
    );
  }
}
