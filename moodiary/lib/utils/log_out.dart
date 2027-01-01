import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../laptop/drafts.dart';
import '../screens/onboarding/onboarding_screen.dart';
import '../services/local_notifications_service.dart';
import '../services/push_notifications_service.dart';
import '../services/realtime_notifications.dart';
import '../services/session_store.dart';
import '../services/theme_controller.dart';
import '../widgets/backdrop.dart';
import '../widgets/glass.dart';
import 'transitions.dart';
import 'user_cache.dart';

/// Asks first and names anything unsaved, then shows the welcome page.
Future<void> confirmAndLogOut(BuildContext context) async {
  final unsaved = [
    if (Drafts.unsavedJournal) 'your journal page',
    if (Drafts.unsavedMood) 'your mood',
  ].join(' and ');
  final confirmed = await showGlassDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Log out?'),
      content: Text(
        unsaved.isNotEmpty
            ? 'Not saved yet: $unsaved. Logging out deletes what you changed.'
            : 'You can sign in again anytime.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Log out'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  final token = await SessionStore.instance.readToken();
  if (token != null) {
    try {
      // Messages for this account must not reach the next person here.
      await PushNotificationsService.instance
          .unregisterWithAuthToken(token)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Logging out also works offline.
    }
  }
  final prefs = await SharedPreferences.getInstance();
  await UserCache.clear(prefs);
  await SessionStore.instance.clearSession();
  await prefs.remove('user_name');
  todayMood.value = null;
  RealtimeNotifications.instance.disconnect();
  await ThemeController.instance.resetToDefault();
  await LocalNotificationsService.instance.cancelAllScheduled();
  if (!context.mounted) return;
  unawaited(
    Navigator.of(context).pushAndRemoveUntil(
      FadeSlideRoute<void>(page: const OnboardingScreen()),
      (_) => false,
    ),
  );
}
