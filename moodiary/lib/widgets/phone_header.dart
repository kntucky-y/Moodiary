import 'dart:ui';

import 'package:flutter/material.dart';

import '../laptop/laptop_nav.dart';
import '../screens/app_shell.dart';
import '../theme/moodiary_colors.dart';
import 'motion.dart';

/// The space around a phone page that scrolls behind its header and the bar.
EdgeInsets phonePagePadding(BuildContext context) {
  final covered = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(16, covered.top + 8, 16, covered.bottom + 24);
}

/// The top of every page on phones: its title and its actions. Used as the
/// app bar of a page with `extendBodyBehindAppBar`, it turns to glass once the
/// page scrolls behind it.
class PhoneHeader extends StatefulWidget implements PreferredSizeWidget {
  const PhoneHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.back = false,
    this.onBack,
    this.bottom,
  });

  final String title;
  final String? subtitle;

  /// A picture before the title.
  final Widget? leading;
  final List<Widget> actions;

  /// Shows Back in a section that belongs to another. Pages opened on top of
  /// the sections always show it.
  final bool back;

  /// Replaces leaving the page.
  final VoidCallback? onBack;
  final Widget? bottom;

  /// Only the most it may take, with the largest text; the page starts below
  /// its real height.
  @override
  Size get preferredSize => const Size.fromHeight(400);

  @override
  State<PhoneHeader> createState() => _PhoneHeaderState();
}

class _PhoneHeaderState extends State<PhoneHeader> {
  ScrollNotificationObserverState? _scrolls;
  bool _scrolled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scrolls?.removeListener(_onScroll);
    _scrolls = ScrollNotificationObserver.maybeOf(context)
      ?..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrolls?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll(ScrollNotification notification) {
    final place = notification.metrics;
    if (notification.depth != 0 || place.axis != Axis.vertical) return;
    final scrolled = place.extentBefore > 0;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _scrolled ? 1 : 0),
          duration: reduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          builder: (context, shown, _) =>
              shown == 0 ? const SizedBox.shrink() : _HeaderGlass(shown: shown),
        ),
      ),
      _buildContent(context),
    ],
  );

  Widget _buildContent(BuildContext context) {
    final PhoneHeader(:title, :subtitle, :actions, :back, :bottom) = widget;
    final showsBack = back || (ModalRoute.canPopOf(context) ?? false);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: EdgeInsets.only(left: showsBack ? 8 : 20, right: 12),
              child: Row(
                children: [
                  if (showsBack)
                    IconButton(
                      onPressed:
                          widget.onBack ??
                          () => Navigator.of(context).maybePop(),
                      tooltip: 'Back',
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: context.mdPrimaryText,
                      ),
                    ),
                  if (widget.leading != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: widget.leading,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: widget.leading == null ? 24 : 18,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: context.mdPrimaryText,
                            ),
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: context.mdMutedText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
            if (bottom != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: bottom,
              ),
          ],
        ),
      ),
    );
  }
}

/// The header's glass, which has to fade by itself: inside an opacity layer
/// there would be nothing behind it to blur.
class _HeaderGlass extends StatelessWidget {
  const _HeaderGlass({required this.shown});

  final double shown;

  @override
  Widget build(BuildContext context) {
    final solid = reduceMotion(context);
    final color = solid ? context.mdSurface : context.mdFloatingGlass;
    final glass = DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: color.a * shown),
        border: Border(
          bottom: BorderSide(
            color: context.mdLine.withValues(alpha: context.mdLine.a * shown),
          ),
        ),
      ),
    );
    if (solid) return glass;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24 * shown, sigmaY: 24 * shown),
        child: glass,
      ),
    );
  }
}

/// Switches between the two halves of Community.
class CommunitySwitch extends StatelessWidget {
  const CommunitySwitch({super.key, required this.selected});

  final MoodiaryTab selected;

  @override
  Widget build(BuildContext context) => SegmentedButton<MoodiaryTab>(
    showSelectedIcon: false,
    expandedInsets: EdgeInsets.zero,
    segments: const [
      ButtonSegment(
        value: MoodiaryTab.buddies,
        icon: Icon(Icons.people_alt_outlined, size: 20),
        label: Text('Buddies'),
      ),
      ButtonSegment(
        value: MoodiaryTab.forums,
        icon: Icon(Icons.chat_bubble_outline, size: 20),
        label: Text('Forums'),
      ),
    ],
    selected: {selected},
    onSelectionChanged: (tabs) => LaptopNav.instance.open(tabs.first),
  );
}
