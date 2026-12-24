# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users
Mobile users in West Africa, Mali first, on entry-level Android phones (2–3 GB of memory) with metered mobile data bought as prepaid bundles counted in Mo/Go. They browse news, social sites, Wikipedia and shopping, and save videos to watch offline. *(Inferred from the README, the default shortcuts and the code; not stated by the user in an interview.)*

## Product Purpose
A light Flutter web browser that spends as little data and memory as possible: it blocks ads and trackers, can stop loading images, detects videos on a page and downloads them, and keeps at most 3 pages in memory.

## Positioning
The savings are shown to the user in the unit of their data bundle: megabytes saved by the ad blocker are an *estimate* (20 KB per blocked request), always labelled as such.

## Capabilities and Constraints
- Up to 12 tabs, of which 3 stay loaded. The others are "en veille" and reload when opened.
- Private tabs: no history and no cache, but cookies are shared with normal tabs.
- Downloads go to Download/NexaBrowser. YouTube videos may not be offered for download (Google Play rule).
- Can be set as the default browser, and receives shared links.
- Ad blocker (user request, 2026-12-24): the adblock-rust engine (Brave, MPL 2.0) reads uBlock Origin / EasyList filter syntax. It is on by default and can be switched off in Extensions, or per site.
  - EasyList and EasyPrivacy are bundled (CC BY-SA 3.0, credited to « The EasyList authors »). The other lists are downloaded from their authors when enabled.
  - It is not uBlock Origin itself: Android WebView cannot run browser extensions, and uBO scriptlets are not applied. The app must not use the uBlock Origin name for itself; « compatible avec les listes de uBlock Origin » is the allowed wording.
- All interface text is in French.
- Site icons are not downloaded (it would cost data): sites are shown as coloured initials.

## Brand Commitments
- Brand colour is the Nexa family indigo `#6366F1`, shared with NexaFiles and used in the app icon. Confirmed by the user on 2026-12-23.
- App id `com.hdeveloppement.nexabrowser`.

## Product Principles
- Every megabyte counts: no decoration that costs data or memory.
- Say what the browser did, in words (blocked, saved, en veille), not only with colour.
- Familiar Android behaviour first: system Back, Material components, quick-settings-like toggles.

## Accessibility & Inclusion
Text must stay readable at large system font sizes and in bright outdoor light; states are never shown by colour alone.
