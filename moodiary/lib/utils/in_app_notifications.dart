import 'dart:async';

import 'package:flutter/material.dart';

import '../laptop/laptop_nav.dart';
import '../laptop/laptop_widgets.dart';
import '../services/auth_service.dart';
import '../theme/moodiary_colors.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/tick.dart';

/// Says that something worked. With [undo], it can be taken back.
void showDone(String text, {VoidCallback? undo}) => InAppNotifications.instance
    ._showNote(_Note(text, action: 'Undo', onAction: undo));

/// Says what went wrong, and stays until it is closed.
void showProblem(String text, {VoidCallback? retry}) =>
    InAppNotifications.instance._showNote(
      _Note(text, problem: true, action: 'Try again', onAction: retry),
    );

/// The server's own words when they were written for people, or else
/// [fallback].
String plainReason(Object error, String fallback) =>
    error is AuthException ? error.message : fallback;

/// Every message the app shows by itself: news from people, and what came of
/// the person's own actions.
class InAppNotifications extends ChangeNotifier {
  InAppNotifications._();

  static final InAppNotifications instance = InAppNotifications._();

  /// News whose pop-up has not left yet. The bell counts it after that.
  final ValueNotifier<int> waiting = ValueNotifier<int>(0);

  GlobalKey<NavigatorState>? _navigatorKey;
  OverlayEntry? _entry;
  OverlayState? _overlay;
  final List<_News> _news = [];
  _Note? _note;

  void configure(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
  }

  /// Shows news from a person. News with the same [group] joins into one
  /// pop-up with a count.
  void showFromPerson({
    required String name,
    required String message,
    required VoidCallback onOpen,
    Object? group,
  }) {
    final same = group == null
        ? -1
        : _news.indexWhere((news) => news.group == group);
    if (same >= 0) {
      _news[same] = _News(
        name: name,
        message: message,
        onOpen: onOpen,
        group: group,
        count: _news[same].count + 1,
        key: _news[same].key,
      );
    } else {
      _news.add(
        _News(
          name: name,
          message: message,
          onOpen: onOpen,
          group: group,
          key: UniqueKey(),
        ),
      );
    }
    _changed();
  }

  void _showNote(_Note note) {
    _note = note;
    _changed();
  }

  void _closeNews(Key key) {
    _news.removeWhere((news) => news.key == key);
    _changed();
  }

  void _closeNote(_Note note) {
    if (_note != note) return;
    _note = null;
    _changed();
  }

  /// Takes the problem [text] away once it is solved.
  void closeProblem(String text) {
    final note = _note;
    if (note != null && note.problem && note.text == text) _closeNote(note);
  }

  /// Takes everything away, such as when the person logs out.
  void clear() {
    _news.clear();
    _note = null;
    _changed();
  }

  void _changed() {
    waiting.value = _news.fold(0, (sum, news) => sum + news.count);
    if (_news.isEmpty && _note == null) {
      _entry?.remove();
      _entry = null;
      return;
    }
    final overlay = _navigatorKey?.currentState?.overlay;
    if (overlay == null) {
      _news.clear();
      _note = null;
      waiting.value = 0;
      return;
    }
    // An entry counts as mounted only a frame later, so two messages at once
    // would each add one.
    if (_entry == null || _overlay != overlay) {
      _overlay = overlay;
      _entry = OverlayEntry(builder: (_) => const _Messages());
      overlay.insert(_entry!);
    }
    notifyListeners();
  }
}

class _News {
  const _News({
    required this.name,
    required this.message,
    required this.onOpen,
    required this.group,
    required this.key,
    this.count = 1,
  });

  final String name;
  final String message;
  final VoidCallback onOpen;
  final Object? group;
  final Key key;
  final int count;
}

class _Note {
  _Note(
    this.text, {
    required this.action,
    required this.onAction,
    this.problem = false,
  });

  final String text;
  final String action;
  final VoidCallback? onAction;
  final bool problem;
}

/// Places the messages over the page. Empty space lets touches through.
class _Messages extends StatelessWidget {
  const _Messages();

  @override
  Widget build(BuildContext context) {
    final messages = InAppNotifications.instance;
    final media = MediaQuery.of(context);
    final laptop = LaptopScope.of(context);
    return ListenableBuilder(
      listenable: messages,
      builder: (context, _) {
        final news = messages._news.firstOrNull;
        final note = messages._note;
        final newsCard = news == null
            ? null
            : _NewsCard(key: news.key, news: news);
        return Padding(
          // Clear of the phone's bar, and of the field under a chat or a post.
          padding: EdgeInsets.fromLTRB(
            laptop ? 24 : 16,
            media.padding.top + 12,
            laptop ? 24 : 16,
            media.viewInsets.bottom +
                (laptop ? 104 : media.padding.bottom + 84),
          ),
          child: Column(
            spacing: 12,
            children: [
              if (!laptop) ?newsCard,
              const Spacer(),
              if (laptop && newsCard != null)
                Align(alignment: Alignment.centerRight, child: newsCard),
              if (note != null) _NotePill(key: ObjectKey(note), note: note),
            ],
          ),
        );
      },
    );
  }
}

/// Brings a message in, and takes it away after [stay] or on [onLeave].
class _Passing extends StatefulWidget {
  const _Passing({
    required this.stay,
    required this.from,
    required this.onLeave,
    required this.child,
    this.restart,
  });

  /// Null stays until it is closed.
  final Duration? stay;

  /// Where it comes from, as a part of its own size.
  final Offset from;
  final VoidCallback onLeave;

  /// A new value starts the time again.
  final Object? restart;
  final Widget Function(VoidCallback leave) child;

  @override
  State<_Passing> createState() => _PassingState();
}

class _PassingState extends State<_Passing>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final _shown = CurvedAnimation(
    parent: _controller,
    curve: kRevealCurve,
    reverseCurve: Curves.easeIn,
  );
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    reduceMotion(context) ? _controller.value = 1 : _controller.forward();
    _wait();
  }

  @override
  void didUpdateWidget(_Passing old) {
    super.didUpdateWidget(old);
    if (old.restart != widget.restart) {
      if (_controller.status == AnimationStatus.reverse) _controller.forward();
      _wait();
    }
  }

  void _wait() {
    _timer?.cancel();
    final stay = widget.stay;
    if (stay == null) return;
    _timer = Timer(stay, _leave);
  }

  Future<void> _leave() async {
    _timer?.cancel();
    if (!reduceMotion(context)) {
      await _controller.reverse().orCancel.catchError((_) {});
      // Another message from the same person brought it back.
      if (!mounted || _controller.status != AnimationStatus.dismissed) return;
    }
    widget.onLeave();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shown.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _timer?.cancel(),
    onExit: (_) => _wait(),
    child: Semantics(
      liveRegion: true,
      container: true,
      child: SlideTransition(
        position: Tween(begin: widget.from, end: Offset.zero).animate(_shown),
        child: FadeTransition(
          // Glass cannot blur the page while it fades, so the fade is short.
          opacity: _controller.drive(CurveTween(curve: const Interval(0, 0.3))),
          child: widget.child(_leave),
        ),
      ),
    ),
  );
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({super.key, required this.news});

  final _News news;

  void _close() => InAppNotifications.instance._closeNews(news.key);

  @override
  Widget build(BuildContext context) {
    final laptop = LaptopScope.of(context);
    Widget card = _Passing(
      // Reaching it with a screen reader takes longer than any timer would give.
      stay: MediaQuery.accessibleNavigationOf(context)
          ? null
          : const Duration(seconds: 5),
      restart: news.count,
      from: laptop ? const Offset(1.1, 0) : const Offset(0, -1.4),
      onLeave: _close,
      child: (leave) => _Rim(
        child: GlassContainer(
          floating: true,
          padding: EdgeInsets.zero,
          child: InkWell(
            onTap: () {
              _close();
              news.onOpen();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
              child: Row(
                children: [
                  BuddyAvatar(name: news.name, image: null),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            Flexible(
                              child: Text(
                                news.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: context.mdPrimaryText,
                                ),
                              ),
                            ),
                            if (news.count > 1)
                              Badge(
                                backgroundColor: context.mdAccentSoft,
                                textColor: context.mdOnAccentSoft,
                                label: Text(
                                  '${news.count}',
                                  semanticsLabel: '${news.count} messages',
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          news.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: context.mdMutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _CloseButton(onPressed: leave),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    card = Dismissible(
      key: const ValueKey('sideways'),
      resizeDuration: null,
      onDismissed: (_) => _close(),
      child: card,
    );
    if (!laptop) {
      card = Dismissible(
        key: const ValueKey('up'),
        direction: DismissDirection.up,
        resizeDuration: null,
        onDismissed: (_) => _close(),
        child: card,
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: laptop ? 360 : 520),
      child: card,
    );
  }
}

class _NotePill extends StatelessWidget {
  const _NotePill({super.key, required this.note});

  final _Note note;

  @override
  Widget build(BuildContext context) {
    final onAction = note.onAction;
    // Reaching the button with a screen reader takes longer than a timer gives.
    final stays =
        note.problem ||
        onAction != null && MediaQuery.accessibleNavigationOf(context);
    return _Passing(
      stay: stays ? null : Duration(seconds: onAction == null ? 4 : 8),
      from: const Offset(0, 0.6),
      onLeave: () => InAppNotifications.instance._closeNote(note),
      child: (leave) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: _Rim(
          child: GlassContainer(
            floating: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (note.problem)
                    Icon(Icons.error_outline, size: 24, color: context.mdDanger)
                  else
                    DrawnTick(size: 24, color: context.mdAccentText),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        note.text,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: context.mdPrimaryText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (onAction != null)
                    TextButton(
                      onPressed: () {
                        InAppNotifications.instance._closeNote(note);
                        onAction();
                      },
                      child: Text(note.action),
                    ),
                  if (stays)
                    _CloseButton(onPressed: leave)
                  else if (onAction == null)
                    const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A lavender rim, so the glass stands out from the cards under it.
class _Rim extends StatelessWidget {
  const _Rim({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    foregroundDecoration: BoxDecoration(
      border: Border.all(
        color: context.mdAccentSoft.withValues(
          alpha: context.isDarkMode ? 0.5 : 1,
        ),
        width: 1.5,
      ),
      borderRadius: BorderRadius.circular(context.mdRadiusLg),
    ),
    child: child,
  );
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: 'Close',
    icon: Icon(Icons.close, size: 20, color: context.mdMutedText),
  );
}
