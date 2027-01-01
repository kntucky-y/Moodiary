import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'demo/demo_backend.dart';
import 'demo/demo_config.dart';
import 'demo/web_bridge.dart';
import 'laptop/drafts.dart';
import 'laptop/laptop_frame.dart';
import 'laptop/laptop_nav.dart';
import 'laptop/laptop_widgets.dart';
import 'laptop/leave_warning.dart';
import 'screens/app_shell.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/reset_password_screen.dart';
import 'screens/companion/companion_screen.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/profile/mbti_test_screen.dart';
import 'services/auth_service.dart';
import 'services/local_notifications_service.dart';
import 'services/push_notifications_service.dart';
import 'services/realtime_notifications.dart';
import 'services/session_store.dart';
import 'services/theme_controller.dart';
import 'utils/in_app_notifications.dart';
import 'utils/route_observer.dart';
import 'utils/transitions.dart';
import 'utils/user_cache.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();

(bool, String?) _resolveStartupResetRoute(Uri uri) {
  final candidates = <Uri>[uri];

  final fragment = uri.fragment.trim();
  if (fragment.isNotEmpty) {
    final normalizedFragment = fragment.startsWith('/')
        ? fragment.substring(1)
        : fragment;
    final fragmentUri = Uri.tryParse(normalizedFragment);
    if (fragmentUri != null) {
      candidates.add(fragmentUri);
    }
  }

  for (final candidate in candidates) {
    final token = candidate.queryParameters['token'];
    final routePath = candidate.path.toLowerCase();
    final hasResetRoute = routePath.contains('reset-password');
    if ((token != null && token.isNotEmpty) || hasResetRoute) {
      return (true, token);
    }
  }

  return (false, null);
}

Future<void> main() async {
  if (!kDemoMode) return _run();

  // Created outside the demo zone, so it still reaches the real network for
  // fonts, map tiles, clinic search and the Groq proxy.
  final network = http.Client();
  // Every http call made inside this zone, including ones from tap handlers,
  // goes to the in-browser API. The binding must start inside the zone so
  // input events are delivered in it too.
  return http.runWithClient(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await DemoBackend.init(network: network);
    await _run();
  }, () => DemoClient(DemoBackend.instance, network));
}

Future<void> _run() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.instance.load();
  connectHostPage(ThemeController.instance);
  if (!kDemoMode) warnBeforeLeaving(() => Drafts.unsaved);
  await DataSaverMode.load();
  InAppNotifications.instance.configure(_rootNavigatorKey);
  final startupRoute = _resolveStartupResetRoute(Uri.base);
  runApp(
    MoodiaryApp(
      themeController: ThemeController.instance,
      showResetPasswordScreen: startupRoute.$1,
      initialResetToken: startupRoute.$2,
    ),
  );
  unawaited(LocalNotificationsService.instance.initialize());
  unawaited(PushNotificationsService.instance.initialize());
}

class MoodiaryApp extends StatelessWidget {
  final ThemeController themeController;
  final bool showResetPasswordScreen;
  final String? initialResetToken;

  const MoodiaryApp({
    super.key,
    required this.themeController,
    required this.showResetPasswordScreen,
    required this.initialResetToken,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeController.listenable,
      builder: (context, mode, _) {
        return MaterialApp(
          navigatorKey: _rootNavigatorKey,
          title: 'Moodiary',
          debugShowCheckedModeBanner: false,
          navigatorObservers: [routeObserver, LaptopNav.instance],
          themeMode: mode,
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          builder: (context, child) => AppFrame(child: child),
          home: showResetPasswordScreen
              ? ResetPasswordScreen(initialToken: initialResetToken)
              : const StartupGate(),
        );
      },
    );
  }

  /// The base for both themes; [moodiaryTheme] adds the look on top.
  ThemeData _buildTheme(Brightness brightness) {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF9B7FDB),
        brightness: brightness,
      ),
    );
    return base.copyWith(
      textTheme: GoogleFonts.lexendTextTheme(base.textTheme),
    );
  }
}

class StartupGate extends StatefulWidget {
  const StartupGate({super.key});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  late final Future<Widget> _startupFuture;

  @override
  void initState() {
    super.initState();
    _startupFuture = _resolveStartupScreen();
  }

  Future<Widget> _resolveStartupScreen() async {
    final prefs = await SharedPreferences.getInstance();
    final token = (await SessionStore.instance.readToken())?.trim() ?? '';

    if (token.isEmpty) {
      return const OnboardingScreen();
    }

    unawaited(_restoreBackgroundServices(token, prefs));

    final userName = prefs.getString('user_name')?.trim();
    final mbtiLatestType = prefs.getString('mbti_latest_type')?.trim();
    final companionId = prefs.getInt('companion_id');
    final companionName = prefs.getString('companion_name')?.trim();

    final resolvedUserName = userName == null || userName.isEmpty
        ? 'Friend'
        : userName;
    final hasMbti = mbtiLatestType != null && mbtiLatestType.isNotEmpty;
    final hasCompanion =
        companionId != null &&
        companionName != null &&
        companionName.isNotEmpty;

    if (!hasMbti) {
      return MbtiTestScreen(
        userName: resolvedUserName,
        requireCompanionSelection: !hasCompanion,
        forceHomeOnComplete: hasCompanion,
        initialCompanionId: companionId,
        initialCompanionName: companionName,
      );
    }

    if (!hasCompanion) {
      return CompanionScreen(userName: resolvedUserName);
    }

    return MoodiaryShell(
      userName: resolvedUserName,
      companionId: companionId,
      companionName: companionName,
      initialTab: MoodiaryTab.home,
    );
  }

  Future<void> _restoreBackgroundServices(
    String token,
    SharedPreferences prefs,
  ) async {
    try {
      await AuthService.instance.getConnectedUserIds(authToken: token);
      if (!await _isCurrent(token)) return;
      await RealtimeNotifications.instance.ensureConnected(token: token);
    } on LoginRefused {
      if (!await _isCurrent(token)) return;
      await _clearStoredSession(prefs);
      await PushNotificationsService.instance.forgetAccount(token);
    } catch (_) {
      // Offline, or the server is waking up: the login is still good.
    }
  }

  /// False once they logged out or switched accounts while the server answered.
  Future<bool> _isCurrent(String token) async =>
      await SessionStore.instance.readToken() == token;

  Future<void> _clearStoredSession(SharedPreferences prefs) async {
    await SessionStore.instance.clearSession();
    await prefs.remove('user_name');
    await prefs.remove('last_user_id');
    await prefs.remove('user_avatar_url');
    await prefs.remove('mbti_latest_type');
    RealtimeNotifications.instance.disconnect();
    await UserCache.clear(prefs);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _startupFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            body: Center(
              child: Semantics(
                label: 'Loading',
                child: const Drawing(asset: 'assets/love.png', size: 96),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      'Your account could not be opened.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Log in again to go on.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        Navigator.of(context).pushReplacement(
                          FadeSlideRoute(page: const LoginScreen()),
                        );
                      },
                      child: const Text('Go to login'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return LaptopColumn(child: snapshot.data ?? const OnboardingScreen());
      },
    );
  }
}
