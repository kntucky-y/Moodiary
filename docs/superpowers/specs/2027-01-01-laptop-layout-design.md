# Laptop layout for the Moodiary web app

Status: approved by Kent on 2027-01-01.

## Intent

Moodiary's web app shows a phone inside a picture of a phone, even on a laptop. People who open it
on a laptop should get an app made for a laptop. People who open it on a phone should get the phone
app, full screen, with no frame.

**Goals**

- One website that picks its layout from the window width, and switches when the window is resized.
- A laptop layout that uses the space: a fixed menu, lists beside their details, and the companion
  open beside the day on Home.
- The same look as today: Lexend, the hand-drawn faces, cream and near-black, one soft purple.

**Not goals**

- New features, new server endpoints or changes to stored data, except the one fix under Calendar.
- Changes to how the phone layout looks or works.
- Changes to the portfolio demo. It keeps its phone frame.
- Phone or desktop builds outside the browser. They keep the layout they have.

**It has failed if** the phone layout breaks, someone loses text they were writing, or the laptop
version is only the phone screen made wider.

## When each layout appears

| Window width | Layout |
| --- | --- |
| Under 720px | Phone layout, full screen, no frame (as today) |
| 720 to 1023px | Phone layout, centered with today's width limit, bottom bar, no frame |
| 1024px and up | Laptop layout |

- Width alone decides, not the device type or the window height.
- Resizing across 1024px keeps the current section, the open item and any unsent or unsaved text.
- Only the real web app (`MODE=app`) gets the laptop layout. The demo keeps the phone frame and the
  phone layout inside it.

## Approaches

Kent chose between three drawings of Home on 2027-01-01.

| Approach | Gives | Costs |
| --- | --- | --- |
| **A. Companion beside you** (chosen) | Chat always open beside the day; the same frame suits every section | The most familiar of the three |
| B. Open notebook | Feels like a real diary | Little room for the companion; does not suit Forums or Resources |
| C. Month of faces | Patterns at a glance | Empty for new people |

Two ideas from B and C are used where they fit best: the lined page in Journal, and the wall of
faces in Calendar. This was proposed to Kent, not asked for by him.

The pictures show the look and the arrangement. Where a picture and the text differ, the text wins.
Nothing people can do today is removed.

## The shared frame

- **Menu, left, 232px** (200px below 1280px): logo, Home, Journal, Calendar, Buddies, Forums,
  Resources. At the bottom: light/dark switch, Settings, and the person's name, which opens Profile.
  The menu stays visible in every section. Buddies shows the number of waiting friend requests.
- **Change companion and Log out** sit in Settings. Log out still asks first.
- The bottom bar, the slide-out menu and its button do not appear on laptops.
- **Full page, without the menu:** the personality quiz and choosing a companion. They keep today's
  centered layout, with the new colors and corners.
- The companion's chat panel is on Home only. The other sections need that space for their details.
- Details open beside their list, not as a new page or a bottom sheet. Short forms and
  confirmations open as centered dialogs.
- The browser's Back button closes the open detail first, then returns to the previous section.

## Screens

**Home** ([light](laptop-layout/home.png), [dark](laptop-layout/home-dark.png)). Two parts:

- The day: greeting and date, mood check-in, today's tasks beside the latest journal entry, and this
  week. The mood score, its message and the streak sit at the top right.
- Tasks show their points. Choosing one opens today's detail dialog, where it is marked as done.
- This week holds the last seven days as faces, the weekly message, its refresh button, and the
  buttons "Look at my day" and "Look at my week". The result opens under them.
- The companion, right, 376px (320px below 1280px): the existing companion chat, always open. Below
  1280px, tasks and journal stack in one column.
- Loading, empty and error states keep today's messages, inside the card they belong to.

**Buddies** ([picture](laptop-layout/buddies.png)). Requests and friends, 400px, beside the open
chat. The menu on each friend, their profile and partner requests work as today. Nothing is open at
first: the space says "Choose a buddy to start chatting". Find friends opens in the same space.

**Journal** ([picture](laptop-layout/journal.png)). Entries beside a lined page. Choosing an entry
opens it ready to edit; "New entry" opens a blank page. Saving is by button, as today. Leaving a
page for another entry with unsaved changes asks whether to save, discard or stay. Archived entries stay behind the
archive button.

**Calendar** ([picture](laptop-layout/calendar.png)). A month of faces beside the chosen day: its
mood, activities and score, with the form to log or change it. The drawing's journal text, tasks and
companion are not included. The trend chart sits under the month. Choosing another day with unsaved
changes asks first.

*A fix this needs.* Today, finishing a task on a day without a mood saves that day as "Okay" and adds
its 20 points (`backend/routes/moods.js`). The wall would show a face nobody chose. The server will
save such a day without a mood, and the calendar will show its score with an empty circle. Phones
get the same fix. Days already saved this way cannot be told apart from a real "Okay", so they stay.

**Forums** ([light](laptop-layout/forums.png), [dark](laptop-layout/forums-dark.png)). Posts beside
the open post and its comments. Writing a post and reporting open as dialogs. Nothing is open at
first: the space says "Choose a post to read it".

**Resources, Profile, Settings, Account and Notifications.** One column up to 960px wide, with cards
in two columns where both stay at least 360px wide. Notifications opens from Settings, as today.

**Welcome, login and sign-up** ([picture](laptop-layout/login.png)). One page replaces the phone's
introduction slides: the message and faces on the left, the form on the right. It starts on Log in.
The left side also says that Moodiary is a student project, not a medical service, and has the
light/dark switch. Email code and password reset use the same right side. The Google button keeps
Google's own look, without today's white box in dark mode.

## Text people are writing

- Unsent messages and comments are kept for each buddy, post and the companion until the page is
  closed or the person logs out.
- An unsaved journal page or calendar log stays as it was when the person opens another section and
  comes back. Nothing asks in the way.
- Closing or refreshing the browser tab, or logging out, warns if a journal page or calendar log is
  unsaved.

## Look

- Colors come from the app's theme (`lib/theme/moodiary_colors.dart`), never from single screens.
  Secondary text on laptop screens is darkened to pass WCAG AA (about `#62626C` on light).
- Purple is a soft fill with near-black text. Text is never purple on light.
- Flat surfaces with thin borders. The glass effect stays on phones.
- Spacing 4, 8, 12, 16, 24, 32, 48. Corners: 12 on buttons and fields, 16 on list items, 20 on
  cards, 24 on dialogs.
- Black companion drawings turn white in dark mode, on laptops only.
- Motion: cards settle in once when a section first opens; the detail fades in when the choice
  changes; buttons lift on hover. 150 to 250ms for feedback, 400 to 600ms for entrances. None of it
  runs under reduced motion or the app's data saver.

## Using it with a keyboard

- Everything works with Tab, Enter and Escape, with a visible focus ring.
- Enter sends a chat message or comment. Escape closes a dialog.
- Icon-only buttons have a label and a tooltip.

## Constraints

- One codebase. Screens keep their current data loading; the laptop layout arranges the same parts.
- No new packages.
- Widths inside a panel come from the panel, not the window. Several parts use the window today, such
  as chat bubbles.
- There is only one live copy of each chat, so messages are not loaded or shown twice.
- The app must never be built without `BACKEND_BASE_URL`.

## Delivery

Three pull requests. Each one works alone and is merged and published only with Kent's approval.

1. The mood fix, frame removed, shared menu, Home, and Welcome, login and sign-up. The welcome page is in this step
   because the "not a medical service" notice and the policy links are on the page being replaced.
   The quiz and companion pages are adjusted here too. Kent sees pictures before step 2 starts.
2. Buddies, Forums, Journal.
3. Calendar, Resources, Profile, Settings, Account and Notifications.

Until its step ships, a section shows today's layout beside the new menu, centered.

## Checks

- Automated tests at 375, 800, 1024 and 1440px wide, in light and dark: nothing overflows, and the
  right layout shows.
- Tests that resizing and changing section keep the section, open item and unsaved text.
- Server and demo tests that a day with only tasks has no mood.
- Phone pictures before and after each step, compared to show nothing changed.
- A full run in a browser with made-up people, at phone and laptop size, before each publish.

## Left to the builder

File and widget structure, how sections are kept alive, and how the browser's Back button is wired.
