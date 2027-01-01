import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import '../utils/transitions.dart';

/// Ease-out used by every entrance in the app.
const Curve kRevealCurve = Cubic(0.22, 1, 0.36, 1);

/// True when motion should be skipped: the OS asks for reduced motion
/// (`prefers-reduced-motion` on the web) or data saver is on.
bool reduceMotion(BuildContext context) =>
    DataSaverMode.enabled ||
    MediaQuery.maybeDisableAnimationsOf(context) == true;

/// Fades a child in while it rises 16px, once per [id] per session.
///
/// Widgets that mount together are staggered 70ms apart, so a list that
/// loads reveals top to bottom, while one scrolled into view later shows
/// with no extra wait. Scrolling back never replays a reveal.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.id, required this.child});

  /// Identifies the content, e.g. `'journal-<entryId>'`.
  final Object id;
  final Widget child;

  static final Set<Object> _shown = {};
  static DateTime _batchStart = DateTime.fromMillisecondsSinceEpoch(0);
  static int _batchCount = 0;

  static Duration _nextDelay() {
    final now = DateTime.now();
    if (now.difference(_batchStart) > const Duration(milliseconds: 120)) {
      _batchStart = now;
      _batchCount = 0;
    }
    final delay = Duration(milliseconds: 70 * _batchCount.clamp(0, 7));
    _batchCount++;
    return delay;
  }

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _progress;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null || Reveal._shown.contains(widget.id)) return;
    Reveal._shown.add(widget.id);
    if (reduceMotion(context)) return;

    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _controller = controller;
    _progress = CurvedAnimation(parent: controller, curve: kRevealCurve);
    Future<void>.delayed(Reveal._nextDelay(), () {
      if (mounted) controller.forward();
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    if (progress == null) return widget.child;
    return FadeTransition(
      opacity: progress,
      child: AnimatedBuilder(
        animation: progress,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, 16 * (1 - progress.value)),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Counts a number up from zero the first time it is shown, then animates
/// between later values.
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    this.style,
    this.prefix = '',
    this.suffix = '',
  });

  final num value;
  final TextStyle? style;
  final String prefix;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) {
      return Text('$prefix${value.round()}$suffix', style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: kRevealCurve,
      builder: (context, current, _) =>
          Text('$prefix${current.round()}$suffix', style: style),
    );
  }
}

/// Bounces its child when [on] becomes true, such as a chosen face or a heart.
class Pop extends StatefulWidget {
  const Pop({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<Pop> createState() => _PopState();
}

class _PopState extends State<Pop> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 420),
  );
  late final _scale = TweenSequence<double>([
    for (final (from, to) in [(1.0, 1.28), (1.28, 0.94), (0.94, 1.0)])
      TweenSequenceItem(
        tween: Tween(
          begin: from,
          end: to,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
  ]).animate(_controller);

  @override
  void didUpdateWidget(Pop old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !reduceMotion(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

/// A number whose old value rolls away when it changes.
class RollingCount extends StatelessWidget {
  const RollingCount(this.value, {super.key, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      switchInCurve: kRevealCurve,
      switchOutCurve: kRevealCurve.flipped,
      transitionBuilder: (child, animation) => SlideTransition(
        // The new number rises from below, and the old one leaves upward.
        position: Tween(
          begin: Offset(0, child.key == ValueKey(value) ? 0.8 : -0.8),
          end: Offset.zero,
        ).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Text('$value', key: ValueKey(value), style: style),
    ),
  );
}

/// Slides a new chat message in from the side of whoever wrote it.
class SlideIn extends StatelessWidget {
  const SlideIn({
    super.key,
    required this.active,
    required this.mine,
    required this.child,
  });

  /// False for messages that were there when the chat opened.
  final bool active;
  final bool mine;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: active && !reduceMotion(context) ? 0 : 1, end: 1),
    duration: const Duration(milliseconds: 400),
    curve: kRevealCurve,
    builder: (context, shown, child) => Opacity(
      opacity: shown,
      child: Transform.translate(
        offset: Offset((mine ? 40 : -40) * (1 - shown), 0),
        child: child,
      ),
    ),
    child: child,
  );
}

/// Three dots that breathe while someone writes.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key, required this.label});

  /// What screen readers say, such as "Priya is writing".
  final String label;

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _controller.stop() : _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: context.mdSoftSurface,
        borderRadius: BorderRadius.circular(context.mdRadiusMd),
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            for (var dot = 0; dot < 3; dot++)
              Transform.scale(
                scale: 0.85 + 0.25 * _breath(dot),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: context.mdMutedText.withValues(
                      alpha: 0.5 + 0.5 * _breath(dot),
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  double _breath(int dot) =>
      0.5 + 0.5 * math.sin((_controller.value - dot * 0.16) * 2 * math.pi);
}
