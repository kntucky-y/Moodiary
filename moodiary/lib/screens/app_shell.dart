import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../laptop/laptop_frame.dart';
import '../laptop/laptop_nav.dart';
import '../widgets/motion.dart';
import '../widgets/phone_bar.dart';
import 'calendar/calendar_screen.dart';
import 'forums/forums_screen.dart';
import 'friends/friends_screen.dart';
import 'home/home_screen.dart';
import 'journal/journal_screen.dart';
import 'profile/user_profile_screen.dart';
import 'resources/resources_screen.dart';
import 'settings/settings_screen.dart';

enum MoodiaryTab {
  profile,
  buddies,
  home,
  forums,
  resources,
  journal,
  calendar,
  settings;

  /// Where Back leads on phones, from a section opened inside another.
  MoodiaryTab? get parent => switch (this) {
    resources => home,
    settings => profile,
    _ => null,
  };

  /// The place in the phone's bar. Buddies stands for Community.
  MoodiaryTab get inBar => this == forums ? buddies : parent ?? this;
}

class MoodiaryShell extends StatefulWidget implements LaptopWidePage {
  final String userName;
  final int companionId;
  final String companionName;
  final MoodiaryTab initialTab;

  const MoodiaryShell({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
    this.initialTab = MoodiaryTab.home,
  });

  @override
  State<MoodiaryShell> createState() => MoodiaryShellState();
}

class MoodiaryShellState extends State<MoodiaryShell>
    with SingleTickerProviderStateMixin {
  // Fades a section in when it is opened.
  late final _fade = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 250),
  );
  late MoodiaryTab _tab = widget.initialTab;
  // Sections to go back to, kept on laptops only.
  final List<MoodiaryTab> _history = [];
  // Opened on first visit, then kept with what people were doing there.
  final Map<MoodiaryTab, Widget> _pages = {};
  // The half of Community that was open last.
  MoodiaryTab _community = MoodiaryTab.buddies;

  MoodiaryTab get tab => _tab;

  Widget _buildPage(MoodiaryTab tab) => switch (tab) {
    MoodiaryTab.profile => const UserProfileScreen(),
    MoodiaryTab.buddies => FriendsScreen(
      userName: widget.userName,
      companionId: widget.companionId,
      companionName: widget.companionName,
    ),
    MoodiaryTab.home => HomeScreen(
      userName: widget.userName,
      companionId: widget.companionId,
      companionName: widget.companionName,
    ),
    MoodiaryTab.forums => ForumsScreen(
      userName: widget.userName,
      companionId: widget.companionId,
      companionName: widget.companionName,
      inShell: true,
    ),
    MoodiaryTab.resources => ResourcesScreen(
      userName: widget.userName,
      companionId: widget.companionId,
      companionName: widget.companionName,
    ),
    MoodiaryTab.journal => _journal(),
    MoodiaryTab.calendar => CalendarScreen(
      userName: widget.userName,
      companionId: widget.companionId,
      companionName: widget.companionName,
    ),
    MoodiaryTab.settings => SettingsScreen(userName: widget.userName),
  };

  Widget _journal({bool startWriting = false}) => JournalScreen(
    // A new key starts the page again, on a blank entry.
    key: startWriting ? UniqueKey() : null,
    userName: widget.userName,
    companionId: widget.companionId,
    companionName: widget.companionName,
    startWriting: startWriting,
  );

  void selectTab(MoodiaryTab next) {
    if (next == _tab) return;
    LaptopScope.of(context) ? _history.add(_tab) : _history.clear();
    _show(next);
  }

  /// Opens Journal on a blank page.
  void writeEntry() {
    _pages[MoodiaryTab.journal] = _journal(startWriting: true);
    selectTab(MoodiaryTab.journal);
  }

  void _goBack() {
    if (LaptopNav.instance.backHandlers[_tab]?.call() ?? false) return;
    final parent = LaptopScope.of(context) ? null : _tab.parent;
    if (parent != null) {
      _show(parent);
    } else if (_history.isNotEmpty) {
      _show(_history.removeLast());
    } else {
      SystemNavigator.pop();
    }
  }

  void _show(MoodiaryTab next) {
    if (next == _tab) return;
    setState(() {
      _tab = next;
      if (next.inBar == MoodiaryTab.buddies) _community = next;
    });
    reduceMotion(context) ? _fade.value = 1 : _fade.forward(from: 0);
    LaptopNav.instance.shellChanged();
  }

  @override
  void initState() {
    super.initState();
    LaptopNav.instance.attach(this);
  }

  @override
  void dispose() {
    LaptopNav.instance.detach(this);
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _pages[_tab] ??= _buildPage(_tab);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        extendBody: true,
        body: FadeTransition(
          opacity: _fade,
          child: IndexedStack(
            index: _tab.index,
            children: [
              for (final tab in MoodiaryTab.values)
                if (tab == MoodiaryTab.home)
                  _pages[tab] ?? const SizedBox.shrink()
                else
                  LaptopColumn(child: _pages[tab] ?? const SizedBox.shrink()),
            ],
          ),
        ),
        bottomNavigationBar: LaptopScope.of(context)
            ? null
            : PhoneBar(
                selected: _tab.inBar,
                onSelected: (tab) =>
                    selectTab(tab == MoodiaryTab.buddies ? _community : tab),
              ),
      ),
    );
  }
}
