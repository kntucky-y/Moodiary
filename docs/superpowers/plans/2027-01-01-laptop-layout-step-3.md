# Laptop Layout, Step 3: Implementation Plan

**Goal:** On a laptop, Calendar shows a month of faces beside the chosen day, and Resources, Profile,
Settings, Account and Notifications use a page up to 960px wide. Phones and the demo keep their layout.

**Architecture:** As in step 2, each screen keeps its state class and data loading, and its `build`
hands over to a `*_laptop.dart` part. Settings and Account show the same cards on both, so their
cards are only arranged differently. The mood being logged moves into `Drafts`, and the phone's sheet
and the laptop's panel both edit that one draft.

**Spec:** `docs/superpowers/specs/2027-01-01-laptop-layout-design.md`. The constraints of step 1 apply.
Clear actions are icons with a tooltip; words stay where no icon is clear.

## Review focus

- A log that fails to save stays unsaved, and the month goes back to what it showed.
- Loading moods never replaces a log that is being changed.
- Choosing another day with unsaved changes asks; opening another section does not.
- Resizing with an unsaved log open moves it between the panel and the phone's sheet.
- A day with only tasks shows an empty circle with its score, not a face.
- Canceling a profile edit brings back the saved text and picture.
- Clinic details open beside the map, not in a sheet.

## Tasks

1. **Shared parts.** `MoodDraft` in `drafts.dart`, warnings for it on closing the tab and logging out,
   the save question and the face button shared with Journal, `laptop_page.dart` (title, actions, two
   columns), chips and cards in `laptop_theme.dart`.
2. **Calendar.** `calendar_laptop.dart`.
3. **Resources.** `resources_laptop.dart`.
4. **Profile.** `user_profile_laptop.dart`.
5. **Settings, Account, Notifications.** `notifications_laptop.dart`; the other two rearrange their cards.
6. **Checks.** Tests at 1024 and 1440px in both themes and at 375px, browser pictures, phone pictures
   compared with `main`.
