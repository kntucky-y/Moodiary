// Links the web demo to the page around it, which draws the phone frame and
// its own light/dark toggle. Only the web build talks to the page; every
// other platform gets the no-op stub.
export 'web_bridge_stub.dart'
    if (dart.library.js_interop) 'web_bridge_web.dart';
