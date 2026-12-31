import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../theme/moodiary_colors.dart';

/// Asks for the code emailed at sign-up. Pops with the login response once the
/// account is created.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({
    super.key,
    required this.signupId,
    required this.name,
    required this.email,
    required this.password,
  });

  final String signupId;
  final String name;
  final String email;
  final String password;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  static const int _resendCooldownSeconds = 30;

  final _codeController = TextEditingController();
  late String _signupId = widget.signupId;
  String? _error;
  bool _isSubmitting = false;
  bool _isResending = false;
  int _resendSecondsLeft = 0;
  Timer? _resendTimer;

  bool get _isBusy => _isSubmitting || _isResending;

  @override
  void initState() {
    super.initState();
    _startResendCooldown();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    _resendSecondsLeft = _resendCooldownSeconds;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _resendSecondsLeft -= 1);
      if (_resendSecondsLeft == 0) timer.cancel();
    });
  }

  Future<void> _submit() async {
    if (_isBusy || _codeController.text.length != 6) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final data = await AuthService.instance.verifyEmail(
        signupId: _signupId,
        code: _codeController.text,
      );
      if (mounted) Navigator.of(context).pop(data);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _isResending = true;
      _error = null;
    });
    try {
      final data = await AuthService.instance.register(
        name: widget.name,
        email: widget.email,
        password: widget.password,
      );
      if (!mounted) return;
      setState(() {
        _signupId = data['signupId'] as String? ?? _signupId;
        _codeController.clear();
        _startResendCooldown();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New code sent. Use the newest email.')),
      );
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: context.mdScaffold,
      appBar: AppBar(title: const Text('Confirm your email')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'We sent a 6-digit code to ${widget.email}. '
                  'Check your spam folder if you can\'t find it.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.mdSecondaryText,
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _codeController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: TextStyle(
                    fontSize: 24,
                    letterSpacing: 8,
                    color: context.mdPrimaryText,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Code',
                    counterText: '',
                    errorText: _error,
                    errorMaxLines: 3,
                    filled: true,
                    fillColor: context.mdInputFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    onPressed: _isBusy || _codeController.text.length != 6
                        ? null
                        : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : const Text('Create account'),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _isBusy || _resendSecondsLeft > 0 ? null : _resend,
                  child: Text(
                    _isResending
                        ? 'Sending…'
                        : _resendSecondsLeft > 0
                        ? 'Send a new code in ${_resendSecondsLeft}s'
                        : 'Send a new code',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
