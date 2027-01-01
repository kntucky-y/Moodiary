// Only the web build can ask before the browser tab closes.
export 'leave_warning_stub.dart'
    if (dart.library.js_interop) 'leave_warning_web.dart';
