import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import 'laptop_menu.dart';
import 'laptop_nav.dart';
import 'laptop_theme.dart';

/// Holds every page of the app: a centered column up to the laptop width, and
/// the menu with the page beside it from there.
class AppFrame extends StatelessWidget {
  const AppFrame({super.key, required this.child});

  final Widget? child;

  double _resolveMaxWidth(double width) {
    if (width >= 1400) return 900;
    if (width >= 1000) return 820;
    if (width >= 700) return 720;
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final content = child;
    if (content == null) {
      return const SizedBox.shrink();
    }

    return ListenableBuilder(
      listenable: LaptopNav.instance,
      builder: (context, _) => _buildFrame(context, content),
    );
  }

  // One tree for both layouts, so a resize keeps the state of every page.
  Widget _buildFrame(BuildContext context, Widget content) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final laptop = laptopLayoutEnabled && width >= kLaptopWidth;
    final menuWidth = laptop && LaptopNav.instance.showsMenu
        ? (width >= kRoomyWidth ? 232.0 : 200.0)
        : 0.0;
    final maxWidth = laptop ? double.infinity : _resolveMaxWidth(width);
    final sideInset = laptop
        ? 0.0
        : width >= 1000
        ? 24.0
        : width >= 700
        ? 16.0
        : 0.0;

    return LaptopScope(
      active: laptop,
      roomy: width >= kRoomyWidth,
      child: Theme(
        data: laptop ? laptopTheme(context) : Theme.of(context),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: laptop ? context.mdScaffold : null,
            gradient: laptop
                ? null
                : LinearGradient(
                    colors: [
                      context.mdScaffold,
                      context.mdSecondarySurface.withValues(alpha: 0.28),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: menuWidth,
                child: menuWidth > 0 ? const LaptopMenu() : null,
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: sideInset),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: MediaQuery(
                        data: media.copyWith(
                          size: Size(width - menuWidth, media.size.height),
                        ),
                        // Pages hide what is drawn before them from screen
                        // readers; this keeps that from reaching the menu.
                        child: Semantics(
                          container: true,
                          explicitChildNodes: true,
                          // Page transitions draw a shadow left of the page.
                          child: ClipRect(child: content),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centers a page that has no laptop design of its own. On phones it changes
/// nothing.
class LaptopColumn extends StatelessWidget {
  const LaptopColumn({super.key, required this.child});

  static const double maxWidth = 900;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (child is LaptopWidePage) return child;
    final laptop = LaptopScope.of(context);
    final media = MediaQuery.of(context);
    return ColoredBox(
      color: laptop ? context.mdScaffold : Colors.transparent,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: laptop ? maxWidth : double.infinity,
          ),
          child: MediaQuery(
            data: laptop
                ? media.copyWith(
                    size: Size(
                      math.min(media.size.width, maxWidth),
                      media.size.height,
                    ),
                  )
                : media,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Hides a control on laptops, where the menu replaces it, and keeps its
/// space so what sits beside it stays put.
class PhoneOnly extends StatelessWidget {
  const PhoneOnly({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: !LaptopScope.of(context),
    maintainState: true,
    maintainAnimation: true,
    maintainSize: true,
    child: child,
  );
}
