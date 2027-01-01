import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../laptop/laptop_frame.dart';
import '../laptop/laptop_widgets.dart';
import '../widgets/backdrop.dart';

class DataSaverMode {
  static const _prefsKey = 'settings_data_saver';
  static bool _enabled = false;

  static bool get enabled => _enabled;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_prefsKey) ?? false;
  }

  static Future<void> setEnabled(bool value) async {
    _enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }

  static Duration gateDuration({
    required Duration normal,
    Duration reduced = const Duration(milliseconds: 1),
  }) {
    return _enabled ? reduced : normal;
  }
}

/// Smooth fade + slight upward-slide page transition for all screen pushes.
class FadeSlideRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  FadeSlideRoute({required this.page, super.settings})
    : super(
        pageBuilder: (context, animation, secondaryAnimation) =>
            Backdrop(child: LaptopColumn(child: page)),
        transitionDuration: DataSaverMode.enabled
            ? Duration.zero
            : const Duration(milliseconds: 350),
        reverseTransitionDuration: DataSaverMode.enabled
            ? Duration.zero
            : const Duration(milliseconds: 250),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (MediaQuery.disableAnimationsOf(context)) return child;
          final fade = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          );
          final slide =
              Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              );
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(position: slide, child: child),
          );
        },
      );
}

/// Scales the child down slightly on press and back up on release.
/// Drop-in replacement for [GestureDetector] wherever tactile press feedback
/// is desired.
class TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  const TapScale({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.94,
  });

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: DataSaverMode.gateDuration(
        normal: const Duration(milliseconds: 80),
      ),
      reverseDuration: DataSaverMode.gateDuration(
        normal: const Duration(milliseconds: 200),
      ),
    );
    _scaleAnim = Tween<double>(
      begin: 1.0,
      end: widget.scale,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      enabled: widget.onTap != null,
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap?.call(),
        ),
        // Browsers send Enter as this one.
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) => widget.onTap?.call(),
        ),
      },
      child: GestureDetector(
        onTapDown: (_) => _ctrl.forward(),
        onTapUp: (_) => _ctrl.reverse(),
        // Also what lets screen readers press the card.
        onTap: widget.onTap,
        onTapCancel: () => _ctrl.reverse(),
        child: ScaleTransition(
          scale: _scaleAnim,
          child: FocusRing(radius: 16, child: widget.child),
        ),
      ),
    );
  }
}
