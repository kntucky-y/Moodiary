import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/local_notifications_service.dart';
import '../../services/push_notifications_service.dart';
import '../../services/realtime_notifications.dart';
import '../../services/session_store.dart';
import '../../services/theme_controller.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/avatar_utils.dart';
import '../../utils/in_app_notifications.dart';
import '../../utils/transitions.dart';
import '../../utils/user_cache.dart';
import '../../widgets/glass.dart';
import '../../widgets/google_button.dart';
import '../app_shell.dart';
import '../onboarding/onboarding_screen.dart';

enum AccountSection {
  password('Password and security'),
  people('Blocked and muted people'),
  delete('Delete account');

  const AccountSection(this.title);

  final String title;
}

/// One part of the account at a time, opened from Settings.
class AccountManagementScreen extends StatefulWidget implements LaptopWidePage {
  const AccountManagementScreen({super.key, required this.section});

  final AccountSection section;

  @override
  State<AccountManagementScreen> createState() =>
      _AccountManagementScreenState();
}

class _AccountManagementScreenState extends State<AccountManagementScreen> {
  String _userId = '';
  String _authToken = '';
  bool _isReady = false;
  bool _loadingSafetyLists = false;
  List<Map<String, dynamic>> _blockedUsers = const [];
  List<Map<String, dynamic>> _mutedUsers = const [];

  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isChangingPassword = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    _userId = await SessionStore.instance.readUserId() ?? '';
    _authToken = await SessionStore.instance.readToken() ?? '';
    if (!mounted) return;
    setState(() => _isReady = true);
    if (widget.section == AccountSection.people) await _loadSafetyLists();
  }

  Future<void> _loadSafetyLists() async {
    if (_userId.isEmpty || _authToken.isEmpty) return;
    setState(() => _loadingSafetyLists = true);
    try {
      final results = await Future.wait<dynamic>([
        AuthService.instance.getBlockedUsers(
          userId: _userId,
          authToken: _authToken,
        ),
        AuthService.instance.getMutedUsers(
          userId: _userId,
          authToken: _authToken,
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _blockedUsers = (results[0] as List<Map<String, dynamic>>);
        _mutedUsers = (results[1] as List<Map<String, dynamic>>);
      });
    } catch (e) {
      if (!mounted) return;
      showProblem(
        plainReason(e, 'Could not load these lists.'),
        retry: _loadSafetyLists,
      );
    } finally {
      if (mounted) setState(() => _loadingSafetyLists = false);
    }
  }

  Future<void> _unblockUser(String targetUserId) async {
    if (!_isReady) return;
    try {
      await AuthService.instance.unblockUser(
        userId: _userId,
        authToken: _authToken,
        targetUserId: targetUserId,
      );
      await _loadSafetyLists();
      showDone('Unblocked.');
    } catch (e) {
      showProblem(plainReason(e, 'Could not unblock them. Please try again.'));
    }
  }

  Future<void> _unmuteUser(String targetUserId) async {
    if (!_isReady) return;
    try {
      await AuthService.instance.unmuteUser(
        userId: _userId,
        authToken: _authToken,
        targetUserId: targetUserId,
      );
      await _loadSafetyLists();
      showDone('Unmuted.');
    } catch (e) {
      showProblem(plainReason(e, 'Could not unmute them. Please try again.'));
    }
  }

  Future<void> _changePassword() async {
    // Validation
    if (_currentPasswordController.text.isEmpty) {
      showProblem('Enter your current password.');
      return;
    }

    if (_newPasswordController.text.isEmpty) {
      showProblem('Enter a new password.');
      return;
    }

    if (_newPasswordController.text.length < 8) {
      showProblem('The new password needs at least 8 characters.');
      return;
    }

    if (_newPasswordController.text != _confirmPasswordController.text) {
      showProblem('The new passwords do not match.');
      return;
    }

    setState(() {
      _isChangingPassword = true;
    });

    try {
      final updated = await AuthService.instance.updateUserProfile(
        userId: _userId,
        authToken: _authToken,
        currentPassword: _currentPasswordController.text,
        newPassword: _newPasswordController.text,
      );

      if (mounted) {
        showDone('Password changed.');
        _currentPasswordController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();
      }

      final newToken = updated['token'] as String?;
      if (newToken != null) await _continueWithToken(newToken);
    } catch (e) {
      if (mounted) {
        showProblem(
          plainReason(e, 'Could not change your password. Please try again.'),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isChangingPassword = false;
        });
      }
    }
  }

  /// The server ends every session on a password change and sends this device a
  /// new token. The open tabs hold the old one, so they are rebuilt.
  Future<void> _continueWithToken(String token) async {
    await SessionStore.instance.setToken(token);
    _authToken = token;
    unawaited(RealtimeNotifications.instance.ensureConnected(token: token));
    unawaited(
      PushNotificationsService.instance
          .syncWithAuthToken(token)
          .catchError((_) {}),
    );

    final prefs = await SharedPreferences.getInstance();
    final companionId = prefs.getInt('companion_id');
    final companionName = prefs.getString('companion_name');
    if (!mounted || companionId == null || companionName == null) return;
    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        FadeSlideRoute(
          page: MoodiaryShell(
            userName: prefs.getString('user_name') ?? 'Friend',
            companionId: companionId,
            companionName: companionName,
          ),
        ),
        (_) => false,
      ),
    );
  }

  Future<void> _deleteAccount() async {
    if (!mounted) return;
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'Everything in it is deleted for good. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.mdDanger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed != true) return;

    final proof = await showGlassDialog<_DeleteProof>(
      context: context,
      builder: (context) => _PasswordConfirmDialog(),
    );

    if (!mounted) return;
    if (proof == null || (proof.password?.isEmpty ?? false)) return;

    try {
      await AuthService.instance.deleteAccount(
        userId: _userId,
        authToken: _authToken,
        password: proof.password,
        googleToken: proof.googleToken,
      );

      if (mounted) {
        final prefs = await SharedPreferences.getInstance();
        await UserCache.clear(prefs);
        await SessionStore.instance.clearSession();
        await prefs.remove('user_name');
        await prefs.remove('last_user_id');
        await prefs.remove('user_avatar_url');
        await prefs.remove('mbti_latest_type');
        RealtimeNotifications.instance.disconnect();
        await ThemeController.instance.resetToDefault();
        await LocalNotificationsService.instance.cancelAllScheduled();

        if (mounted) {
          unawaited(
            Navigator.of(context).pushAndRemoveUntil(
              FadeSlideRoute(page: const OnboardingScreen()),
              (_) => false,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        showProblem(
          plainReason(e, 'Could not delete your account. Please try again.'),
        );
      }
    }
  }

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LaptopPage(
    title: widget.section.title,
    actions: [
      if (widget.section == AccountSection.people)
        IconButton(
          onPressed: _loadingSafetyLists ? null : _loadSafetyLists,
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh_rounded),
        ),
    ],
    children: switch (widget.section) {
      AccountSection.password => [_buildPassword()],
      AccountSection.people => [
        _buildPeople(
          'Blocked',
          _blockedUsers,
          'You have not blocked anyone.',
          'Unblock',
          Icons.lock_open_rounded,
          _unblockUser,
        ),
        const SizedBox(height: 24),
        _buildPeople(
          'Muted',
          _mutedUsers,
          'You have not muted anyone.',
          'Unmute',
          Icons.volume_up_outlined,
          _unmuteUser,
        ),
      ],
      AccountSection.delete => [_buildDelete()],
    },
  );

  Widget _buildPassword() => LaptopCard(
    child: AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PasswordField(
            controller: _currentPasswordController,
            label: 'Current password',
            autofillHint: AutofillHints.password,
          ),
          const SizedBox(height: 16),
          _PasswordField(
            controller: _newPasswordController,
            label: 'New password',
            helper: 'At least 8 characters',
            autofillHint: AutofillHints.newPassword,
          ),
          const SizedBox(height: 16),
          _PasswordField(
            controller: _confirmPasswordController,
            label: 'Repeat the new password',
            autofillHint: AutofillHints.newPassword,
          ),
          const SizedBox(height: 24),
          LaptopButton(
            label: 'Change password',
            primary: true,
            busy: _isChangingPassword,
            onPressed: _changePassword,
          ),
        ],
      ),
    ),
  );

  Widget _buildPeople(
    String title,
    List<Map<String, dynamic>> people,
    String nobody,
    String label,
    IconData icon,
    Future<void> Function(String id) allowAgain,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
        child: LaptopHeading(title),
      ),
      GlassContainer(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            if (people.isEmpty)
              ListTile(
                title: Text(
                  _loadingSafetyLists ? 'Loading...' : nobody,
                  style: laptopMuted(context),
                ),
              ),
            for (final (index, user) in people.indexed) ...[
              if (index > 0) const Divider(height: 1),
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                leading: BuddyAvatar(
                  name: (user['name'] as String?) ?? 'User',
                  image: avatarImageProvider(user['avatarUrl'] as String?),
                ),
                title: Text((user['name'] as String?) ?? 'User'),
                trailing: IconButton(
                  onPressed: () =>
                      allowAgain((user['_id'] ?? user['id']).toString()),
                  tooltip: '$label ${(user['name'] as String?) ?? 'user'}',
                  icon: Icon(icon, size: 20),
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );

  Widget _buildDelete() => LaptopCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LaptopHeading('This cannot be undone'),
        const SizedBox(height: 8),
        Text(
          'Your profile, moods, journal, posts, comments and chats are '
          'deleted for good.',
          style: laptopMuted(context),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _deleteAccount,
          style: FilledButton.styleFrom(
            backgroundColor: context.mdDanger,
            foregroundColor: context.mdScaffold,
          ),
          child: const Text('Delete my account'),
        ),
      ],
    ),
  );
}

/// A password that can be shown.
class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.label,
    required this.autofillHint,
    this.helper,
  });

  final TextEditingController controller;
  final String label;
  final String autofillHint;
  final String? helper;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    obscureText: !_shown,
    autofillHints: [widget.autofillHint],
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.helper,
      suffixIcon: IconButton(
        onPressed: () => setState(() => _shown = !_shown),
        tooltip: _shown ? 'Hide password' : 'Show password',
        icon: Icon(
          _shown ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          size: 20,
        ),
      ),
    ),
  );
}

typedef _DeleteProof = ({String? password, String? googleToken});

class _PasswordConfirmDialog extends StatefulWidget {
  @override
  State<_PasswordConfirmDialog> createState() => _PasswordConfirmDialogState();
}

class _PasswordConfirmDialogState extends State<_PasswordConfirmDialog> {
  final _passwordController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        kGoogleSignIn ? 'Confirm it is you' : 'Confirm your password',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PasswordField(
            controller: _passwordController,
            label: 'Your password',
            autofillHint: AutofillHints.password,
          ),
          if (kGoogleSignIn) ...[
            const SizedBox(height: 16),
            const Text('or'),
            const SizedBox(height: 16),
            GoogleButton(
              width: 240,
              onToken: (token) => Navigator.pop<_DeleteProof>(context, (
                password: null,
                googleToken: token,
              )),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop<_DeleteProof>(context, (
            password: _passwordController.text,
            googleToken: null,
          )),
          child: const Text('Confirm'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }
}
