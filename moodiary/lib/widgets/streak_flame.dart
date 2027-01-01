import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import 'motion.dart';

const _flameColor = Color(0xFFFB7A2C);
const _emberColor = Color(0xFFF9B81F);

String streakLabel(int days) => '$days-day streak';

/// A flame drawn like the mood faces: gray until today is logged, then lit.
class StreakFlame extends StatelessWidget {
  const StreakFlame({super.key, required this.lit, this.size = 28});

  final bool lit;
  final double size;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: lit ? 1 : 0),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 400),
      curve: kRevealCurve,
      builder: (context, light, _) => CustomPaint(
        size: Size.square(size),
        painter: _FlamePainter(light: light, gray: context.mdMutedText),
      ),
    );
  }
}

/// Lights the flame over the page, says the streak, and closes by itself.
Future<void> showStreakCelebration(BuildContext context, int days) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black38,
    transitionDuration: reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 220),
    transitionBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, _) => _StreakCelebration(days: days),
  );
}

class _StreakCelebration extends StatefulWidget {
  const _StreakCelebration({required this.days});

  final int days;

  @override
  State<_StreakCelebration> createState() => _StreakCelebrationState();
}

class _StreakCelebrationState extends State<_StreakCelebration>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final _light = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.25, 0.6, curve: Curves.easeOut),
  );
  late final _pop = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.86, end: 0.8), weight: 25),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.8,
        end: 1.12,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.12,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 45,
    ),
  ]).animate(_controller);
  late final _sparks = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.35, 0.85, curve: kRevealCurve),
  );
  late final _words = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.5, 0.9, curve: kRevealCurve),
  );
  Timer? _close;

  @override
  void initState() {
    super.initState();
    _close = Timer(const Duration(milliseconds: 2800), () {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _close?.cancel();
    _light.dispose();
    _sparks.dispose();
    _words.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: Material(
          color: context.mdSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: context.mdLine),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(48, 32, 48, 32),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => CustomPaint(
                      size: const Size.square(160),
                      painter: _FlamePainter(
                        light: _light.value,
                        gray: context.mdMutedText,
                        scale: 0.72 * _pop.value,
                        sparks: _sparks.value,
                        face: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FadeTransition(
                    opacity: _words,
                    child: Column(
                      children: [
                        Text(
                          streakLabel(widget.days),
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                            color: context.mdPrimaryText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.days == 1
                              ? 'A good place to start.'
                              : 'You showed up again today.',
                          style: TextStyle(
                            fontSize: 14,
                            color: context.mdMutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FlamePainter extends CustomPainter {
  const _FlamePainter({
    required this.light,
    required this.gray,
    this.scale = 1,
    this.sparks = 0,
    this.face = false,
  });

  /// 0 is gray, 1 is lit.
  final double light;
  final Color gray;
  final double scale;

  /// How far the sparks around the flame have flown, from 0 to 1.
  final double sparks;
  final bool face;

  // Drawn on a 100 by 100 sheet.
  static final _outline = Path()
    ..moveTo(50, 95)
    ..cubicTo(25, 95, 13, 77, 18, 58)
    ..cubicTo(21, 45, 33, 39, 36, 25)
    ..cubicTo(37, 18, 36, 12, 34, 5)
    ..cubicTo(52, 11, 62, 26, 63, 43)
    ..cubicTo(67, 39, 69, 34, 69, 28)
    ..cubicTo(81, 39, 87, 53, 84, 68)
    ..cubicTo(80, 86, 67, 95, 48, 95);
  static final _ember = Path()
    ..moveTo(50, 90)
    ..cubicTo(37, 90, 31, 80, 35, 70)
    ..cubicTo(38, 62, 46, 58, 48, 47)
    ..cubicTo(59, 54, 66, 64, 65, 74)
    ..cubicTo(64, 85, 58, 90, 48, 90);

  // The same line drawn a few times over, as in the mood faces.
  static const _passes = [
    (0.0, 1.0, 0.0),
    (0.05, 0.96, 1.2),
    (-0.045, 1.03, -0.8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final outer = Color.lerp(gray, _flameColor, light)!;
    final inner = Color.lerp(gray, _emberColor, light)!;

    canvas
      ..save()
      ..scale(size.width / 100);
    if (sparks > 0 && sparks < 1) {
      pen
        ..color = _emberColor.withValues(alpha: 1 - sparks)
        ..strokeWidth = 2;
      for (var i = 0; i < 9; i++) {
        final angle = -math.pi * (0.02 + 0.12 * i);
        final way = Offset(math.cos(angle), math.sin(angle));
        final from = const Offset(50, 54) + way * (32 + 14 * sparks);
        canvas.drawLine(from, from + way * (5 + (i.isEven ? 4 : 0)), pen);
      }
    }

    canvas
      ..translate(50, 95)
      ..scale(scale)
      ..translate(-50, -95);
    if (scale != 1) canvas.translate(0, -12);

    void sketch(Path path, Color color, double width, Offset middle) {
      pen
        ..color = color
        ..strokeWidth = width;
      for (final (turn, grow, shift) in _passes) {
        canvas
          ..save()
          ..translate(middle.dx + shift, middle.dy)
          ..rotate(turn)
          ..scale(grow)
          ..translate(-middle.dx, -middle.dy)
          ..drawPath(path, pen)
          ..restore();
      }
    }

    // Small flames need a heavier pen to read as well as the faces.
    final width = size.width < 60 ? 4.0 : 1.8;
    sketch(_outline, outer, width, const Offset(50, 55));
    if (!face) {
      sketch(_ember, inner, width * 0.8, const Offset(50, 72));
    } else {
      pen
        ..color = outer
        ..strokeWidth = 2.6;
      // Eyes go from closed to smiling as the flame lights.
      final lift = 7 * (2 * light - 1);
      for (final x in [38.0, 62.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(x - 5, 66)
            ..quadraticBezierTo(x, 66 - 1.6 * lift, x + 5, 66),
          pen,
        );
      }
      canvas.drawPath(
        Path()
          ..moveTo(42, 76)
          ..quadraticBezierTo(50, 77 + 9 * light, 58, 76),
        pen,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlamePainter old) =>
      light != old.light ||
      gray != old.gray ||
      scale != old.scale ||
      sparks != old.sparks;
}
