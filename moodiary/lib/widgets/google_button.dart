import 'package:flutter/foundation.dart';

import '../demo/demo_config.dart';

// Google draws its own button on the web. Phones need a different setup, so
// every other platform gets an empty stub.
export 'google_button_stub.dart'
    if (dart.library.js_interop) 'google_button_web.dart';

/// Public ID of the app's Google web client. Empty hides Google sign-in.
const String kGoogleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');

const bool kGoogleSignIn = kIsWeb && !kDemoMode && kGoogleClientId != '';
