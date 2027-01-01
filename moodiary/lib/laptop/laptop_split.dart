import 'package:flutter/material.dart';

import '../theme/moodiary_colors.dart';
import '../widgets/motion.dart';
import 'laptop_nav.dart';
import 'laptop_widgets.dart';

/// A section's list with the chosen item open beside it.
class LaptopSplit extends StatelessWidget {
  const LaptopSplit({
    super.key,
    required this.title,
    required this.actions,
    required this.list,
    required this.hint,
    required this.detailKey,
    required this.detail,
  });

  final String title;
  final List<Widget> actions;
  final Widget list;

  /// Shown while nothing is open.
  final String hint;

  /// Changes with the open item, which then fades in.
  final Object? detailKey;
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final roomy = LaptopScope.roomyOf(context);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: roomy ? 400 : 352,
            child: FocusTraversalGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(32, 24, roomy ? 32 : 24, 16),
                    child: Row(
                      spacing: 4,
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                color: context.mdPrimaryText,
                              ),
                            ),
                          ),
                        ),
                        ...actions,
                      ],
                    ),
                  ),
                  Expanded(child: list),
                ],
              ),
            ),
          ),
          Expanded(
            child: FocusTraversalGroup(
              child: Material(
                color: context.mdGlass,
                shape: Border(left: BorderSide(color: context.mdLine)),
                child: detail == null
                    ? Center(child: Text(hint, style: laptopMuted(context)))
                    : TweenAnimationBuilder<double>(
                        key: ValueKey(detailKey),
                        tween: Tween(begin: 0, end: 1),
                        duration: reduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        curve: kRevealCurve,
                        builder: (context, shown, child) =>
                            Opacity(opacity: shown, child: child),
                        child: detail,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One item of a [LaptopSplit]'s list.
class LaptopListItem extends StatelessWidget {
  const LaptopListItem({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Phones set the items in one card, whose corners they follow.
    final corners = BorderRadius.circular(
      LaptopScope.of(context) ? context.mdRadiusMd : context.mdRadiusLg,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: LaptopScope.of(context) ? 4 : 0),
      child: Semantics(
        button: onTap != null,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: corners,
          focusColor: Colors.transparent,
          child: FocusRing(
            radius: context.mdRadiusMd,
            child: Ink(
              decoration: BoxDecoration(
                color: selected ? context.mdGlass : null,
                borderRadius: corners,
                border: Border.all(
                  color: selected ? context.mdLine : Colors.transparent,
                ),
              ),
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// An item of a list in one card, with a line above all but the [first].
class LinedItem extends StatelessWidget {
  const LinedItem({super.key, required this.first, required this.child});

  final bool first;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!first) const Divider(height: 1, indent: 16, endIndent: 16),
      child,
    ],
  );
}

TextStyle laptopStrong(BuildContext context) => TextStyle(
  fontSize: 14,
  height: 1.5,
  fontWeight: FontWeight.w600,
  color: context.mdPrimaryText,
);

TextStyle laptopMuted(BuildContext context) =>
    TextStyle(fontSize: 14, height: 1.5, color: context.mdMutedText);

/// How long ago something happened, as short as "5m", "2h" or "3d".
String shortAgo(BuildContext context, DateTime time) {
  final gap = DateTime.now().difference(time);
  if (gap.inMinutes < 1) return 'Now';
  if (gap.inHours < 1) return '${gap.inMinutes}m';
  if (gap.inDays < 1) return '${gap.inHours}h';
  if (gap.inDays < 7) return '${gap.inDays}d';
  return MaterialLocalizations.of(context).formatShortMonthDay(time);
}
