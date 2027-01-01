import 'package:flutter/material.dart';

import 'motion.dart';

/// A tick that draws itself when it appears.
class DrawnTick extends StatelessWidget {
  const DrawnTick({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 450),
    curve: kRevealCurve,
    builder: (context, drawn, _) => CustomPaint(
      size: Size.square(size),
      painter: _TickPainter(drawn: drawn, color: color),
    ),
  );
}

class _TickPainter extends CustomPainter {
  const _TickPainter({required this.drawn, required this.color});

  /// How much of the line is there, from 0 to 1.
  final double drawn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn == 0) return;
    final line = Path()
      ..moveTo(size.width * 0.2, size.height * 0.53)
      ..lineTo(size.width * 0.42, size.height * 0.74)
      ..lineTo(size.width * 0.8, size.height * 0.29);
    final length = line.computeMetrics().single;
    canvas.drawPath(
      length.extractPath(0, length.length * drawn),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = size.width * 0.1
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.drawn != drawn || old.color != color;
}
