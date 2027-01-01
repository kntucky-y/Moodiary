import 'package:flutter/widgets.dart';

import '../screens/app_shell.dart';
import '../utils/transitions.dart';
import 'laptop_nav.dart';

/// Shows a section's open item beside its list on laptops and as a page above
/// it on phones, and moves it between the two when the window is resized.
mixin LaptopDetail<T extends StatefulWidget> on State<T> {
  PageRoute<void>? _page;

  MoodiaryTab get section;

  /// The open item as a phone page, or null when nothing is open.
  Widget? get detailPage;

  /// Forgets the open item. Called after its phone page closes.
  void detailClosed();

  /// Closes the open item for the browser's Back button. False when there is
  /// none.
  bool backFromDetail();

  @override
  void initState() {
    super.initState();
    LaptopNav.instance.backHandlers[section] = backFromDetail;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    LaptopScope.of(context);
    Visibility.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncDetail();
    });
  }

  @override
  void dispose() {
    if (LaptopNav.instance.backHandlers[section] == backFromDetail) {
      LaptopNav.instance.backHandlers.remove(section);
    }
    super.dispose();
  }

  /// Puts the open item where this window shows it.
  void syncDetail() {
    final page = _page;
    if (LaptopScope.of(context)) {
      if (page == null) return;
      _page = null;
      if (page.isActive) Navigator.of(context).removeRoute(page);
      return;
    }
    final detail = detailPage;
    if (page != null || detail == null || !Visibility.of(context)) return;
    final route = FadeSlideRoute<void>(page: detail);
    _page = route;
    Navigator.of(context).push(route).whenComplete(() {
      if (_page != route) return;
      _page = null;
      if (mounted) detailClosed();
    });
  }
}
