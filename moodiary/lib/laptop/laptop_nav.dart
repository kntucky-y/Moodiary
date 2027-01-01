import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../demo/demo_config.dart';
import '../screens/app_shell.dart';
import '../services/inbox.dart';
import '../utils/transitions.dart';
import 'drafts.dart';

/// Window width where the laptop layout starts.
const double kLaptopWidth = 1024;

/// The demo keeps its phone frame and phone apps keep the phone layout.
/// Not a constant, so tests can turn it on.
bool laptopLayoutEnabled = kIsWeb && !kDemoMode;

/// Window width where the menu and side panels get their full width.
const double kRoomyWidth = 1280;

/// Tells the pages below it whether the laptop layout is showing.
class LaptopScope extends InheritedWidget {
  const LaptopScope({
    super.key,
    required this.active,
    required this.roomy,
    required super.child,
  });

  final bool active;
  final bool roomy;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LaptopScope>()?.active ??
      false;

  static bool roomyOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LaptopScope>()?.roomy ?? false;

  @override
  bool updateShouldNotify(LaptopScope oldWidget) =>
      active != oldWidget.active || roomy != oldWidget.roomy;
}

/// A page with its own laptop design, which uses all the space it gets.
abstract interface class LaptopWidePage {}

/// A page that covers the menu, such as the quiz.
abstract interface class LaptopFullPage {}

/// Follows what is on screen, so the menu can sit outside the pages and stay
/// put while they change.
class LaptopNav extends NavigatorObserver with ChangeNotifier {
  LaptopNav._();

  static final LaptopNav instance = LaptopNav._();

  /// Closes each section's open item when the browser's Back button is
  /// pressed. They answer false when nothing is open.
  final Map<MoodiaryTab, bool Function()> backHandlers = {};

  /// A forum post another section asked for. Forums opens it and clears this.
  final ValueNotifier<String?> postToOpen = ValueNotifier<String?>(null);

  /// A chat another section asked for. Buddies opens it and clears this.
  final ValueNotifier<String?> chatToOpen = ValueNotifier<String?>(null);

  /// The buddy whose chat is open.
  String? openBuddyId;

  /// Whether that buddy's chat is on screen right now. Phones show it as a
  /// page of its own, which closes before anything else opens.
  bool isReading(Object? friendshipId) {
    final shell = _shell;
    return shell != null &&
        friendshipId != null &&
        friendshipId == openBuddyId &&
        shell.tab == MoodiaryTab.buddies &&
        (!LaptopScope.of(shell.context) || openPage == null);
  }

  final List<Route<dynamic>> _routes = [];
  MoodiaryShellState? _shell;

  MoodiaryShellState? get shell => _shell;

  void attach(MoodiaryShellState shell) {
    _shell = shell;
    Inbox.instance.start();
    _changed();
  }

  void detach(MoodiaryShellState shell) {
    if (_shell != shell) return;
    _shell = null;
    Inbox.instance.stop();
    postToOpen.value = null;
    chatToOpen.value = null;
    openBuddyId = null;
    Drafts.clear();
    _changed();
  }

  void shellChanged() => _changed();

  /// The page on top, when it was opened over the shell.
  Widget? get openPage {
    final route = _routes.whereType<PageRoute<dynamic>>().lastOrNull;
    return route is FadeSlideRoute<dynamic> ? route.page : null;
  }

  bool get showsMenu => _shell != null && openPage is! LaptopFullPage;

  /// The shade of the dialog on top, or null when there is none.
  Color? get dialogShade {
    final route = _routes.lastOrNull;
    return route is PopupRoute<dynamic> ? route.barrierColor : null;
  }

  /// Opens a section, closing any page above the menu's sections first.
  void open(MoodiaryTab tab) {
    navigator?.popUntil((route) => route.isFirst);
    _shell?.selectTab(tab);
  }

  void openPost(String postId) {
    postToOpen.value = postId;
    open(MoodiaryTab.forums);
  }

  void openChat(String friendshipId) {
    open(MoodiaryTab.buddies);
    // A chat that is closing on a phone finishes first.
    Future(() => chatToOpen.value = friendshipId);
  }

  /// Opens what a notification is about.
  void openNews(Object? type, String? friendshipId) {
    switch (type) {
      case 'friend_message' || 'friend_accepted' when friendshipId != null:
        openChat(friendshipId);
      case 'friend_message' ||
          'friend_accepted' ||
          'friend_request' ||
          'friend_removed':
        open(MoodiaryTab.buddies);
    }
  }

  // Routes and shells change while widgets build, when listeners cannot.
  void _changed() {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.idle) {
      notifyListeners();
    } else {
      scheduler.addPostFrameCallback((_) => notifyListeners());
      scheduler.ensureVisualUpdate();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _changed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (newRoute != null && index >= 0) _routes[index] = newRoute;
    _changed();
  }
}
