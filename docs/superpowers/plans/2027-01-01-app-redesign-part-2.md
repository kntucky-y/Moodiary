# App redesign, part 2: one look

**Goal:** real glass and one organized look on phones and laptops, in light and dark.
**Spec:** `docs/superpowers/specs/2027-01-01-app-redesign-design.md`, part 2.

## Look

- **Palette:** lavender `#D9CBFA`, blush `#FBD9E5` and sky `#CFE4FB` behind the pages, ink `#1A1A2E` on
  white glass. Dark: deep blue-violet `#14131F` with the same three, toned down.
- **Font:** Lexend everywhere, buttons included.
- **Standout:** one of the soft colors behind the page is today's mood.

## Rules

- `Backdrop` paints the soft colors once per page, lined up with the window, so pages join without a seam.
- `GlassContainer` is the card: a light see-through fill, a bright edge, no blur. Blurring a soft color
  gives the same color, so blur there only costs frames.
- `GlassContainer(floating: true)` blurs what is behind it: the bar, headers once the page scrolls,
  sheets, dialogs and pop-ups.
- A glass card inside glass becomes a plain soft fill.
- Less motion gives floating glass a solid fill.
- Phones use the laptop's button, field and dialog theme. Home uses the same cards on both.
- No new packages.

## Steps

1. Backdrop, glass, colors, shared theme, headers that turn to glass, glass dialogs and sheets.
2. Home, Journal and Calendar on phones.
3. Community, chats, Profile, Settings and the remaining pages on phones.
4. Laptop panels and menu.
5. Contrast test for text on glass, all tests, pictures in both themes.
