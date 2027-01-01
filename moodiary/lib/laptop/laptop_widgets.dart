import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import '../widgets/motion.dart';

/// A flat card with a thin border.
class LaptopCard extends StatelessWidget {
  const LaptopCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.mdSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.mdRadiusLg),
        side: BorderSide(color: context.mdLine),
      ),
      child: Padding(padding: const EdgeInsets.all(24), child: child),
    );
  }
}

/// A button that lifts slightly under the pointer. [primary] fills it.
class LaptopButton extends StatefulWidget {
  const LaptopButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  /// Shows a spinner and ignores presses.
  final bool busy;

  @override
  State<LaptopButton> createState() => _LaptopButtonState();
}

class _LaptopButtonState extends State<LaptopButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.primary
        ? context.mdOnAccentSoft
        : context.mdPrimaryText;
    final onPressed = widget.busy ? null : widget.onPressed;
    final lifted = _hovered && onPressed != null && !reduceMotion(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: kRevealCurve,
      transform: Matrix4.translationValues(0, lifted ? -2 : 0, 0),
      child: TextButton(
        onPressed: onPressed,
        onHover: (hovered) => setState(() => _hovered = hovered),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          backgroundColor: WidgetStatePropertyAll(
            widget.primary ? context.mdAccentSoft : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) && !widget.busy
                ? text.withValues(alpha: 0.5)
                : text,
          ),
          textStyle: WidgetStatePropertyAll(
            Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(width: 2, color: context.mdPrimaryText)
                : widget.primary
                ? BorderSide.none
                : BorderSide(color: context.mdLine),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(context.mdRadiusSm),
            ),
          ),
        ),
        child: widget.busy
            ? SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: text),
              )
            : Text(widget.label),
      ),
    );
  }
}

/// One of the app's hand drawings. [ink] marks the black ones, which turn
/// white in the dark theme.
class Drawing extends StatelessWidget {
  const Drawing({
    super.key,
    required this.asset,
    required this.size,
    this.ink = false,
  });

  static const _invert = ColorFilter.matrix([
    -1, 0, 0, 0, 255, //
    0, -1, 0, 0, 255, //
    0, 0, -1, 0, 255, //
    0, 0, 0, 1, 0, //
  ]);

  final String asset;
  final double size;
  final bool ink;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      asset,
      width: size,
      height: size,
      // The files are large; shrinking them first keeps thin lines smooth.
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) => SizedBox.square(
        dimension: size,
        child: Icon(
          Icons.sentiment_satisfied_alt,
          color: context.mdPrimaryText,
        ),
      ),
    );
    return ink && context.isDarkMode
        ? ColorFiltered(colorFilter: _invert, child: image)
        : image;
  }
}

/// The look of text fields on laptops.
InputDecoration laptopField(
  BuildContext context, {
  required String hint,
  Widget? suffixIcon,
}) {
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(context.mdRadiusSm),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: context.mdMutedText),
    filled: true,
    fillColor: context.mdSurface,
    contentPadding: const EdgeInsets.all(16),
    isDense: true,
    border: border(context.mdMutedText),
    enabledBorder: border(context.mdMutedText),
    focusedBorder: border(context.mdPrimaryText, 2),
    suffixIcon: suffixIcon,
  );
}

/// Outlines its child while the keyboard focus around it is on it.
class FocusRing extends StatelessWidget {
  const FocusRing({super.key, this.radius, required this.child});

  final double? radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final focused =
        Focus.of(context).hasFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius ?? context.mdRadiusSm),
        border: Border.all(
          width: 2,
          color: focused ? context.mdPrimaryText : Colors.transparent,
        ),
      ),
      child: child,
    );
  }
}
