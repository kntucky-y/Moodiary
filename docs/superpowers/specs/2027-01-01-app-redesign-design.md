# Moodiary redesign: everything where people expect it

Status: waiting for Kent's approval.

## Why

Kent built Moodiary without a background in interface design, and actions ended up in odd places. His example: Profile has no Log out. People should find each action where they first look, and the app should feel alive.

## Goals

- Daily actions are one tap away on a phone.
- Every page has a way back, and every action has one obvious home.
- Pop-ups are useful: they say who, what, and what to do next.
- Phones and laptops look like the same app.
- Movement explains what happened.

## Not in this work

- New features such as group chats or new kinds of tracking.
- Push notifications on phones.
- New drawings, a new font or a new accent color.

## What would make it a failure

- Features get lost in the move.
- Animations make the app feel slow or tiring.

## Approaches

| Phone bottom bar | For | Against |
| --- | --- | --- |
| **Home, Journal, Calendar, Community, Profile** (Kent's choice) | Daily features are one tap away | Buddies and Forums share a tab; Resources moves to Home |
| The current five | Nothing moves | Journal and Calendar stay hidden |

## What is wrong today

- Phones: Log out is only in the slide-out menu. Journal and Calendar are in neither menu, and have no Back button or bottom bar.
- Notifications are inside Settings, with no bell. Friend requests create no notification.
- Tapping a message pop-up only closes it.
- Almost all other feedback (86 places) is the same plain bar, and some of it shows raw server errors.
- Home opens with AI insights, before "How are you today?".
- Tapping a buddy opens a menu instead of the chat.
- Opening Settings sends a weekly report again when that switch is on, and nothing sends the report weekly.

## Part 1: where things live

**Phone bar:** Home, Journal, Calendar, Community, Profile. The slide-out menu is removed. Each tab keeps its place and unsaved text when you leave it. Community shows a count of unread messages and requests.

**Laptop menu:** unchanged, with a bell beside the Moodiary name.

| Page | What it holds |
| --- | --- |
| Home | Greeting, bell, mood, tasks, companion, this week, Find support |
| Journal | Entries, write button, archive. Delete is inside the entry |
| Calendar | Month, the chosen day, mood trend |
| Community | Buddies and Forums, with a switch at the top |
| Buddies | Tap opens the chat. The ••• button: view profile, partner, unfriend |
| Profile | You, streak, personality type, your posts; then edit, companion, settings, privacy, and Log out last |
| Settings | Theme, notifications, password and security, blocked and muted people, less motion, about, and Delete account last |
| Notifications | Opened from the bell. Tapping one opens what it is about |
| Resources | Opened from Find support on Home; has a Back button |

- Log out asks first, and names any unsaved text, on phones as on laptops. On laptops it moves from Settings to Profile.
- "Data saver mode" is renamed "Less motion", since reducing motion is what it does.
- The weekly email switch and its test button become one button: **Email me my week**. A true weekly email needs a scheduled job on the server and can come later.

## Part 2: one look

- Real glass, in light and dark (changed at Kent's request; the first version had flat cards). Today's
  glass looks gray because nothing colorful is behind it and every card uses it.
  - A soft, still background in the app's lavender, pink and blue sits behind each page, so there is
    something for the glass to blur.
  - Layers that float use clear glass: the bottom bar, headers once the page scrolls, pop-ups, sheets
    and dialogs. Strong blur, a light see-through fill and a thin bright edge; no gray and no glow.
  - Cards that hold reading text use a more solid glass, so text keeps WCAG AA contrast.
  - Glass never sits on glass. Less motion and weak devices get a solid fill with the same shape.
  - Phones and laptops share the spacing, lines and corners.
- Headers are a title and its actions. The date stays only on Home.
- Icons for clear actions, with a name for screen readers; words where no icon is obvious.
- Corners: 12 on controls, 20 on cards, 24 on sheets and dialogs.
- The app's font on every button; some phone buttons use another font today.

## Part 3: pop-ups and motion

**Three kinds of message, each with its own place**

| Kind | Where | Behavior |
| --- | --- | --- |
| From people: message, friend request, request accepted | Phone: top. Laptop: bottom right | Picture or initial, name, text. Tap opens it. Swipe or close dismisses. Waits while pointed at. Several from one person become one with a count |
| Done: saved, archived, sent | Small pill above the phone bar; bottom center on laptops | A tick draws itself. Archive offers **Undo**. Leaves after 4 seconds, or 8 with Undo |
| Problem | Same place as Done | Plain words, never raw errors. Stays until closed, with **Try again** where that helps |

- When a pop-up from a person leaves, the bell gives one small swing and its count goes up.
- No pop-up for a chat that is already open.
- The server creates notifications for friend requests and accepted requests. Blocked and muted people never cause one.

**Motion everywhere it explains something**

| Moment | Motion |
| --- | --- |
| Changing tabs | The lavender pill slides to the new tab, its icon fills, and the page fades in |
| Opening a page or entry | It rises and fades in; Back reverses it |
| First view of a page | Cards arrive one after another, once |
| Choosing a mood | The face bounces and the others step back; the points count up |
| Finishing a task | The box fills, the tick draws, the points count up |
| Streak kept today | The flame lights, as now |
| Liking a post | The heart pops and the count rolls |
| Chat | New messages slide in from their side; typing dots breathe |
| Lists | Removed items fold away; restored ones return |
| Loading | Soft placeholder shapes instead of spinners |
| Buttons | Press in slightly on touch; lift slightly on hover |

- Feedback takes 150 to 250 ms, and entrances 400 to 800 ms. Only position, size scaling and transparency move, so it stays smooth.
- Nothing loops except typing dots and loading shapes.
- With reduced motion or Less motion on, changes appear at once and nothing is lost.

## Part 4: each screen's details

Go through every screen at 375 px and on a laptop, in light and dark: empty, loading and error states, button placement, wording, and touch targets of at least 44 px. This includes onboarding, login, the personality quiz and choosing a companion.

## Constraints

- No new packages. Free services only.
- The web app, the recruiter demo and the phone builds share this code, so all get the redesign.
- Pages keep their logic; this changes where things are and how they look. Server changes are limited to the new notifications.

## Order and release

Parts 1 to 4, in order. Each ends with something Kent can open and check, all tests passing, and his go-ahead for the next. Merging and publishing are asked for separately.

## How we know it works

- Every action available today is still reachable, checked against a written list.
- Log out, Journal and Calendar are each at most two taps from Home.
- Tapping each kind of notification opens the right place.
- Opening Settings sends no email.

## Left to the builder

File layout, names, and exact animation curves within the limits above.
