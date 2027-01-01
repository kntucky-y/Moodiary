# App redesign, part 1: where things live

**Goal:** Every action has one obvious home, and daily pages are one tap away on phones.

**Architecture:** `MoodiaryShell` already holds all eight sections. Phones now use the same sections as
laptops instead of opening some of them as pages on top, so the bottom bar is always there. Two
sections have a parent on phones: Resources goes back to Home, and Settings to Profile. Buddies and
Forums share the Community tab.

**Spec:** `docs/superpowers/specs/2027-01-01-app-redesign-design.md`, part 1. Built in one session,
without subagents.

## Constraints

- No new packages. New widgets use the theme's colors, in light and dark.
- Motion and the new pop-ups come in part 3; the glass look of old cards comes in part 2. Parts that are
  written new here (the bar, page headers, the switch) get the final look at once.
- The demo's built-in server answers like the real one.

## Review focus

- A mood saved in Calendar shows on Home and Profile, and lights the flame once.
- Unsaved journal text and an open mood survive a change of tab, and Log out names them.
- A notification about a buddy who is gone opens Buddies and says so, instead of doing nothing.
- Back on a phone goes from Resources to Home and from Settings to Profile, and still leaves the app
  from the main tabs.
- The bar fits at 320 px and with large text, and no page hides its last item under it.

## Tasks

1. **Server.** `friend_request` and `friend_accepted` notifications through `emitNotification`, which
   skips people who blocked or muted the sender. `POST /api/notifications/read-all` takes an optional
   `friendshipId`, and the list also returns `unreadMessages`. The demo's server matches.
   Test: `backend/test/friend_notifications.test.js`, `test/demo/demo_backend_test.dart`.
2. **Counts.** `lib/services/inbox.dart`: `Inbox.instance` with `unread`, `messages` and `requests`
   (`ValueNotifier<int>`), `refresh()`, `readChat(friendshipId)`. Replaces the count in the laptop menu.
3. **Bar and headers.** `lib/widgets/phone_bar.dart` (`PhoneBar`), `lib/widgets/phone_header.dart`
   (`PhoneHeader(title, subtitle, actions, back)`), `lib/widgets/community_switch.dart`.
   `MoodiaryTab.parent` for Back and for the highlighted tab. Journal and Calendar keep their state and
   load again when shown.
4. **Bell.** `lib/widgets/notification_bell.dart` on Home and in the laptop menu. `LaptopNav.openChat(id)`
   next to `openPost(id)`; `NotificationsScreen` opens what an item is about and marks it read.
5. **Log out.** `lib/utils/log_out.dart`: `confirmAndLogOut(context)`, used by Profile only.
6. **Profile.** Companion, Settings, Public profile and Log out below the person, on both layouts.
7. **Settings.** Theme and less motion, reminders and "Email me my week", password, blocked and muted
   people, about, Delete account last. Nothing is sent by opening the page.
8. **Home, Buddies, Journal, Resources.** Order from the spec; tap opens the chat, ••• the rest; archive
   inside the entry; Back on Resources.
9. **Remove** `app_sidebar.dart`, the seven log-outs, the old `_BottomNav` and the hidden-bar plumbing.
10. **Checks.** `test/phone_test.dart` at 320 and 375 px in both themes, all suites, a real local
    server with two accounts, pictures of every page on a phone and a laptop.
