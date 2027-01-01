import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/transitions.dart';
import '../../widgets/glass.dart';
import '../app_shell.dart';
import '../profile/mbti_test_screen.dart';

const _companions = [
  _Companion(
    1,
    'Sparky',
    'An energetic and cheerful friend who finds joy in the smallest things. Sparky helps you celebrate your happy moments.',
  ),
  _Companion(
    2,
    'Gloomy Gus',
    'A thoughtful and empathetic soul who understands that it\'s okay to be sad. Gus is a great listener.',
  ),
  _Companion(
    3,
    'Zen',
    'Calm and centered, Zen helps you find your inner peace and focus on the present moment, even when things feel chaotic.',
  ),
  _Companion(
    4,
    'Rory',
    'A fiery but fiercely loyal protector. Rory helps you acknowledge your anger and channel it constructively.',
  ),
  _Companion(
    5,
    'Anxie',
    'A gentle worrier who is always thinking ahead. Anxie reminds you to be kind to yourself during moments of anxiety.',
  ),
  _Companion(
    6,
    'Joy',
    'Pure, bubbly happiness in doodle form. Joy\'s infectious laughter can brighten even the cloudiest of days.',
  ),
  _Companion(
    7,
    'Dreamer',
    'A sleepy and imaginative companion who encourages you to rest and explore the wonderful world of your dreams.',
  ),
  _Companion(
    8,
    'Witty',
    'Clever and quick with a joke, Witty helps you find the humor and absurdity in everyday situations.',
  ),
  _Companion(
    9,
    'Braveheart',
    'Courageous and supportive, Braveheart stands by your side, giving you the strength to face your fears.',
  ),
  _Companion(
    10,
    'Curio',
    'Endlessly inquisitive, Curio encourages you to ask questions and learn something new about yourself and the world.',
  ),
  _Companion(
    11,
    'Grumbles',
    'A bit grumpy on the outside, but secretly a big softy. Grumbles understands that sometimes you just need to vent.',
  ),
  _Companion(
    12,
    'Shylo',
    'A gentle and reserved companion who appreciates quiet moments and the beauty of introversion.',
  ),
];

class _Companion {
  final int id;
  final String name;
  final String description;

  const _Companion(this.id, this.name, this.description);

  String get asset => 'assets/doodle$id.png';
}

class CompanionScreen extends StatelessWidget implements LaptopFullPage {
  final String userName;

  const CompanionScreen({super.key, required this.userName});

  Future<void> _continueLater(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final companionId = prefs.getInt('companion_id') ?? _companions.first.id;
    final companion = _companions.firstWhere(
      (entry) => entry.id == companionId,
      orElse: () => _companions.first,
    );

    await prefs.setInt('companion_id', companion.id);
    await prefs.setString('companion_name', companion.name);

    if (!context.mounted) return;
    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        FadeSlideRoute(
          page: MoodiaryShell(
            userName: userName,
            companionId: companion.id,
            companionName: companion.name,
            initialTab: MoodiaryTab.home,
          ),
        ),
        (_) => false,
      ),
    );
  }

  void _showDetail(BuildContext context, _Companion companion) {
    showGlassDialog(
      context: context,
      builder: (_) => _CompanionModal(companion: companion, userName: userName),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LaptopPage(
      title: 'Choose a companion',
      subtitle: 'Tap one to read its story. You can change it in Profile.',
      actions: [
        if (!(ModalRoute.canPopOf(context) ?? false))
          TextButton(
            onPressed: () => _continueLater(context),
            child: const Text('Choose later'),
          ),
      ],
      children: [
        GridView.extent(
          maxCrossAxisExtent: 200,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final companion in _companions)
              MergeSemantics(
                child: Semantics(
                  button: true,
                  child: TapScale(
                    onTap: () => _showDetail(context, companion),
                    child: GlassContainer(
                      tint: context.mdMoodLight(companion.id % 5),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 12,
                        children: [
                          Flexible(
                            child: Drawing(
                              asset: companion.asset,
                              size: 72,
                              ink: true,
                            ),
                          ),
                          Text(
                            companion.name,
                            textAlign: TextAlign.center,
                            style: laptopStrong(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CompanionModal extends StatelessWidget {
  final _Companion companion;
  final String userName;

  const _CompanionModal({required this.companion, required this.userName});

  Future<void> _choose(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final mbtiLatestType = prefs.getString('mbti_latest_type') ?? '';
    if (mbtiLatestType.isEmpty) {
      if (!context.mounted) return;
      Navigator.of(context).pop();
      await Navigator.of(context).push(
        FadeSlideRoute(
          page: MbtiTestScreen(
            userName: userName,
            requireCompanionSelection: true,
          ),
        ),
      );
      return;
    }

    await prefs.setInt('companion_id', companion.id);
    await prefs.setString('companion_name', companion.name);
    if (context.mounted) {
      unawaited(
        Navigator.of(context).pushAndRemoveUntil(
          FadeSlideRoute(
            page: MoodiaryShell(
              userName: userName,
              companionId: companion.id,
              companionName: companion.name,
              initialTab: MoodiaryTab.home,
            ),
          ),
          (_) => false,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      // Leaves room for both buttons on the smallest phones.
      insetPadding: const EdgeInsets.all(16),
      constraints: const BoxConstraints(maxWidth: 400),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 56,
              backgroundColor: context.mdMoodLight(companion.id % 5),
              child: Drawing(asset: companion.asset, size: 80, ink: true),
            ),
            const SizedBox(height: 16),
            LaptopHeading(companion.name),
            const SizedBox(height: 8),
            Text(
              companion.description,
              textAlign: TextAlign.center,
              style: laptopMuted(context),
            ),
            const SizedBox(height: 24),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _choose(context),
                    child: const Text('Choose'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
