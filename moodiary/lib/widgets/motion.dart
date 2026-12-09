import 'package:flutter/material.dart';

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
