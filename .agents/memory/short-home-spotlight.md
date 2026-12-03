---
name: Short home spotlight and extension routing
description: The short-drama home owns a three-card spotlight component; every source entry point must route shorts to /shortHome.
---

`short-spotlight` is the short-drama hero: `ShortSpotlightCarousel` in
`lib/modules/media/short_spotlight_cards.dart`, a `PageView` with
`viewportFraction .62` that renders the active portrait poster centred and its
neighbours peeking from each edge (scaled, dimmed, slightly rotated while the
pager scrolls), plus a caption and paging dots. Tapping a peeking poster
centres it; tapping the centre poster opens it.

It is registered three times so every surface agrees:
- `gallery_component_catalog.dart`: id `short-spotlight`, alias
  `short-hero`, `galleryFamily: GalleryComponentFamily.shortSpotlight`,
  category `EXTENSIONS SHORT`.
- `layout_component_registry.dart`: the family maps to
  `LayoutComponentRenderer.spotlight`, with `verticalSpotlight` previews.
- `gallery_component_renderer.dart`: the `short-spotlight` / `short-hero`
  cases build the carousel and the section renders it full-bleed (no header).

**Why:** `ShortHomeScreen` wraps `WatchExtensionHomeScreen`, so the short home
used to inherit the generic Watch hero, and short sources opened from Browse,
global search, the bypass notification or a restored session pushed
`/mangaHome` and landed on the manga listing.

**How to apply:** `WatchExtensionHomeScreen.spotlightComponent` swaps any
`spotlight` section a short extension declares (the layout JSON still drives
the data), and `ShortHomeScreen` passes `short-spotlight`. Keep every
`Source` dispatch point routing `ItemType.short` to `/shortHome`; the
`mangaHome` builder also redirects shorts there as a fallback. Never give the
short home a manga or Watch hero again.
