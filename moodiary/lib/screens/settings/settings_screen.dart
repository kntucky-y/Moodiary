import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../demo/demo_config.dart';
import '../../demo/demo_widgets.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../services/auth_service.dart';
import '../../services/local_notifications_service.dart';
import '../../services/session_store.dart';
import '../../services/theme_controller.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/transitions.dart';
import '../../widgets/glass.dart';
import '../../widgets/phone_header.dart';
import '../account/account_management_screen.dart';
import '../legal/legal_screens.dart';

class SettingsScreen extends StatefulWidget implements LaptopWidePage {
  final String userName;
  const SettingsScreen({super.key, required this.userName});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _dailyKey = 'settings_daily_reminders';
  static const _dataSaverKey = 'settings_data_saver';

  bool _dailyReminders = true;
  bool _dataSaver = false;
  bool _loading = true;
  bool _sendingWeek = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final daily = prefs.getBool(_dailyKey) ?? true;
    final dataSaver = prefs.getBool(_dataSaverKey) ?? false;
    setState(() {
      _dailyReminders = daily;
      _dataSaver = dataSaver;
      _loading = false;
    });
    await DataSaverMode.setEnabled(dataSaver);
    await _scheduleDaily(daily, silent: true);
    // Older versions could repeat a weekly reminder, which nothing turns off now.
    if (await prefs.remove('settings_weekly_summary')) {
      await LocalNotificationsService.instance.cancelWeeklySummary();
    }
  }

  Future<void> _updateBool(String key, bool value) async {
    setState(() {
      switch (key) {
        case _dailyKey:
          _dailyReminders = value;
          break;
        case _dataSaverKey:
          _dataSaver = value;
          break;
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
    if (key == _dataSaverKey) {
      await DataSaverMode.setEnabled(value);
      return;
    }
    await _scheduleDaily(value);
  }

  Future<void> _updateTheme(ThemeMode mode) async {
    final saved = ThemeController.instance.setMode(mode);
    setState(() {});
    await saved;
  }

  Future<void> _scheduleDaily(bool enabled, {bool silent = false}) async {
    final notifications = LocalNotificationsService.instance;
    if (!enabled) {
      await notifications.cancelDailyReminder();
      return;
    }
    if (await notifications.ensurePermissions()) {
      await notifications.scheduleDailyReminder();
      return;
    }
    if (mounted) setState(() => _dailyReminders = false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dailyKey, false);
    if (!silent) _showPermissionSnack();
  }

  void _showPermissionSnack() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Enable notification permissions in system settings to receive reminders.',
        ),
      ),
    );
  }

  Future<void> _emailMyWeek() async {
    if (_sendingWeek) return;
    setState(() => _sendingWeek = true);
    try {
      final userId = await SessionStore.instance.readUserId() ?? '';
      final token = await SessionStore.instance.readToken() ?? '';
      if (userId.isEmpty || token.isEmpty) {
        throw AuthException('Please log in again.');
      }
      await AuthService.instance.sendWeeklyReportEmail(
        userId: userId,
        authToken: token,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            kDemoMode
                ? 'Demo mode sends no email, so no report went out.'
                : 'Your week is on its way to your email.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not send the email: $e')));
    } finally {
      if (mounted) setState(() => _sendingWeek = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final appearance = _Group(
      label: 'Appearance',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Theme', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final isCompact =
                    constraints.maxWidth < 360 && !LaptopScope.of(context);
                final labelStyle = TextStyle(
                  fontSize: isCompact ? 12 : 14,
                  fontWeight: FontWeight.w600,
                );
                final iconSize = isCompact ? 18.0 : 20.0;
                return SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    padding: WidgetStateProperty.all(
                      EdgeInsets.symmetric(
                        horizontal: isCompact ? 8 : 12,
                        vertical: isCompact ? 6 : 10,
                      ),
                    ),
                    textStyle: LaptopScope.of(context)
                        ? null
                        : WidgetStateProperty.all(labelStyle),
                  ),
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(
                        LaptopScope.of(context)
                            ? Icons.laptop_outlined
                            : Icons.phone_iphone_outlined,
                        size: iconSize,
                      ),
                      label: Text(isCompact ? 'Sys' : 'System'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.wb_sunny_outlined, size: iconSize),
                      label: const Text('Light'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.nightlight_round, size: iconSize),
                      label: const Text('Dark'),
                    ),
                  ],
                  selected: <ThemeMode>{ThemeController.instance.mode},
                  onSelectionChanged: (selection) =>
                      _updateTheme(selection.first),
                );
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Less motion'),
              subtitle: const Text('Shows pages without animations'),
              value: _dataSaver,
              onChanged: (value) => _updateBool(_dataSaverKey, value),
            ),
          ],
        ),
      ),
    );
    final notifications = _Group(
      label: 'Notifications',
      child: Column(
        children: [
          SwitchListTile.adaptive(
            title: const Text('Daily reminders'),
            subtitle: const Text('Receive gentle pings to finish tasks'),
            value: _dailyReminders,
            onChanged: (value) => _updateBool(_dailyKey, value),
          ),
          const Divider(height: 0),
          ListTile(
            leading: _sendingWeek
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.mail_outline_rounded),
            title: const Text('Email me my week'),
            subtitle: const Text(
              'Sends one recap of your moods and activities',
            ),
            enabled: !_sendingWeek,
            onTap: _sendingWeek ? null : _emailMyWeek,
          ),
        ],
      ),
    );
    ListTile accountRow(IconData icon, AccountSection section) => ListTile(
      leading: Icon(icon),
      title: Text(section.title),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.of(context).push(
        FadeSlideRoute<void>(page: AccountManagementScreen(section: section)),
      ),
    );
    final account = _Group(
      label: 'Account',
      child: Column(
        children: [
          accountRow(Icons.lock_outline, AccountSection.password),
          const Divider(height: 0),
          accountRow(Icons.block_rounded, AccountSection.people),
        ],
      ),
    );
    final about = _Group(
      label: 'About',
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Version'),
            subtitle: Text('v1.0.0'),
          ),
          const Divider(height: 0),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () {
              Navigator.of(
                context,
              ).push(FadeSlideRoute(page: const PrivacyPolicyScreen()));
            },
          ),
          const Divider(height: 0),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of service'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () {
              Navigator.of(
                context,
              ).push(FadeSlideRoute(page: const TermsOfServiceScreen()));
            },
          ),
        ],
      ),
    );

    final delete = _Group(
      child: accountRow(Icons.delete_outline, AccountSection.delete),
    );

    if (LaptopScope.of(context)) {
      return LaptopPage(
        title: 'Settings',
        children: [
          LaptopColumns(
            left: [appearance, notifications],
            right: [account, about, delete],
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: context.mdScaffold,
      body: Column(
        children: [
          const PhoneHeader(title: 'Settings', back: true),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              children: [
                appearance,
                const SizedBox(height: 24),
                notifications,
                const SizedBox(height: 24),
                account,
                const SizedBox(height: 24),
                about,
                const SizedBox(height: 24),
                if (kDemoMode) ...[
                  const _SectionHeader(label: 'Demo'),
                  const DemoSettingsCard(),
                  const SizedBox(height: 24),
                ],
                delete,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A card of settings, with a title when it needs one.
class _Group extends StatelessWidget {
  const _Group({this.label, required this.child});

  final String? label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (label != null) _SectionHeader(label: label!),
      if (LaptopScope.of(context))
        Card(clipBehavior: Clip.antiAlias, child: child)
      else
        GlassContainer(
          blurSigma: context.mdGlassBlurMedium,
          borderRadius: BorderRadius.circular(20),
          backgroundColor: context.mdGlassSurface,
          borderColor: context.mdGlassBorder,
          padding: EdgeInsets.zero,
          child: Material(type: MaterialType.transparency, child: child),
        ),
    ],
  );
}

class _SectionHeader extends StatelessWidget {
  final String label;
  const _SectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(
          letterSpacing: 0.6,
          color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.8),
        ),
      ),
    );
  }
}
