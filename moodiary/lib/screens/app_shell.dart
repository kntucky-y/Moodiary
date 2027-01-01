import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../laptop/laptop_frame.dart';
import '../laptop/laptop_nav.dart';
import '../theme/moodiary_colors.dart';
import '../widgets/glass.dart';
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
  // On phones these open as pages above the tabs, not as tabs.
  journal,
  calendar,
  settings;

  bool get isPhoneTab => index <= MoodiaryTab.resources.index;
}

typedef ShellTabSelector = void Function(MoodiaryTab tab, {bool fromSidebar});
typedef ShellNavVisibilitySetter = void Function(bool hidden);

class MoodiaryShell extends StatefulWidget implements LaptopWidePage {
  final String userName;
  final int companionId;
  final String companionName;
  final String? initialProfileAvatarUrl;
  final MoodiaryTab initialTab;
  final bool initialHideTopNav;

  const MoodiaryShell({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
    this.initialProfileAvatarUrl,
    this.initialTab = MoodiaryTab.home,
    this.initialHideTopNav = false,
  });

  @override
  State<MoodiaryShell> createState() => MoodiaryShellState();
}

class MoodiaryShellState extends State<MoodiaryShell> {
  late int _index;
  // Sections to go back to, kept on laptops only.
  final List<MoodiaryTab> _history = [];
  late final List<Widget?> _pages;
  String? _avatarUrl;
  final ValueNotifier<bool> _hideBottomNav = ValueNotifier<bool>(false);
  final List<bool?> _tabHideTopNav = List<bool?>.filled(
    MoodiaryTab.values.length,
    null,
  );

  void _setShellNavHidden(bool hidden) {
    if (_hideBottomNav.value == hidden) return;
    _hideBottomNav.value = hidden;
  }

  Widget _buildPage(int index, {required bool hideTopNav}) {
    switch (MoodiaryTab.values[index]) {
      case MoodiaryTab.profile:
        return UserProfileScreen(
          onShellTabSelected: _selectFromPage,
          showTopNav: !hideTopNav,
          onShellNavVisibilityChanged: _setShellNavHidden,
        );
      case MoodiaryTab.buddies:
        return FriendsScreen(
          userName: widget.userName,
          companionId: widget.companionId,
          companionName: widget.companionName,
          onShellTabSelected: _selectFromPage,
          showTopNav: !hideTopNav,
          onShellNavVisibilityChanged: _setShellNavHidden,
        );
      case MoodiaryTab.home:
        return HomeScreen(
          userName: widget.userName,
          companionId: widget.companionId,
          companionName: widget.companionName,
          initialProfileAvatarUrl: _avatarUrl,
          showBottomNav: false,
          onShellTabSelected: _selectFromPage,
        );
      case MoodiaryTab.forums:
        return ForumsScreen(
          userName: widget.userName,
          companionId: widget.companionId,
          companionName: widget.companionName,
          onShellTabSelected: _selectFromPage,
          showTopNav: !hideTopNav,
          onShellNavVisibilityChanged: _setShellNavHidden,
        );
      case MoodiaryTab.resources:
        return ResourcesScreen(
          userName: widget.userName,
          companionId: widget.companionId,
          companionName: widget.companionName,
          onShellTabSelected: _selectFromPage,
          showTopNav: !hideTopNav,
          onShellNavVisibilityChanged: _setShellNavHidden,
        );
      case MoodiaryTab.journal:
        return JournalScreen(
          userName: widget.userName,
          companionId: widget.companionId,
          companionName: widget.companionName,
        );
      case MoodiaryTab.calendar:
        return CalendarScreen(
          userName: widget.userName,
          companionId: widget.companionId,
          companionName: widget.companionName,
        );
      case MoodiaryTab.settings:
        return SettingsScreen(userName: widget.userName);
    }
  }

  void _ensurePage(int index, {bool? hideTopNavOverride}) {
    final hideTopNav = hideTopNavOverride ?? _tabHideTopNav[index] ?? false;
    _tabHideTopNav[index] = hideTopNav;
    _pages[index] ??= _buildPage(index, hideTopNav: hideTopNav);
  }

  MoodiaryTab get tab => MoodiaryTab.values[_index];

  void selectTab(MoodiaryTab next) {
    if (next == tab) return;
    if (LaptopScope.of(context)) _history.add(tab);
    _selectTab(next);
  }

  /// Opens Journal on a blank page.
  void writeEntry() {
    _pages[MoodiaryTab.journal.index] = JournalScreen(
      userName: widget.userName,
      companionId: widget.companionId,
      companionName: widget.companionName,
      startWriting: true,
    );
    _tabHideTopNav[MoodiaryTab.journal.index] = false;
    selectTab(MoodiaryTab.journal);
  }

  void _selectFromPage(MoodiaryTab tab, {bool fromSidebar = false}) =>
      selectTab(tab);

  void _goBack() {
    final closeDetail = LaptopNav.instance.backHandlers[tab];
    if (LaptopScope.of(context) && (closeDetail?.call() ?? false)) return;
    if (_history.isNotEmpty) {
      _selectTab(_history.removeLast());
    } else {
      // Leaves the app, as Back does on phones.
      SystemNavigator.pop();
    }
  }

  void _selectTab(MoodiaryTab tab) {
    final nextIndex = tab.index;
    const hideTopNav = false;
    if (_index == nextIndex) {
      return;
    }
    // These load when they open, as they do on phones.
    if (!this.tab.isPhoneTab) _pages[_index] = null;
    if (_tabHideTopNav[nextIndex] != hideTopNav) {
      _pages[nextIndex] = null;
    }
    setState(() {
      _ensurePage(nextIndex, hideTopNavOverride: hideTopNav);
      _index = nextIndex;
    });
    LaptopNav.instance.shellChanged();
  }

  @override
  void initState() {
    super.initState();
    _index = widget.initialTab.index;
    _avatarUrl = widget.initialProfileAvatarUrl;
    _pages = List<Widget?>.filled(MoodiaryTab.values.length, null);
    _tabHideTopNav[_index] = false;
    _ensurePage(_index, hideTopNavOverride: false);
    _loadAvatarUrl();
    LaptopNav.instance.attach(this);
  }

  @override
  void dispose() {
    LaptopNav.instance.detach(this);
    _hideBottomNav.dispose();
    super.dispose();
  }

  Future<void> _loadAvatarUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('user_avatar_url');
    if (!mounted || stored == _avatarUrl) return;
    setState(() {
      _avatarUrl = stored;
      // Note: HomeScreen loads its own avatar from SharedPreferences,
      // so we don't recreate the page here to avoid losing state
      // (mood score, tasks, etc.).
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final horizontalInset = media.size.width >= 1000
        ? 32.0
        : media.size.width >= 700
        ? 24.0
        : 22.0;
    final bottomInset = media.padding.bottom > 0 ? 4.0 : 8.0;
    final navInnerHorizontalInset = width >= 1000
        ? 180.0
        : width >= 800
        ? 120.0
        : width >= 600
        ? 72.0
        : width >= 380
        ? 28.0
        : 12.0;
    final labelBehavior = width < 380
        ? NavigationDestinationLabelBehavior.alwaysHide
        : NavigationDestinationLabelBehavior.onlyShowSelected;

    final laptop = LaptopScope.of(context);

    return PopScope(
      // On laptops Back first closes what is open beside a list.
      canPop: _history.isEmpty && !laptop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: _index,
          children: List<Widget>.generate(
            MoodiaryTab.values.length,
            (index) => index == MoodiaryTab.home.index
                ? _pages[index] ?? const SizedBox.shrink()
                : LaptopColumn(child: _pages[index] ?? const SizedBox.shrink()),
          ),
        ),
        bottomNavigationBar: ValueListenableBuilder<bool>(
          valueListenable: _hideBottomNav,
          builder: (context, hidden, child) {
            // Journal and Calendar have their own menu button on phones.
            if (hidden ||
                laptop ||
                tab == MoodiaryTab.journal ||
                tab == MoodiaryTab.calendar) {
              return const SizedBox.shrink();
            }
            return SafeArea(
              minimum: EdgeInsets.fromLTRB(
                horizontalInset,
                0,
                horizontalInset,
                bottomInset,
              ),
              child: GlassContainer(
                blurSigma: context.mdGlassBlurSmall,
                borderRadius: BorderRadius.circular(context.mdRadiusLg),
                backgroundColor: context.mdGlassSurfaceStrong,
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: navInnerHorizontalInset,
                  ),
                  child: NavigationBar(
                    selectedIndex: tab.isPhoneTab
                        ? _index
                        : MoodiaryTab.home.index,
                    onDestinationSelected: (index) =>
                        selectTab(MoodiaryTab.values[index]),
                    height: 58,
                    backgroundColor: Colors.transparent,
                    indicatorColor: cs.primaryContainer.withValues(alpha: 0.56),
                    elevation: 0,
                    labelBehavior: labelBehavior,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.account_circle_outlined),
                        selectedIcon: Icon(Icons.account_circle),
                        label: 'Profile',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.people_alt_outlined),
                        selectedIcon: Icon(Icons.people_alt),
                        label: 'Buddies',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home),
                        label: 'Home',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.chat_bubble_outline),
                        selectedIcon: Icon(Icons.chat_bubble),
                        label: 'Forums',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.folder_outlined),
                        selectedIcon: Icon(Icons.folder),
                        label: 'Resources',
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
