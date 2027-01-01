import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import 'motion.dart';

/// Today's mood from 0 (terrible) to 4 (excellent), or null when none is
/// saved. It colors the light behind every page.
final ValueNotifier<int?> todayMood = ValueNotifier(null);

/// Where the page sits in the window, so its [Backdrop] joins the one around it.
class BackdropWindow extends InheritedWidget {
  const BackdropWindow({
    super.key,
    required this.size,
    required this.left,
    required super.child,
  });

  final Size size;
  final double left;

  @override
  bool updateShouldNotify(BackdropWindow old) =>
      old.size != size || old.left != left;
}

/// The soft colors behind a page, which give the glass something to show.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final window = context.dependOnInheritedWidgetOfExactType<BackdropWindow>();
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: ClipRect(
            child: RepaintBoundary(
              child: ValueListenableBuilder(
                valueListenable: todayMood,
                builder: (context, mood, _) => TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: context.mdMoodLight(mood)),
                  duration: reduceMotion(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 800),
                  builder: (context, light, _) => CustomPaint(
                    painter: _SoftColors(
                      base: context.mdScaffold,
                      lights: [light!, ...context.mdBackdropLights],
                      window: window?.size,
                      left: window?.left ?? 0,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        ?child,
      ],
    );
  }
}

class _SoftColors extends CustomPainter {
  const _SoftColors({
    required this.base,
    required this.lights,
    required this.window,
    required this.left,
  });

  /// The middle of each light, as a part of the window.
  static const _places = [Offset(0.9, 0.04), Offset(0, 0.42), Offset(1, 0.88)];

  final Color base;
  final List<Color> lights;
  final Size? window;
  final double left;

  @override
  void paint(Canvas canvas, Size size) {
    final area = window ?? size;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = base)
      ..translate(-left, 0);
    final radius = area.longestSide * 0.56;
    for (final (index, light) in lights.indexed) {
      final circle = Rect.fromCircle(
        center: _places[index].scale(area.width, area.height),
        radius: radius,
      );
      canvas.drawRect(
        circle,
        Paint()
          ..shader = RadialGradient(
            colors: [
              light,
              light.withValues(alpha: light.a * 0.5),
              light.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(circle),
      );
    }
  }

  @override
  bool shouldRepaint(_SoftColors old) =>
      old.base != base ||
      old.lights.first != lights.first ||
      old.window != window ||
      old.left != left;
}
