import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import '../widgets/motion.dart';

/// The look of every control: thin lines, small corners, and lavender only as
/// a soft fill.
ThemeData moodiaryTheme(BuildContext context) {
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

  // The label presses in on touch.
  Widget press(BuildContext context, Set<WidgetState> states, Widget? child) =>
      AnimatedScale(
        scale: states.contains(WidgetState.pressed) && !reduceMotion(context)
            ? 0.92
            : 1,
        duration: const Duration(milliseconds: 150),
        curve: kRevealCurve,
        child: child,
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
      foregroundBuilder: press,
    );
  }

  return theme.copyWith(
    // Desktop browsers shrink buttons below 44px by default.
    visualDensity: VisualDensity.standard,
    // The backdrop shows through every page.
    scaffoldBackgroundColor: Colors.transparent,
    // Shows through chips and behind open dropdowns.
    canvasColor: context.mdSurface,
    textTheme: theme.textTheme.apply(
      bodyColor: context.mdPrimaryText,
      displayColor: context.mdPrimaryText,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: context.mdAccentText,
      selectionColor: context.mdAccentSoft.withValues(alpha: 0.5),
      selectionHandleColor: context.mdAccentText,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: context.mdAccentText,
      linearTrackColor: context.mdSoftFill,
    ),
    dividerTheme: DividerThemeData(color: context.mdLine, thickness: 1),
    listTileTheme: ListTileThemeData(
      iconColor: context.mdPrimaryText,
      textColor: context.mdPrimaryText,
      subtitleTextStyle: theme.textTheme.bodyMedium?.copyWith(
        color: context.mdMutedText,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? context.mdOnAccentSoft
            : context.mdMutedText,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? context.mdAccentSoft
            : context.mdSoftFill,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? context.mdAccentSoft
            : context.mdMutedText,
      ),
    ),
    colorScheme: theme.colorScheme.copyWith(
      primary: context.mdPrimaryText,
      onPrimary: context.mdScaffold,
      primaryContainer: context.mdAccentSoft,
      onPrimaryContainer: context.mdOnAccentSoft,
      secondaryContainer: context.mdAccentSoft,
      onSecondaryContainer: context.mdOnAccentSoft,
      surface: context.mdSurface,
      onSurface: context.mdPrimaryText,
      onSurfaceVariant: context.mdMutedText,
      outline: context.mdMutedText,
      outlineVariant: context.mdLine,
      error: context.mdDanger,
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
      // See-through, as showGlassDialog blurs the page behind it.
      backgroundColor: reduceMotion(context)
          ? context.mdSurface
          : context.mdDialogGlass,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: context.mdPrimaryText,
      ),
      contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
        height: 1.5,
        color: context.mdMutedText,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.mdRadiusXl),
        side: BorderSide(color: context.mdGlassEdge),
      ),
    ),
    cardTheme: CardThemeData(
      color: context.mdGlass,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.mdRadiusLg),
        side: BorderSide(color: context.mdLine),
      ),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      backgroundColor: context.mdSoftFill,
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
      // At least 44 tall with the label.
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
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
        foregroundBuilder: press,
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
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? context.mdSelected
              : context.mdGlass,
        ),
        foregroundColor: WidgetStatePropertyAll(context.mdPrimaryText),
        side: WidgetStatePropertyAll(BorderSide(color: context.mdLine)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: small),
        ),
      ),
    ),
  );
}
