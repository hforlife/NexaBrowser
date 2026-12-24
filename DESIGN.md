# Design — NexaBrowser

Android browser, Material 3 in Flutter. Every surface here is an **Operate** surface: the user wants to get somewhere. The design aims for precision and restraint, not decoration. Reference used for the 2026-12-23 redesign: the clean, flat, nearly monochrome work of the *Never Before Seen* studio on Dribbble. It inspired the tone only; the controls are standard Material.

Tokens live in `lib/core/theme.dart`. Screens use colour **roles** (`scheme.primary`, `scheme.surfaceContainerHigh`…), never raw hex values. The one exception is `AppTheme.monogramColor`, which gives each site the colour of its initial.

## Colour

Strategy: **Restrained**. Neutral surfaces plus one accent.

| Role | Light | Dark | Use |
|---|---|---|---|
| primary | `#4F46E5` | `#A5B4FC` | main action (FAB), selection, the ad-blocker counter, focus |
| primaryContainer / on | `#E0E7FF` / `#1E1B4B` | `#312E81` / `#E0E7FF` | shield chip with its count, toggle tiles that are on |
| surface | `#FAFAFB` | `#0F0F12` | screen background |
| surfaceContainerLow | `#F4F4F6` | `#16161A` | cards, sheets |
| surfaceContainer | `#EFEFF2` | `#1B1B20` | bottom bar |
| surfaceContainerHigh | `#E9E9ED` | `#232329` | address bar, menu tiles |
| surfaceContainerHighest | `#E3E3E8` | `#2C2C33` | background of the initials and icons |
| onSurfaceVariant | `#52525B` | `#A1A1AA` | secondary text (≥ 7:1 on surface) |
| outlineVariant | `#D9D9DE` | `#34343B` | 1 dp outlines; they replace shadows |

- The brand indigo `#6366F1` is the Nexa family colour and stays the seed of the scheme. Its use is kept scarce on purpose.
- The greys are true neutrals (zinc-like). Material's default tint, which made them pinkish, is overridden.
- **Private tab = dark theme**, whatever the phone's theme. Address bar, bottom bar, start page and tab card all switch to `AppTheme.dark()`. This is how a private tab is recognised at a glance.
- Site initials take one of 6 tones (indigo, teal, amber, rose, green, violet), picked by a hash of the domain, so a site always keeps the same colour. Each tone has a light and a dark version. No site icon is downloaded, because that would cost data.

## Type

- Roboto (the system face), Material type scale. Titles use weight 600; there is no display face.
- All counters (blocked ads, Mo, tab count) use tabular figures: `AppTheme.tabularFigures`.
- Text follows the Android font size. The tab cards and the menu grid adapt to it: 2 tiles per row once a tile would be narrower than `textScaler.scale(105)` dp.

## Shape and depth

- Radius 16: cards, menu tiles, banners. Radius 30 % of the size: the site initials. Pill: the address bar.
- No shadows except on the FAB. Depth comes from the surface step plus a 1 dp `outlineVariant` outline.
- The selected tab gets a 2 dp `primary` outline, plus an « Affiché » label with an icon, so the state never depends on colour alone.

## Components

- **Address bar**: one pill holding lock (or search), address, shield and reload.
  - The shield shows the blocked count as a `primaryContainer` chip.
  - While editing, the shield and reload give way to « Effacer ».
- **Bottom bar**: back, forward, home, tabs counter, menu. Material arrows, not iOS chevrons.
  - Home is filled when the start page is shown.
  - The menu shows a dot while downloads are running.
- **Start page**, from top to bottom:
  - shortcuts: 4 per row, the initial in a 56 dp square;
  - the savings banner: « ≈ X de forfait économisés », always marked as an estimate;
  - « Récemment visités »: 3 different sites.
- **Tabs**: a grid of cards (max 240 dp wide) showing site, title on 3 lines and state.
  - The state reads « Affiché », « En veille » or « Chargement… ».
  - Swiping a card sideways closes the tab.
  - Private tabs are in their own dark section with « Tout fermer ».
  - There is one FAB, « Nouvel onglet »; a new private tab comes from the app bar.
- **Menu**: the current page (initial, title, address), then 9 tiles laid out like Android quick settings.
  - Toggle tiles fill with `primaryContainer` and spell out « Activée » / « Désactivée ».
  - Everything fits without scrolling.
- **Shield sheet**:
  - the site and what was blocked on this page;
  - the per-site switch;
  - a « Depuis le … » block with two figures, data saved and items blocked.
- **Video button**: an extended FAB that reads « 2 vidéos ».

## Motion

Material defaults. The one added motion is the shield chip growing when the first ad is blocked (200 ms, ease-out cubic).

## Do not

- Download favicons or images for the interface.
- Add shadows, gradients or glass effects.
- Show a state by colour alone.
- Use more than one FAB per screen.
