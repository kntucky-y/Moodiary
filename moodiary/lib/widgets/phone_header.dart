import 'package:flutter/material.dart';

import '../laptop/laptop_nav.dart';
import '../screens/app_shell.dart';
import '../theme/moodiary_colors.dart';

/// The top of every page on phones: its title and its actions.
class PhoneHeader extends StatelessWidget {
  const PhoneHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.back = false,
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// Shows Back in a section that belongs to another. Pages opened on top of
  /// the sections always show it.
  final bool back;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final showsBack = back || (ModalRoute.canPopOf(context) ?? false);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(showsBack ? 8 : 20, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  if (showsBack)
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      tooltip: 'Back',
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: context.mdPrimaryText,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 24,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: context.mdPrimaryText,
                            ),
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: context.mdMutedText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
            if (bottom != null)
              Padding(
                padding: const EdgeInsets.only(top: 12, right: 8),
                child: bottom,
              ),
          ],
        ),
      ),
    );
  }
}

/// Switches between the two halves of Community.
class CommunitySwitch extends StatelessWidget {
  const CommunitySwitch({super.key, required this.selected});

  final MoodiaryTab selected;

  @override
  Widget build(BuildContext context) => SegmentedButton<MoodiaryTab>(
    showSelectedIcon: false,
    expandedInsets: EdgeInsets.zero,
    segments: const [
      ButtonSegment(
        value: MoodiaryTab.buddies,
        icon: Icon(Icons.people_alt_outlined, size: 20),
        label: Text('Buddies'),
      ),
      ButtonSegment(
        value: MoodiaryTab.forums,
        icon: Icon(Icons.chat_bubble_outline, size: 20),
        label: Text('Forums'),
      ),
    ],
    selected: {selected},
    onSelectionChanged: (tabs) => LaptopNav.instance.open(tabs.first),
  );
}
