# Laptop Layout, Step 1: Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to work through this task by task.

**Goal:** On a laptop the real web app shows a fixed menu, the new Home with the companion beside
it, and one welcome and login page. Phones and the demo stay as they are.

**Architecture:** The menu lives outside the app's Navigator, in the frame `MaterialApp.builder`
already puts around every page. Pushed pages therefore open beside the menu, and because the
Navigator has a GlobalKey, moving between layouts keeps every page's state. A small controller
tells the frame which shell is on screen and whether a full page or a dialog covers it.

**Tech stack:** Flutter 3.44, Express 5, Mongoose 9. No new packages.

**Spec:** `docs/superpowers/specs/2027-01-01-laptop-layout-design.md`

## Global constraints

- Laptop layout only when `kIsWeb && !kDemoMode` and the window is at least 1024px wide.
- Menu 232px (200px below 1280px). Companion panel 376px (320px below 1280px).
- Spacing 4, 8, 12, 16, 24, 32, 48. Corners 12 controls, 16 list items, 20 cards, 24 dialogs.
- Colors only from `lib/theme/moodiary_colors.dart`. Purple is never text on light.
- Phone layout and demo look the same before and after.
- Motion is skipped under `reduceMotion(context)`.

## Review focus

- Resizing while typing a message or a password: the text stays.
- Choosing a menu item while a dialog is open: nothing happens behind the dialog.
- Logging out from the menu's Settings: the menu disappears and the welcome page shows.
- A very long name, or 200% text size: the menu and cards do not overflow.
- A new person with no moods, tasks or entries: each card says what to do next.

### Task 1: Days without a mood stay without one

**Files:** `backend/routes/moods.js`, `backend/models/Mood.js`, readers of `moodLevel` in
`backend/routes/{users,friends}.js`, `lib/demo/demo_backend.dart`, `lib/demo/demo_seed.dart`,
`lib/screens/calendar/calendar_screen.dart`. Tests: `backend/test/moods.test.js`,
`test/demo/demo_backend_test.dart`.

- [ ] Failing test: posting `{dateKey, taskScore: 10}` on an empty day saves `moodLevel: null`,
  `moodLevelScore: 0`, `score: 10`. Posting `{dateKey, moodLevel: 4}` after it gives `score: 45`.
- [ ] Failing demo test with the same two calls.
- [ ] `moodLevel` falls back to `null`; the schema default goes. The current mood
  on profiles and in Buddies is the latest day that has one. `_MoodLog.moodLevel` becomes `int?`.
- [ ] Commit: `fix: keep days with only tasks free of a mood`

### Task 2: Know when the laptop layout applies

**Files:** create `lib/laptop/laptop_layout.dart`; modify `lib/main.dart`,
`lib/utils/transitions.dart`. Test: `test/laptop/laptop_frame_test.dart`.

**Produces:**
- `const double kLaptopWidth = 1024`
- `bool laptopLayoutEnabled` (tests may set it)
- `LaptopScope.of(BuildContext) -> bool`
- `class LaptopNav` with `static final instance`, `attach/detach(MoodiaryShellHandle)`,
  `observer` (a `NavigatorObserver`), and `ValueListenable<LaptopNavState>`
- marker classes `LaptopPage` (uses the whole width) and `LaptopFullPage` (hides the menu)
- `Widget laptopPage(Widget page)`: centers a page that has no laptop design at 900px

- [ ] Failing tests: at 1023px the frame is today's; at 1024px the page gets the full width; text
  typed at 1440px is still there at 375px.
- [ ] Frame gives pages a `MediaQuery` size without the menu's width.
- [ ] `FadeSlideRoute` and `StartupGate` pass pages through `laptopPage`.
- [ ] Commit: `feat: detect when the laptop layout applies`

### Task 3: Only the demo is framed

**Files:** `web/index.html`, `lib/demo/web_bridge_web.dart` (unchanged, checked).

- [ ] The two frame media queries move to `<style id="frame">`, removed at once unless
  `data-mode="demo"`.
- [ ] `iframe[src*="accounts.google.com"] { color-scheme: light; }` removes the white box.
- [ ] Check in a browser: app at 1440px has no frame, demo at 1440px is unchanged.
- [ ] Commit each: `feat: show the real app without a phone frame`,
  `fix: remove the white box behind the Google button`

### Task 4: The menu

**Files:** create `lib/laptop/laptop_menu.dart`; modify `lib/screens/app_shell.dart`,
`lib/screens/settings/settings_screen.dart`, `lib/theme/moodiary_colors.dart`. Test:
`test/laptop/laptop_menu_test.dart`.

**Produces:** `enum ShellSection { profile, buddies, home, forums, resources, journal, calendar,
settings }`, whose first five match `MoodiaryTab`; `MoodiaryShellState.select(ShellSection)`.

- [ ] Failing tests: every item opens its section with the menu still visible; Back returns to the
  previous section; Log out is in Settings and asks first; the light/dark switch works.
- [ ] Journal, Calendar and Settings become shell sections on laptops, rebuilt each time they open.
- [ ] The number beside Buddies is the count of waiting requests; hidden at zero.
- [ ] Log out moves to one shared function used by all screens that show it on laptops.
- [ ] Commit: `feat: add the laptop menu`

### Task 5: Home

**Files:** create `lib/screens/home/home_laptop.dart` (a `part` of `home_screen.dart`); modify
`home_screen.dart`. Test: `test/laptop/laptop_home_test.dart`.

- [ ] Failing tests at 1024 and 1440px, light and dark: the five moods, tasks with points, journal
  preview, seven days, score with message, streak and companion show without overflow; a message
  half typed survives a resize; an empty account shows its empty states.
- [ ] `_CompanionChat` gains `docked` and takes its text controller from Home.
- [ ] Days are faces from `moodLevel`; a day without a mood is an empty circle.
- [ ] Coming back to Home reloads moods and the journal preview.
- [ ] Commit: `feat: show the companion beside the day on laptops`

### Task 6: Welcome, login and sign-up

**Files:** create `lib/laptop/welcome_frame.dart`, `lib/screens/auth/login_laptop.dart` (a `part`);
modify `login_screen.dart`, `onboarding_screen.dart`, `verify_email_screen.dart`,
`reset_password_screen.dart`. Test: `test/laptop/laptop_welcome_test.dart`.

- [ ] Failing tests: a laptop starts on Log in with no slides; the left side says "student project,
  not a medical service"; the terms and policy open; Sign up and back keeps the email; a resize
  keeps typed text; an empty form shows its error.
- [ ] Commit: `feat: add the laptop welcome and login page`

### Task 7: Quiz, companion picker and the final check

- [ ] Both are `LaptopFullPage`, centered; the journal editor is one too until step 2, so the menu
  cannot discard a page someone is writing.
- [ ] Run all server and app tests and the analyzer.
- [ ] Browser run with made-up people on a throwaway database at 375, 800, 1024 and 1440px, light
  and dark. Compare phone pictures with the current release.
- [ ] Show Kent pictures and wait before step 2.
