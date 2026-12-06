import 'package:flutter/widgets.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';

/// The Marketplace tabs, in display order.
///
/// The screen used to keep two parallel lists — one of icons, one of captions —
/// which meant adding a tab in one place and forgetting the other produced a
/// `RangeError` at runtime instead of a compile error. Everything is derived
/// from this single list, so the two can no longer drift apart.
enum MarketplaceTab {
  forYou(Broken.category),
  watch(Broken.video),
  manga(Broken.bookmark),
  music(Broken.musicnote),
  games(Broken.game),
  novels(Broken.book_1),

  /// Vertical short dramas (ReelShort-style sources).
  short(Broken.video_vertical),

  /// Native plugins, tools and downloadable engines.
  plugins(Broken.element_4);

  const MarketplaceTab(this.icon);

  final IconData icon;

  String label(AppLocalizations l10n) => switch (this) {
    forYou => l10n.catalog_tab_for_you,
    watch => l10n.catalog_tab_watch,
    manga => l10n.catalog_tab_manga,
    music => l10n.catalog_tab_music,
    games => l10n.catalog_tab_games,
    novels => l10n.catalog_tab_novels,
    short => 'Short',
    plugins => l10n.nav_plugin,
  };
}
