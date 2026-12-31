<div align="center">

<img src=".github/readme/banner.webp" width="100%" alt="Moodiary: log how you feel, write it down, and see your patterns" />

<br />

<img alt="Flutter" src="https://img.shields.io/badge/Flutter-Dart_3-02569b?style=flat-square&labelColor=2f2b3d&logo=flutter&logoColor=white" />
<img alt="Node.js" src="https://img.shields.io/badge/Node.js-Express-5fa04e?style=flat-square&labelColor=2f2b3d&logo=nodedotjs&logoColor=white" />
<img alt="MongoDB" src="https://img.shields.io/badge/MongoDB-Mongoose-47a248?style=flat-square&labelColor=2f2b3d&logo=mongodb&logoColor=white" />
<img alt="Socket.io" src="https://img.shields.io/badge/Socket.io-realtime-a68cf0?style=flat-square&labelColor=2f2b3d&logo=socketdotio&logoColor=white" />

<br />

<a href="https://demo.moodiary.workers.dev/"><img alt="Live demo: try it in your browser" src="https://img.shields.io/badge/Live_demo-try_it_in_your_browser-8b74c8?style=for-the-badge&labelColor=2f2b3d" /></a>

</div>

<br />

**Moodiary** is a journaling and mood-tracking app. Log a mood in one tap, write about your day,
and watch the patterns build up on a calendar and trend chart. An AI companion reads your recent
moods and offers short, gentle insights, and friends and forums are there when you want company.

It is a full-stack project: a **Flutter** client for mobile, web and desktop, and a
**Node.js / Express** API with MongoDB and Socket.io.

> [!IMPORTANT]
> Moodiary is a wellness tool, not a clinical or diagnostic one.

## Live demo

**[Try Moodiary in your browser](https://demo.moodiary.workers.dev/)** and tap
**Skip to the demo account**. There is nothing to install and no sign-up.

The demo is the real Flutter app built for the web with `DEMO_MODE=true`. A Dart port of the
Express API runs inside the browser tab against a month of sample data, so every screen works:
moods, journal, forums, friends with live replies, notifications and the MBTI quiz. AI features
call Groq through a small proxy that keeps the API key server-side, with on-device replies as a
fallback. Changes stay in your browser, and **Settings › Reset demo data** starts over.

## Screenshots

<img src=".github/readme/screens.webp" width="100%" alt="Moodiary onboarding, home, mood calendar and companion match screens" />

## Features

| Track | Reflect | Connect |
| --- | --- | --- |
| One-tap mood check-ins, five levels | Journal entries with mood tags | Friends with realtime chat |
| Mood calendar and trend chart | AI weekly pulse and day or week analysis | Community forums |
| Daily mood score, tasks and streaks | Companion chat, matched by an MBTI-style quiz | Push notifications |
| | | Nearby resources on an OpenStreetMap map |

Accounts use JWT authentication with password reset by email.

## Tech stack

| Layer | Tools |
| --- | --- |
| Client | Flutter (Dart 3.11), shared preferences, secure storage |
| API | Node.js, Express, JWT, bcrypt |
| Data | MongoDB with Mongoose |
| Realtime | Socket.io |
| AI | Groq: Llama 3.3 70B in the API, GPT-OSS 120B in the web demo |
| Notifications | Firebase Admin (push), Mailgun (email) |
| Maps | OpenStreetMap and Nominatim |
| Hosting | Cloudflare Workers (web demo and Groq proxy) |

## Getting started

You need **Node.js 20.19+**, the **Flutter SDK** (Dart 3.11+) and a MongoDB database (local or Atlas).
The macOS desktop app targets **macOS 12.0+**.

**1. API**

```bash
cd backend
npm install
npm run dev
```

Create `backend/.env` first:

```bash
MONGO_URI=mongodb+srv://<user>:<pass>@cluster.example.mongodb.net/moodiary
JWT_SECRET=replace_with_a_strong_secret
GROQ_API_KEY=your_groq_api_key
PORT=5000
# Websites allowed to call the API, comma-separated. Mobile and desktop apps need no entry
ALLOWED_ORIGINS=http://localhost:8080
# Email through Mailgun (US region). Sign-up needs it to send the confirmation code
MAILGUN_API_KEY=your_mailgun_sending_key
MAILGUN_DOMAIN=mg.example.com
```

<details>
<summary><b>Optional settings: email sender, Google sign-in, push notifications, AI model</b></summary>

<br />

```bash
# AI model (defaults to openai/gpt-oss-120b)
GROQ_MODEL=openai/gpt-oss-120b

# Email sender. Defaults to noreply@MAILGUN_DOMAIN
MAIL_FROM="Moodiary <noreply@mg.example.com>"

# Google sign-in: the web client ID from Google Cloud. The app build needs the same one
GOOGLE_CLIENT_ID=your_client_id.apps.googleusercontent.com

# Push notifications (Firebase Admin)
FIREBASE_SERVICE_ACCOUNT_JSON={...}
```

</details>

Check it is up with `GET /api/health`.

**2. App**

```bash
cd moodiary
flutter pub get
flutter run --dart-define=BACKEND_BASE_URL=http://localhost:5000
```

To show the Google button in the web app, add `--dart-define=GOOGLE_CLIENT_ID=<client id>`. It is
web only for now.

For a release build, pass your deployed API the same way:

```bash
flutter build apk --dart-define=BACKEND_BASE_URL=https://api.your-domain.com
```

**3. Web demo (optional)**

The demo needs no API. Build it with the in-browser backend:

```bash
cd moodiary
flutter build web --web-define=MODE=demo --dart-define=DEMO_MODE=true \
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

The demo itself is served as static files by a second Worker, set up in `moodiary/wrangler.toml`.
After a build, `npx wrangler deploy` in `moodiary/` publishes it. The `Deploy web demo` workflow
does the same for every push to `main`. It reads the proxy URL from the `AI_PROXY_URL`
repository variable, and it needs a `CLOUDFLARE_API_TOKEN` secret and a `CLOUDFLARE_ACCOUNT_ID`
variable.

> [!WARNING]
> Keep `backend/.env` out of version control, never put secrets in the Flutter source, and rotate
> any credential that has ever been committed.

## Project structure

```text
backend/            Express API
  routes/           auth, moods, journal, friends, chat, forums, notifications, resources, ai
  models/           Mongoose schemas
  socket.js         realtime messaging
moodiary/           Flutter app
  lib/screens/      onboarding, home, calendar, journal, companion, friends, forums, profile, ...
  lib/services/     API, session and realtime clients
  lib/demo/         in-browser API, sample data and AI fallback for the web demo
  docs/             product and methodology notes
ai-proxy/           Cloudflare Worker that calls Groq for the web demo
```

The MBTI-style companion quiz is educational; its method is documented in
[`moodiary/docs/mbti_methodology.md`](moodiary/docs/mbti_methodology.md).

## License

All rights reserved. See [LICENSE](LICENSE).

<br />

<p align="center"><sub>Built in Cebu by <a href="https://github.com/kntucky-y">Kent Jester Gatchalian</a></sub></p>
