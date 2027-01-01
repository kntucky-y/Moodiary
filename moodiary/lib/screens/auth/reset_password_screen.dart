import 'dart:async';

import 'package:flutter/material.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/welcome_frame.dart';
import '../../services/auth_service.dart';
import '../../widgets/code_field.dart';

class ResetPasswordScreen extends StatefulWidget
    implements LaptopFullPage, LaptopWidePage {
  const ResetPasswordScreen({super.key, this.initialEmail, this.initialToken});

  final String? initialEmail;
  final String? initialToken;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _passwordFocusNode = FocusNode();

  final _codeController = TextEditingController();

  bool _isSubmitting = false;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _isEmailLocked = false;
  bool _isResending = false;
  int _resendSecondsLeft = 0;
  Timer? _resendTimer;

  static const int _resendCooldownSeconds = 30;

  @override
  void initState() {
    super.initState();
    if ((widget.initialEmail ?? '').isNotEmpty) {
      _emailController.text = widget.initialEmail!;
      _isEmailLocked = true;
    }
    if ((widget.initialToken ?? '').isNotEmpty) {
      _applyToken(widget.initialToken!);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _passwordFocusNode.dispose();
    _resendTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  bool get _isOtpComplete => _codeController.text.length == CodeField.length;

  void _applyToken(String token) {
    final trimmed = token.trim();
    if (trimmed.length != CodeField.length) return;

    _codeController.text = trimmed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _passwordFocusNode.requestFocus();
      }
    });
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSecondsLeft = _resendCooldownSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _resendSecondsLeft = 0);
      } else {
        setState(() => _resendSecondsLeft -= 1);
      }
    });
  }

  Future<void> _handleResendCode() async {
    if (_resendSecondsLeft > 0 || _isResending) return;

    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showSnack('Please enter your email to resend the code');
      return;
    }

    setState(() => _isResending = true);
    try {
      final message = await AuthService.instance.requestPasswordReset(
        email: email,
      );
      if (!mounted) return;
      _showSnack(message);
      _startResendCooldown();
    } on AuthException catch (err) {
      _showSnack(err.message);
    } catch (_) {
      _showSnack('Unable to resend the code right now');
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  Future<void> _handleReset() async {
    final email = _emailController.text.trim();
    final token = _codeController.text;
    final password = _passwordController.text.trim();
    final confirm = _confirmController.text.trim();

    if (token.isEmpty || password.isEmpty || confirm.isEmpty) {
      _showSnack('Please fill in all fields');
      return;
    }

    if (token.length != 6) {
      _showSnack('Enter the 6-digit verification code');
      return;
    }

    if (token.length == 6 && email.isEmpty) {
      _showSnack('Email is required for the verification code flow');
      return;
    }

    if (password != confirm) {
      _showSnack('Passwords do not match');
      return;
    }

    if (password.length < 8) {
      _showSnack('Password must be at least 8 characters long');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await AuthService.instance.resetPassword(
        email: email.isEmpty ? null : email,
        token: token,
        password: password,
      );
      if (!mounted) return;
      _showSnack('Password updated successfully');
      Navigator.of(context).pop();
    } on AuthException catch (err) {
      _showSnack(err.message);
    } catch (_) {
      _showSnack('Unable to reset password right now');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final laptop = LaptopScope.of(context);
    final theme = Theme.of(context);
    final form = [
      TextField(
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        readOnly: _isEmailLocked,
        decoration: const InputDecoration(
          labelText: 'Email',
          helperText: 'Use the same email that received the code',
        ),
      ),
      const SizedBox(height: 24),
      Text('Verification code', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Text(
        'Enter the 6-digit code from your email',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 16),
      CodeField(
        controller: _codeController,
        onChanged: (_) {
          setState(() {});
          if (_isOtpComplete) _passwordFocusNode.requestFocus();
        },
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton(
            onPressed: _resendSecondsLeft > 0 || _isResending
                ? null
                : _handleResendCode,
            child: _isResending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Resend code'),
          ),
          if (_resendSecondsLeft > 0)
            Text(
              'Resend in ${_resendSecondsLeft}s',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
      const SizedBox(height: 24),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: _isOtpComplete
            ? Column(
                key: const ValueKey('password-fields'),
                children: [
                  TextField(
                    controller: _passwordController,
                    focusNode: _passwordFocusNode,
                    obscureText: _obscureNewPassword,
                    decoration: InputDecoration(
                      labelText: 'New password',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureNewPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscureNewPassword = !_obscureNewPassword,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _confirmController,
                    obscureText: _obscureConfirmPassword,
                    decoration: InputDecoration(
                      labelText: 'Confirm password',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscureConfirmPassword =
                              !_obscureConfirmPassword,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : const SizedBox.shrink(),
      ),
      const SizedBox(height: 32),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _isSubmitting || !_isOtpComplete ? null : _handleReset,
          child: _isSubmitting
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Update password'),
        ),
      ),
    ];

    if (laptop) {
      return WelcomeFrame(
        title: 'Reset password',
        onBack: Navigator.of(context).canPop()
            ? () => Navigator.of(context).pop()
            : null,
        children: form,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ListView(children: form),
        ),
      ),
    );
  }
}
