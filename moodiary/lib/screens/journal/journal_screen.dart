import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../laptop/drafts.dart';
import '../../laptop/laptop_detail.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/in_app_notifications.dart';
import '../../utils/route_observer.dart';
import '../../widgets/folding.dart';
import '../../widgets/glass.dart';
import '../../widgets/loading_shapes.dart';
import '../../widgets/motion.dart';
import '../../widgets/page_note.dart';
import '../../widgets/phone_header.dart';
import '../app_shell.dart';

part 'journal_laptop.dart';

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
      return 'Could not save the page. Please try again.';
    }
    page.entryId = (jsonDecode(resp.body) as Map)['_id'] as String?;
    page.markSaved(written);
    return null;
  } catch (_) {
    return 'Could not save the page. Check your connection and try again.';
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
  bool _failed = false;
  String? _token;
  bool _wasVisible = true;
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
    if (Drafts.journal == null) {
      if (!_showArchived || LaptopScope.of(context)) return false;
      _toggleArchived();
      return true;
    }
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
        if (currentList.isEmpty) {
          setState(() {
            _loading = true;
            _failed = false;
          });
        }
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
            _failed = false;
          });
        }
      } else {
        _loadFailed();
      }
    } catch (_) {
      _loadFailed();
    }
  }

  void _loadFailed() {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = true;
    });
  }

  Future<void> _toggleArchived() async {
    final nextShowArchived = !_showArchived;
    setState(() {
      _showArchived = nextShowArchived;
    });
    await _fetchEntries(archived: nextShowArchived);
  }

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String confirmText,
    bool danger = false,
  }) async {
    final result = await showGlassDialog<bool>(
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
            child: Text(
              confirmText,
              style: TextStyle(color: danger ? context.mdDanger : null),
            ),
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
    setState(() => _workingIds.add(entry.id));
    try {
      final resp = await http.delete(
        Uri.parse('$_kBaseUrl/api/journal/${entry.id}'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final index = _activeEntries.indexWhere((e) => e.id == entry.id);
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
        showDone(
          'Entry archived.',
          undo: () => _recoverEntry(entry, at: index),
        );
      } else {
        showProblem(
          'Could not archive the entry.',
          retry: () => _archiveEntry(entry),
        );
      }
    } catch (e) {
      if (mounted) {
        showProblem(
          'Could not archive the entry.',
          retry: () => _archiveEntry(entry),
        );
      }
    } finally {
      if (mounted) setState(() => _workingIds.remove(entry.id));
    }
  }

  /// Brings an entry back. [at] is where it was, when Undo asks for it.
  Future<void> _recoverEntry(_JournalEntry entry, {int? at}) async {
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
            _activeEntries.insert(
              (at ?? 0).clamp(0, _activeEntries.length),
              recoveredEntry,
            );
            _activeLoaded = true;
          }
        });
        showDone('Entry restored.');
      } else {
        showProblem(
          'Could not restore the entry.',
          retry: () => _recoverEntry(entry, at: at),
        );
      }
    } catch (e) {
      if (mounted) {
        showProblem(
          'Could not restore the entry.',
          retry: () => _recoverEntry(entry, at: at),
        );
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
      danger: true,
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
        showDone('Entry deleted.');
      } else {
        showProblem('Could not delete the entry. Please try again.');
      }
    } catch (e) {
      if (mounted) {
        showProblem(
          'Could not delete the entry. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _workingIds.remove(entry.id));
    }
  }

  Future<void> _openEditor({_JournalEntry? existing}) async {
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
    problem == null ? showDone('Page saved.') : showProblem(problem);
    if (problem == null) await _refreshEntries();
    return problem == null;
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

  @override
  Widget build(BuildContext context) {
    if (LaptopScope.of(context)) return _JournalLaptop(page: this);
    return _JournalPhone(page: this);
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
    showProblem(problem);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: _leave,
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    if (widget.page.entryId != null)
                      IconButton(
                        onPressed: _saving ? null : _archive,
                        tooltip: 'Archive entry',
                        icon: const Icon(Icons.archive_outlined),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: GlassContainer(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  padding: EdgeInsets.zero,
                  child: _LinedPage(
                    open: widget.page,
                    saving: _saving,
                    onTag: (tag) => setState(() => widget.page.tag = tag),
                    onSave: _save,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
