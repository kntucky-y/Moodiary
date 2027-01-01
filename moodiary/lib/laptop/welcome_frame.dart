import 'package:flutter/material.dart';

import '../services/theme_controller.dart';
import '../theme/moodiary_colors.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/phone_header.dart';
import 'laptop_nav.dart';
import 'laptop_widgets.dart';

/// A form beside what Moodiary is, or by itself on phones. Used by login,
/// sign-up, the email code and password reset.
class WelcomeFrame extends StatelessWidget {
  const WelcomeFrame({
    super.key,
    required this.title,
    required this.children,
    this.onBack,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    if (!LaptopScope.of(context)) return _buildPhone(context);

    final roomy = LaptopScope.roomyOf(context);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _Message(padding: roomy ? 80 : 48)),
          SizedBox(
            width: roomy ? 560 : 480,
            child: Material(
              color: context.mdSurface,
              shape: Border(left: BorderSide(color: context.mdLine)),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: SizedBox(
                    width: 400,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (onBack != null) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: LaptopButton(
                              label: 'Back',
                              icon: Icons.arrow_back_rounded,
                              onPressed: onBack,
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 24,
                              height: 1.4,
                              fontWeight: FontWeight.w600,
                              color: context.mdPrimaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        ...children,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhone(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: PhoneHeader(title: title, onBack: onBack),
    body: Builder(
      builder: (context) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: phonePagePadding(context),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: GlassContainer(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.padding});

  final double padding;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkMode;
    final muted = TextStyle(
      fontSize: 16,
      height: 1.6,
      color: context.mdMutedText,
    );
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: 48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 32,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Moodiary',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: context.mdPrimaryText,
                        ),
                      ),
                    ),
                    LaptopButton(
                      label: dark ? 'Light mode' : 'Dark mode',
                      icon: dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      onPressed: () =>
                          ThemeController.instance.toggleDark(!dark),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 576),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 16,
                    children: [
                      Reveal(
                        id: 'welcome-title',
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Log how you feel, write it down, and see your '
                            'patterns.',
                            style: TextStyle(
                              fontSize: 44,
                              height: 1.15,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.5,
                              color: context.mdPrimaryText,
                            ),
                          ),
                        ),
                      ),
                      Reveal(
                        id: 'welcome-text',
                        child: Text(
                          'Log a mood, chat with an AI companion or message a '
                          'friend.',
                          style: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 24,
                  children: [
                    const Reveal(
                      id: 'welcome-faces',
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          spacing: 32,
                          children: [
                            Drawing(asset: 'assets/terrible.png', size: 72),
                            Drawing(asset: 'assets/bad.png', size: 72),
                            Drawing(asset: 'assets/okay.png', size: 72),
                            Drawing(asset: 'assets/good.png', size: 72),
                            Drawing(asset: 'assets/excellent.png', size: 72),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      'Moodiary is a student project, not a medical service.',
                      style: muted.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
