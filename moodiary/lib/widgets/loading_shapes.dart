import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import 'glass.dart';
import 'motion.dart';

/// Soft shapes where a list is about to be.
class LoadingShapes extends StatefulWidget {
  const LoadingShapes({super.key, this.rows = 4, this.padding});

  final int rows;

  /// Fills a page, with this space around the shapes.
  final EdgeInsets? padding;

  @override
  State<LoadingShapes> createState() => _LoadingShapesState();
}

class _LoadingShapesState extends State<LoadingShapes>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    value: 1,
    lowerBound: 0.45,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context)
        ? _controller.stop()
        : _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _bar(double width, double height) => FractionallySizedBox(
    widthFactor: width,
    alignment: Alignment.centerLeft,
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: context.mdSelected,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final shapes = Semantics(
      label: 'Loading',
      child: FadeTransition(
        opacity: _controller,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            for (var row = 0; row < widget.rows; row++)
              GlassContainer(
                child: Row(
                  spacing: 16,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: context.mdSelected,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          _bar(row.isEven ? 0.5 : 0.35, 12),
                          _bar(row.isEven ? 0.85 : 0.7, 8),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    final padding = widget.padding;
    if (padding == null) return shapes;
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      child: shapes,
    );
  }
}
