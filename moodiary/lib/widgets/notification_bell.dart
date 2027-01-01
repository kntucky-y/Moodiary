import 'package:flutter/material.dart';

import '../laptop/laptop_nav.dart';
import '../screens/notifications/notifications_screen.dart';
import '../services/inbox.dart';
import '../theme/moodiary_colors.dart';
import '../utils/transitions.dart';

/// Opens Notifications and shows how many are unread.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: Inbox.instance.unread,
    builder: (context, unread, _) {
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
          child: Icon(
            Icons.notifications_outlined,
            size: 24,
            color: context.mdPrimaryText,
            semanticLabel: inPage ? null : label,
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
