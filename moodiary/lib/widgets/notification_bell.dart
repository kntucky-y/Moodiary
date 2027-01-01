import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../laptop/laptop_nav.dart';
import '../screens/notifications/notifications_screen.dart';
import '../services/inbox.dart';
import '../theme/moodiary_colors.dart';
import '../utils/in_app_notifications.dart';
import '../utils/transitions.dart';
import 'motion.dart';

/// Opens Notifications and shows how many are unread.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell>
    with SingleTickerProviderStateMixin {
  final _waiting = InAppNotifications.instance.waiting;
  late final _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  int _before = 0;

  @override
  void initState() {
    super.initState();
    _before = _waiting.value;
    _waiting.addListener(_onWaiting);
  }

  /// Swings once when a pop-up has left.
  void _onWaiting() {
    if (_waiting.value < _before && !reduceMotion(context)) {
      _swing.forward(from: 0);
    }
    _before = _waiting.value;
  }

  @override
  void dispose() {
    _waiting.removeListener(_onWaiting);
    _swing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([Inbox.instance.unread, _waiting]),
    builder: (context, _) {
      // News still in a pop-up counts once that has left.
      final unread = math.max(0, Inbox.instance.unread.value - _waiting.value);
      final label = unread > 0 ? 'Notifications, $unread new' : 'Notifications';
      // The laptop menu sits outside the pages, where a tooltip cannot show.
      final inPage = Overlay.maybeOf(context) != null;
      return IconButton(
        onPressed: () {
          if (LaptopNav.instance.openPage is NotificationsScreen) return;
          LaptopNav.instance.navigator?.push(
            FadeSlideRoute<void>(page: const NotificationsScreen()),
          );
        },
        tooltip: inPage ? label : null,
        icon: CountBadge(
          count: unread,
          child: AnimatedBuilder(
            animation: _swing,
            builder: (context, icon) => Transform.rotate(
              angle:
                  0.35 *
                  (1 - _swing.value) *
                  math.sin(_swing.value * 5 * math.pi),
              alignment: Alignment.topCenter,
              child: icon,
            ),
            child: Icon(
              Icons.notifications_outlined,
              size: 24,
              color: context.mdPrimaryText,
              semanticLabel: inPage ? null : label,
            ),
          ),
        ),
      );
    },
  );
}

/// A small number at the corner of [child], hidden while it is zero. Screen
/// readers hear it from the control around it.
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    backgroundColor: context.mdPrimaryText,
    textColor: context.mdSurface,
    label: ExcludeSemantics(child: Text(count > 99 ? '99+' : '$count')),
    child: child,
  );
}
