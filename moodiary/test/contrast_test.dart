import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moodiary/theme/moodiary_colors.dart';

double _contrast(Color a, Color b) {
  final light = [a.computeLuminance(), b.computeLuminance()];
  return (light.reduce(max) + 0.05) / (light.reduce(min) + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('text on glass is easy to read (${brightness.name})', (
      tester,
    ) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Builder(
            builder: (built) {
              context = built;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      void check(String name, Color text, Color fill) => expect(
        _contrast(text, fill),
        greaterThanOrEqualTo(4.5),
        reason: '$name: $text on $fill',
      );

      final moods = [
        for (var mood = -1; mood < 5; mood++) context.mdMoodLight(mood),
      ];
      // Every color the glass can lie on.
      for (final page in [
        context.mdScaffold,
        ...context.mdBackdropLights,
        ...moods,
      ]) {
        final card = Color.alphaBlend(context.mdGlass, page);
        for (final (place, fill) in [
          ('page', page),
          ('card', card),
          ('card in a card', Color.alphaBlend(context.mdSoftFill, card)),
          ('chosen item', Color.alphaBlend(context.mdGlass, card)),
          ('bar', Color.alphaBlend(context.mdFloatingGlass, page)),
          ('dialog', Color.alphaBlend(context.mdDialogGlass, page)),
        ]) {
          check('text on $place', context.mdPrimaryText, fill);
          check('muted text on $place', context.mdMutedText, fill);
        }
        check('accent on card', context.mdAccentText, card);
        check('danger on card', context.mdDanger, card);
      }
      check('button', context.mdOnAccentSoft, context.mdAccentSoft);
      check('delete button', context.mdScaffold, context.mdDanger);
      check('selected', context.mdPrimaryText, context.mdSelected);
      check('field', context.mdMutedText, context.mdSurface);
    });
  }
}
