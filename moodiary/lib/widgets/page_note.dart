import 'package:flutter/material.dart';

import '../laptop/laptop_split.dart';
import '../laptop/laptop_widgets.dart';
import 'glass.dart';

/// Stands in for a list that has nothing in it: a drawing, a few words and,
/// when there is one, the next step.
class PageNote extends StatelessWidget {
  const PageNote({
    super.key,
    required this.asset,
    required this.text,
    this.action,
    this.onAction,
  });

  final String asset;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => GlassContainer(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Center(child: Drawing(asset: asset, size: 72)),
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: laptopMuted(context),
          ),
        ),
        if (action case final action?)
          Center(
            child: LaptopButton(
              label: action,
              primary: true,
              onPressed: onAction,
            ),
          ),
      ],
    ),
  );
}

/// Says that a list could not be loaded, so nobody thinks it is empty.
class LoadFailed extends StatelessWidget {
  const LoadFailed({super.key, required this.what, required this.onRetry});

  /// What is missing, such as "your entries".
  final String what;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => PageNote(
    asset: 'assets/confused.png',
    text: 'Could not load $what. Check your connection.',
    action: 'Try again',
    onAction: onRetry,
  );
}
