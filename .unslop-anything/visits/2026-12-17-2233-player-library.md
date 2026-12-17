# Fast Music — player and library polish

Scope: native macOS menu-bar player, favorites, recent searches, collection and search. Light treatment; existing dark/yellow identity and navigation retained.

## Findings and changes
- `Sources/FastMusic/PlayerView.swift`, libraryPanel: `.hidden` still showed the legacy macOS scrollbar in an actual NSHostingView capture. Changed to `.never` plus `showsIndicators: false`. Before/after captures confirm the gutter is gone.
- Same file, shortcut/tab surfaces: removed inactive tile outlines and outer tab outline, softened panel/divider borders. Existing selected outline remains. Added shared row hover/pressed states and consistent recent-search row spacing.
- Same file, empty/error state: failed content requests no longer also say the library is empty. Long detail headings and catalog subtitles truncate, with the full heading available in a tooltip.
- Same file, transport: loading can be cancelled or skipped, with the correct accessible Play label.
- `Sources/FastMusic/MusicStore.swift`, prepare/togglePlayback: a failed AVPlayer used to be reused. It is now released; Play requests a fresh stream URL. A single successor is prebuffered, including shuffle selection and wave batch continuation.

## Evidence
- Live Happ VPN connected. Account, liked tracks, signed stream metadata, audio HTTP 206 and muted AVPlayer playback succeeded. The audio server redirects with HTTP 308 to a Yandex HTTPS CDN; the diagnostic follows only allowlisted URLs, never sends OAuth to the CDN.
- One local sample: cold AVPlayer startup 6.29 s; prebuffered transition 0.16 s. This is a sample, not a guarantee or a VPN bypass. AVPlayer buffered 118.23 seconds despite the 5-second preferred buffer hint; only one successor is held.
- Eight Swift tests passed, including preload consumption and cancellation/queue-replacement races. Release build passed.
- Actual native screenshots inspected for favorites, recent and collection, with demo data explicitly labeled. Screenshot files are in the session temporary directory, named `music-library-before.png` and `music-*-after.png`.
- Detector findings were fixed text sizes (including SF Symbol sizes). Existing reference-locked 392pt desktop typography retained; this was not an iOS Dynamic Type audit.

## Assessment
Estimated after score: 19/24 — Task path 3, Truth 4, Native fit 3, States 3, Access ~2, Specificity 4. Native controls, music-first content and the yellow identity remain. Fewer decorative outlines, no navigation changes, no new dependencies.

Not checked: all VPN exit servers, long-session CPU/memory profiling, full keyboard/VoiceOver walkthrough, larger accessibility text, light mode (project is deliberately dark-only). No independent reviewer was used. UI scrolling and hover interactions still need a user check in the live popover; static captures verify appearance only.
