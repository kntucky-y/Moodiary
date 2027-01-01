import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';

/// The app's theme with the laptop look: flat, thin lines, small corners on
/// controls, and purple only as a soft fill.
ThemeData laptopTheme(BuildContext context) {
  final theme = Theme.of(context);
  final small = BorderRadius.circular(context.mdRadiusSm);
  final label = theme.textTheme.bodyMedium?.copyWith(
    fontWeight: FontWeight.w600,
  );

  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: small,
        borderSide: BorderSide(color: color, width: width),
      );

  ButtonStyle button({Color? fill, BorderSide? line}) {
    final text = fill == null ? context.mdPrimaryText : context.mdOnAccentSoft;
    return ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? fill?.withValues(alpha: 0.5)
            : fill ?? Colors.transparent,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? text.withValues(alpha: 0.5)
            : text,
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(width: 2, color: context.mdPrimaryText)
            : line ?? BorderSide.none,
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: small),
      ),
      textStyle: WidgetStatePropertyAll(label),
    );
  }

  return theme.copyWith(
    // Desktop browsers shrink buttons below 44px by default.
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: context.mdScaffold,
    colorScheme: theme.colorScheme.copyWith(
      primary: context.mdPrimaryText,
      onPrimary: context.mdScaffold,
      primaryContainer: context.mdAccentSoft,
      onPrimaryContainer: context.mdOnAccentSoft,
      secondaryContainer: context.mdAccentSoft,
      onSecondaryContainer: context.mdOnAccentSoft,
      outlineVariant: context.mdLine,
      errorContainer: context.mdSurface,
      onErrorContainer: context.mdMutedText,
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(color: context.mdMutedText),
      labelStyle: TextStyle(color: context.mdMutedText),
      helperStyle: TextStyle(color: context.mdMutedText),
      border: field(context.mdMutedText),
      enabledBorder: field(context.mdMutedText),
      focusedBorder: field(context.mdPrimaryText, 2),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: context.mdSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: context.mdLine),
      ),
    ),
    cardTheme: CardThemeData(
      color: context.mdSurface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.mdRadiusLg),
        side: BorderSide(color: context.mdLine),
      ),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      backgroundColor: context.mdSurface,
      selectedColor: context.mdAccentSoft,
      labelStyle: theme.textTheme.bodyMedium?.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? context.mdOnAccentSoft
              : context.mdPrimaryText,
        ),
      ),
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(width: 2, color: context.mdPrimaryText)
            : BorderSide(color: context.mdLine),
      ),
      shape: RoundedRectangleBorder(borderRadius: small),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: button(fill: context.mdAccentSoft),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: button(fill: context.mdAccentSoft),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(line: BorderSide(color: context.mdLine)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: small),
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(width: 2, color: context.mdPrimaryText)
              : null,
        ),
      ),
    ),
    // Floats above the field under a chat or a post, which it would cover.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      width: 400,
      insetPadding: const EdgeInsets.only(bottom: 96),
      shape: RoundedRectangleBorder(borderRadius: small),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: context.mdSurface,
      surfaceTintColor: Colors.transparent,
      iconColor: context.mdMutedText,
      shape: RoundedRectangleBorder(
        borderRadius: small,
        side: BorderSide(color: context.mdLine),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: button()),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll(label),
        side: WidgetStatePropertyAll(BorderSide(color: context.mdLine)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: small),
        ),
      ),
    ),
  );
}
