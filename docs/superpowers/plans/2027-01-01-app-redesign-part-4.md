# App redesign, part 4: every screen and every state

**Goal:** No screen misleads, dead-ends or hides an action: failed loads say so and can be tried again, empty pages offer the next step, and every button is at least 44 px.

**Spec:** [2027-01-01-app-redesign-design.md](../specs/2027-01-01-app-redesign-design.md), part 4.

**Found by:** photographing every screen at 375 px and 1440 px in light and dark, measuring every button, and reading what each page does when its request fails.

## Limits

No new packages. Pages keep their logic. Glass never on glass. Kent's own drawings. Words on buttons only in dialogs, empty pages and failures.

## Findings and fixes

1. **A failed load looks like lost data.** Journal, Buddies, a chat, Find friends, Forums and Notifications show "No entries yet" and the like when the server cannot be reached.
   New `lib/widgets/page_note.dart`: `PageNote({asset, text, action, onAction})` and `LoadFailed({what, onRetry})`, used by all of them. Calendar shows a problem message with Try again when it has nothing saved.
2. **Empty pages are a line of gray text.** They use `PageNote` with a drawing and, where there is one, the next step.
3. **Starting the app offline logs the person out.** Only a refused login may clear the session.
4. **Actions that fail in silence.** Answering a friend request, confirming or resending the email code, searching a chat, and sending an incomplete post or report.
5. **Raw errors on screen.** Mood analysis, clinics and the quiz print the error itself. They use `plainReason`.
6. **Placement.** Archives on phones get Back in place of a second archive icon, and Back leaves them. Opening Forums on a phone shows the feed, not the last post. Posts on your own profile open.
7. **Small targets.** Switches with sections, chips, the legal links and the author's name grow to 44 px.
8. **Lost text.** "Create a post" keeps what was written until it is published.
9. **Wording.** Dates on Profile, the hint in Resources, and the log-in, reset and quiz messages.
10. **Loading.** Startup and matching use the app's drawing and shapes in place of a bare spinner. Shapes inside a card lose their own cards.

## Review focus

- The list has old data and the refresh fails: the old data stays.
- Try again works, and the failure goes away once it does.
- Large text at 320 px fits the notes.
- A failed archive load does not show the archive as empty.
- An offline start keeps the login; a refused login still ends it.

## Checks

`flutter analyze`, all app and server tests, each commit builds, pictures in both themes at 375 px and 1440 px, then "How we know it works" from the spec.
