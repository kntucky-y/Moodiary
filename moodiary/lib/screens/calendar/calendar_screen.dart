import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/drafts.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/realtime_notifications.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/in_app_notifications.dart';
import '../../utils/route_observer.dart';
import '../../widgets/backdrop.dart';
import '../../widgets/glass.dart';
import '../../widgets/loading_shapes.dart';
import '../../widgets/motion.dart';
import '../../widgets/phone_header.dart';

part 'calendar_laptop.dart';

const _kBaseUrl = kBackendBaseUrl;

// ΓöÇΓöÇΓöÇ Activity data ΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇ
class _Activity {
  final String name;
  final int score;
  final String category;
  const _Activity(this.name, this.score, this.category);
}

const _allActivities = [
  _Activity('Work', -1, 'Challenges'),
  _Activity('Exercise', 2, 'Health'),
  _Activity('Yoga', 3, 'Health'),
  _Activity('Meditation', 3, 'Health'),
  _Activity('Good Sleep', 2, 'Health'),
  _Activity('Ate Healthy', 1, 'Health'),
  _Activity('Drank Water', 1, 'Health'),
  _Activity('Social', 2, 'Social'),
  _Activity('Family Time', 2, 'Social'),
  _Activity('Date Night', 3, 'Social'),
  _Activity('Party', 1, 'Social'),
  _Activity('Deep Talk', 2, 'Social'),
  _Activity('New Friend', 2, 'Social'),
  _Activity('Hobby', 2, 'Hobbies'),
  _Activity('Creative', 2, 'Hobbies'),
  _Activity('Gaming', 1, 'Hobbies'),
  _Activity('Reading', 1, 'Hobbies'),
  _Activity('Movies', 1, 'Hobbies'),
  _Activity('Music', 1, 'Hobbies'),
  _Activity('Cooking', 2, 'Hobbies'),
  _Activity('Tidy Up', 1, 'Productivity'),
  _Activity('Finished Task', 2, 'Productivity'),
  _Activity('Planned Day', 1, 'Productivity'),
  _Activity('Studying', 1, 'Productivity'),
  _Activity('Self-care', 2, 'Relaxation'),
  _Activity('Rest', 1, 'Relaxation'),
  _Activity('Outdoors', 2, 'Relaxation'),
  _Activity('Journaling', 2, 'Relaxation'),
  _Activity('Bath', 1, 'Relaxation'),
  _Activity('Stressed', -2, 'Challenges'),
  _Activity('Anxious', -2, 'Challenges'),
  _Activity('Argument', -3, 'Challenges'),
  _Activity('Bad Sleep', -2, 'Challenges'),
  _Activity('Sick', -2, 'Challenges'),
  _Activity('Busy Day', -1, 'Challenges'),
  _Activity('Sad', -2, 'Challenges'),
];

Iterable<_Activity> _allActivitiesMatching(String text) => _allActivities.where(
  (a) => a.name.toLowerCase().contains(text.toLowerCase()),
);

const _commonActivityNames = [
  'Exercise',
  'Social',
  'Work',
  'Hobby',
  'Rest',
  'Studying',
];

final _activityScoreMap = Map.fromEntries(
  _allActivities.map((a) => MapEntry(a.name, a.score)),
);

// Points earned per mood level selection (index = moodLevel - 1)
// Terrible=5, Bad=10, Okay=20, Good=35, Excellent=50
const _moodLevelPoints = [5, 10, 20, 35, 50];

const _moodLabels = ['Terrible', 'Bad', 'Okay', 'Good', 'Excellent'];
const _moodAssets = [
  'assets/terrible.png',
  'assets/bad.png',
  'assets/okay.png',
  'assets/good.png',
  'assets/excellent.png',
];

int _scoreOf(MoodDraft draft) =>
    (draft.level > 0 ? _moodLevelPoints[draft.level - 1] : 0) +
    draft.activities.fold<int>(
      0,
      (sum, a) => sum + (_activityScoreMap[a] ?? 0),
    );

Color _scoreBarColor(int score) {
  if (score >= 50) return const Color(0xFF4ADE80);
  if (score >= 30) return const Color(0xFFA3E635);
  if (score >= 15) return const Color(0xFFFBBF24);
  return const Color(0xFFF87171);
}

// ΓöÇΓöÇΓöÇ MoodLog model ΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇ
class _MoodLog {
  final String dateKey;
  final int? moodLevel; // null when only tasks were finished that day
  final List<String> activities;
  final int activityScore; // points from activities only
  final int moodScore; // moodLevelScore + activityScore
  final int score; // moodScore + taskScore
  _MoodLog({
    required this.dateKey,
    required this.moodLevel,
    required this.activities,
    required this.activityScore,
    required this.moodScore,
    required this.score,
  });

  factory _MoodLog.fromJson(Map<String, dynamic> j) => _MoodLog(
    dateKey: j['dateKey'] as String,
    moodLevel: j['moodLevel'] as int?,
    activities: List<String>.from(j['activities'] ?? []),
    activityScore: (j['activityScore'] ?? 0) as int,
    moodScore: (j['moodScore'] ?? j['score'] ?? 0) as int,
    score: (j['score'] ?? 0) as int,
  );
}

// ΓöÇΓöÇΓöÇ Helpers ΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇ

String _toDateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

// ΓöÇΓöÇΓöÇ CalendarScreen ΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇΓöÇ
class CalendarScreen extends StatefulWidget implements LaptopWidePage {
  final String userName;
  final int companionId;
  final String companionName;
  const CalendarScreen({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
  });

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> with RouteAware {
  // Comes back to the month of a day that is still open.
  DateTime _displayMonth = DateUtils.addMonthsToMonthDate(
    Drafts.mood?.day ?? DateTime.now(),
    0,
  );
  final Map<String, _MoodLog> _logs = {};
  bool _loading = true;
  bool _wasVisible = true;
  String? _token;
  bool _saving = false;

  /// The phone's sheet with the open day.
  ModalRoute<void>? _sheet;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      routeObserver.subscribe(this, route);
    }
    LaptopScope.of(context);
    final visible = Visibility.of(context);
    if (visible && !_wasVisible) _refreshLogs();
    _wasVisible = visible;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncSheet();
    });
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() {
    _refreshLogs();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = await SessionStore.instance.readToken();
    await RealtimeNotifications.instance.ensureConnected(token: _token);
    // Load from local cache instantly, then refresh from DB in background
    _loadFromCache(prefs);
    unawaited(_fetchLogs(prefs));
  }

  Future<void> _refreshLogs() async {
    final prefs = await SharedPreferences.getInstance();
    _loadFromCache(prefs);
    await _fetchLogs(prefs);
  }

  void _loadFromCache(SharedPreferences prefs) {
    final cached = prefs.getString('mood_logs_cache');
    if (cached == null) return;
    try {
      final List<dynamic> data = jsonDecode(cached);
      setState(() {
        _logs.clear();
        for (final d in data) {
          final log = _MoodLog.fromJson(d as Map<String, dynamic>);
          _logs[log.dateKey] = log;
        }
        _refreshDraft();
        _loading = false;
      });
    } catch (_) {}
  }

  Future<void> _fetchLogs(SharedPreferences prefs) async {
    if (_token == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final resp = await http.get(
        Uri.parse('$_kBaseUrl/api/moods'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      final List<dynamic> data = jsonDecode(resp.body);
      // Save to local cache
      await prefs.setString('mood_logs_cache', resp.body);
      if (mounted) {
        setState(() {
          _logs.clear();
          for (final d in data) {
            final log = _MoodLog.fromJson(d as Map<String, dynamic>);
            _logs[log.dateKey] = log;
          }
          _refreshDraft();
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      // An empty month would look like nothing was ever logged.
      if (_logs.isEmpty) {
        showProblem('Could not load your moods.', retry: _refreshLogs);
      }
    }
  }

  /// Answers false when the server did not take it.
  Future<bool> _saveLog(
    String dateKey,
    int moodLevel,
    List<String> activities,
  ) async {
    final activityScore = activities.fold<int>(
      0,
      (sum, a) => sum + (_activityScoreMap[a] ?? 0),
    );
    final moodScore = _moodLevelPoints[moodLevel - 1] + activityScore;
    // Optimistic update
    setState(() {
      _logs[dateKey] = _MoodLog(
        dateKey: dateKey,
        moodLevel: moodLevel,
        activities: activities,
        activityScore: activityScore,
        moodScore: moodScore,
        score: moodScore,
      );
    });
    final prefs = await SharedPreferences.getInstance();
    await _writeCache(prefs);
    if (_token == null) return true;
    try {
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/moods'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: jsonEncode({
          'dateKey': dateKey,
          'moodLevel': moodLevel,
          'activities': activities,
          'activityScore': activityScore,
        }),
      );
      // Update with true combined score (includes taskScore from home)
      if (mounted && resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        setState(() {
          _logs[dateKey] = _MoodLog(
            dateKey: dateKey,
            moodLevel: moodLevel,
            activities: activities,
            activityScore: activityScore,
            moodScore: (data['moodScore'] ?? moodScore) as int,
            score: (data['score'] ?? moodScore) as int,
          );
        });
        await _writeCache(prefs);
      }
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Persists the current _logs map to SharedPreferences.
  Future<void> _writeCache(SharedPreferences prefs) async {
    await prefs.setString(
      'mood_logs_cache',
      jsonEncode(
        _logs.values
            .map(
              (l) => {
                'dateKey': l.dateKey,
                'moodLevel': l.moodLevel,
                'activities': l.activities,
                'activityScore': l.activityScore,
                'moodScore': l.moodScore,
                'score': l.score,
              },
            )
            .toList(),
      ),
    );
  }

  MoodDraft _draftFor(DateTime day) {
    final log = _logs[_toDateKey(day)];
    return MoodDraft(
      day,
      level: log?.moodLevel ?? 0,
      activities: log?.activities ?? const [],
    );
  }

  /// Shows what was just loaded, unless the open day is being changed.
  void _refreshDraft() {
    final open = Drafts.mood;
    if (open == null || open.unsaved || _sheet != null) return;
    Drafts.mood = _draftFor(open.day);
  }

  void _openDaySheet(MoodDraft draft) {
    Drafts.mood = draft;
    showGlassSheet<void>(
      context: context,
      builder: (sheetContext) {
        _sheet = ModalRoute.of(sheetContext);
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: _DayPanel(page: this, open: draft),
        );
      },
    ).whenComplete(() {
      // Null when a resize moved the day beside the month.
      if (_sheet == null) return;
      _sheet = null;
      Drafts.mood = null;
    });
  }

  /// Moves an open day between the phone's sheet and the laptop's panel.
  void _syncSheet() {
    final sheet = _sheet;
    if (LaptopScope.of(context)) {
      if (sheet == null) return;
      _sheet = null;
      if (sheet.isActive) Navigator.of(context).removeRoute(sheet);
      return;
    }
    final draft = Drafts.mood;
    if (sheet != null || draft == null || !draft.unsaved) return;
    if (Visibility.of(context)) _openDaySheet(draft);
  }

  Future<void> _chooseDay(DateTime day) async {
    if (DateUtils.isSameDay(day, Drafts.mood?.day)) return;
    if (Drafts.unsavedMood) {
      final save = await askToSave(context, 'Save this mood?');
      if (save == null || !mounted) return;
      if (save && !await _saveDraft()) return;
      if (!mounted) return;
    }
    setState(() => Drafts.mood = _draftFor(day));
  }

  static const _noMood = 'Choose a mood first.';

  void _changeDraft(VoidCallback change) {
    setState(change);
    if (Drafts.mood?.level != 0) {
      InAppNotifications.instance.closeProblem(_noMood);
    }
  }

  void _showMonth(DateTime month) => setState(() => _displayMonth = month);

  Future<bool> _saveDraft() async {
    final draft = Drafts.mood;
    if (draft == null || _saving) return false;
    if (draft.level == 0) {
      showProblem(_noMood);
      return false;
    }
    final key = _toDateKey(draft.day);
    final before = _logs[key];
    final sent = draft.chosen;
    setState(() => _saving = true);
    final saved = await _saveLog(key, sent.$1, sent.$2.toList());
    _saving = false;
    if (saved) {
      draft.markSaved(sent);
      if (DateUtils.isSameDay(draft.day, DateTime.now())) {
        todayMood.value = sent.$1 - 1;
      }
    } else {
      before == null ? _logs.remove(key) : _logs[key] = before;
      await _writeCache(await SharedPreferences.getInstance());
    }
    if (!mounted) return saved;
    setState(() {});
    saved
        ? showDone('Mood saved.')
        : showProblem('Could not save your mood. Please try again.');
    return saved;
  }

  List<_MoodLog> get _trendLogs {
    final now = DateTime.now();
    final result = <_MoodLog>[];
    for (int i = 29; i >= 0; i--) {
      final key = _toDateKey(now.subtract(Duration(days: i)));
      if (_logs.containsKey(key)) result.add(_logs[key]!);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    if (LaptopScope.of(context)) return _CalendarLaptop(page: this);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const PhoneHeader(title: 'Calendar'),
      body: Builder(
        builder: (context) => _loading
            ? LoadingShapes(padding: phonePagePadding(context))
            : SingleChildScrollView(
                padding: phonePagePadding(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    Reveal(
                      id: 'phone-month',
                      child: GlassContainer(
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                        child: Column(
                          spacing: 16,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: _MonthBar(page: this),
                            ),
                            _MonthOfFaces(page: this),
                          ],
                        ),
                      ),
                    ),
                    Reveal(
                      id: 'phone-trend',
                      child: _TrendCard(page: this),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  LineChartData _trendData(
    List<_MoodLog> trendLogs,
    Color labels,
    double lineEvery,
  ) {
    final maxScore = trendLogs.isEmpty
        ? 50
        : trendLogs.fold<int>(
            trendLogs.first.score,
            (max, log) => math.max(max, log.score),
          );
    final minScore = trendLogs.isEmpty
        ? 0
        : trendLogs.fold<int>(
            trendLogs.first.score,
            (min, log) => math.min(min, log.score),
          );
    final chartMaxY = math.max(60, maxScore + 10).toDouble();
    final chartMinY = math.min(0, minScore - 10).toDouble();
    return LineChartData(
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: lineEvery,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: context.mdLine, strokeWidth: 1),
      ),
      titlesData: FlTitlesData(
        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: 1,
            getTitlesWidget: (value, _) {
              final i = value.toInt();
              if (i < 0 || i >= trendLogs.length) {
                return const SizedBox();
              }
              // Only label every few points to avoid crowding
              final total = trendLogs.length;
              if (total > 10 &&
                  i != 0 &&
                  i != total - 1 &&
                  i % ((total / 4).ceil()) != 0) {
                return const SizedBox();
              }
              final parts = trendLogs[i].dateKey.split('-');
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${parts[1]}/${parts[2]}',
                  style: TextStyle(fontSize: 9, color: labels),
                ),
              );
            },
          ),
        ),
      ),
      borderData: FlBorderData(show: false),
      minY: chartMinY,
      maxY: chartMaxY,
      lineBarsData: [
        LineChartBarData(
          spots: trendLogs
              .asMap()
              .entries
              .map((e) => FlSpot(e.key.toDouble(), e.value.score.toDouble()))
              .toList(),
          isCurved: true,
          color: context.mdAccentText,
          barWidth: 3,
          dotData: FlDotData(
            getDotPainter: (_, _, _, _) => FlDotCirclePainter(
              radius: 4,
              color: context.mdAccentText,
              strokeWidth: 0,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            color: context.mdAccentText.withValues(alpha: 0.08),
          ),
        ),
      ],
    );
  }
}
