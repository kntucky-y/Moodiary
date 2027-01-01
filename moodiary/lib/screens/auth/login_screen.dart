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
import '../../utils/transitions.dart';
import '../../utils/user_cache.dart';
import '../../widgets/google_button.dart';
import '../app_shell.dart';
import '../companion/companion_screen.dart';
import '../legal/legal_screens.dart';
import '../profile/mbti_test_screen.dart';
import 'reset_password_screen.dart';
import 'verify_email_screen.dart';

part 'login_laptop.dart';

const _kPurple = Color(0xFF9B7FDB);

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
  String? _error; // Shown in the form on laptops, in a snack bar on phones.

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
      _showError('Please fill in all fields');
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
      _showError('Cannot connect to the server right now');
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
      if (mounted) _showError('Cannot connect to the server right now');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (LaptopScope.of(context)) {
      setState(() => _error = message);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  void _showInfo(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _isValidEmail(String email) {
    final normalized = email.trim();
    return normalized.contains('@') && normalized.contains('.');
  }

  Future<void> _showForgotPasswordSheet() async {
    String trimmedEmail = _emailController.text.trim();

    if (trimmedEmail.isEmpty || !_isValidEmail(trimmedEmail)) {
      final emailController = TextEditingController(text: trimmedEmail);
      try {
        final email = await showDialog<String>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text('Reset password'),
              content: TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'you@example.com',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(
                    dialogContext,
                  ).pop(emailController.text.trim()),
                  child: const Text('Send code'),
                ),
              ],
            );
          },
        );

        trimmedEmail = email?.trim() ?? '';
        if (trimmedEmail.isEmpty || !_isValidEmail(trimmedEmail)) {
          return;
        }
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
      _showInfo(message);
      unawaited(
        Navigator.of(context).push(
          FadeSlideRoute(page: ResetPasswordScreen(initialEmail: trimmedEmail)),
        ),
      );
    } on AuthException catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Cannot connect to the server right now');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (LaptopScope.of(context)) return _LoginLaptop(login: this);

    final primaryText = context.mdPrimaryText;
    final subtleText = context.mdSecondaryText;
    final viewPadding = MediaQuery.of(context).padding;

    return Scaffold(
      backgroundColor: context.mdScaffold,
      body: Stack(
        children: [
          // Beige curved top section
          Align(
            alignment: Alignment.topCenter,
            child: ClipPath(
              clipper: _TopCurveClipper(),
              child: Container(
                height: MediaQuery.of(context).size.height * 0.28,
                color: context.mdSecondarySurface,
              ),
            ),
          ),
          // Scrollable content
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final topInset = constraints.maxHeight < 700 ? 48.0 : 72.0;
                final sectionGap = constraints.maxHeight < 700 ? 28.0 : 36.0;
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        28,
                        topInset,
                        28,
                        24 + viewPadding.bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Title
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: _isLogin
                                ? RichText(
                                    key: const ValueKey('login-title'),
                                    text: TextSpan(
                                      style: TextStyle(
                                        fontSize: 34,
                                        fontWeight: FontWeight.bold,
                                        color: primaryText,
                                      ),
                                      children: const [
                                        TextSpan(text: 'Log '),
                                        TextSpan(
                                          text: 'I',
                                          style: TextStyle(
                                            color: Color(0xFF4A90D9),
                                          ),
                                        ),
                                        TextSpan(text: 'n'),
                                      ],
                                    ),
                                  )
                                : RichText(
                                    key: const ValueKey('signup-title'),
                                    text: TextSpan(
                                      style: TextStyle(
                                        fontSize: 34,
                                        fontWeight: FontWeight.bold,
                                        color: primaryText,
                                      ),
                                      children: const [
                                        TextSpan(text: 'Sign '),
                                        TextSpan(
                                          text: 'U',
                                          style: TextStyle(
                                            color: Color(0xFF5DB87A),
                                          ),
                                        ),
                                        TextSpan(text: 'p'),
                                      ],
                                    ),
                                  ),
                          ),
                          SizedBox(height: sectionGap),
                          if (kDemoMode && _isLogin) ...[
                            DemoAccountCard(
                              onUse: _useDemoAccount,
                              busy: _isLoading,
                            ),
                            const SizedBox(height: 24),
                          ],
                          // Email field (shared)
                          Text(
                            'Your Email',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: primaryText,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            style: TextStyle(color: primaryText),
                            decoration: _fieldDecoration(
                              context,
                              'Enter your email',
                            ),
                          ),
                          const SizedBox(height: 24),
                          // Name field (signup only)
                          if (!_isLogin) ...[
                            Text(
                              'Name',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              style: TextStyle(color: primaryText),
                              decoration: _fieldDecoration(
                                context,
                                'Enter your name',
                              ),
                              controller: _nameController,
                            ),
                            const SizedBox(height: 24),
                          ],
                          // Password label
                          if (_isLogin)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Password',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: primaryText,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _showForgotPasswordSheet,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    'Forgot password?',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: subtleText,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(
                              'Password',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                              ),
                            ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _passwordController,
                            style: TextStyle(color: primaryText),
                            obscureText: _isLogin
                                ? _obscurePassword
                                : _obscurePasswordSignup,
                            decoration:
                                _fieldDecoration(
                                  context,
                                  _isLogin
                                      ? 'Enter your password'
                                      : 'Create a password',
                                ).copyWith(
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      (_isLogin
                                              ? _obscurePassword
                                              : _obscurePasswordSignup)
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: subtleText,
                                      size: 20,
                                    ),
                                    onPressed: _togglePassword,
                                  ),
                                ),
                          ),
                          SizedBox(height: sectionGap),
                          // Submit button
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2C2C2C),
                                disabledBackgroundColor: const Color(
                                  0xFF2C2C2C,
                                ),
                                foregroundColor: Colors.white,
                                disabledForegroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(50),
                                ),
                                elevation: 0,
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                child: _isLoading
                                    ? const SizedBox(
                                        key: ValueKey('loading'),
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2.5,
                                        ),
                                      )
                                    : Text(
                                        _isLogin ? 'Log in' : 'Sign up',
                                        key: const ValueKey('label'),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (kGoogleSignIn) ...[
                            const SizedBox(height: 16),
                            Center(
                              child: Text(
                                'or',
                                style: TextStyle(color: subtleText),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Center(
                              child: GoogleButton(
                                // The form's width: 420 at most, less its
                                // 28 of padding on each side.
                                width:
                                    min(MediaQuery.sizeOf(context).width, 420) -
                                    56,
                                onToken: _signInWithGoogle,
                              ),
                            ),
                          ],
                          // Google can create an account from either form.
                          if (!_isLogin || kGoogleSignIn) ...[
                            const SizedBox(height: 16),
                            Center(child: _buildLegalNotice(subtleText)),
                          ],
                          SizedBox(height: sectionGap),
                          // Sign up link
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _isLogin
                                    ? "Don't have an account?  "
                                    : 'Already have an account?  ',
                                style: TextStyle(color: subtleText),
                              ),
                              GestureDetector(
                                onTap: _switchForm,
                                child: Text(
                                  _isLogin ? 'Sign up' : 'Log in',
                                  style: const TextStyle(
                                    color: _kPurple,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          // Back button — must be last in Stack to receive touches
          // A laptop window made narrow has no slides to go back to.
          if (Navigator.of(context).canPop())
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 8,
              child: IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios,
                  color: Color(0xFF888888),
                  size: 20,
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLegalNotice(Color? color) {
    final style = TextStyle(
      // Buttons ignore the app's font unless it is named; phones are as is.
      fontFamily: LaptopScope.of(context)
          ? Theme.of(context).textTheme.bodySmall?.fontFamily
          : null,
      color: color,
      fontSize: 13,
    );
    Widget link(String label, Widget page) => TextButton(
      onPressed: () => Navigator.of(context).push(FadeSlideRoute(page: page)),
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

  InputDecoration _fieldDecoration(BuildContext context, String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: context.mdSecondaryText),
      filled: true,
      fillColor: context.mdInputFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.mdInputBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.mdAccentPurple, width: 1.5),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.mdInputBorder),
      ),
    );
  }
}

class _TopCurveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, size.height * 0.72);
    path.quadraticBezierTo(
      size.width * 0.5,
      size.height * 1.12,
      size.width,
      size.height * 0.72,
    );
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(_TopCurveClipper old) => false;
}
