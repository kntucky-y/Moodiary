import 'dart:js_interop';

import 'package:flutter/material.dart';

import '../services/theme_controller.dart';

// Both functions live on `window` and are defined by web/index.html.
@JS('moodiaryThemeChanged')
external JSFunction? get _themeChanged;

@JS('moodiarySetTheme')
external set _setTheme(JSFunction handler);

/// Keeps the app's theme and the host page's theme in step: the page follows
/// the app's own toggle, and the page's toggle switches the app.
void connectHostPage(ThemeController theme) {
  void report() => _themeChanged?.callAsFunction(null, theme.mode.name.toJS);

  theme.listenable.addListener(report);
  report();

  _setTheme = ((JSString mode) {
    final next = ThemeMode.values.asNameMap()[mode.toDart];
    if (next != null) theme.setMode(next);
  }).toJS;
}
