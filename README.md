<div align="center">

<img src=".github/readme/banner.webp" width="100%" alt="Moodiary: log how you feel, write it down, and see your patterns" />

<br />

<img alt="Flutter" src="https://img.shields.io/badge/Flutter-Dart_3-02569b?style=flat-square&labelColor=2f2b3d&logo=flutter&logoColor=white" />
<img alt="Node.js" src="https://img.shields.io/badge/Node.js-Express-5fa04e?style=flat-square&labelColor=2f2b3d&logo=nodedotjs&logoColor=white" />
<img alt="MongoDB" src="https://img.shields.io/badge/MongoDB-Mongoose-47a248?style=flat-square&labelColor=2f2b3d&logo=mongodb&logoColor=white" />
<img alt="Socket.io" src="https://img.shields.io/badge/Socket.io-realtime-a68cf0?style=flat-square&labelColor=2f2b3d&logo=socketdotio&logoColor=white" />

<br />

<a href="https://app.moodiary.workers.dev/"><img alt="Open the app: create an account" src="https://img.shields.io/badge/Open_the_app-create_an_account-8b74c8?style=for-the-badge&labelColor=2f2b3d" /></a>
<a href="https://demo.moodiary.workers.dev/"><img alt="Live demo: try it in your browser" src="https://img.shields.io/badge/Live_demo-try_it_in_your_browser-8b74c8?style=for-the-badge&labelColor=2f2b3d" /></a>

</div>

<br />

**Moodiary** is a journaling and mood-tracking app. Log a mood in one tap, write about your day,
and watch the patterns build up on a calendar and trend chart. An AI companion reads your recent
moods and offers short, gentle insights, and friends and forums are there when you want company.
Phones and laptops each get their own layout, in light and dark.

It is a full-stack project: a **Flutter** client for mobile, web and desktop, and a
**Node.js / Express** API with MongoDB and Socket.io.

> [!IMPORTANT]
> Moodiary is a wellness tool, not a clinical or diagnostic one.

## Try it

| Site | Account | Data |
| --- | --- | --- |
| **[The app](https://app.moodiary.workers.dev/)** | Your own, by email or Google | Saved to your account |
| **[The demo](https://demo.moodiary.workers.dev/)** | None needed | Sample data, kept in your browser |

The app has public [privacy](https://app.moodiary.workers.dev/privacy) and
[terms](https://app.moodiary.workers.dev/terms) pages.

### Live demo

**[Try Moodiary in your browser](https://demo.moodiary.workers.dev/)** and tap
**Skip to the demo account**. There is nothing to install and no sign-up.

The demo is the real Flutter app built for the web with `DEMO_MODE=true`. A Dart port of the
Express API runs inside the browser tab against six weeks of sample data, so every screen works:
moods, journal, forums, friends with live replies, notifications and the MBTI quiz. AI features
call Groq through a small proxy that keeps the API key server-side, with on-device replies as a
fallback. Changes stay in your browser, and **Settings › Reset demo data** starts over.

## Screenshots

<img src=".github/readme/screens.webp" width="100%" alt="Moodiary on a laptop and on phones: home in light and dark, the mood calendar, journal, forums and a buddy chat" />

## Features

| Track | Reflect | Connect |
| --- | --- | --- |
| One-tap mood check-ins, five levels | Journal entries with mood tags | Friends with realtime chat |
| Mood calendar and trend chart | AI weekly pulse and day or week analysis | Community forums, with your name or anonymously |
| Daily mood score, tasks and streaks | Companion chat, matched by an MBTI-style quiz | Notifications for messages and friend requests |
| | | Nearby resources on an OpenStreetMap map |

The interface follows the device's theme, or the one chosen in the app, and **Less motion** in
Settings turns animations off. Failed loads offer a retry, and archiving can be undone.

Accounts use JWT authentication. Sign-up confirms the email address with a 6-digit code, and
password reset sends a code too. The web app also has Google sign-in. People can delete their
account and its data from inside the app.

## Tech stack

| Layer | Tools |
| --- | --- |
| Client | Flutter (Dart 3.11), shared preferences, secure storage |
| API | Node.js, Express 5, JWT, bcrypt |
| Data | MongoDB with Mongoose 9 |
| Realtime | Socket.io |
| AI | Groq: GPT-OSS 120B, through the API in the app and through a proxy in the web demo |
| Notifications | Mailgun (email), Firebase Admin (phone push, not yet tested on the current setup) |
| Maps | OpenStreetMap and Nominatim |
| Hosting | Cloudflare Workers (web app, web demo and Groq proxy), Railway (API), MongoDB Atlas (database) |

## Getting started

You need **Node.js 20.19+**, the **Flutter SDK** (Dart 3.11+) and a MongoDB database (local or Atlas).
The macOS desktop app targets **macOS 12.0+**.

**1. API**

```bash
cd backend
npm install
cp .env.example .env
```

Fill in `backend/.env`, then start the API:

```bash
npm run dev
```

You need a database address, a JWT secret and a Groq key. Mailgun is needed to sign up, because it
sends the confirmation code. Google sign-in and phone push are optional, and
[`backend/.env.example`](backend/.env.example) explains each setting.

Check it is up with `GET /api/health`.

**2. App**

```bash
cd moodiary
flutter pub get
flutter run --dart-define=BACKEND_BASE_URL=http://localhost:5000
```

Always pass `BACKEND_BASE_URL`; the built-in default is an old address. To run in Chrome, add
`-d chrome --web-port=8080 --web-define=MODE=app`, so the address matches `ALLOWED_ORIGINS`.

To show the Google button in the web app, add `--dart-define=GOOGLE_CLIENT_ID=<client id>`. It is
web only for now.

For a release build, pass your deployed API the same way:

```bash
flutter build apk --dart-define=BACKEND_BASE_URL=https://api.your-domain.com
```

**3. Tests**

```bash
(cd backend && npm test)
(cd ai-proxy && npm test)
(cd moodiary && flutter analyze --no-fatal-infos && flutter test)
```

Run these from the repository root. GitHub Actions runs the `backend/` and `ai-proxy/` tests
when those folders change, and the Flutter checks before each demo deploy.

## Deployment

**API**

The API runs on Railway with a MongoDB Atlas database, and a merge to `main` redeploys it. Set the
same variables there as in `backend/.env`, and list the web app's address in `ALLOWED_ORIGINS`.

**Web app**

The web app is published by hand. Build it, then deploy it with its own Worker config:

```bash
cd moodiary
flutter build web --release --web-define=MODE=app --output=build/web-app \
  --dart-define=BACKEND_BASE_URL=https://api.your-domain.com \
  --dart-define=GOOGLE_CLIENT_ID=<client id>
npx wrangler deploy -c wrangler.app.toml
```

**Web demo**

The demo needs no API. Build it with the in-browser backend:

```bash
cd moodiary
flutter build web --release --web-define=MODE=demo --dart-define=DEMO_MODE=true \
  --dart-define=AI_PROXY_URL=https://<your-worker>.workers.dev
```

Leave out `AI_PROXY_URL` to use the on-device AI fallback. The proxy in `ai-proxy/` is a
Cloudflare Worker; deploy it with your own Groq key stored as a Worker secret:

```bash
cd ai-proxy
npx wrangler secret put GROQ_API_KEY
npx wrangler deploy
```

List the sites allowed to call it in `ALLOWED_ORIGINS` in `ai-proxy/wrangler.toml`.

The demo itself is served as static files by its own Worker, set up in `moodiary/wrangler.toml`.
After a build, `npx wrangler deploy` in `moodiary/` publishes it. The `Deploy web demo` workflow
does the same when a push to `main` changes `moodiary/`. It reads the proxy URL from
the `AI_PROXY_URL` repository variable, and it needs a `CLOUDFLARE_API_TOKEN` secret and a
`CLOUDFLARE_ACCOUNT_ID` variable.

> [!WARNING]
> Keep `backend/.env` out of version control, never put secrets in the Flutter source, and rotate
> any credential that has ever been committed.

## Project structure

```text
backend/            Express API
  routes/           auth, moods, journal, friends, chat, forums, notifications, resources, users, ai
  models/           Mongoose schemas
  socket.js         realtime messaging
  .env.example      every setting, explained
  test/             API tests
moodiary/           Flutter app
  lib/screens/      onboarding, home, calendar, journal, companion, friends, forums, profile, ...
  lib/laptop/       the laptop layout and shared design pieces
  lib/widgets/      glass cards, motion and other shared widgets
  lib/services/     API, session and realtime clients
  lib/demo/         in-browser API, sample data and AI fallback for the web demo
  web/              web page around the app, plus the privacy and terms pages
  docs/             companion quiz method
  wrangler.app.toml Cloudflare config for the web app
  wrangler.toml     Cloudflare config for the web demo
ai-proxy/           Cloudflare Worker that calls Groq for the web demo
docs/superpowers/   design documents and plans
```

The MBTI-style companion quiz is educational; its method is documented in
[`moodiary/docs/mbti_methodology.md`](moodiary/docs/mbti_methodology.md).

## License

Moodiary is not open source. You may read the code and run an unmodified copy to evaluate it.
Any other use needs written permission from [kntucky-y](https://github.com/kntucky-y). See [LICENSE](LICENSE).

<br />

<p align="center"><sub>Built in Cebu by <a href="https://github.com/kntucky-y">Kent Jester Gatchalian</a></sub></p>
