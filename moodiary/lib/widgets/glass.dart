import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import 'motion.dart';

/// A sheet of glass with a bright edge.
///
/// Cards lie on the page and only tint its soft colors. [floating] glass, such
/// as menus and dialogs, also blurs what moves behind it. Glass inside glass
/// becomes a plain fill.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderRadius,
    this.tint,
    this.floating = false,
    // Pages without the new look still pass these.
    double? blurSigma,
    Color? backgroundColor,
    Color? borderColor,
    Gradient? gradient,
    List<BoxShadow>? shadows,
    bool? showTintOverlay,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;

  /// Replaces the clear fill.
  final Color? tint;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final corners = borderRadius ?? BorderRadius.circular(context.mdRadiusLg);
    final inside =
        !floating &&
        context.dependOnInheritedWidgetOfExactType<_OnGlass>() != null;
    final solid = floating && reduceMotion(context);
    final fill =
        tint ??
        (inside
            ? context.mdSoftFill
            : solid
            ? context.mdSurface
            : floating
            ? context.mdFloatingGlass
            : context.mdGlass);

    Widget glass = Material(
      color: fill,
      borderRadius: corners,
      clipBehavior: Clip.antiAlias,
      child: _OnGlass(
        child: Padding(padding: padding, child: child),
      ),
    );
    if (!inside) {
      glass = CustomPaint(
        foregroundPainter: _Edge(
          corners: corners,
          bright: context.mdGlassEdge,
          dim: context.mdGlassEdgeDim,
        ),
        child: glass,
      );
    }
    if (floating && !solid) {
      glass = ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: glass,
        ),
      );
    }
    return margin == null ? glass : Padding(padding: margin!, child: glass);
  }
}

/// A card that pages without the new look still use.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.borderRadius,
    // Pages without the new look still pass these.
    double? blurSigma,
    Color? backgroundColor,
    Color? borderColor,
    Gradient? gradient,
    List<BoxShadow>? shadows,
    bool? showTintOverlay,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) => GlassContainer(
    padding: EdgeInsets.zero,
    borderRadius: borderRadius,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: padding ?? const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
}

class _OnGlass extends InheritedWidget {
  const _OnGlass({required super.child});

  @override
  bool updateShouldNotify(_OnGlass old) => false;
}

/// Light catches the top left of the glass and fades toward the other end.
class _Edge extends CustomPainter {
  const _Edge({required this.corners, required this.bright, required this.dim});

  final BorderRadius corners;
  final Color bright;
  final Color dim;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRRect(
      corners.toRRect(area).deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bright, dim],
        ).createShader(area),
    );
  }

  @override
  bool shouldRepaint(_Edge old) =>
      old.corners != corners || old.bright != bright || old.dim != dim;
}

/// Shows a dialog over a softly blurred page.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final theme = InheritedTheme.capture(
    from: context,
    to: Navigator.of(context, rootNavigator: true).context,
  );
  final still = reduceMotion(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: context.mdOverlayBarrier,
    transitionDuration: still
        ? Duration.zero
        : const Duration(milliseconds: 220),
    pageBuilder: (context, _, _) =>
        SafeArea(child: theme.wrap(Builder(builder: builder))),
    // The blur stays outside the fade, which would hide the page from it.
    transitionBuilder: (context, animation, _, child) {
      final shown = CurvedAnimation(parent: animation, curve: kRevealCurve);
      final dialog = FadeTransition(
        opacity: shown,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(shown),
          child: child,
        ),
      );
      if (still) return dialog;
      return AnimatedBuilder(
        animation: shown,
        builder: (context, child) => BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 12 * shown.value,
            sigmaY: 12 * shown.value,
          ),
          child: child,
        ),
        child: dialog,
      );
    },
  );
}

/// Shows a sheet of glass from the bottom, with a handle to drag it away.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  elevation: 0,
  barrierColor: context.mdOverlayBarrier,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (context) => GlassContainer(
    floating: true,
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(context.mdRadiusXl),
    ),
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Fills the width, however narrow the content is.
        const SizedBox(width: double.infinity),
        Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: context.mdMutedText.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Flexible(child: Builder(builder: builder)),
      ],
    ),
  ),
);
