import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/moodiary_colors.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import 'laptop_nav.dart';

/// A card with the space a laptop has; phones get a little less.
class LaptopCard extends StatelessWidget {
  const LaptopCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => GlassContainer(
    padding: EdgeInsets.all(LaptopScope.of(context) ? 24 : 16),
    child: child,
  );
}

/// A button that lifts slightly under the pointer and presses in on touch.
/// [primary] fills it. With
/// an [icon], the label becomes its tooltip, and [count] can stand beside it.
class LaptopButton extends StatefulWidget {
  const LaptopButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.count,
    this.primary = false,
    this.busy = false,
  });

  final String label;
  final IconData? icon;
  final int? count;
  final VoidCallback? onPressed;
  final bool primary;

  /// Shows a spinner and ignores presses.
  final bool busy;

  @override
  State<LaptopButton> createState() => _LaptopButtonState();
}

class _LaptopButtonState extends State<LaptopButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.primary
        ? context.mdOnAccentSoft
        : context.mdPrimaryText;
    final onPressed = widget.busy ? null : widget.onPressed;
    final moves = onPressed != null && !reduceMotion(context);
    final pressed = moves && _pressed;
    final lifted = moves && !pressed && _hovered;
    final icon = widget.icon;
    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: kRevealCurve,
      transformAlignment: Alignment.center,
      transform: pressed
          ? Matrix4.diagonal3Values(0.95, 0.95, 1)
          : Matrix4.translationValues(0, lifted ? -2 : 0, 0),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: TextButton(
          onPressed: onPressed,
          onHover: (hovered) => setState(() => _hovered = hovered),
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(
                horizontal: icon == null ? 16 : 12,
                vertical: 12,
              ),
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
              : icon == null
              ? Text(widget.label)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Pop(on: widget.primary, child: Icon(icon, size: 20)),
                    if (widget.count case final count?) RollingCount(count),
                  ],
                ),
        ),
      ),
    );
    return icon == null
        ? button
        : MergeSemantics(
            child: Tooltip(message: widget.label, child: button),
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

/// A small icon with its number, such as likes. [label] is read aloud.
class IconCount extends StatelessWidget {
  const IconCount({
    super.key,
    required this.icon,
    required this.count,
    required this.label,
  });

  final IconData icon;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Icon(icon, size: 16, color: context.mdMutedText),
        Text(
          '$count',
          style: TextStyle(fontSize: 12, color: context.mdMutedText),
        ),
      ],
    ),
  );
}

/// An item of a pop-up menu.
class IconLabel extends StatelessWidget {
  const IconLabel(this.icon, this.label, {super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Icon(icon, size: 20, color: context.mdMutedText),
      Flexible(child: Text(label)),
    ],
  );
}

/// A buddy's picture, or the first letter of their name.
class BuddyAvatar extends StatelessWidget {
  const BuddyAvatar({super.key, required this.name, required this.image});

  final String name;
  final ImageProvider<Object>? image;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CircleAvatar(
      radius: 22,
      backgroundColor: context.mdSelected,
      backgroundImage: image,
      child: image == null
          ? Text(
              name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.mdPrimaryText,
              ),
            )
          : null,
    ),
  );
}

/// The field and button under a chat or a post. Enter sends, and Shift with
/// Enter starts a new line.
class LaptopComposer extends StatelessWidget {
  const LaptopComposer({
    super.key,
    required this.controller,
    required this.hint,
    required this.button,
    required this.onSend,
    this.onChanged,
    this.maxLength,
    this.busy = false,
  });

  final TextEditingController controller;
  final String hint;
  final String button;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  final bool busy;

  void _enter() {
    // While a word is being composed, Enter only accepts that word.
    if (!busy && !controller.value.isComposingRangeValid) onSend();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: LaptopScope.of(context)
          ? Border(top: BorderSide(color: context.mdLine))
          : null,
    ),
    child: Padding(
      padding: LaptopScope.of(context)
          ? const EdgeInsets.symmetric(horizontal: 32, vertical: 16)
          : EdgeInsets.fromLTRB(
              16,
              8,
              16,
              MediaQuery.paddingOf(context).bottom + 12,
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 12,
        children: [
          Expanded(
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.enter): _enter,
                const SingleActivator(LogicalKeyboardKey.numpadEnter): _enter,
              },
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                minLines: 1,
                maxLines: 4,
                maxLength: maxLength,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(fontSize: 14, color: context.mdPrimaryText),
                decoration: laptopField(
                  context,
                  hint: hint,
                ).copyWith(counterText: ''),
              ),
            ),
          ),
          // Level with the middle of a field that has one line.
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: LaptopButton(
              label: button,
              icon: Icons.send_rounded,
              primary: true,
              busy: busy,
              onPressed: onSend,
            ),
          ),
        ],
      ),
    ),
  );
}

/// A mood face to choose. [label] is its tooltip.
class FaceChoice extends StatelessWidget {
  const FaceChoice({
    super.key,
    required this.asset,
    required this.label,
    required this.selected,
    required this.onTap,
    this.stepBack = false,
    this.size = 36,
  });

  final String asset;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// True while another face is chosen.
  final bool stepBack;
  final double size;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(context.mdRadiusSm);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: corners,
          focusColor: Colors.transparent,
          child: FocusRing(
            child: Ink(
              decoration: BoxDecoration(
                color: selected ? context.mdSelected : null,
                borderRadius: corners,
                border: Border.all(
                  color: selected ? context.mdMutedText : Colors.transparent,
                ),
              ),
              padding: const EdgeInsets.all(4),
              child: MoodFace(
                asset: asset,
                size: size,
                chosen: selected,
                stepBack: stepBack,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A mood's face: it bounces when chosen, and steps back for another one.
class MoodFace extends StatelessWidget {
  const MoodFace({
    super.key,
    required this.asset,
    required this.size,
    required this.chosen,
    required this.stepBack,
  });

  final String asset;
  final double size;
  final bool chosen;
  final bool stepBack;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: stepBack ? 0.84 : 1,
    duration: reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 250),
    curve: kRevealCurve,
    child: Pop(
      on: chosen,
      child: Drawing(asset: asset, size: size),
    ),
  );
}

/// Asks about unsaved changes: true saves, false discards, null stays.
Future<bool?> askToSave(BuildContext context, String title) =>
    showGlassDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: const Text('It has changes that are not saved yet.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
