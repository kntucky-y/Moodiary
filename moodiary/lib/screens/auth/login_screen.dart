import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../demo/demo_config.dart';
import '../../demo/demo_widgets.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_widgets.dart';
import '../../laptop/welcome_frame.dart';
import '../../services/auth_service.dart';
import '../../services/push_notifications_service.dart';
import '../../services/realtime_notifications.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/in_app_notifications.dart';
import '../../utils/transitions.dart';
import '../../utils/user_cache.dart';
import '../../widgets/glass.dart';
import '../../widgets/google_button.dart';
import '../app_shell.dart';
import '../companion/companion_screen.dart';
import '../legal/legal_screens.dart';
import '../profile/mbti_test_screen.dart';
import 'reset_password_screen.dart';
import 'verify_email_screen.dart';

part 'login_laptop.dart';

class LoginScreen extends StatefulWidget
    implements LaptopFullPage, LaptopWidePage {
  const LoginScreen({super.key, this.startDemo = false});

  /// Signs in to the demo account as soon as the screen opens.
  final bool startDemo;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _obscurePassword = true;
  bool _isLogin = true;
  bool _obscurePasswordSignup = true;
  bool _isLoading = false;
  String? _error;

  final _emailController = TextEditingController();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (kDemoMode && widget.startDemo) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _useDemoAccount());
    }
  }

  void _useDemoAccount() {
    if (!mounted || _isLoading) return;
    setState(() => _isLogin = true);
    _emailController.text = kDemoEmail;
    _passwordController.text = kDemoPassword;
    unawaited(_submit());
  }

  @override
  void dispose() {
    _emailController.dispose();
    _nameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _finalizeLogin(Map<String, dynamic> data) async {
    final token = data['token'] as String?;
    final user = (data['user'] as Map<String, dynamic>?) ?? {};

    if (token == null) {
      throw AuthException('Invalid response from server');
    }

    final prefs = await SharedPreferences.getInstance();
    final lastUserId = prefs.getString('last_user_id');
    await SessionStore.instance.setToken(token);

    final userName = (user['name'] ?? 'Friend') as String;
    await prefs.setString('user_name', userName);
    final mbtiLatestType = user['mbtiLatestType']?.toString();
    if (mbtiLatestType != null && mbtiLatestType.isNotEmpty) {
      await prefs.setString('mbti_latest_type', mbtiLatestType);
    } else {
      await prefs.remove('mbti_latest_type');
    }
    final avatarUrl = (user['avatarUrl'] as String?)?.trim();
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      await prefs.setString('user_avatar_url', avatarUrl);
    } else {
      await prefs.remove('user_avatar_url');
    }

    final userId = (user['id'] ?? user['_id'])?.toString();
    if (userId != null && userId.isNotEmpty) {
      if (lastUserId != null && lastUserId != userId) {
        await UserCache.clear(prefs);
      }
      await SessionStore.instance.setUserId(userId);
      await prefs.setString('last_user_id', userId);
    }

    unawaited(RealtimeNotifications.instance.ensureConnected(token: token));
    unawaited(PushNotificationsService.instance.syncWithAuthToken(token));
    unawaited(_warmProfileCache(userId: userId, authToken: token));

    if (kDemoMode &&
        user['email'] == kDemoEmail &&
        prefs.getInt('companion_id') == null) {
      // The sample account comes with its companion picked, so the demo
      // opens straight on the home screen.
      await prefs.setInt('companion_id', 7);
      await prefs.setString('companion_name', 'Dreamer');
    }

    final companionId = prefs.getInt('companion_id');
    final companionName = prefs.getString('companion_name');
    final requiresMbti =
        mbtiLatestType == null || mbtiLatestType.trim().isEmpty;

    if (!mounted) return;

    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        FadeSlideRoute(
          page: requiresMbti
              ? MbtiTestScreen(
                  userName: userName,
                  requireCompanionSelection:
                      companionId == null || companionName == null,
                  forceHomeOnComplete:
                      companionId != null && companionName != null,
                  initialCompanionId: companionId,
                  initialCompanionName: companionName,
                )
              : companionId != null && companionName != null
              ? MoodiaryShell(
                  userName: userName,
                  companionId: companionId,
                  companionName: companionName,
                  initialTab: MoodiaryTab.home,
                )
              : CompanionScreen(userName: userName),
        ),
        (_) => false,
      ),
    );
  }

  Future<void> _warmProfileCache({
    required String? userId,
    required String authToken,
  }) async {
    if (userId == null || userId.isEmpty) return;

    try {
      final results = await Future.wait<dynamic>([
        AuthService.instance.getUserProfile(
          userId: userId,
          authToken: authToken,
        ),
        AuthService.instance.getMyForumPosts(authToken: authToken),
      ]);
      final bundle = {
        'profile': results[0] as Map<String, dynamic>,
        'posts': results[1] as List<Map<String, dynamic>>,
      };

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        UserCache.profileBundleCacheKey,
        jsonEncode(bundle),
      );
    } catch (_) {
      // Cache warm-up is best-effort only.
    }
  }

  void _switchForm() => setState(() {
    _isLogin = !_isLogin;
    _error = null;
  });

  void _togglePassword() => setState(() {
    if (_isLogin) {
      _obscurePassword = !_obscurePassword;
    } else {
      _obscurePasswordSignup = !_obscurePasswordSignup;
    }
  });

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final name = _nameController.text.trim();

    if (email.isEmpty || password.isEmpty || (!_isLogin && name.isEmpty)) {
      _showError(
        _isLogin
            ? 'Enter your email and password.'
            : 'Enter your name, email and a password.',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      var data = _isLogin
          ? await AuthService.instance.login(email: email, password: password)
          : await AuthService.instance.register(
              name: name,
              email: email,
              password: password,
            );

      final signupId = data['signupId'] as String?;
      if (signupId != null) {
        if (!mounted) return;
        final verified = await Navigator.of(context).push(
          MaterialPageRoute<Map<String, dynamic>>(
            builder: (_) => VerifyEmailScreen(
              signupId: signupId,
              name: name,
              email: email,
              password: password,
            ),
          ),
        );
        if (verified == null) return;
        data = verified;
      }

      await _finalizeLogin(data);
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Could not connect. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signInWithGoogle(String idToken) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      await _finalizeLogin(
        await AuthService.instance.signInWithGoogle(idToken: idToken),
      );
    } on AuthException catch (error) {
      if (mounted) _showError(error.message);
    } catch (_) {
      _showError('Could not connect. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  bool _isValidEmail(String email) {
    final normalized = email.trim();
    return normalized.contains('@') && normalized.contains('.');
  }

  Future<void> _showForgotPasswordSheet() async {
    String trimmedEmail = _emailController.text.trim();

    if (trimmedEmail.isEmpty || !_isValidEmail(trimmedEmail)) {
      final emailController = TextEditingController(text: trimmedEmail);
      String? problem;
      try {
        final email = await showGlassDialog<String>(
          context: context,
          builder: (dialogContext) {
            return StatefulBuilder(
              builder: (dialogContext, setDialogState) {
                void send() {
                  final email = emailController.text.trim();
                  if (_isValidEmail(email)) {
                    Navigator.of(dialogContext).pop(email);
                  } else {
                    setDialogState(() => problem = 'Enter your full email.');
                  }
                }

                return AlertDialog(
                  title: const Text('Reset password'),
                  content: TextField(
                    controller: emailController,
                    autofocus: true,
                    keyboardType: TextInputType.emailAddress,
                    onSubmitted: (_) => send(),
                    decoration: InputDecoration(
                      labelText: 'Email',
                      hintText: 'you@example.com',
                      errorText: problem,
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: send,
                      child: const Text('Send code'),
                    ),
                  ],
                );
              },
            );
          },
        );

        if (email == null) return;
        trimmedEmail = email;
      } finally {
        emailController.dispose();
      }
    }

    try {
      setState(() => _isLoading = true);
      final message = await AuthService.instance.requestPasswordReset(
        email: trimmedEmail,
      );

      if (!mounted) return;
      showDone(message);
      unawaited(
        Navigator.of(context).push(
          FadeSlideRoute(page: ResetPasswordScreen(initialEmail: trimmedEmail)),
        ),
      );
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Could not connect. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _LoginForm(login: this);

  Widget _buildLegalNotice(Color? color) {
    final style = TextStyle(
      // Buttons ignore the app's font unless it is named.
      fontFamily: Theme.of(context).textTheme.bodySmall?.fontFamily,
      color: color,
      fontSize: 13,
    );
    Widget link(String label, Widget page) => TextButton(
      onPressed: () => Navigator.of(context).push(FadeSlideRoute(page: page)),
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        minimumSize: const Size(44, 44),
        textStyle: style.copyWith(decoration: TextDecoration.underline),
      ),
      child: Text(label),
    );

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('By creating an account, you agree to the', style: style),
        link('Terms of Service', const TermsOfServiceScreen()),
        Text('and', style: style),
        link('Privacy Policy', const PrivacyPolicyScreen()),
      ],
    );
  }
}
