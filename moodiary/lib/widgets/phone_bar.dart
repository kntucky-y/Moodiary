import 'package:flutter/material.dart';

import '../laptop/laptop_widgets.dart';
import '../screens/app_shell.dart';
import '../services/inbox.dart';
import '../theme/moodiary_colors.dart';
import 'glass.dart';
import 'motion.dart';
import 'notification_bell.dart';

/// The five places phones can go from anywhere.
class PhoneBar extends StatelessWidget {
  const PhoneBar({super.key, required this.selected, required this.onSelected});

  static const _items = [
    (MoodiaryTab.home, Icons.home_outlined, Icons.home, 'Home'),
    (MoodiaryTab.journal, Icons.menu_book_outlined, Icons.menu_book, 'Journal'),
    (
      MoodiaryTab.calendar,
      Icons.calendar_month_outlined,
      Icons.calendar_month,
      'Calendar',
    ),
    (
      MoodiaryTab.buddies,
      Icons.people_alt_outlined,
      Icons.people_alt,
      'Community',
    ),
    (
      MoodiaryTab.profile,
      Icons.account_circle_outlined,
      Icons.account_circle,
      'Profile',
    ),
  ];

  /// One of the five; [MoodiaryTab.buddies] stands for Community.
  final MoodiaryTab selected;
  final ValueChanged<MoodiaryTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final index = _items.indexWhere((item) => item.$1 == selected);
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Main menu',
            child: GlassContainer(
              floating: true,
              padding: const EdgeInsets.all(4),
              child: SizedBox(
                height: 52,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FractionallySizedBox(
                      widthFactor: 1 / _items.length,
                      alignment: Alignment.centerLeft,
                      child: AnimatedSlide(
                        offset: Offset(index.toDouble(), 0),
                        duration: reduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        curve: kRevealCurve,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: context.mdSelected,
                            borderRadius: BorderRadius.circular(
                              context.mdRadiusMd,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (tab, icon, selectedIcon, label) in _items)
                          Expanded(
                            child: _Item(
                              icon: tab == selected ? selectedIcon : icon,
                              label: label,
                              selected: tab == selected,
                              community: tab == MoodiaryTab.buddies,
                              onTap: () => onSelected(tab),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.label,
    required this.selected,
    required this.community,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool community;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inbox = Inbox.instance;
    final color = selected ? context.mdPrimaryText : context.mdMutedText;
    return ListenableBuilder(
      listenable: Listenable.merge([inbox.messages, inbox.requests]),
      builder: (context, _) {
        final count = community ? inbox.community : 0;
        return Semantics(
          button: true,
          selected: selected,
          label: count > 0 ? '$label, $count new' : label,
          onTap: onTap,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(context.mdRadiusMd),
            focusColor: Colors.transparent,
            child: FocusRing(
              radius: context.mdRadiusMd,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CountBadge(
                    count: count,
                    child: AnimatedSwitcher(
                      duration: reduceMotion(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      child: Icon(
                        icon,
                        key: ValueKey(icon),
                        size: 24,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        textScaler: MediaQuery.textScalerOf(
                          context,
                        ).clamp(maxScaleFactor: 1.3),
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.2,
                          color: color,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
