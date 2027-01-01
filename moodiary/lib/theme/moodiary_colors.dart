import 'package:flutter/material.dart';

extension MoodiaryColors on BuildContext {
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;

  Color _pick(int light, int dark) => Color(isDarkMode ? dark : light);

  // The page and the soft colors behind it.
  Color get mdScaffold => _pick(0xFFF6F4FB, 0xFF14131F);
  List<Color> get mdBackdropLights => [
    _pick(0xFFFBDCE8, 0xFF3A2440),
    _pick(0xFFCFE4FB, 0xFF1D3050),
  ];

  /// The light for a mood from 0 to 4; lavender when none is saved.
  Color mdMoodLight(int? mood) => switch (mood) {
    0 => _pick(0xFFFAC9CD, 0xFF3F1F29),
    1 => _pick(0xFFBFD9F8, 0xFF1A334C),
    2 => _pick(0xFFFBE6AE, 0xFF3B301A),
    3 => _pick(0xFFC4EBCF, 0xFF19372D),
    4 => _pick(0xFFDFC6FB, 0xFF392656),
    _ => _pick(0xFFD9CBFA, 0xFF2C234B),
  };

  // Text.
  Color get mdPrimaryText => _pick(0xFF1A1A2E, 0xFFF1EFF8);
  Color get mdMutedText => _pick(0xFF555465, 0xFFC0BDD2);
  Color get mdAccentText => _pick(0xFF6744BD, 0xFFC7B5F5);
  Color get mdDanger => _pick(0xFFB3363E, 0xFFF2A3A6);

  // Fills. Lavender is only ever a fill, with [mdOnAccentSoft] on top.
  Color get mdSurface => _pick(0xFFFFFFFF, 0xFF1F1D2E);
  Color get mdSoftSurface => _pick(0xFFEFEBF8, 0xFF2B283D);
  Color get mdSoftFill => _pick(0x0F4B2E91, 0x10FFFFFF);
  Color get mdAccentSoft => _pick(0xFFD9CBFA, 0xFFB9A3EE);
  Color get mdOnAccentSoft => const Color(0xFF1A1A2E);
  Color get mdSelected => _pick(0xFFE4DAFB, 0xFF433763);
  Color get mdLine => _pick(0x1F3B2D66, 0x1FFFFFFF);

  // Glass.
  Color get mdGlass => _pick(0xB8FFFFFF, 0x12FFFFFF);
  Color get mdFloatingGlass => _pick(0xBFFFFFFF, 0xB8242135);
  Color get mdDialogGlass => _pick(0xD9FFFFFF, 0xD1242135);
  Color get mdGlassEdge => _pick(0xFFFFFFFF, 0x3DFFFFFF);
  Color get mdGlassEdgeDim => _pick(0x73FFFFFF, 0x0FFFFFFF);
  Color get mdOverlayBarrier => _pick(0x331A1A2E, 0x66000000);

  double get mdRadiusSm => 12;
  double get mdRadiusMd => 16;
  double get mdRadiusLg => 20;
  double get mdRadiusXl => 24;
}

/// Names that pages without the new look still use.
extension OldMoodiaryColors on BuildContext {
  Color get mdSecondarySurface => mdSoftSurface;
  Color get mdCardGlow => mdLine;
  Color get mdSecondaryText => mdMutedText;
  Color get mdInputFill => mdSurface;
  Color get mdInputBorder => mdMutedText;
  Color get mdAccentPurple => mdAccentText;
  Color get mdGlassSurface => mdGlass;
  Color get mdGlassSurfaceStrong => mdGlass;
  Color get mdGlassBorder => mdLine;
  double get mdGlassBlurSmall => 8;
  double get mdGlassBlurMedium => 18;
  double get mdGlassBlurLarge => 24;
  Gradient get mdGlassHeroGradient =>
      LinearGradient(colors: [mdSoftSurface, mdGlass]);
}
