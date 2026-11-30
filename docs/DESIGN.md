# Design system

The interface is deliberately quiet: warm paper, near-black ink, one accent and
a lot of air. Everything else is typography and spacing.

## Foundations

### Colour

Four complete palettes live in `lib/core/theme/palette.dart` as a single
`ThemeExtension`:

| Palette | Background | Use |
| --- | --- | --- |
| Light | `#FBFAF7` warm paper | default, daylight |
| Dark | `#101113` soft charcoal | evening |
| Night | `#000000` pure black | OLED, battery |
| System | follows the OS | any |

Each palette defines `ink` (primary text), `inkSecondary`, `inkTertiary`,
`surface`, `surfaceSunken`, `hairline`, `accent`, `accentSoft`, `userBubble`,
`codeBackground` and the semantic `danger`/`success`/`warning`.

Night mode raises the accent brightness and keeps body copy at `#EDEDEA`, which
clears WCAG AA on pure black without the halation that pure white causes on OLED.

Accents: saffron `#D98324` (default), emerald, indigo, rose. Each has a darker
seed for light mode and a brighter tint for dark/night, so contrast holds in
both directions.

### Typography

Three bundled variable fonts, no network fetch:

- **Instrument Serif** for display headlines (`Bogun nima yaratamiz?`). It gives
  the app its editorial voice without being decorative.
- **Inter** for every UI string. Full Latin Extended coverage, so `o‘`, `g‘`,
  `ʻ` and `’` render correctly in Uzbek.
- **JetBrains Mono** for code, model ids and numeric readouts.

The ramp in `typography.dart` is a single function of a `scale` factor, so the
Small / Default / Large preference rescales the entire app in one place.

### Spacing and shape

A 4-point scale (`Insets`) and a small radius set (`Radii`): 12 for rows, 16 for
cards, 20–26 for the composer, full pill for chips. No arbitrary numbers in
widget code.

### Motion

Three durations: 140 ms (press), 220 ms (state), 320 ms (theme). One easing
family, `easeOutCubic`, plus a custom entry curve. Only opacity, scale, slide and
colour animate — nothing that triggers layout.

## Components

| Component | Purpose |
| --- | --- |
| `Pressable` | every tap target; subtle scale + opacity + haptic |
| `AppButton` | primary / secondary / ghost / danger, three sizes |
| `AppSheet` + `SheetTile` | modal action sheets |
| `GlassSurface` | floating chrome with backdrop blur |
| `AuroraBackground` | the single, restrained radial glow behind home |
| `CodeBlock` | syntax-highlighted, scrollable, copyable |
| `MarkdownView` | tuned markdown stylesheet per palette |
| `BrandMark` / `AppIconMark` | the orbit mark, shared with the launcher icon |
| `BootSplash` | first frame while storage hydrates |

## The mark

A single tilted ring around a solid core, drawn by `OrbitPainter`. It suggests a
system in motion — an orbit — without leaning on the chat-bubble or sparkle
clichés of the category, and it never collides with the provider glyphs used
inside the app (star, diamond, hub).

- **Launcher:** saffron gradient tile (`#E7A24A` → `#C46F16`) with a soft
  highlight, full-bleed square for iOS and three adaptive layers for Android.
- **In-app:** the same orbit at 24–54 px inside an accent-coloured tile, or in
  plain ink when the surface is already tinted.
- **Legibility:** verified at 20, 29, 40, 60, 180 and 1024 px; the ring stays
  continuous and the core stays round at the smallest size.

Because `IconPainter` and `BrandMark` share `OrbitPainter`, changing the mark in
one place updates the store icon, the splash and every in-app appearance.

## Principles

1. **No hard-coded colours in widgets.** Read `context.palette`; that is what
   makes instant theme switching possible.
2. **No hard-coded user-facing strings.** Read `context.l10n`.
3. **Whitespace over dividers.** Use `hairline` (0.8 px) only where a boundary
   is genuinely needed.
4. **One accent per screen.** Accent marks actions and selection, never body
   copy.
5. **Motion explains, never decorates.** If an animation does not communicate a
   state change, remove it.

## Accessibility

- Body copy meets WCAG AA against every palette.
- Every icon-only control has a `tooltip` that doubles as its semantic label.
- Tap targets are 40–44 pt.
- Text scaling up to 1.4× is respected because sizes derive from one scale.
- The app never relies on colour alone: selected states also carry a check mark
  or weight change.
