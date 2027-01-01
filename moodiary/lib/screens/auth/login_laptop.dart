part of 'login_screen.dart';

/// The login and sign-up form.
class _LoginForm extends StatelessWidget {
  const _LoginForm({required this.login});

  final _LoginScreenState login;

  @override
  Widget build(BuildContext context) {
    final isLogin = login._isLogin;
    final obscured = isLogin
        ? login._obscurePassword
        : login._obscurePasswordSignup;
    final text = TextStyle(fontSize: 14, color: context.mdPrimaryText);
    final muted = text.copyWith(color: context.mdMutedText);
    final error = login._error;

    return WelcomeFrame(
      title: isLogin ? 'Welcome back' : 'Create your account',
      children: [
        if (kDemoMode && isLogin) ...[
          DemoAccountCard(onUse: login._useDemoAccount, busy: login._isLoading),
          const SizedBox(height: 24),
        ],
        if (kGoogleSignIn) ...[
          Center(
            child: GoogleButton(
              // The form's width inside its card and page padding.
              width: min(MediaQuery.sizeOf(context).width - 72, 400),
              onToken: login._signInWithGoogle,
            ),
          ),
          const SizedBox(height: 16),
          Text('or use your email', textAlign: TextAlign.center, style: muted),
          const SizedBox(height: 16),
        ],
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isLogin) ...[
                _Labeled(
                  label: 'Name',
                  child: TextField(
                    controller: login._nameController,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    style: text,
                    decoration: laptopField(context, hint: 'Enter your name'),
                  ),
                ),
                const SizedBox(height: 24),
              ],
              _Labeled(
                label: 'Email',
                child: TextField(
                  controller: login._emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  style: text,
                  decoration: laptopField(context, hint: 'Enter your email'),
                ),
              ),
              const SizedBox(height: 24),
              _Labeled(
                label: 'Password',
                child: TextField(
                  controller: login._passwordController,
                  obscureText: obscured,
                  autofillHints: [
                    isLogin
                        ? AutofillHints.password
                        : AutofillHints.newPassword,
                  ],
                  onSubmitted: (_) => login._submit(),
                  style: text,
                  decoration: laptopField(
                    context,
                    hint: isLogin ? 'Enter your password' : 'Create a password',
                    suffixIcon: IconButton(
                      onPressed: login._togglePassword,
                      tooltip: obscured ? 'Show password' : 'Hide password',
                      color: context.mdMutedText,
                      icon: Icon(
                        obscured
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: text.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
        const SizedBox(height: 24),
        LaptopButton(
          label: isLogin ? 'Log in' : 'Sign up',
          primary: true,
          busy: login._isLoading,
          onPressed: login._submit,
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (isLogin)
              TextButton(
                onPressed: login._showForgotPasswordSheet,
                child: const Text('Forgot password?'),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isLogin ? 'New here?' : 'Already have an account?',
                  style: muted,
                ),
                TextButton(
                  onPressed: login._switchForm,
                  child: Text(isLogin ? 'Sign up' : 'Log in'),
                ),
              ],
            ),
          ],
        ),
        if (!isLogin || kGoogleSignIn) ...[
          const SizedBox(height: 16),
          login._buildLegalNotice(context.mdMutedText),
        ],
      ],
    );
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          ExcludeSemantics(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.mdPrimaryText,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
