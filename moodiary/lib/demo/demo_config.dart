/// Build-time switch for the portfolio demo.
///
/// Built with `--dart-define=DEMO_MODE=true`, the app runs against an
/// in-browser copy of the Express API instead of a live server, so the
/// hosted demo keeps working without any backend to pay for or maintain.
const bool kDemoMode = bool.fromEnvironment('DEMO_MODE');

/// Host the demo backend answers on. `.invalid` is reserved (RFC 2606), so a
/// request that slips past the demo client can never reach a real server.
const String kDemoApiBaseUrl = 'https://api.moodiary.invalid';

const String kDemoEmail = 'demo@example.com';
const String kDemoPassword = 'moodiary-demo';

const String kDemoSourceUrl = 'https://github.com/kntucky-y/Moodiary';

/// The Groq proxy (see `ai-proxy/`) that answers the AI features with the
/// same prompts the API used. The Groq key lives only in that Worker; this
/// build holds just its public URL. Left empty, AI answers come from the
/// on-device fallback in `demo_ai.dart`.
const String kAiProxyUrl = String.fromEnvironment('AI_PROXY_URL');
