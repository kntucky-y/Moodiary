# App redesign, part 3: pop-ups and motion

**Goal:** messages that say who, what and what to do next, and movement that explains what happened.
**Spec:** `docs/superpowers/specs/2027-01-01-app-redesign-design.md`, part 3.

## Pop-ups

- `lib/utils/in_app_notifications.dart` holds every message, drawn on floating glass in one overlay entry:
  - `showFromPerson(...)`: initial, name and text. Top on phones, bottom right on laptops. Tap opens it;
    swipe or the close icon dismisses it; it waits while pointed at. Messages from one person join into
    one with a count.
  - `showDone(text, undo:)`: a pill with a tick that draws itself. 4 seconds, or 8 with Undo.
  - `showProblem(text, retry:)`: stays until closed.
- On laptops both kinds share one column, so they never cover each other.
- No page uses `SnackBar` any more, and no message shows a raw error or a server reply.
- Archiving offers Undo instead of asking first. It still asks when unsaved text would be lost.
- The bell counts a message once its pop-up has left, and swings once.
- Answering a friend request marks its notification as read, on the server and in the demo.

## Motion

- Tabs: the icon fills and the page fades in.
- Mood: the chosen face bounces and the others step back.
- Tasks: the box fills and the tick draws.
- Likes: the heart pops and the count rolls.
- Chat: new messages slide in from their side; typing dots breathe.
- Lists: removed items fold away and restored ones return.
- Loading: soft shapes instead of a spinner on pages. Small spinners stay inside buttons.
- Buttons press in on touch and lift on hover.
- Every one of these is skipped with reduced motion or Less motion on.
- No new packages.

## Review focus

- A page that closes before its message shows: the message still appears.
- Undo pressed after leaving the page: the item still returns.
- Logging out with a message on screen: it goes away with the account.
- Three messages from one person in a row: one pop-up that says 3.
- A message while its chat is open: no pop-up.
