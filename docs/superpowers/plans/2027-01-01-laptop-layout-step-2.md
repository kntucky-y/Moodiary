# Laptop Layout, Step 2: Implementation Plan

**Goal:** On a laptop, Buddies, Forums and Journal show their list beside the open chat, post or
page. Phones and the demo keep their layout.

**Architecture:** Each screen keeps its state class and data loading. On laptops its `build` hands
over to a `*_laptop.dart` part that lays out the same state. A shared `LaptopSplit` draws the list,
the space beside it and the "choose one" hint. The open item moves between the space beside the list
and the phone's page when the window is resized.

**Spec:** `docs/superpowers/specs/2027-01-01-laptop-layout-design.md`. The constraints of step 1 apply.

## Review focus

- Resize with a chat, post or page open: the item stays open and its unsent text stays.
- Browser Back closes the open item before it leaves the section.
- Only one live copy of a chat, also right after a resize.
- A buddy who unfriends you while the chat is open: the space goes back to the hint.
- A comment or message that fails to send is not lost.
- Logging out clears every unsent text, so the next person never sees it.
- Refreshing the post list keeps the open post's comments.

## Tasks

1. **Shared parts.** `lib/laptop/drafts.dart` (unsent text and the open journal page, in memory
   only, cleared when the shell closes), `lib/laptop/leave_warning*.dart` (browser warning),
   `lib/laptop/laptop_split.dart` (`LaptopSplit`, `LaptopListItem`), `lib/laptop/laptop_detail.dart`
   (moves the open item on resize), Back and "open this post" in `laptop_nav.dart` and
   `app_shell.dart`, icon buttons, menus and cards in `laptop_theme.dart`.
2. **Buddies.** `friends_laptop.dart`, `friend_chat_laptop.dart`, Find friends beside the list,
   search as a dialog. Enter sends, Shift+Enter starts a new line.
3. **Forums.** `forums_laptop.dart`, post and report dialogs at a readable width.
4. **Journal.** `journal_laptop.dart` with the lined page, save, discard or stay, warnings on closing
   the tab and logging out.
5. **Checks.** Tests at 375, 1024 and 1440px in both themes, all tests, browser pictures, phone
   pictures compared with `main`.
