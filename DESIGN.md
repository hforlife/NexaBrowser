# Design — NexaBrowser

Android browser, Material 3 in Flutter. Every surface here is an **Operate** surface: the user wants to get somewhere. The design aims for precision and restraint, not decoration. Reference used for the 2026-12-23 redesign: the clean, flat, nearly monochrome work of the *Never Before Seen* studio on Dribbble. It inspired the tone only; the controls are standard Material.

Tokens live in `lib/core/theme.dart`. Screens use colour **roles** (`scheme.primary`, `scheme.surfaceContainerHigh`…), never raw hex values. The one exception is `AppTheme.monogramColor`, which gives each site the colour of its initial.

## Colour

Strategy: **Restrained**. Neutral surfaces plus one accent.

| Role | Light | Dark | Use |
|---|---|---|---|
| primary | `#4F46E5` | `#A5B4FC` | main action (FAB), selection, the ad-blocker counter, focus |
| primaryContainer / on | `#E0E7FF` / `#1E1B4B` | `#312E81` / `#E0E7FF` | shield chip with its count, toggle tiles that are on |
| surface | `#FAFAFB` | `#1C1B24` | screen background (dark: violet-tinted charcoal, not black: user request 2026-12-24) |
| surfaceContainerLow | `#F4F4F6` | `#22212B` | cards, sheets |
| surfaceContainer | `#EFEFF2` | `#272630` | bottom bar |
| surfaceContainerHigh | `#E9E9ED` | `#2E2D38` | address bar, menu tiles |
| surfaceContainerHighest | `#E3E3E8` | `#373542` | background of the initials and icons |
| onSurfaceVariant | `#52525B` | `#B6B4C4` | secondary text (≥ 7:1 on surface) |
| outlineVariant | `#D9D9DE` | `#423F50` | 1 dp outlines; they replace shadows |

- The brand indigo `#6366F1` is the Nexa family colour and stays the seed of the scheme. Its use is kept scarce on purpose.
- The light greys are true neutrals (zinc-like); Material's default tint, which made them pinkish, is overridden.
- **Background gradient** (user request, 2026-12-24): a radial violet glow from the top left (`AppTheme.backgroundGradient`). Light theme: `#DCD3FF` → `#EEEAFD` → surface. Dark theme: `#4B3A8F` → `#2E2847` → surface. It is drawn by `AppBackground` behind the start page (the address bar is transparent there), the tabs screen and the group screens. It is never drawn behind web pages.
- **Private tab = dark theme**, whatever the phone's theme. Address bar, bottom bar, start page and tab card all switch to `AppTheme.dark()`. This is how a private tab is recognised at a glance.
- Site initials take one of 6 tones (indigo, teal, amber, rose, green, violet), picked by a hash of the domain, so a site always keeps the same colour. Each tone has a light and a dark version. No site icon is downloaded, because that would cost data.

## Icons

- **Phosphor Icons** (`phosphor_flutter`). They use the Regular stroke; the Fill variant is kept for active states (current home, bookmarked, shield, selected tab).
- Screens only use the names in `lib/core/app_icons.dart`. To swap one icon or the whole library, change that file only.
- Private browsing uses the detective icon. Tab groups use folders. Inactive tabs use an hourglass.

## Type

- Roboto (the system face), Material type scale. Titles use weight 600; there is no display face.
- All counters (blocked ads, Mo, tab count) use tabular figures: `AppTheme.tabularFigures`.
- Short labels (menu tiles, shortcuts, tab-sheet titles) use `FitLabel`: it never breaks a word. If the longest word does not fit, the label shrinks down to 75 % of its size, then ends with « … ».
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
- **Start page**: shortcuts, 4 per row, the initial in a 56 dp square. Below them, « Récemment visités » with 3 different sites.
  - « Masquer » hides that section; it comes back from the snackbar's « Annuler » or from Paramètres › Affichage.
  - Swiping a row removes it from the history.
  - The savings figures are no longer on the start page (user request, 2026-12-24); they stay in the shield sheet.
- **Tabs**: three sheets in a Material TabBar: « Onglets », « Privés » and « Groupes », each with its count.
  - Each sheet has one FAB, matching it: « Nouvel onglet », « Onglet privé », « Nouveau groupe ».
  - The top-right menu holds: new private tab, new group, « Tout restaurer », close inactive tabs, close all tabs, and tab settings.
  - Tab cards (max 240 dp wide) show site, title on 3 lines and state (« Affiché », « En veille », « Chargement… »). Swipe to close; long-press to put the tab in a group or take it out.
  - **Inactive tabs**, as in Chrome: normal tabs not shown for N days are collapsed into an « Onglets inactifs » block at the top of the first sheet, with « Tout restaurer » and « Tout fermer ». N is 7, 14, 21 (default) or never, set in Paramètres › Onglets.
  - **Groups**: each has a name and one of 6 colours. A group card lists its first 3 tabs. Its screen allows renaming, changing the colour, ungrouping, closing the group and opening a new tab in it. A group never exists without tabs, and private tabs never join a group.
- **Menu**: a header with the current page (initial, title, address), or « Menu » on the start page, and a tonal settings button on the right. Below it, 9 tiles laid out like Android quick settings: new tab, private tab, bookmark, bookmarks, history, downloads, **Extensions**, desktop version, data saver.
  - Toggle tiles fill with `primaryContainer` and spell out « Activée » / « Désactivée ».
  - Everything fits without scrolling.
- **Extensions**: one card per built-in extension, with its own on/off switch. Today there is only the ad blocker.
  - The card shows « Compatible avec les listes de uBlock Origin », the number of active rules and the savings.
  - Below the card: blocker options (hide ad slots, allowed sites), the filter lists as switches with their state (« Intégrée à l'app », « Mise à jour : … », « Téléchargée à l'activation »), updates, and the credits and licences.
- **Shield sheet**:
  - the site and what was blocked on this page;
  - the per-site switch;
  - a « Depuis le … » block with two figures, data saved and items blocked.
- **Video button**: an extended FAB that reads « 2 vidéos ».

## Motion

Material defaults. The one added motion is the shield chip growing when the first ad is blocked (200 ms, ease-out cubic).

## Do not

- Download favicons or images for the interface.
- Add shadows or glass effects, or gradients other than the background glow.
- Show a state by colour alone.
- Use more than one FAB per screen.
