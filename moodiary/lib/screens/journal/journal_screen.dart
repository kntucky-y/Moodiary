import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../laptop/drafts.dart';
import '../../laptop/laptop_detail.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/route_observer.dart';
import '../../utils/transitions.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/phone_header.dart';
import '../app_shell.dart';

part 'journal_laptop.dart';

const _kPurple = Color(0xFFA076F9);
const _kSubtle = Color(0xFF8A8A8D);
const _kBaseUrl = kBackendBaseUrl;

// ─── Tag data ─────────────────────────────────────────────────────────────────
const _kTags = ['terrible', 'bad', 'okay', 'good', 'excellent'];
const _kTagAssets = {
  'terrible': 'assets/terrible.png',
  'bad': 'assets/bad.png',
  'okay': 'assets/okay.png',
  'good': 'assets/good.png',
  'excellent': 'assets/excellent.png',
};

// ─── Model ────────────────────────────────────────────────────────────────────
class _JournalEntry {
  final String id;
  final String title;
  final String content;
  final String tag;
  final DateTime createdAt;
  final bool isArchived;

  const _JournalEntry({
    required this.id,
    required this.title,
    required this.content,
    required this.tag,
    required this.createdAt,
    required this.isArchived,
  });

  factory _JournalEntry.fromJson(Map<String, dynamic> j) => _JournalEntry(
    id: j['_id'] as String,
    title: j['title'] as String,
    content: j['content'] as String,
    tag: (j['tag'] as String?) ?? 'okay',
    createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
    isArchived: (j['isArchived'] as bool?) ?? false,
  );
}

/// Saves a page. Answers what went wrong, or null.
Future<String?> _savePage(JournalPage page, String? token) async {
  final written = page.written;
  final title = page.title.text.trim();
  final content = page.content.text.trim();
  if (title.isEmpty || content.isEmpty) {
    return 'Please fill in both title and content.';
  }
  try {
    final body = jsonEncode({
      'title': title,
      'content': content,
      'tag': page.tag,
    });
    final headers = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final resp = page.entryId != null
        ? await http.put(
            Uri.parse('$_kBaseUrl/api/journal/${page.entryId}'),
            headers: headers,
            body: body,
          )
        : await http.post(
            Uri.parse('$_kBaseUrl/api/journal'),
            headers: headers,
            body: body,
          );
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      return 'Failed to save: ${resp.body}';
    }
    page.entryId = (jsonDecode(resp.body) as Map)['_id'] as String?;
    page.markSaved(written);
    return null;
  } catch (e) {
    return 'Error: $e';
  }
}

// ─── JournalScreen ────────────────────────────────────────────────────────────
class JournalScreen extends StatefulWidget implements LaptopWidePage {
  final String userName;
  final int companionId;
  final String companionName;

  /// Opens a blank page straight away.
  final bool startWriting;

  const JournalScreen({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
    this.startWriting = false,
  });

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen>
    with RouteAware, LaptopDetail<JournalScreen> {
  List<_JournalEntry> _activeEntries = [];
  List<_JournalEntry> _archivedEntries = [];
  bool _loading = true;
  String? _token;
  bool _wasVisible = true;
  bool _fabExpanded = false;
  bool _showArchived = false;
  final Set<String> _workingIds = <String>{};
  bool _activeLoaded = false;
  bool _archivedLoaded = false;
  bool _saving = false;

  @override
  MoodiaryTab get section => MoodiaryTab.journal;

  @override
  Widget? get detailPage {
    final page = Drafts.journal;
    return page == null
        ? null
        : _JournalEditorScreen(
            token: _token,
            page: page,
            onSaved: _refreshEntries,
            onArchive: _archiveOpen,
            onLeave: _leavePage,
          );
  }

  /// Archives the open entry. A page that was never saved has none.
  Future<void> _archiveOpen() async {
    final id = Drafts.journal?.entryId;
    final entry = _activeEntries.where((entry) => entry.id == id).firstOrNull;
    if (entry != null) await _archiveEntry(entry);
  }

  /// Text that was not saved waits here, and its page opens again on return.
  @override
  void detailClosed() {
    if (!Drafts.unsavedJournal) _open(null);
  }

  @override
  bool backFromDetail() {
    if (Drafts.journal == null) return false;
    _leavePage().then((left) {
      if (left && mounted) _open(null);
    });
    return true;
  }

  void _open(JournalPage? page) {
    setState(() => Drafts.journal = page);
    syncDetail();
  }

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
    final visible = Visibility.of(context);
    if (visible && !_wasVisible) _refreshEntries();
    _wasVisible = visible;
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void didPopNext() {
    _refreshEntries();
  }

  Future<void> _init() async {
    _token = await SessionStore.instance.readToken();
    // A new page that is still unsaved is today's entry already.
    final draft = Drafts.journal;
    final writing = draft != null && draft.entryId == null && draft.unsaved;
    if (widget.startWriting && mounted && !writing) unawaited(_openEditor());
    await _fetchEntries(archived: false, force: true);
  }

  Future<void> _refreshEntries() async {
    _activeLoaded = false;
    _archivedLoaded = false;
    await _fetchEntries(archived: false, force: true);
    if (_showArchived) {
      await _fetchEntries(archived: true, force: true);
    }
  }

  Future<void> _fetchEntries({
    required bool archived,
    bool force = false,
  }) async {
    if (_token == null) {
      setState(() => _loading = false);
      return;
    }
    if (!force) {
      final loaded = archived ? _archivedLoaded : _activeLoaded;
      if (loaded) return;
    }

    try {
      if (mounted) {
        final currentList = archived ? _archivedEntries : _activeEntries;
        if (currentList.isEmpty) setState(() => _loading = true);
      }
      final resp = await http.get(
        Uri.parse('$_kBaseUrl/api/journal?archived=$archived'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (resp.statusCode == 200) {
        final List<dynamic> data = jsonDecode(resp.body);
        final parsed = data
            .map((d) => _JournalEntry.fromJson(d as Map<String, dynamic>))
            .toList();
        if (mounted) {
          setState(() {
            if (archived) {
              _archivedEntries = parsed;
              _archivedLoaded = true;
            } else {
              _activeEntries = parsed;
              _activeLoaded = true;
            }
            _loading = false;
          });
        }
      } else {
        if (mounted) setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleArchived() async {
    final nextShowArchived = !_showArchived;
    setState(() {
      _showArchived = nextShowArchived;
      _fabExpanded = false;
    });
    await _fetchEntries(archived: nextShowArchived);
  }

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String confirmText,
    Color confirmColor = _kPurple,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmText, style: TextStyle(color: confirmColor)),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _archiveEntry(_JournalEntry entry) async {
    if (_token == null) return;
    final open = Drafts.journal?.entryId == entry.id;
    if (open && !await _leavePage()) return;
    final shouldArchive = await _confirmAction(
      title: 'Archive journal?',
      message: 'This will move it to Archive and you can recover it later.',
      confirmText: 'Archive',
    );
    if (!shouldArchive) return;

    setState(() => _workingIds.add(entry.id));
    try {
      final resp = await http.delete(
        Uri.parse('$_kBaseUrl/api/journal/${entry.id}'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final payload = jsonDecode(resp.body) as Map<String, dynamic>;
        final archivedJson = payload['entry'];
        setState(() {
          _activeEntries.removeWhere((e) => e.id == entry.id);
          if (Drafts.journal?.entryId == entry.id) Drafts.journal = null;
          if (archivedJson is Map<String, dynamic>) {
            final archivedEntry = _JournalEntry.fromJson(archivedJson);
            _archivedEntries.removeWhere((e) => e.id == archivedEntry.id);
            _archivedEntries.insert(0, archivedEntry);
            _archivedLoaded = true;
          }
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Journal archived.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to archive: ${resp.body}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Archive failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _workingIds.remove(entry.id));
    }
  }

  Future<void> _recoverEntry(_JournalEntry entry) async {
    if (_token == null) return;
    setState(() => _workingIds.add(entry.id));
    try {
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/journal/${entry.id}/recover'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final payload = jsonDecode(resp.body) as Map<String, dynamic>;
        final recoveredJson = payload['entry'];
        setState(() {
          _archivedEntries.removeWhere((e) => e.id == entry.id);
          if (recoveredJson is Map<String, dynamic>) {
            final recoveredEntry = _JournalEntry.fromJson(recoveredJson);
            _activeEntries.removeWhere((e) => e.id == recoveredEntry.id);
            _activeEntries.insert(0, recoveredEntry);
            _activeLoaded = true;
          }
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Journal recovered.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to recover: ${resp.body}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Recover failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _workingIds.remove(entry.id));
    }
  }

  Future<void> _hardDeleteEntry(_JournalEntry entry) async {
    if (_token == null) return;
    final shouldDelete = await _confirmAction(
      title: 'Delete permanently?',
      message:
          'This will permanently delete this archived journal and cannot be undone.',
      confirmText: 'Delete',
      confirmColor: Colors.red,
    );
    if (!shouldDelete) return;

    setState(() => _workingIds.add(entry.id));
    try {
      final resp = await http.delete(
        Uri.parse('$_kBaseUrl/api/journal/${entry.id}/permanent'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() {
          _archivedEntries.removeWhere((e) => e.id == entry.id);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Journal permanently deleted.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete permanently: ${resp.body}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _workingIds.remove(entry.id));
    }
  }

  Future<void> _openEditor({_JournalEntry? existing}) async {
    setState(() => _fabExpanded = false);
    final openId = Drafts.journal?.entryId;
    if (existing != null && existing.id == openId) return;
    if (!await _leavePage() || !mounted) return;
    _open(
      existing == null
          ? JournalPage()
          : JournalPage(
              entryId: existing.id,
              date: existing.createdAt,
              title: existing.title,
              content: existing.content,
              tag: existing.tag,
            ),
    );
  }

  /// Asks what to do with unsaved changes. False means stay on the page.
  Future<bool> _leavePage() async {
    if (!Drafts.unsavedJournal) return true;
    final save = await askToSave(context, 'Save this page?');
    if (save == null || !mounted) return false;
    return !save || await _saveOpenPage();
  }

  void _chooseTag(String tag) => setState(() => Drafts.journal?.tag = tag);

  Future<bool> _saveOpenPage() async {
    final page = Drafts.journal;
    if (page == null || _saving) return false;
    setState(() => _saving = true);
    final problem = await _savePage(page, _token);
    if (!mounted) return problem == null;
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(problem ?? 'Page saved.')));
    if (problem == null) await _refreshEntries();
    return problem == null;
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final day = dt.day.toString().padLeft(2, '0');
    final month = months[dt.month - 1];
    final year = dt.year.toString().substring(2);
    return '$day $month, $year';
  }

  String _formatWeekday(DateTime dt) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return days[dt.weekday - 1];
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    if (LaptopScope.of(context)) return _JournalLaptop(page: this);
    final shownEntries = _showArchived ? _archivedEntries : _activeEntries;
    return Scaffold(
      backgroundColor: context.mdScaffold,
      body: Stack(
        children: [
          Column(
            children: [
              PhoneHeader(
                title: _showArchived ? 'Archived entries' : 'Journal',
                actions: [
                  IconButton(
                    tooltip: _showArchived
                        ? 'Show active entries'
                        : 'Show archived entries',
                    onPressed: _toggleArchived,
                    icon: Icon(
                      _showArchived
                          ? Icons.unarchive_outlined
                          : Icons.archive_outlined,
                      color: context.mdPrimaryText,
                    ),
                  ),
                ],
              ),
              // ── Entry list ──────────────────────────────────────────────────
              Expanded(
                child: GlassContainer(
                  blurSigma: context.mdGlassBlurMedium,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(context.mdRadiusXl),
                  ),
                  backgroundColor: context.mdGlassSurface,
                  borderColor: context.mdGlassBorder,
                  padding: EdgeInsets.zero,
                  child: _loading
                      ? shownEntries.isEmpty
                            ? const Center(child: CircularProgressIndicator())
                            : _buildEntriesList(shownEntries)
                      : shownEntries.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(
                                'assets/doodle${widget.companionId}.png',
                                width: 72,
                                errorBuilder: (context, error, stackTrace) =>
                                    const SizedBox(),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _showArchived
                                    ? 'Archive is empty.'
                                    : 'No entries yet.',
                                style: const TextStyle(
                                  color: _kSubtle,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _showArchived
                                    ? 'Soft-deleted journals appear here.'
                                    : 'Tap + to write your first one!',
                                style: const TextStyle(
                                  color: _kSubtle,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        )
                      : _buildEntriesList(shownEntries),
                ),
              ),
            ],
          ),
          // ── FAB / companion bubble ───────────────────────────────────────────
          if (!_showArchived && _fabExpanded)
            GestureDetector(
              onTap: () => setState(() => _fabExpanded = false),
              child: Container(color: Colors.transparent),
            ),
          if (!_showArchived)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              right: 20,
              child: _fabExpanded
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Image.asset(
                          'assets/doodle${widget.companionId}.png',
                          width: 72,
                          errorBuilder: (context, error, stackTrace) =>
                              const SizedBox(),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Speech bubble
                            GlassContainer(
                              blurSigma: context.mdGlassBlurMedium,
                              borderRadius: BorderRadius.circular(12),
                              backgroundColor: context.mdGlassSurfaceStrong,
                              borderColor: context.mdGlassBorder,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Text(
                                "What's on your mind today?",
                                style: TextStyle(
                                  color: context.mdPrimaryText,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                // Dismiss
                                GestureDetector(
                                  onTap: () =>
                                      setState(() => _fabExpanded = false),
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFEF4444),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                // Add
                                GestureDetector(
                                  onTap: () => _openEditor(),
                                  child: SizedBox(
                                    width: 52,
                                    height: 52,
                                    child: GlassContainer(
                                      blurSigma: context.mdGlassBlurMedium,
                                      borderRadius: BorderRadius.circular(26),
                                      backgroundColor:
                                          context.mdGlassSurfaceStrong,
                                      borderColor: context.mdGlassBorder,
                                      padding: EdgeInsets.zero,
                                      child: Center(
                                        child: Icon(
                                          Icons.add,
                                          color: context.mdPrimaryText,
                                          size: 28,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    )
                  : GestureDetector(
                      onTap: () => setState(() => _fabExpanded = true),
                      child: SizedBox(
                        width: 60,
                        height: 60,
                        child: GlassContainer(
                          blurSigma: context.mdGlassBlurMedium,
                          borderRadius: BorderRadius.circular(30),
                          backgroundColor: _kPurple.withValues(alpha: 0.60),
                          borderColor: context.mdGlassBorder,
                          padding: EdgeInsets.zero,
                          child: const Center(
                            child: Icon(
                              Icons.add,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildEntriesList(List<_JournalEntry> entries) {
    final primaryText = context.mdPrimaryText;
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.paddingOf(context).bottom + 100,
      ),
      itemCount: entries.length + 1,
      itemBuilder: (ctx, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _showArchived ? 'Archived Entries' : 'All Entries',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: primaryText,
              ),
            ),
          );
        }
        final entry = entries[i - 1];
        return Reveal(
          id: 'journal-${entry.id}',
          child: _EntryCard(
            entry: entry,
            formatDate: _formatDate,
            formatWeekday: _formatWeekday,
            formatTime: _formatTime,
            onTap: _showArchived ? null : () => _openEditor(existing: entry),
            showArchivedActions: _showArchived,
            actionBusy: _workingIds.contains(entry.id),
            onRecover: () => _recoverEntry(entry),
            onPermanentDelete: () => _hardDeleteEntry(entry),
          ),
        );
      },
    );
  }
}

// ─── Entry card ───────────────────────────────────────────────────────────────
class _EntryCard extends StatelessWidget {
  final _JournalEntry entry;
  final String Function(DateTime) formatDate;
  final String Function(DateTime) formatWeekday;
  final String Function(DateTime) formatTime;
  final VoidCallback? onTap;
  final bool showArchivedActions;
  final bool actionBusy;
  final VoidCallback? onRecover;
  final VoidCallback? onPermanentDelete;

  const _EntryCard({
    required this.entry,
    required this.formatDate,
    required this.formatWeekday,
    required this.formatTime,
    required this.onTap,
    this.showArchivedActions = false,
    this.actionBusy = false,
    this.onRecover,
    this.onPermanentDelete,
  });

  @override
  Widget build(BuildContext context) {
    final primaryText = context.mdPrimaryText;
    final asset = _kTagAssets[entry.tag] ?? 'assets/okay.png';
    final preview = entry.content.length > 120
        ? '${entry.content.substring(0, 120)}...'
        : entry.content;

    return TapScale(
      onTap: onTap,
      child: GlassContainer(
        blurSigma: context.mdGlassBlurMedium,
        borderRadius: BorderRadius.circular(20),
        backgroundColor: context.mdGlassSurface,
        borderColor: context.mdGlassBorder,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Date column
            Container(
              width: 78,
              padding: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                border: Border(
                  right: BorderSide(color: context.mdInputBorder, width: 1.5),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    formatDate(entry.createdAt),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: primaryText,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatWeekday(entry.createdAt),
                    style: const TextStyle(fontSize: 10, color: _kSubtle),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatTime(entry.createdAt),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFFAAAAAA),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Image.asset(
                    asset,
                    width: 36,
                    height: 36,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.sentiment_neutral, size: 36),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Content column
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          entry.title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    preview,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.mdSecondaryText,
                      height: 1.5,
                    ),
                  ),
                  if (showArchivedActions) ...[
                    const SizedBox(height: 10),
                    actionBusy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: onRecover,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _kPurple,
                                  side: const BorderSide(color: _kPurple),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(Icons.restore, size: 16),
                                label: const Text('Recover'),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: onPermanentDelete,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red,
                                  side: const BorderSide(color: Colors.red),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(Icons.delete, size: 16),
                                label: const Text('Delete'),
                              ),
                            ],
                          ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Journal Editor Screen ────────────────────────────────────────────────────
class _JournalEditorScreen extends StatefulWidget {
  final String? token;
  final JournalPage page;
  final VoidCallback onSaved;
  final Future<void> Function() onArchive;

  /// Asks about unsaved text. False when people want to keep writing.
  final Future<bool> Function() onLeave;

  const _JournalEditorScreen({
    required this.token,
    required this.page,
    required this.onSaved,
    required this.onArchive,
    required this.onLeave,
  });

  @override
  State<_JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends State<_JournalEditorScreen> {
  bool _saving = false;

  Future<void> _leave() async {
    if (!await widget.onLeave() || !mounted) return;
    Drafts.journal = null;
    Navigator.of(context).pop();
  }

  Future<void> _archive() async {
    await widget.onArchive();
    // Archiving closes the page; canceling keeps it.
    if (mounted && Drafts.journal == null) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final problem = await _savePage(widget.page, widget.token);
    if (problem == null) widget.onSaved();
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  Widget build(BuildContext context) {
    final primaryText = context.mdPrimaryText;
    final secondaryText = context.mdSecondaryText;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: context.mdScaffold,
        body: SafeArea(
          child: Column(
            children: [
              // ── Top bar ──────────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _leave,
                      tooltip: 'Back',
                      icon: Icon(Icons.arrow_back_rounded, color: primaryText),
                    ),
                    const Spacer(),
                    if (widget.page.entryId != null)
                      IconButton(
                        onPressed: _saving ? null : _archive,
                        tooltip: 'Archive entry',
                        icon: Icon(Icons.archive_outlined, color: primaryText),
                      ),
                    const SizedBox(width: 8),
                    _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : GestureDetector(
                            onTap: _save,
                            child: GlassContainer(
                              blurSigma: context.mdGlassBlurMedium,
                              borderRadius: BorderRadius.circular(20),
                              backgroundColor: context.mdGlassSurface,
                              borderColor: context.mdGlassBorder,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 8,
                              ),
                              child: const Text(
                                'Done',
                                style: TextStyle(
                                  color: _kPurple,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                  ],
                ),
              ),
              // ── Title + Body ─────────────────────────────────────────────────
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Column(
                    children: [
                      TextField(
                        controller: widget.page.title,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: primaryText,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Title...',
                          hintStyle: TextStyle(
                            color: secondaryText,
                            fontWeight: FontWeight.bold,
                            fontSize: 24,
                          ),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                        textCapitalization: TextCapitalization.sentences,
                      ),
                      Expanded(
                        child: TextField(
                          controller: widget.page.content,
                          maxLines: null,
                          expands: true,
                          style: TextStyle(
                            fontSize: 14,
                            color: primaryText,
                            height: 1.6,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Start typing...',
                            hintStyle: TextStyle(
                              color: secondaryText,
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                          ),
                          textCapitalization: TextCapitalization.sentences,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // ── Tag picker ───────────────────────────────────────────────────
              _TagPicker(
                selected: widget.page.tag,
                onSelect: (tag) => setState(() => widget.page.tag = tag),
              ),
              SizedBox(height: MediaQuery.of(context).padding.bottom + 4),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Tag picker ───────────────────────────────────────────────────────────────
class _TagPicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelect;

  const _TagPicker({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final primaryText = context.mdPrimaryText;
    return GlassContainer(
      blurSigma: context.mdGlassBlurMedium,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      borderRadius: BorderRadius.circular(20),
      backgroundColor: context.mdGlassSurface,
      borderColor: context.mdGlassBorder,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        children: [
          Text(
            'Choose a tag!',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: primaryText,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              ..._kTags.map((tag) {
                final isSelected = tag == selected;
                return GestureDetector(
                  onTap: () => onSelect(tag),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? _kPurple : Colors.transparent,
                        width: 2.5,
                      ),
                      color: isSelected
                          ? const Color(0xFFF3E8FF)
                          : Colors.transparent,
                    ),
                    child: Image.asset(
                      _kTagAssets[tag]!,
                      width: 40,
                      height: 40,
                      errorBuilder: (context, error, stackTrace) =>
                          const Icon(Icons.sentiment_neutral, size: 40),
                    ),
                  ),
                );
              }),
            ],
          ),
        ],
      ),
    );
  }
}
