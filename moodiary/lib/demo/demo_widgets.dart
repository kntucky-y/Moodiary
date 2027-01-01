import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../laptop/laptop_page.dart';
import '../laptop/laptop_split.dart';
import '../screens/onboarding/onboarding_screen.dart';
import '../services/local_notifications_service.dart';
import '../services/realtime_notifications.dart';
import '../services/session_store.dart';
import '../services/theme_controller.dart';
import '../utils/transitions.dart';
import '../widgets/glass.dart';
import 'demo_backend.dart';
import 'demo_config.dart';

/// Login card that signs a visitor in to the sample account in one tap.
class DemoAccountCard extends StatelessWidget {
  const DemoAccountCard({super.key, required this.onUse, required this.busy});

  final VoidCallback onUse;
  final bool busy;

  @override
  Widget build(BuildContext context) => GlassContainer(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LaptopHeading('Exploring the demo?'),
        const SizedBox(height: 4),
        Text(
          'Sign in to a sample account with a month of moods, friends and '
          'posts. It all runs in your browser, so feel free to try anything.',
          style: laptopMuted(context),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : onUse,
          child: const Text('Use demo account'),
        ),
      ],
    ),
  );
}

/// The part of Settings explaining the demo, with reset and source links.
class DemoSettingsCard extends StatelessWidget {
  const DemoSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('You are in the demo'),
          subtitle: Text(
            'The API runs in this browser tab with sample data. '
            'Your changes stay on this device.',
          ),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.restart_alt_rounded),
          title: const Text('Reset demo data'),
          subtitle: const Text('Start again from the sample account'),
          onTap: () => _confirmReset(context),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.code_rounded),
          title: const Text('View source code'),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => unawaited(
            launchUrl(
              Uri.parse(kDemoSourceUrl),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset the demo?'),
        content: const Text(
          'This clears everything you added or changed and signs you out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await resetDemo();
    if (!context.mounted) return;
    unawaited(
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        FadeSlideRoute(page: const OnboardingScreen()),
        (_) => false,
      ),
    );
  }
}

/// Signs out and restores the sample data and default settings.
Future<void> resetDemo() async {
  RealtimeNotifications.instance.disconnect();
  await SessionStore.instance.clearSession();
  await LocalNotificationsService.instance.cancelAllScheduled();
  final prefs = await SharedPreferences.getInstance();
  // Every stored preference belongs to this demo; the backend writes its
  // fresh seed back right after.
  await prefs.clear();
  await ThemeController.instance.resetToDefault();
  await DataSaverMode.load();
  await DemoBackend.instance.reset();
}
