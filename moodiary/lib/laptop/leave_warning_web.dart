import 'dart:js_interop';

@JS('onbeforeunload')
external set _onBeforeUnload(JSFunction handler);

/// Has the browser ask before the tab is closed or refreshed while [unsaved].
void warnBeforeLeaving(bool Function() unsaved) {
  // Browsers show their own words; any returned text makes them ask.
  _onBeforeUnload =
      ((JSAny? _) => unsaved() ? 'Unsaved journal page'.toJS : null).toJS;
}
