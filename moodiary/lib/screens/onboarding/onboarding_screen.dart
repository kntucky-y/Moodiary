import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../demo/demo_config.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../theme/moodiary_colors.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../auth/login_screen.dart';

const _slides = [
  (
    title: 'We are here to track your mood journey',
    text: 'Log how you feel and get to know yourself along the way.',
  ),
  (
    title: 'Track how you feel, every day',
    text:
        'Tap a doodle mood, write your thoughts, and understand your '
        'emotional patterns.',
  ),
  (
    title: 'Gain mental clarity',
    text:
        'Mood graphs show what affects your well-being, and a companion helps '
        'you on your journey.',
  ),
];

class OnboardingScreen extends StatefulWidget
    implements LaptopFullPage, LaptopWidePage {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  // Laptops go straight to the form. It stays after a resize, which would
  // otherwise lose what was typed.
  bool _skipSlides = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _skipSlides = _skipSlides || LaptopScope.of(context);
  }

  void _next() {
    if (_page < _slides.length - 1) {
      _show(_page + 1);
    } else {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
  }

  void _show(int page) {
    if (reduceMotion(context)) {
      _controller.jumpToPage(page);
      return;
    }
    unawaited(
      _controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 400),
        curve: kRevealCurve,
      ),
    );
  }

  void _openDemo() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginScreen(startDemo: true)),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_skipSlides) return const LoginScreen();

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: Stack(
                  children: [
                    PageView(
                      controller: _controller,
                      onPageChanged: (i) => setState(() => _page = i),
                      children: const [
                        _WelcomeArt(),
                        _ArtGrid([
                          'assets/star.png',
                          'assets/neutral.png',
                          'assets/bliss.png',
                          'assets/cry.png',
                          'assets/angry.png',
                          'assets/kiss.png',
                        ]),
                        _ArtGrid([
                          'assets/doodle1.png',
                          'assets/doodle2.png',
                          'assets/doodle3.png',
                          'assets/doodle4.png',
                          'assets/doodle5.png',
                          'assets/doodle6.png',
                        ], ink: true),
                      ],
                    ),
                    if (_page > 0)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: IconButton(
                          onPressed: () => _show(_page - 1),
                          tooltip: 'Back',
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * 0.65,
              ),
              child: _buildSheet(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSheet(BuildContext context) {
    final slide = _slides[_page];
    return GlassContainer(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(context.mdRadiusXl),
      ),
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          32,
          24,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              // Keeps the button in place from slide to slide.
              constraints: const BoxConstraints(minHeight: 152),
              child: AnimatedSwitcher(
                duration: reduceMotion(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                layoutBuilder: (current, previous) =>
                    Stack(children: [...previous, ?current]),
                child: Column(
                  key: ValueKey(_page),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        slide.title,
                        style: TextStyle(
                          fontSize: 28,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: context.mdPrimaryText,
                        ),
                      ),
                    ),
                    Text(
                      slide.text,
                      style: laptopMuted(context).copyWith(fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _next,
              child: Text(_page < _slides.length - 1 ? 'Next' : 'Get started'),
            ),
            if (kDemoMode) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _openDemo,
                child: const Text('Skip to the demo account'),
              ),
            ],
            const SizedBox(height: 16),
            _Dots(current: _page),
          ],
        ),
      ),
    );
  }
}

/// The name of the app between floating moods.
class _WelcomeArt extends StatelessWidget {
  const _WelcomeArt();

  @override
  Widget build(BuildContext context) => Center(
    // Short screens scale the drawings down instead of cutting them off.
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Row(
              spacing: 72,
              children: [
                _FloatingImage('assets/sad.png', size: 88),
                _FloatingImage(
                  'assets/confused.png',
                  size: 88,
                  delayFraction: 0.25,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Welcome to', style: laptopMuted(context)),
            Semantics(
              label: 'Moodiary',
              excludeSemantics: true,
              child: const _MoodiaryLogo(),
            ),
            const SizedBox(height: 24),
            const Row(
              spacing: 72,
              children: [
                _FloatingImage('assets/love.png', size: 88, delayFraction: 0.5),
                _FloatingImage(
                  'assets/angry.png',
                  size: 88,
                  delayFraction: 0.75,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _MoodiaryLogo extends StatelessWidget {
  const _MoodiaryLogo();

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: 'mo',
            style: GoogleFonts.lexend(
              fontSize: 44,
              fontWeight: FontWeight.w900,
              color: context.mdPrimaryText,
            ),
          ),
          TextSpan(
            text: 'o',
            style: GoogleFonts.lexend(
              fontSize: 44,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF60A5FA),
            ),
          ),
          TextSpan(
            text: 'd',
            style: GoogleFonts.playfairDisplay(
              fontSize: 44,
              fontWeight: FontWeight.w900,
              color: context.mdPrimaryText,
            ),
          ),
          TextSpan(
            text: 'i',
            style: GoogleFonts.caveat(
              fontSize: 58,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF4ADE80),
            ),
          ),
          TextSpan(
            text: 'a',
            style: GoogleFonts.playfairDisplay(
              fontSize: 44,
              fontWeight: FontWeight.w900,
              color: context.mdPrimaryText,
            ),
          ),
          TextSpan(
            text: 'r',
            style: GoogleFonts.lexend(
              fontSize: 44,
              fontWeight: FontWeight.w900,
              color: const Color(0xFFA076F9),
            ),
          ),
          TextSpan(
            text: 'y',
            style: GoogleFonts.caveat(
              fontSize: 58,
              fontWeight: FontWeight.w700,
              color: context.mdPrimaryText,
            ),
          ),
        ],
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Page ${current + 1} of ${_slides.length}',
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 8,
      children: [
        for (var i = 0; i < _slides.length; i++)
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == current ? context.mdAccentText : null,
              shape: BoxShape.circle,
              border: Border.all(
                color: i == current
                    ? context.mdAccentText
                    : context.mdMutedText,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Six drawings in two rows.
class _ArtGrid extends StatelessWidget {
  const _ArtGrid(this.images, {this.ink = false});

  final List<String> images;
  final bool ink;

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          spacing: 32,
          children: [
            for (var row = 0; row < images.length; row += 3)
              Row(
                spacing: 32,
                children: [
                  for (final path in images.skip(row).take(3))
                    Drawing(asset: path, size: 80, ink: ink),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class _FloatingImage extends StatefulWidget {
  final String path;
  final double size;
  final double delayFraction;
  const _FloatingImage(this.path, {this.size = 80, this.delayFraction = 0});

  @override
  State<_FloatingImage> createState() => _FloatingImageState();
}

class _FloatingImageState extends State<_FloatingImage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _ctrl.stop() : _ctrl.repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) {
        final dy = -10 * sin((_ctrl.value + widget.delayFraction) * 2 * pi);
        return Transform.translate(offset: Offset(0, dy), child: child);
      },
      child: Drawing(asset: widget.path, size: widget.size),
    );
  }
}
