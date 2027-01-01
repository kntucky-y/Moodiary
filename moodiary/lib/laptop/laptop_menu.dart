import 'package:flutter/material.dart';

import '../screens/app_shell.dart';
import '../screens/calendar/calendar_screen.dart';
import '../screens/journal/journal_screen.dart';
import '../screens/profile/user_profile_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../services/inbox.dart';
import '../services/theme_controller.dart';
import '../theme/moodiary_colors.dart';
import '../widgets/notification_bell.dart';
import 'laptop_nav.dart';
import 'laptop_widgets.dart';

/// The menu at the left of every section on laptops.
class LaptopMenu extends StatelessWidget {
  const LaptopMenu({super.key});

  static final _nav = LaptopNav.instance;

  @override
  Widget build(BuildContext context) {
    // The frame listens to LaptopNav and rebuilds the menu's parent only.
    return ListenableBuilder(
      listenable: Listenable.merge([
        _nav,
        Inbox.instance.requests,
        Inbox.instance.messages,
      ]),
      builder: (context, _) => _buildMenu(context),
    );
  }

  Widget _buildMenu(BuildContext context) {
    final shell = _nav.shell;
    if (shell == null) return const SizedBox.shrink();
    final shade = _nav.dialogShade;
    // A page opened on a phone sits above the sections until it is closed.
    final active = switch (_nav.openPage) {
      JournalScreen() => MoodiaryTab.journal,
      CalendarScreen() => MoodiaryTab.calendar,
      SettingsScreen() => MoodiaryTab.settings,
      UserProfileScreen() => MoodiaryTab.profile,
      _ => shell.tab,
    };

    Widget item(
      MoodiaryTab tab,
      IconData icon,
      IconData selectedIcon,
      String label, {
      int count = 0,
    }) => _MenuItem(
      icon: active == tab ? selectedIcon : icon,
      label: label,
      count: count,
      selected: active == tab,
      onTap: () => _nav.open(tab),
    );

    return ExcludeSemantics(
      excluding: shade != null,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'Main menu',
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              excluding: shade != null,
              child: Material(
                color: context.mdScaffold,
                shape: Border(right: BorderSide(color: context.mdLine)),
                child: FocusTraversalGroup(
                  child: LayoutBuilder(
                    // Scrolls in short windows, else the last items stay low.
                    builder: (context, constraints) => SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight - 24,
                        ),
                        child: IntrinsicHeight(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const _Brand(),
                              const SizedBox(height: 24),
                              item(
                                MoodiaryTab.home,
                                Icons.home_outlined,
                                Icons.home,
                                'Home',
                              ),
                              item(
                                MoodiaryTab.journal,
                                Icons.menu_book_outlined,
                                Icons.menu_book,
                                'Journal',
                              ),
                              item(
                                MoodiaryTab.calendar,
                                Icons.calendar_month_outlined,
                                Icons.calendar_month,
                                'Calendar',
                              ),
                              item(
                                MoodiaryTab.buddies,
                                Icons.people_alt_outlined,
                                Icons.people_alt,
                                'Buddies',
                                count: Inbox.instance.community,
                              ),
                              item(
                                MoodiaryTab.forums,
                                Icons.chat_bubble_outline,
                                Icons.chat_bubble,
                                'Forums',
                              ),
                              item(
                                MoodiaryTab.resources,
                                Icons.folder_outlined,
                                Icons.folder,
                                'Resources',
                              ),
                              const Spacer(),
                              const SizedBox(height: 24),
                              const ThemeSwitch(),
                              item(
                                MoodiaryTab.settings,
                                Icons.settings_outlined,
                                Icons.settings,
                                'Settings',
                              ),
                              item(
                                MoodiaryTab.profile,
                                Icons.account_circle_outlined,
                                Icons.account_circle,
                                shell.widget.userName,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // An open dialog covers only the page, so shade the menu to match.
            if (shade != null) AbsorbPointer(child: ColoredBox(color: shade)),
          ],
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 0, 0),
      child: Row(
        children: [
          const Drawing(asset: 'assets/love.png', size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Moodiary',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: context.mdPrimaryText,
              ),
            ),
          ),
          const NotificationBell(),
        ],
      ),
    );
  }
}

/// Switches between light and dark, and remembers the choice.
class ThemeSwitch extends StatelessWidget {
  const ThemeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkMode;
    return _MenuItem(
      icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
      label: dark ? 'Light mode' : 'Dark mode',
      onTap: () => ThemeController.instance.toggleDark(!dark),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.count = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final int count;

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.mdPrimaryText : context.mdMutedText;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(context.mdRadiusSm),
          focusColor: Colors.transparent,
          child: FocusRing(
            child: Ink(
              decoration: BoxDecoration(
                // The same fill as the open tab in the phone's bottom bar.
                color: selected
                    ? NavigationBarTheme.of(context).indicatorColor
                    : null,
                borderRadius: BorderRadius.circular(context.mdRadiusSm),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(icon, size: 20, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: color,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (count > 0)
                        Semantics(
                          label: '$count new',
                          excludeSemantics: true,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 24),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: context.mdAccentSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$count',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                color: context.mdOnAccentSoft,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlines its child while the control around it has keyboard focus.
