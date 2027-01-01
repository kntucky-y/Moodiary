import 'dart:ui';

import 'package:flutter/material.dart';

import '../laptop/laptop_nav.dart';
import '../theme/moodiary_colors.dart';

class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final Color? backgroundColor;
  final Color? borderColor;
  final Gradient? gradient;
  final List<BoxShadow>? shadows;
  final bool showTintOverlay;

  const GlassContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.blurSigma = 12,
    this.backgroundColor,
    this.borderColor,
    this.gradient,
    this.shadows,
    this.showTintOverlay = true,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedRadius =
        borderRadius ?? BorderRadius.circular(context.mdRadiusLg);
    // Laptops use flat cards. The widgets stay the same, so a resize keeps
    // the state of what is inside.
    final flat = LaptopScope.of(context);
    final glassColor = backgroundColor ?? context.mdGlassSurface;
    final baseColor = flat
        ? glassColor == context.mdGlassSurface ||
                  glassColor == context.mdGlassSurfaceStrong
              ? context.mdSurface
              : Color.alphaBlend(glassColor, context.mdSurface)
        : glassColor;
    final glassBorder = borderColor ?? context.mdGlassBorder;
    final baseBorder = flat && glassBorder == context.mdGlassBorder
        ? context.mdLine
        : glassBorder;
    final overlayTop = context.mdGlassHighlight.withValues(
      alpha: context.isDarkMode ? 0.10 : 0.14,
    );
    final overlayBottom = Colors.white.withValues(
      alpha: context.isDarkMode ? 0.015 : 0.05,
    );

    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: resolvedRadius,
        child: BackdropFilter(
          enabled: !flat,
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: baseColor,
              gradient: gradient,
              borderRadius: resolvedRadius,
              border: Border.all(color: baseBorder),
              boxShadow: flat ? null : shadows ?? context.mdGlassShadows,
            ),
            child: Stack(
              children: [
                if (showTintOverlay && !flat)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: resolvedRadius,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              overlayTop,
                              Colors.transparent,
                              overlayBottom,
                            ],
                            stops: const [0.0, 0.6, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: padding ?? const EdgeInsets.all(16),
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final double blurSigma;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool showTintOverlay;

  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.borderRadius,
    this.blurSigma = 12,
    this.backgroundColor,
    this.borderColor,
    this.showTintOverlay = true,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedRadius =
        borderRadius ?? BorderRadius.circular(context.mdRadiusLg);

    return GlassContainer(
      blurSigma: blurSigma,
      borderRadius: resolvedRadius,
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      showTintOverlay: showTintOverlay,
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: resolvedRadius,
          child: Padding(
            padding: padding ?? const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
  }
}
