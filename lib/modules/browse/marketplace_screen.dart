import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:isar_community/isar.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/eval/model/source_preference.dart';
import 'package:watchtower/models/catalog_entry.dart';
import 'package:watchtower/modules/browse/marketplace_languages.dart';
import 'package:watchtower/modules/browse/marketplace_palette.dart';
import 'package:watchtower/modules/browse/marketplace_for_you.dart';
import 'package:watchtower/modules/browse/marketplace_search_filter.dart';
import 'package:watchtower/modules/browse/marketplace_tabs.dart';
import 'package:watchtower/modules/library/widgets/search_text_form_field.dart';
import 'package:watchtower/models/catalog_shelf.dart';
import 'package:watchtower/models/catalog_taxonomy.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/browse/catalog_category_page.dart';
import 'package:watchtower/modules/browse/catalog_widgets.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/services/catalog_shelf_builder.dart';
import 'package:watchtower/services/fetch_sources_list.dart';
import 'package:watchtower/services/extension_catalog_notifications.dart';
import 'package:watchtower/services/layout_registry.dart';
import 'package:watchtower/services/marketplace_index_cache.dart';
import 'package:watchtower/services/marketplace_taste_loader.dart';
import 'package:watchtower/services/marketplace_taste_profile.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/modules/browse/plugins_section.dart';
import 'package:watchtower/modules/browse/marketplace_search_rank.dart';
import 'package:watchtower/utils/intelligent_search.dart';
import 'package:watchtower/modules/main_view/widgets/watchtower_header.dart';
import 'package:watchtower/modules/search/shared_search_chrome.dart';
import 'package:watchtower/modules/search/title_suggestion_list.dart';
import 'package:watchtower/modules/search/title_suggestions.dart';
import 'package:watchtower/modules/search/tv_search_keyboard.dart';
import 'package:watchtower/modules/search/tv_search_widgets.dart';
import 'package:watchtower/tv/tv_focus_guard.dart';
import 'package:watchtower/tv/tv_focus_ring.dart';
import 'package:watchtower/tv/tv_ambient_backdrop.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/utils/cached_network.dart';
import 'package:watchtower/modules/more/settings/browse/extension_repositories_screen.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/metadata_plugin_provider.dart';
import 'package:watchtower/modules/music/modules/metadata_plugins/plugin_installer.dart';
import 'package:watchtower/modules/music/utils/primitive_utils.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/utils/log/logger.dart';

// ─── Constants ─────────────────────────────────────────────────────────────────

// raw.githubusercontent.com — _fetch already appends ?_=timestamp so every
// refresh is a cache-miss and always reflects the latest push immediately.
// No CDN purge needed.
const _kWtBase =
    'https://raw.githubusercontent.com/ferelking242/watchtower-extensions/main';

/// Catalogue indices the Marketplace fetches.
///
/// The repository publishes one index per content type; this list is the single
/// source of truth for both the loader and the jsDelivr purge. It previously
/// lived as two hand-maintained copies, and `subtitles.json` was missing from
/// both, which is why the subtitle sources never appeared in the Marketplace.
const List<String> kMarketplaceIndexPaths = [
  'index/manga.json',
  'index/watch.json',
  'index/novel.json',
  'index/music.json',
  'index/game.json',
  'index/subtitles.json',
  'index/short.json',
];

const _kFeaturedNames = {
  'MangaDex',
  'Webtoons',
  'Comick',
  'MangaPlus',
  'NovelUpdates',
  'AsuraScans',
  'ReaperScans',
  'Bato.to',
  'Viz',
  'CrunchyRoll',
};

// Rewrites icon URLs so brand icons keep their REAL colors:
//  • cdn.simpleicons.org is a free community CDN that rate-limits
//    aggressively and only serves SVG — the marketplace SVG path applies a
//    monochrome tint that makes Spotify/YouTube/Deezer look like generic
//    blue placeholders.
//  • We map known music brands to PNG sources with the brand color baked in
//    (icons8 color set / Google favicons), so they render through the
//    untinted Image.network path instead.
const _kMktBrandIcons = <String, String>{
  'spotify': 'https://img.icons8.com/color/128/spotify.png',
  'youtubemusic': 'https://img.icons8.com/color/128/youtube-music.png',
  'applemusic': 'https://img.icons8.com/color/128/apple-music.png',
  'deezer': 'https://img.icons8.com/color/128/deezer.png',
  'musicbrainz':
      'https://www.google.com/s2/favicons?domain=musicbrainz.org&sz=128',
  'flac': 'https://img.icons8.com/color/128/audio-wave.png',
};

String? _mktIconUrl(String? raw) {
  if (raw == null || raw.isEmpty) return raw;
  final m = RegExp(
    r'^https?://cdn\.simpleicons\.org/([a-z0-9-]+)$',
  ).firstMatch(raw);
  if (m != null) {
    return _kMktBrandIcons[m.group(1)] ?? raw;
  }
  return raw;
}

/// Formats a byte count for a card. Unit suffixes are localised ("Ko"/"Mo" in
/// French); the value itself is never localised so it stays a plain number.
String _formatMktSize(AppLocalizations l10n, int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1024 * 1024) {
    return l10n.marketplace_size_kb((bytes / 1024).toStringAsFixed(0));
  }
  return l10n.marketplace_size_mb((bytes / (1024 * 1024)).toStringAsFixed(1));
}

int? _parseMktSize(dynamic raw) {
  if (raw is num) return raw.toInt();
  if (raw is! String) return null;
  final match = RegExp(
    r'^\s*([\d.,]+)\s*(kb|kib|mb|mib|gb|gib)?\s*$',
    caseSensitive: false,
  ).firstMatch(raw);
  if (match == null) return null;
  final value = double.tryParse(match.group(1)!.replaceAll(',', '.'));
  if (value == null) return null;
  final unit = match.group(2)?.toLowerCase() ?? 'b';
  final multiplier = switch (unit) {
    'kb' || 'kib' => 1024,
    'mb' || 'mib' => 1024 * 1024,
    'gb' || 'gib' => 1024 * 1024 * 1024,
    _ => 1,
  };
  return (value * multiplier).round();
}

// ─── Data model ────────────────────────────────────────────────────────────────

class _ExtEntry implements CatalogEntryView {
  @override
  final int id;
  @override
  final String name;
  final String? iconUrl;
  final String lang;
  final String version;
  final ItemType contentType;
  final SourceCodeLanguage compat;
  @override
  final bool isNsfw;
  final String repoUrl;
  final List<String> subCategories;
  final String? uiLayout;
  final String? uiLayoutVersion;
  final List<String> contentSubtype;
  final bool requiresAccount;
  final bool hasDRM;
  final bool isAggregator;
  final String paywall;
  final bool supportsComments;
  final String upstream;
  @override
  final String description;

  /// Localised summaries published by the index, keyed by locale code
  /// (`en`, `fr`, `pt_BR`…). Empty for indexes that only carry a single
  /// [description]. See [localizedDescription].
  final Map<String, String> descriptions;

  final int? sizeBytes;
  final double rating;
  final int reviewCount;

  /// Marketplace tags published by the index, already filtered to the tags this
  /// build understands. Empty for indexes that predate the tag system, in which
  /// case [effectiveTags] derives the shelves from the catalogue and language.
  /// Website the extension serves content from, when the index publishes one.
  @override
  final String? siteUrl;

  @override
  final List<String> tags;

  /// Declared language codes (`lang` plus any `langs` list), lower-cased.
  @override
  final List<String> languages;

  /// Date the entry first appeared in the catalogue, when the index has one.
  @override
  final DateTime? addedAt;

  /// Catalogue index the entry was published under.
  ///
  /// Kept as the raw integer because [CatalogTaxonomy] indexes its vocabulary
  /// by `itemType`, and [contentType] cannot round-trip `7` (subtitles).
  @override
  final int itemType;

  /// Lower-cased blob used for substring search (name, language, type,
  /// sub-categories and description). Built once to avoid re-lowercasing the
  /// whole catalogue on every keystroke.
  late final String searchText = [
    name,
    lang,
    description,
    ...descriptions.values,
    ...subCategories,
  ].join(' ').toLowerCase();

  /// Lower-cased name, computed once: the catalogue is re-sorted on every tab
  /// switch and keystroke, and lower-casing inside the comparator cost more
  /// than the comparisons themselves.
  late final String sortName = name.toLowerCase();

  /// Description to show for [entry] in the current [l10n] locale.
  ///
  /// A localised summary published by the index wins; the single `description`
  /// field is the fallback for indexes that predate the localised map.
  String localizedDescription(String localeName) {
    if (descriptions.isEmpty) return '';
    final normalized = localeName.toLowerCase().replaceAll('-', '_');
    final exact = descriptions[normalized];
    if (exact != null && exact.isNotEmpty) return exact;
    final language = normalized.split('_').first;
    final byLanguage = descriptions[language];
    if (byLanguage != null && byLanguage.isNotEmpty) return byLanguage;
    return '';
  }

  _ExtEntry({
    required this.id,
    required this.name,
    this.iconUrl,
    required this.lang,
    required this.version,
    required this.contentType,
    required this.compat,
    this.isNsfw = false,
    required this.repoUrl,
    this.subCategories = const [],
    this.uiLayout,
    this.uiLayoutVersion,
    this.contentSubtype = const [],
    this.requiresAccount = false,
    this.hasDRM = false,
    this.isAggregator = false,
    this.paywall = 'free',
    this.supportsComments = false,
    this.upstream = '',
    this.description = '',
    this.descriptions = const {},
    this.sizeBytes,
    this.rating = 0,
    this.reviewCount = 0,
    this.tags = const [],
    this.languages = const [],
    this.addedAt,
    this.siteUrl,
    int? itemType,
  }) : itemType = itemType ?? contentType.index;
}

bool _isMusicPluginEntry(_ExtEntry entry) {
  if (entry.contentType != ItemType.music) return false;
  return [entry.upstream, entry.repoUrl]
      .where((url) => url.isNotEmpty)
      .any(
        (url) =>
            Uri.tryParse(url)?.path.toLowerCase().endsWith('.smplug') ?? false,
      );
}

// ─── Top-level parse helpers ───────────────────────────────────────────────────

/// Parses one catalogue index body into the maps [_mapsToEntries] consumes.
///
/// Public (rather than private) so the de-duplication rule below can be
/// exercised directly in tests; the Marketplace screen is its only caller.
@visibleForTesting
List<Map<String, dynamic>> parseMarketplaceIndex(Map<String, String> args) {
  final String body = args['body']!;
  final String url = args['url']!;
  dynamic decoded;
  try {
    decoded = jsonDecode(body);
  } catch (_) {
    return [];
  }
  if (decoded is! List) return [];

  final results = <Map<String, dynamic>>[];
  for (final raw in decoded) {
    if (raw is! Map) continue;
    final e = raw;
    try {
      final rawId = e['id'];
      if (rawId is! num || e['name'] is! String) continue;
      final rawItemType = e['itemType'];
      final rawCompat = e['sourceCodeLanguage'];
      final rawItemTypeValue = rawItemType is num
          ? rawItemType.toInt()
          : 0;
      // `contentType` is an index into [ItemType], whose last member is now
      // `short` (6). Clamping to 4 silently turned every Short source into a
      // game, which is why Short installs landed in the Games tab and never
      // appeared in the Short library. Subtitle providers (7) have no enum
      // member and install as watch sources.
      final itemTypeIdx = rawItemTypeValue == 7
          ? ItemType.anime.index
          : rawItemTypeValue.clamp(0, ItemType.values.length - 1);
      final compatIdx = rawCompat is num ? rawCompat.toInt() : 1;
      if (compatIdx < 0 || compatIdx > 1) continue;
      final rawSubCategories = e['subCategories'];
      final rawTags = e['tags'];
      final rawLangs = e['langs'];
      final primaryLang = (e['lang'] is String ? e['lang'] as String : 'all')
          .toLowerCase();
      results.add({
        'id': rawId.toInt(),
        'name': e['name'],
        'iconUrl': _mktIconUrl(
          e['iconUrl'] is String ? e['iconUrl'] as String : null,
        ),
        'lang': primaryLang,
        'languages': <String>[
          primaryLang,
          if (rawLangs is List) ...rawLangs.whereType<String>(),
        ].map((code) => code.toLowerCase()).toList(),
        'itemType': rawItemTypeValue,
        'tags': rawTags is List
            ? rawTags.whereType<String>().toList()
            : <String>[],
        'siteUrl': e['baseUrl'] is String && (e['baseUrl'] as String).isNotEmpty
            ? e['baseUrl'] as String
            : null,
        'addedAt': e['addedAt'] is String ? e['addedAt'] as String : null,
        'version': e['version'] is String ? e['version'] : '?',
        'contentType': itemTypeIdx,
        'compat': compatIdx,
        'isNsfw': e['isNsfw'] is bool ? e['isNsfw'] as bool : false,
        'repoUrl': url,
        'subCategories': rawSubCategories is List
            ? rawSubCategories.whereType<String>().toList()
            : <String>[],
        'contentSubtype': e['contentSubtype'] is List
            ? (e['contentSubtype'] as List).whereType<String>().toList()
            : <String>[],
        'uiLayout': e['uiLayout'] is String ? e['uiLayout'] : null,
        'uiLayoutVersion': e['uiLayoutVersion'] is String
            ? e['uiLayoutVersion']
            : null,
        // Localised summaries published by the index, keyed by locale code
        // (`en`, `fr`, `pt_BR`…). Optional: an index that only carries a single
        // `description`/`notes` keeps working through the fallback below.
        'descriptions': e['descriptions'] is Map
            ? <String, String>{
                for (final entry in (e['descriptions'] as Map).entries)
                  if (entry.key is String && entry.value is String)
                    (entry.key as String).toLowerCase().replaceAll('-', '_'):
                        (entry.value as String).trim(),
              }
            : null,
        'requiresAccount': e['requiresAccount'] is bool
            ? e['requiresAccount'] as bool
            : false,
        'hasDRM': e['hasDRM'] is bool ? e['hasDRM'] as bool : false,
        'isAggregator': e['isAggregator'] is bool
            ? e['isAggregator'] as bool
            : false,
        'paywall': e['paywall'] is String ? e['paywall'] : 'free',
        'supportsComments': e['supportsComments'] is bool
            ? e['supportsComments'] as bool
            : false,
        'upstream': e['upstream'] is String ? e['upstream'] : '',
        // The index `notes` field is exactly the text the extension's own
        // settings page shows, so the card reuses it verbatim instead of
        // inventing a summary. A catalogue that publishes a non-empty
        // `description` wins.
        'description': switch (e['description']) {
          final String value when value.trim().isNotEmpty => value.trim(),
          _ => e['notes'] is String ? (e['notes'] as String).trim() : '',
        },
        'sizeBytes': _parseMktSize(
          e['sizeBytes'] ?? e['size'] ?? e['downloadSize'],
        ),
        'rating': e['rating'] is num ? (e['rating'] as num).toDouble() : null,
        'reviewCount': e['reviewCount'] is num
            ? (e['reviewCount'] as num).toInt()
            : null,
      });
    } catch (_) {
      // One malformed catalogue entry must not blank every Marketplace tab.
      continue;
    }
  }
  // Two extensions may legitimately share a display name — `SpankBang` ships a
  // `spankbang.js` and a newer `spankbang_new.js`, `AnimeSongLyrics` has an old
  // and a rewritten source, and so on. Keying the de-duplication on the name
  // hid one of each pair from the whole Marketplace, so the key is the id the
  // catalogue guarantees to be unique. Entries without a usable id were
  // already skipped above, so this never merges two distinct sources.
  final seen = <int>{};
  return results.where((r) => seen.add(r['id'] as int)).toList();
}

List<_ExtEntry> _mapsToEntries(List<Map<String, dynamic>> maps) => maps.map((
  m,
) {
  final rawItemType = m['contentType'] is num
      ? (m['contentType'] as num).toInt()
      : -1;
  final rawCompat = m['compat'] is num ? (m['compat'] as num).toInt() : -1;
  final itemType = rawItemType >= 0 && rawItemType < ItemType.values.length
      ? ItemType.values[rawItemType]
      : ItemType.manga;
  final compat = rawCompat >= 0 && rawCompat < 2
      ? SourceCodeLanguage.values[rawCompat]
      : SourceCodeLanguage.javascript;
  return _ExtEntry(
    id: m['id'] as int,
    name: m['name'] as String,
    iconUrl: m['iconUrl'] as String?,
    lang: m['lang'] as String,
    version: m['version'] as String,
    contentType: itemType,
    compat: compat,
    isNsfw: m['isNsfw'] as bool? ?? false,
    repoUrl: m['repoUrl'] as String,
    subCategories: (m['subCategories'] as List<dynamic>?)?.cast<String>() ?? [],
    contentSubtype:
        (m['contentSubtype'] as List<dynamic>?)?.cast<String>() ?? [],
    uiLayout: m['uiLayout'] as String?,
    uiLayoutVersion: m['uiLayoutVersion'] as String?,
    requiresAccount: m['requiresAccount'] as bool? ?? false,
    hasDRM: m['hasDRM'] as bool? ?? false,
    isAggregator: m['isAggregator'] as bool? ?? false,
    paywall: m['paywall'] as String? ?? 'free',
    supportsComments: m['supportsComments'] as bool? ?? false,
    upstream: m['upstream'] as String? ?? '',
    description: m['description'] as String? ?? '',
    descriptions:
        (m['descriptions'] as Map<String, dynamic>?)?.cast<String, String>() ??
        const {},
    sizeBytes: _parseMktSize(m['sizeBytes']),
    rating: (m['rating'] as num?)?.toDouble() ?? 0,
    reviewCount: (m['reviewCount'] as num?)?.toInt() ?? 0,
    // Unknown tags are dropped rather than kept: an older build must shelve an
    // entry it half-understands by the tags it does know, not ignore the entry.
    tags: CatalogTaxonomy.filterKnown(
      (m['tags'] as List<dynamic>?)?.whereType<String>() ?? const <String>[],
    ),
    languages:
        (m['languages'] as List<dynamic>?)?.whereType<String>().toList() ??
        <String>[],
    addedAt: _parseMktDate(m['addedAt']),
    siteUrl: m['siteUrl'] as String?,
    itemType: (m['itemType'] as num?)?.toInt() ?? itemType.index,
  );
}).toList();

/// Parses an index `addedAt` (`YYYY-MM-DD`), returning null for anything else.
///
/// A malformed or absent date must not fail the entry: the only thing it drives
/// is the "recently added" shelf, and the entry stays fully usable without it.
DateTime? _parseMktDate(dynamic raw) {
  if (raw is! String || raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

// ─── Outils natifs (ancienne « page plugin », désormais dans le Marketplace) ──

// ─── Screen ────────────────────────────────────────────────────────────────────

enum MarketplaceSection { extensions, plugins, search }

class MarketplaceScreen extends ConsumerStatefulWidget {
  final MarketplaceSection initialSection;

  /// Content tab to open first. Browse passes the type the user was viewing so
  /// "Marketplace" from Short lands on Short, not on For You.
  final ItemType? initialItemType;

  const MarketplaceScreen({
    super.key,
    this.initialSection = MarketplaceSection.extensions,
    this.initialItemType,
  });

  @override
  ConsumerState<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

// Tab indices
const _kTabHome = 0;
const _kTabManga = 1;
const _kTabAnime = 2;
const _kTabNovel = 3;
const _kTabGames = 4;
const _kTabMusic = 5;
const _kTabShort = 8;
const _kTabBinary = 6;
const _kTabPlugins = 7;

class _MarketplaceScreenState extends ConsumerState<MarketplaceScreen>
    with TickerProviderStateMixin {
  // ── Data ─────────────────────────────────────────────────────────────────────
  List<_ExtEntry> _all = [];

  /// Derived views of [_all]; reset whenever the catalogue is replaced.
  void _resetDerivedViews() {
    _langEntriesCache = null;
    _searchCacheQuery = null;
    _searchCache = null;
  }
  Set<int> _installed = {};
  final Map<int, bool> _busy = {};
  Map<int, String> _installedVersions = {};
  Map<int, Source> _installedSources = {};
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  // ── Tabs ─────────────────────────────────────────────────────────────────────
  late TabController _tabCtrl;

  // ── Search overlay ───────────────────────────────────────────────────────────
  bool _searchOpen = false;
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  // ── Play Store enhanced filter state ─────────────────────────────────────────
  final Map<int, String?> _repoFilter = {};
  final Map<int, String?> _langFilter = {};
  final Map<int, SourceCodeLanguage?> _progLangFilter = {};
  String _sortBy = 'alpha';
  bool _installedOnly = false;
  bool _withUpdatesOnly = false;
  bool _showNsfw = true;

  // ── Cache (survives navigation) ──────────────────────────────────────────
  static List<_ExtEntry>? _cachedAll;
  static DateTime? _cacheTime;
  String? _globalLangFilter;
  String? _globalRepoFilter;
  SourceCodeLanguage? _globalProgLangFilter;

  OverlayEntry? _accountOverlay;

  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 8,
      vsync: this,
      initialIndex: widget.initialSection == MarketplaceSection.plugins ? 7 : 0,
    );
    _searchOpen = widget.initialSection == MarketplaceSection.search;
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
    // Re-opening the Marketplace used to re-download every repository index
    // after 30 s. Five minutes keeps the tab instant; pull-to-refresh and the
    // refresh button still bypass the cache.
    if (_cachedAll != null &&
        _cacheTime != null &&
        DateTime.now().difference(_cacheTime!) < const Duration(minutes: 5)) {
      _all = _cachedAll!;
      _resetDerivedViews();
      _loading = false;
    } else {
      // Paint the last catalogue from disk while the fresh one downloads.
      unawaited(_restoreDiskCache());
      _loadAll();
    }
    _refreshInstalled();
  }

  @override
  void dispose() {
    _accountOverlay?.remove();
    _accountOverlay = null;
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // ── Data load ─────────────────────────────────────────────────────────────────

  /// Finds the installed music plugin matching a marketplace entry.
  /// Matching by exact slug fails for entries like "MusicBrainz" vs the
  /// plugin "Musicbrainz and Listenbrainz" (slug `musicbrainz-and-listenbrainz`)
  /// or "FLAC Music" vs a plugin named "FLAC", so we also compare compact
  /// names and the repository URLs stored on both sides.
  PluginConfiguration? _musicPluginFor(_ExtEntry entry) {
    if (!_isMusicPluginEntry(entry)) return null;
    final plugins =
        ref.read(metadataPluginsProvider).value?.plugins ?? const [];
    if (plugins.isEmpty) return null;
    final urls =
        <String>{entry.repoUrl, if (entry.upstream.isNotEmpty) entry.upstream}
            .where((u) => u.isNotEmpty)
            .map((u) => u.replaceAll(RegExp(r'/+$'), ''))
            .toSet();
    for (final p in plugins) {
      final repo = p.repository?.replaceAll(RegExp(r'/+$'), '');
      if (repo != null && repo.isNotEmpty && urls.contains(repo)) return p;
      if (PrimitiveUtils.namesLikelySame(p.name, entry.name)) return p;
    }
    return null;
  }

  Future<void> _refreshInstalled() async {
    try {
      final allSrcs = await isar.sources.where().findAll();
      final sources = allSrcs.where((s) => s.isAdded == true).toList();
      for (final source in sources) {
        source.hydrateExtendedMetadata();
      }
      // Music plugins (metadata/audio-source) live in the music module's
      // drift DB, not in the Isar `sources` table — mark the marketplace
      // entries matching an installed plugin as installed too.
      final musicPlugins = <int, PluginConfiguration>{};
      for (final entry in _all.where(_isMusicPluginEntry)) {
        final plugin = _musicPluginFor(entry);
        if (plugin != null) musicPlugins[entry.id] = plugin;
      }
      if (mounted) {
        setState(() {
          _installed = {
            ...sources.map((s) => s.id).whereType<int>(),
            ...musicPlugins.keys,
          };
          _installedVersions = {
            for (final s in sources)
              if (s.id != null && s.version != null) s.id!: s.version!,
            ...musicPlugins.map((id, plugin) => MapEntry(id, plugin.version)),
          };
          _installedSources = {
            for (final s in sources)
              if (s.id != null) s.id!: s,
          };
        });
      }
    } catch (_) {}
  }

  // ── Toast notification ─────────────────────────────────────────────────
  void _showToast(
    BuildContext ctx,
    String message, {
    bool isError = false,
    IconData? icon,
  }) {
    final overlay = Overlay.of(ctx);
    late OverlayEntry oe;
    oe = OverlayEntry(
      builder: (_) => _WTToast(
        message: message,
        isError: isError,
        icon: icon,
        onDismiss: () {
          try {
            oe.remove();
          } catch (_) {}
        },
      ),
    );
    overlay.insert(oe);
    Future.delayed(const Duration(milliseconds: 2800), () {
      try {
        oe.remove();
      } catch (_) {}
    });
  }

  /// Raw index bodies from the last successful fetch, keyed by URL.
  final Map<String, String> _rawBodies = {};

  Future<List<_ExtEntry>> _fetch(String url) async {
    final bust = '?_=${DateTime.now().millisecondsSinceEpoch}';
    final bustUrl = url.contains('?') ? url : url + bust;
    final r = await http
        .get(Uri.parse(bustUrl))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) {
      throw Exception('HTTP ${r.statusCode} for $url');
    }
    if (r.bodyBytes.isEmpty) {
      throw Exception('Empty response for $url');
    }
    final decodedBody = utf8.decode(r.bodyBytes, allowMalformed: true);
    _rawBodies[url] = decodedBody;
    final maps = r.bodyBytes.length > 80000
        ? await compute(parseMarketplaceIndex, {
            'body': decodedBody,
            'url': url,
          })
        : parseMarketplaceIndex({'body': decodedBody, 'url': url});
    return _mapsToEntries(maps);
  }

  Future<void> _loadAll({bool bypassCache = false}) async {
    if (_all.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() {
        _refreshing = true;
      });
    }
    if (bypassCache) {
      _cachedAll = null;
      _cacheTime = null;
      try {
        await _purgeJsDelivr().timeout(const Duration(seconds: 6));
      } catch (_) {
        // CDN purging is an optimisation; a slow purge must not block loading.
      }
    }
    try {
      var failures = 0;
      final catalogUrls = [
        for (final path in kMarketplaceIndexPaths) '$_kWtBase/$path',
      ];
      final catalogLoaded = List<bool>.filled(catalogUrls.length, false);
      Future<List<_ExtEntry>> safe(
        int index,
        Future<List<_ExtEntry>> request,
      ) async {
        try {
          final entries = await request;
          catalogLoaded[index] = true;
          return entries;
        } catch (_) {
          failures++;
          return <_ExtEntry>[];
        }
      }

      final results =
          await Future.wait<List<_ExtEntry>>(
            List<Future<List<_ExtEntry>>>.generate(
              catalogUrls.length,
              (index) => safe(index, _fetch(catalogUrls[index])),
            ),
          ).timeout(
            const Duration(seconds: 20),
            onTimeout: () {
              failures = catalogUrls.length;
              return List<List<_ExtEntry>>.generate(
                catalogUrls.length,
                (_) => <_ExtEntry>[],
              );
            },
          );

      if (mounted)
        setState(() {
          _all = results.expand((l) => l).toList();
          _resetDerivedViews();
          _cachedAll = _all;
          _cacheTime = DateTime.now();
          _loading = false;
          _refreshing = false;
          _error = _all.isEmpty
              ? context.l10n.marketplace_error_load_failed(failures)
              : null;
        });
      // Entries are loaded now — recompute the installed set (music
      // plugins included) so cards show their real state on first paint.
      _refreshInstalled();

      if (_all.isNotEmpty) {
        unawaited(MarketplaceIndexCache.instance.write(Map.of(_rawBodies)));
      }
      // The "new extensions" ledger is bookkeeping, not content: it used to be
      // awaited before the catalogue was published, so the page waited on
      // SharedPreferences for every index before showing a single card.
      if (failures < catalogUrls.length) {
        unawaited(
          _recordPublishedExtensions(catalogUrls, catalogLoaded, results),
        );
      }
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
          _refreshing = false;
        });
    }
  }

  /// Shows the catalogue saved by the previous session until the refresh
  /// lands. Parsing runs off the UI isolate for the same reason the network
  /// path does: the index is a few hundred entries.
  Future<void> _restoreDiskCache() async {
    final bodies = await MarketplaceIndexCache.instance.read();
    if (bodies == null || !mounted || _all.isNotEmpty) return;
    final parsed = <_ExtEntry>[];
    for (final entry in bodies.entries) {
      try {
        final body = entry.value;
        final maps = body.length > 80000
            ? await compute(parseMarketplaceIndex, {
                'body': body,
                'url': entry.key,
              })
            : parseMarketplaceIndex({'body': body, 'url': entry.key});
        parsed.addAll(_mapsToEntries(maps));
      } catch (_) {
        // One unreadable cached index must not hide the others.
      }
    }
    if (parsed.isEmpty || !mounted || _all.isNotEmpty) return;
    setState(() {
      _all = parsed;
      _resetDerivedViews();
      _loading = false;
    });
  }

  /// Records newly published extensions so the app can announce them later.
  Future<void> _recordPublishedExtensions(
    List<String> catalogUrls,
    List<bool> catalogLoaded,
    List<List<_ExtEntry>> results,
  ) async {
    final published = <ExtensionPublicationNotice>[];
    for (var index = 0; index < catalogUrls.length; index++) {
      if (!catalogLoaded[index]) continue;
      try {
        published.addAll(
          await ExtensionCatalogNotifications.observeCatalog(
            catalogUrl: catalogUrls[index],
            entries: results[index].map(
              (entry) => ExtensionPublicationNotice(
                id: entry.id,
                name: entry.name,
                itemType: entry.contentType,
                version: entry.version,
                lang: entry.lang,
                iconUrl: entry.iconUrl,
              ),
            ),
          ),
        );
      } catch (error, stackTrace) {
        AppLogger.log(
          'Could not record new marketplace extensions',
          logLevel: LogLevel.warning,
          tag: LogTag.repo,
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
    if (published.isNotEmpty) {
      await WatchtowerNotificationService.instance.showNewExtensions(published);
    }
  }

  // ── jsDelivr purge — appelé automatiquement à chaque refresh forcé ──────────

  Future<void> _purgeJsDelivr() async {
    const purgeBase =
        'https://purge.jsdelivr.net/gh/ferelking242/watchtower-extensions@main';
    const indexes = kMarketplaceIndexPaths;
    await Future.wait(
      indexes.map(
        (p) => http
            .get(Uri.parse('$purgeBase/$p'))
            .timeout(const Duration(seconds: 8))
            .catchError((_) => http.Response('', 200)),
      ),
    );
  }

  // ── Install ───────────────────────────────────────────────────────────────────

  Future<bool> _install(_ExtEntry entry) async {
    final l10n = context.l10n;
    if (_busy[entry.id] == true) return false;
    setState(() => _busy[entry.id] = true);
    try {
      // Only .smplug entries are metadata/audio plugins. Music sources such
      // as the YouTube Music JavaScript extension still install through Isar.
      if (_isMusicPluginEntry(entry)) {
        final repoUrl = entry.upstream.isNotEmpty
            ? entry.upstream
            : entry.repoUrl;
        final pluginsNotifier = ref.read(metadataPluginsProvider.notifier);
        final existingPlugin = _musicPluginFor(entry);
        final pluginConfig = await pluginsNotifier.downloadAndCachePlugin(
          repoUrl,
        );
        if (existingPlugin == null) {
          await pluginsNotifier.addPlugin(pluginConfig);
        } else {
          await pluginsNotifier.replacePlugin(existingPlugin, pluginConfig);
        }
        // addPlugin writes Drift synchronously, but the Riverpod watch stream
        // can publish the new state on the next event-loop turn. Refreshing
        // immediately can therefore report a successful install as missing.

        // New plugins become defaults only when installed, not when replacing
        // an existing plugin that the user may not have selected as default.
        if (existingPlugin == null &&
            pluginConfig.abilities.contains(PluginAbilities.metadata)) {
          try {
            await pluginsNotifier.setDefaultMetadataPlugin(pluginConfig);
          } catch (_) {}
        }
        if (existingPlugin == null &&
            pluginConfig.abilities.contains(PluginAbilities.audioSource)) {
          try {
            await pluginsNotifier.setDefaultAudioSourcePlugin(pluginConfig);
          } catch (_) {}
        }
        ref.invalidate(metadataPluginsProvider);

        var installed = false;
        for (int attempt = 0; attempt < 10; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await _refreshInstalled();
          if (_installed.contains(entry.id)) {
            installed = true;
            break;
          }
        }
        if (!installed) {
          throw StateError(
            l10n.marketplace_error_plugin_not_registered(entry.name),
          );
        }
        await ExtensionCatalogNotifications.dismissById(
          id: entry.id,
          itemType: entry.contentType,
        );
        await ExtensionCatalogNotifications.dismissPendingUpdate(
          id: entry.id,
          itemType: entry.contentType,
        );
        if (mounted) {
          _showToast(
            context,
            l10n.marketplace_installed_toast(entry.name),
            icon: Broken.tick_circle,
          );
        }
        return true;
      }

      final repo = Repo(
        jsonUrl: entry.repoUrl,
        name: _compatLabel(entry.compat),
        website: '',
      );
      await fetchSourcesList(
        id: entry.id,
        repo: repo,
        refresh: true,
        autoUpdateExtensions: true,
        itemType: entry.contentType,
      );
      await _verifyInstalled(entry);
      await ExtensionCatalogNotifications.dismissById(
        id: entry.id,
        itemType: entry.contentType,
      );
      await ExtensionCatalogNotifications.dismissPendingUpdate(
        id: entry.id,
        itemType: entry.contentType,
      );
      await _refreshInstalled();
      if (mounted) {
        _showToast(
          context,
          l10n.marketplace_installed_toast(entry.name),
          icon: Broken.tick_circle,
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        _showToast(
          context,
          l10n.marketplace_error_generic('$e'),
          isError: true,
          icon: Broken.danger,
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy.remove(entry.id));
    }
  }

  // ── Silent core: no toasts, no setState ─────────────────────────────────
  Future<void> _installOneCore(_ExtEntry entry) async {
    if (_isMusicPluginEntry(entry)) {
      final repoUrl = entry.upstream.isNotEmpty
          ? entry.upstream
          : entry.repoUrl;
      final pluginsNotifier = ref.read(metadataPluginsProvider.notifier);
      final pluginConfig = await pluginsNotifier.downloadAndCachePlugin(
        repoUrl,
      );
      final existingPlugin = _musicPluginFor(entry);
      if (existingPlugin == null) {
        await pluginsNotifier.addPlugin(pluginConfig);
      } else {
        await pluginsNotifier.replacePlugin(existingPlugin, pluginConfig);
      }
      await ExtensionCatalogNotifications.dismissById(
        id: entry.id,
        itemType: entry.contentType,
      );
      await ExtensionCatalogNotifications.dismissPendingUpdate(
        id: entry.id,
        itemType: entry.contentType,
      );
      return;
    }
    final repo = Repo(
      jsonUrl: entry.repoUrl,
      name: _compatLabel(entry.compat),
      website: '',
    );
    await fetchSourcesList(
      id: entry.id,
      repo: repo,
      refresh: true,
      autoUpdateExtensions: true,
      itemType: entry.contentType,
    );
    await _verifyInstalled(entry);
    await ExtensionCatalogNotifications.dismissById(
      id: entry.id,
      itemType: entry.contentType,
    );
    await ExtensionCatalogNotifications.dismissPendingUpdate(
      id: entry.id,
      itemType: entry.contentType,
    );
  }

  Future<void> _verifyInstalled(_ExtEntry entry) async {
    final l10n = context.l10n;
    final source = await isar.sources.get(entry.id);
    source?.hydrateExtendedMetadata();
    if (source == null ||
        source.isAdded != true ||
        (source.sourceCode ?? '').trim().isEmpty) {
      throw StateError(l10n.marketplace_error_not_installed(entry.name));
    }
    if (entry.uiLayout?.isNotEmpty == true) {
      if (source.uiLayout != entry.uiLayout ||
          source.uiLayoutVersion != entry.uiLayoutVersion) {
        throw StateError(l10n.marketplace_error_layout_not_saved(entry.name));
      }
      await LayoutRegistry.instance.load(source);
      if (!LayoutRegistry.instance.has(source)) {
        throw StateError(l10n.marketplace_error_layout_unreadable(entry.name));
      }
    }
    if (entry.subCategories.isNotEmpty &&
        !_sameStrings(source.subCategories, entry.subCategories)) {
      throw StateError(l10n.marketplace_error_categories_not_saved(entry.name));
    }
    if (entry.contentSubtype.isNotEmpty &&
        !_sameStrings(source.contentSubtype, entry.contentSubtype)) {
      throw StateError(
        l10n.marketplace_error_content_types_not_saved(entry.name),
      );
    }
  }

  bool _sameStrings(List<String>? actual, List<String> expected) =>
      actual != null &&
      actual.length == expected.length &&
      actual.toSet().containsAll(expected);

  // ── Bulk install: parallel batches of 4, no toasts, single refresh ──────
  Future<void> _installBulk({
    required List<_ExtEntry> entries,
    required void Function(int done, int total, int failed) onProgress,
  }) async {
    if (entries.isEmpty) return;
    var done = 0;
    var failed = 0;
    const batchSize = 4;
    for (int i = 0; i < entries.length; i += batchSize) {
      if (!mounted) break;
      final batch = entries.skip(i).take(batchSize).toList();
      await Future.wait(
        batch.map((entry) async {
          try {
            await _installOneCore(entry);
          } catch (_) {
            failed++;
          }
          done++;
          onProgress(done, entries.length, failed);
        }),
      );
    }
    await _refreshInstalled();
  }

  // ── Uninstall ─────────────────────────────────────────────────────────────────

  Future<void> _uninstall(_ExtEntry entry) async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(l10n.marketplace_uninstall_title(entry.name)),
        content: Text(l10n.marketplace_uninstall_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.uninstall),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy[entry.id] = true);
    try {
      if (_isMusicPluginEntry(entry)) {
        final plugin = _musicPluginFor(entry);
        if (plugin == null) {
          throw StateError(l10n.marketplace_error_audio_plugin_missing);
        }
        await ref.read(metadataPluginsProvider.notifier).removePlugin(plugin);
        ref.invalidate(metadataPluginsProvider);
      } else {
        final source = await isar.sources.get(entry.id);
        if (source == null) {
          throw StateError(l10n.marketplace_error_extension_missing);
        }
        final prefsIds = await isar.sourcePreferences
            .filter()
            .sourceIdEqualTo(source.id!)
            .findAll()
            .then((items) => items.map((item) => item.id!).toList());
        final prefsStringIds = await isar.sourcePreferenceStringValues
            .filter()
            .sourceIdEqualTo(source.id!)
            .findAll()
            .then((items) => items.map((item) => item.id).toList());
        await isar.writeTxn(() async {
          await isar.sources.put(
            source
              ..isAdded = false
              ..sourceCode = ''
              ..isPinned = false
              ..updatedAt = DateTime.now().millisecondsSinceEpoch,
          );
          await isar.sourcePreferences.deleteAll(prefsIds);
          await isar.sourcePreferenceStringValues.deleteAll(prefsStringIds);
        });
        await LayoutRegistry.instance.remove(source);
      }
      await ExtensionCatalogNotifications.dismissPendingUpdate(
        id: entry.id,
        itemType: entry.contentType,
      );
      await _refreshInstalled();
      if (mounted) {
        _showToast(
          context,
          l10n.marketplace_uninstalled_toast(entry.name),
          icon: Broken.trash,
        );
      }
    } catch (e) {
      if (mounted) {
        _showToast(
          context,
          l10n.marketplace_error_uninstall('$e'),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(entry.id));
    }
  }

  // ── Marketplace settings ──────────────────────────────────────────────────────

  void _showMarketplaceSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MarketplaceSettingsSheet(state: this),
    );
  }
  // ── Filter helpers ────────────────────────────────────────────────────────────

  // ── Raw tab entries (no enhanced filters) ────────────────────────────────────
  List<_ExtEntry> _forTabRaw(int tab) {
    switch (tab) {
      case _kTabManga:
        return _all.where((e) => e.contentType == ItemType.manga).toList();
      case _kTabAnime:
        return _all.where((e) => e.contentType == ItemType.anime).toList();
      case _kTabNovel:
        return _all.where((e) => e.contentType == ItemType.novel).toList();
      case _kTabGames:
        return _all.where((e) => e.contentType == ItemType.game).toList();
      case _kTabMusic:
        return _all.where((e) => e.contentType == ItemType.music).toList();
      case _kTabShort:
        // Route on the raw catalogue type, not the clamped enum: a stale or
        // unknown entry must never leak into the Short tab as a Watch source.
        return _all
            .where((e) => e.itemType == ItemType.short.index)
            .toList();
      case _kTabBinary:
        return [];
      case _kTabPlugins:
        return [];
      default:
        return _all;
    }
  }

  // Maps visual tab-controller index → logical tab constant
  int _visualToTabConst(int visual) {
    const m = [
      _kTabHome, // 0
      _kTabAnime, // 1 Watch
      _kTabManga, // 2 Manga
      _kTabNovel, // 3 Novel
      _kTabGames, // 4 Game
      _kTabMusic, // 5 Music
      _kTabShort, // 6 Short
    ];
    return visual < m.length ? m[visual] : _kTabHome;
  }

  // Maps logical tab constant → visual tab-controller index
  int _tabConstToVisual(int tabConst) {
    const m = {
      _kTabHome: 0,
      _kTabAnime: 1,
      _kTabManga: 2,
      _kTabNovel: 3,
      _kTabGames: 4,
      _kTabMusic: 5,
      _kTabShort: 6,
    };
    return m[tabConst] ?? 0;
  }

  String? _searchCacheQuery;
  List<_ExtEntry>? _searchCache;

  /// Ranked matches for [_searchQuery], cached per query so a rebuild does not
  /// re-fold the whole catalogue (thousands of names) on every keystroke.
  List<_ExtEntry> get _searchResults {
    final query = _searchQuery.trim();
    if (query.isEmpty) return const [];
    if (_searchCacheQuery == query && _searchCache != null) {
      return _searchCache!;
    }
    final normalized = normalizeTitle(query);
    final scored = <(_ExtEntry, int, int)>[];
    for (var i = 0; i < _all.length; i++) {
      final entry = _all[i];
      final score = extensionSearchScore(
        normalizedQuery: normalized,
        name: entry.name,
        lang: entry.lang,
        siteUrl: entry.siteUrl,
      );
      if (score >= 0) scored.add((entry, score, i));
    }
    scored.sort((a, b) {
      final byScore = a.$2.compareTo(b.$2);
      if (byScore != 0) return byScore;
      // Same relevance: the more specific (shorter) name, then index order.
      final byLength = a.$1.name.length.compareTo(b.$1.name.length);
      return byLength != 0 ? byLength : a.$3.compareTo(b.$3);
    });
    final ranked = [for (final match in scored) match.$1].take(80).toList();
    _searchCacheQuery = query;
    _searchCache = ranked;
    return ranked;
  }

  // ── Language preference ──────────────────────────────────────────────────────

  Set<String>? _langSelectionCache;
  String? _langLocaleCache;
  List<_ExtEntry>? _langEntriesCache;

  /// The catalogue narrowed to the languages the user asked for.
  ///
  /// Filtering happens once, here, so the shelves, the search, the language
  /// explorer and the "all extensions" grid all describe the same catalogue.
  /// The default is the device language: a French phone no longer opens on a
  /// wall of Brazilian and Arabic sources.
  List<_ExtEntry> get _languageFilteredEntries {
    final selection = ref.watch(marketplaceLanguageFilterProvider);
    final locale = Localizations.localeOf(context);
    final cached = _langEntriesCache;
    if (cached != null &&
        setEquals(selection, _langSelectionCache ?? const <String>{}) &&
        _langLocaleCache == locale.languageCode) {
      return cached;
    }
    final allowed = effectiveMarketplaceLanguages(selection, locale);
    final filtered = allowed.isEmpty
        ? _all
        : _all
              .where(
                (entry) =>
                    entry.itemType == ItemType.short.index ||
                    entry.contentType == ItemType.short ||
                    marketplaceEntryMatchesLanguages(entry.languages, allowed),
              )
              .toList();
    _langSelectionCache = selection;
    _langLocaleCache = locale.languageCode;
    _langEntriesCache = filtered;
    return filtered;
  }

  /// One-line description of the language filter, for the chip under the
  /// shelves. Deliberately short: it sits in a pill.
  String get _languageChipLabel {
    final selection = ref.watch(marketplaceLanguageFilterProvider);
    final l10n = context.l10n;
    if (selection.contains(kMarketplaceAllLanguages)) {
      return l10n.marketplace_languages_all;
    }
    if (selection.isEmpty) {
      final tag = CatalogTaxonomy.languageTagFor(
        Localizations.localeOf(context).languageCode,
      );
      return tag == null
          ? l10n.marketplace_languages_all
          : marketplaceLanguageName(tag);
    }
    if (selection.length == 1) {
      return marketplaceLanguageName(selection.first);
    }
    return l10n.marketplace_languages_selected(selection.length);
  }

  /// Opens the language picker from the catalogue itself, so the reason a
  /// smaller catalogue is on screen is one tap away.
  Future<void> _showLanguagePicker() async {
    final available = catalogueLanguageTags(
      _all.map((entry) => entry.languages),
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: MarketplaceLanguageSheet(available: available),
      ),
    );
  }

  List<_ExtEntry> get _featured =>
      _all.where((e) => _kFeaturedNames.contains(e.name)).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  // ── Static helpers ────────────────────────────────────────────────────────────

  static String _compatLabel(SourceCodeLanguage c) => switch (c) {
    SourceCodeLanguage.javascript => 'JS',
    SourceCodeLanguage.dart => 'Dart',
    SourceCodeLanguage.unsupported => 'Unsupported',
  };

  /// `_kItemTypeSubtitle` is the subtitle catalogue's raw index. It has no
  /// `ItemType` member, so these helpers take the raw index instead.
  static const int _kItemTypeSubtitle = 7;

  static IconData _typeIcon(int itemType) {
    if (itemType == _kItemTypeSubtitle) return Icons.subtitles_rounded;
    return switch (ItemType.values[itemType.clamp(
      0,
      ItemType.values.length - 1,
    )]) {
      ItemType.anime => Broken.video,
      ItemType.manga => Broken.bookmark,
      ItemType.novel => Broken.book_1,
      ItemType.music => Broken.musicnote,
      ItemType.short => Broken.video_vertical,
      _ => Broken.game,
    };
  }

  static Color _typeColor(int itemType) {
    if (itemType == _kItemTypeSubtitle) return const Color(0xFF43A047);
    return switch (ItemType.values[itemType.clamp(
      0,
      ItemType.values.length - 1,
    )]) {
      ItemType.anime => const Color(0xFF9C27B0),
      ItemType.manga => const Color(0xFFE91E63),
      ItemType.novel => const Color(0xFF009688),
      ItemType.music => const Color(0xFF0288D1),
      ItemType.short => const Color(0xFFE53935),
      _ => const Color(0xFF607D8B),
    };
  }

  static String _langCode(String lang) {
    final l = lang.toLowerCase();
    if (l == 'all' || l == 'multi') return 'MULTI';
    if (l.contains('-'))
      return l.split('-').map((p) => p.toUpperCase()).join('-');
    return l.length > 3 ? l.substring(0, 3).toUpperCase() : l.toUpperCase();
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    _showNsfw = ref.watch(showNSFWStateProvider);

    // Keep the installed markers in sync when the music plugin DB changes
    // (install/uninstall from the Music section while the marketplace is open).
    ref.listen<AsyncValue<MetadataPluginState>>(metadataPluginsProvider, (
      prev,
      next,
    ) {
      final a = prev?.value?.plugins.length;
      final b = next.value?.plugins.length;
      if (a != b) _refreshInstalled();
    });

    if (widget.initialSection != MarketplaceSection.plugins) {
      final isSearchRoute = widget.initialSection == MarketplaceSection.search;
      return PopScope<void>(
        // Search is a standalone GoRouter destination. Keep the Android/system
        // back action inside Marketplace instead of popping the app shell.
        canPop: !isSearchRoute,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && isSearchRoute && mounted) {
            context.go('/marketplace');
          }
        },
        child: Scaffold(
          backgroundColor: MarketplacePalette.of(context).background,
          body: SafeArea(
            bottom: false,
            child: _PlayStoreMarketplaceView(
              entries: _languageFilteredEntries,
              installed: _installed,
              installedVersions: _installedVersions,
              installedSources: _installedSources,
              busy: _busy,
              loading: _loading,
              error: _error,
              initialSearch: isSearchRoute,
              initialItemType: widget.initialItemType,
              showNsfw: _showNsfw,
              onEnableNsfw: () =>
                  ref.read(showNSFWStateProvider.notifier).set(true),
              onOpenSettings: _showMarketplaceSettings,
              onInstall: _install,
              onUninstall: _uninstall,
              onSettings: _openSettings,
              onRefresh: () => _loadAll(bypassCache: true),
              languageSummary: _languageChipLabel,
              onOpenLanguages: _showLanguagePicker,
            ),
          ),
        ),
      );
    }

    // Only the plugins section reaches this point: every other section is
    // rendered by the Play Store catalogue above. The plugin surface is a
    // single column, so it does not need the old tab controller.
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          if (_searchOpen)
            _buildSearchOverlay(cs, theme)
          else if (_error != null && _all.isEmpty)
            _buildError(cs)
          else
            Column(
              children: [
                _buildLogoRow(cs, theme),
                _buildPersistentSearch(cs, theme),
                const Expanded(child: _BinaryTab()),
              ],
            ),
          if (_refreshing)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                minHeight: 2,
                color: cs.primary,
                backgroundColor: Colors.transparent,
              ),
            ),
        ],
      ),
    );
  }

  // ── Top bar ───────────────────────────────────────────────────────────────────

  Widget _buildLogoRow(ColorScheme cs, ThemeData theme) {
    return Container(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outline.withValues(alpha: 0.2)),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/app_icons/icon.png',
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Watchtower',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'Extension Marketplace',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Adulte',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Transform.scale(
                    scale: 0.78,
                    child: Switch(
                      value: _showNsfw,
                      onChanged: (v) =>
                          ref.read(showNSFWStateProvider.notifier).set(v),
                      activeThumbColor: Colors.red.shade400,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Tab bar row (pinned — inside NestedScrollView body) ───────────────────────

  // ── Persistent search bar — theme-aware, taller, more spacious ──────────────
  Widget _buildPersistentSearch(ColorScheme cs, ThemeData theme) {
    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _searchQuery.isNotEmpty
                  ? cs.primary.withValues(alpha: 0.55)
                  : cs.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            children: [
              const SizedBox(width: 14),
              Icon(
                Broken.search_normal_1,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  onTap: () => setState(() => _searchOpen = true),
                  style: TextStyle(fontSize: 14, color: cs.onSurface),
                  decoration: InputDecoration(
                    hintText: context.l10n.marketplace_search_extension_hint,
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_searchQuery.isNotEmpty)
                IconButton(
                  icon: Icon(
                    Broken.close_circle,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchQuery = '');
                  },
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
              if (widget.initialSection != MarketplaceSection.plugins)
                _MarketplaceFilterButton(
                  active:
                      _globalLangFilter != null ||
                      _globalRepoFilter != null ||
                      _globalProgLangFilter != null,
                  onTap: _showMarketplaceFilterOverlay,
                ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }

  void _showMarketplaceFilterOverlay() {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Icon(Broken.filter, color: cs.primary, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.marketplace_filter_extensions,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        Broken.close_circle,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _buildFilterRows(cs, theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterRows(ColorScheme cs, ThemeData theme) {
    final l10n = context.l10n;
    final repoSet = <String>{};
    for (final e in _all) {
      final m = RegExp(r'github\.com/([^/]+/[^/]+)').firstMatch(e.repoUrl);
      if (m != null) repoSet.add(m.group(1)!);
    }
    final repos = repoSet.toList()..sort();
    final tabItems = _forTabRaw(_visualToTabConst(_tabCtrl.index));
    final humanLangs = tabItems.map((e) => e.lang).toSet().toList()..sort();
    final activeCount =
        (_globalRepoFilter != null ? 1 : 0) +
        (_globalProgLangFilter != null ? 1 : 0) +
        (_globalLangFilter != null ? 1 : 0);

    // ── Theme-aware filter decorations ──────────────────────────────────────
    BoxDecoration deco(bool active) => BoxDecoration(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(
        color: active ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5),
        width: active ? 1.5 : 1,
      ),
    );

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                // ── Repo filter ─────────────────────────────────────────────
                Expanded(
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: deco(_globalRepoFilter != null),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: _globalRepoFilter,
                        isExpanded: true,
                        isDense: true,
                        icon: Icon(
                          Icons.expand_more_rounded,
                          size: 14,
                          color: cs.onSurfaceVariant,
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: _globalRepoFilter != null
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                        dropdownColor: cs.surfaceContainerLow,
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              context.l10n.marketplace_repository,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          ...repos.map((r) {
                            final label = r.contains('ferelking242')
                                ? '⭐ ${context.l10n.marketplace_official}'
                                : r.split('/').lastOrNull ?? r;
                            return DropdownMenuItem<String?>(
                              value: r,
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurface,
                                ),
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setState(() => _globalRepoFilter = v),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // ── Prog-lang filter ─────────────────────────────────────────
                SizedBox(
                  width: 96,
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: deco(_globalProgLangFilter != null),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<SourceCodeLanguage?>(
                        value: _globalProgLangFilter,
                        isExpanded: true,
                        isDense: true,
                        icon: Icon(
                          Icons.expand_more_rounded,
                          size: 12,
                          color: cs.onSurfaceVariant,
                        ),
                        dropdownColor: cs.surfaceContainerLow,
                        selectedItemBuilder: (_) => [
                          Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.code_rounded,
                                  size: 12,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Lang',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const _ProgLangBadge(
                                  color: Color(0xFFF7DF1E),
                                  textColor: Color(0xFF000000),
                                  label: 'JS',
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'JS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const _ProgLangBadge(
                                  color: Color(0xFF0175C2),
                                  textColor: Colors.white,
                                  label: 'D',
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Dart',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        items: [
                          DropdownMenuItem<SourceCodeLanguage?>(
                            value: null,
                            child: Text(
                              l10n.browse_all,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          DropdownMenuItem<SourceCodeLanguage?>(
                            value: SourceCodeLanguage.javascript,
                            child: Row(
                              children: [
                                const _ProgLangBadge(
                                  color: Color(0xFFF7DF1E),
                                  textColor: Color(0xFF000000),
                                  label: 'JS',
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'JavaScript',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DropdownMenuItem<SourceCodeLanguage?>(
                            value: SourceCodeLanguage.dart,
                            child: Row(
                              children: [
                                const _ProgLangBadge(
                                  color: Color(0xFF0175C2),
                                  textColor: Colors.white,
                                  label: 'D',
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Dart',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _globalProgLangFilter = v),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                // ── Language filter ──────────────────────────────────────────
                Expanded(
                  child: GestureDetector(
                    onTap: () => _showLangGridPicker(humanLangs),
                    child: Container(
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: deco(_globalLangFilter != null),
                      child: Row(
                        children: [
                          Icon(
                            Icons.language_outlined,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _globalLangFilter != null
                                  ? '${_MarketplaceScreenState._langFlag(_globalLangFilter!)} ${_MarketplaceScreenState._langDisplayName(_globalLangFilter!)}'
                                  : context.l10n.language,
                              style: TextStyle(
                                fontSize: 12,
                                color: _globalLangFilter != null
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            Icons.expand_more_rounded,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // ── Settings / active filters badge ──────────────────────────
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: _showMarketplaceSettings,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: activeCount > 0
                              ? cs.primaryContainer
                              : cs.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: activeCount > 0
                                ? cs.primary
                                : cs.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: activeCount > 0
                              ? cs.onPrimaryContainer
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (activeCount > 0)
                      Positioned(
                        top: -5,
                        right: -5,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: cs.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              '$activeCount',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: cs.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _langFlag(String lang) {
    const flags = <String, String>{
      'en': '\u{1F1EC}\u{1F1E7}',
      'fr': '\u{1F1EB}\u{1F1F7}',
      'ja': '\u{1F1EF}\u{1F1F5}',
      'zh': '\u{1F1E8}\u{1F1F3}',
      'ko': '\u{1F1F0}\u{1F1F7}',
      'es': '\u{1F1EA}\u{1F1F8}',
      'pt': '\u{1F1E7}\u{1F1F7}',
      'de': '\u{1F1E9}\u{1F1EA}',
      'it': '\u{1F1EE}\u{1F1F9}',
      'ru': '\u{1F1F7}\u{1F1FA}',
      'ar': '\u{1F1F8}\u{1F1E6}',
      'tr': '\u{1F1F9}\u{1F1F7}',
      'pl': '\u{1F1F5}\u{1F1F1}',
      'nl': '\u{1F1F3}\u{1F1F1}',
      'id': '\u{1F1EE}\u{1F1E9}',
      'th': '\u{1F1F9}\u{1F1ED}',
      'vi': '\u{1F1FB}\u{1F1F3}',
      'uk': '\u{1F1FA}\u{1F1E6}',
      'cs': '\u{1F1E8}\u{1F1FF}',
      'ro': '\u{1F1F7}\u{1F1F4}',
      'sv': '\u{1F1F8}\u{1F1EA}',
      'he': '\u{1F1EE}\u{1F1F1}',
      'hi': '\u{1F1EE}\u{1F1F3}',
      'hu': '\u{1F1ED}\u{1F1FA}',
    };
    return flags[lang.toLowerCase()] ?? '\u{1F5FA}';
  }

  static String _langDisplayName(String lang) {
    const names = <String, String>{
      'en': 'English',
      'fr': 'Fran\u00e7ais',
      'ja': '\u65e5\u672c\u8a9e',
      'zh': '\u4e2d\u6587',
      'ko': '\ud55c\uad6d\uc5b4',
      'es': 'Espa\u00f1ol',
      'pt': 'Portugu\u00eas',
      'de': 'Deutsch',
      'it': 'Italiano',
      'ru': '\u0420\u0443\u0441\u0441\u043a\u0438\u0439',
      'ar': '\u0639\u0631\u0628\u064a',
      'tr': 'T\u00fcrk\u00e7e',
      'pl': 'Polski',
      'nl': 'Nederlands',
      'id': 'Bahasa Indonesia',
      'th': '\u0e20\u0e32\u0e29\u0e32\u0e44\u0e17\u0e22',
      'vi': 'Ti\u1ebfng Vi\u1ec7t',
      'uk': '\u0423\u043a\u0440\u0430\u0457\u043d\u0441\u044c\u043a\u0430',
      'cs': '\u010ce\u0161tina',
      'ro': 'Rom\u00e2n\u0103',
      'sv': 'Svenska',
      'he': '\u05e2\u05d1\u05e8\u05d9\u05ea',
      'hi': '\u0939\u093f\u0902\u0926\u0940',
      'hu': 'Magyar',
    };
    return names[lang.toLowerCase()] ?? lang.toUpperCase();
  }

  void _showLangGridPicker(List<String> langs) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LangGridPickerSheet(
        langs: langs,
        selected: _globalLangFilter,
        onPick: (v) {
          setState(() => _globalLangFilter = v);
          Navigator.pop(context);
        },
      ),
    );
  }

  // ── Loading / Error ────────────────────────────────────────────────────────────

  Widget _buildError(ColorScheme cs) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.wifi_off_rounded,
          size: 52,
          color: cs.error.withValues(alpha: 0.6),
        ),
        const SizedBox(height: 12),
        Text(
          context.l10n.marketplace_load_error,
          style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface),
        ),
        const SizedBox(height: 6),
        FilledButton.tonal(
          onPressed: () => _loadAll(bypassCache: true),
          child: Text(context.l10n.retry),
        ),
      ],
    ),
  );

  // ── Section title ──────────────────────────────────────────────────────────────

  void _closeSearch() {
    if (widget.initialSection == MarketplaceSection.search) {
      context.go('/marketplace');
      return;
    }
    setState(() {
      _searchOpen = false;
      _searchQuery = '';
      _searchCtrl.clear();
    });
  }

  Widget _buildSearchOverlay(ColorScheme cs, ThemeData theme) {
    return Container(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Search bar pill (Play Store style) ──────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_rounded, color: cs.onSurface),
                    onPressed: _closeSearch,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 16),
                          Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              focusNode: _searchFocus,
                              autofocus: true,
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v),
                              style: TextStyle(
                                fontSize: 15,
                                color: cs.onSurface,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                    context.l10n.marketplace_search_apps_hint,
                                hintStyle: TextStyle(
                                  fontSize: 15,
                                  color: cs.onSurfaceVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          if (_searchQuery.isNotEmpty)
                            IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: cs.onSurfaceVariant,
                              ),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                            ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.mic_rounded,
                            size: 22,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Body ────────────────────────────────────────────────────────
            Expanded(
              child: _searchQuery.isEmpty
                  ? _buildSearchBrowse(cs)
                  : _searchResults.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '(・_・;)',
                            style: TextStyle(
                              fontSize: 46,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            context.l10n.marketplace_empty_search_title,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.l10n.marketplace_empty_search_hint,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _searchResults.length,
                      itemBuilder: (ctx, i) => _PlayStoreCard(
                        entry: _searchResults[i],
                        installed: _installed.contains(_searchResults[i].id),
                        hasUpdate: _hasUpdate(
                          _searchResults[i].id,
                          _searchResults[i].version,
                        ),
                        busy: _busy[_searchResults[i].id] == true,
                        onInstall: () => _install(_searchResults[i]),
                        onSettings: _installed.contains(_searchResults[i].id)
                            ? () => _openSettings(_searchResults[i].id)
                            : null,
                        onUninstall: _installed.contains(_searchResults[i].id)
                            ? () => _uninstall(_searchResults[i])
                            : null,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBrowse(ColorScheme cs) {
    // Content type categories grid (Play Store style)
    final l10n = context.l10n;
    final categories = [
      (
        _kTabAnime,
        Icons.live_tv_rounded,
        l10n.catalog_tab_watch,
        const Color(0xFF9C27B0),
      ),
      (
        _kTabManga,
        Icons.auto_stories_rounded,
        l10n.catalog_tab_manga,
        const Color(0xFFE91E63),
      ),
      (
        _kTabNovel,
        Icons.menu_book_rounded,
        l10n.catalog_tab_novels,
        const Color(0xFF009688),
      ),
      (
        _kTabMusic,
        Icons.music_note_rounded,
        l10n.catalog_tab_music,
        const Color(0xFF0288D1),
      ),
      (
        _kTabGames,
        Icons.sports_esports_rounded,
        l10n.catalog_tab_games,
        const Color(0xFF607D8B),
      ),
      (
        _kTabShort,
        Broken.video_vertical,
        'Short',
        const Color(0xFFE53935),
      ),
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(
              context.l10n.marketplace_browse_extensions,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
          ),
          // 2-column grid of categories
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                for (int i = 0; i < categories.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SearchCategoryTile(
                            icon: categories[i].$2,
                            label: categories[i].$3,
                            color: categories[i].$4,
                            onTap: () {
                              _closeSearch();
                              _tabCtrl.animateTo(
                                _tabConstToVisual(categories[i].$1),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (i + 1 < categories.length)
                          Expanded(
                            child: _SearchCategoryTile(
                              icon: categories[i + 1].$2,
                              label: categories[i + 1].$3,
                              color: categories[i + 1].$4,
                              onTap: () {
                                _closeSearch();
                                _tabCtrl.animateTo(
                                  _tabConstToVisual(categories[i + 1].$1),
                                );
                              },
                            ),
                          )
                        else
                          const Expanded(child: SizedBox()),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Recommandations (featured horizontal)
          if (_featured.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  Text(
                    context.l10n.marketplace_search_recommended,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 136,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                itemCount: _featured.length.clamp(0, 12),
                itemBuilder: (ctx, i) => _MiniCard(
                  entry: _featured[i],
                  installed: _installed.contains(_featured[i].id),
                  hasUpdate: _hasUpdate(
                    _featured[i].id,
                    _featured[i].version,
                    _featured[i].uiLayoutVersion,
                  ),
                  busy: _busy[_featured[i].id] == true,
                  onInstall: () => _install(_featured[i]),
                  onSettings: _installed.contains(_featured[i].id)
                      ? () => _openSettings(_featured[i].id)
                      : null,
                ),
              ),
            ),
          ],

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ── Update detection ──────────────────────────────────────────────────────────

  bool _hasUpdate(
    int id,
    String availableVersion, [
    String? availableLayoutVersion,
  ]) {
    final installed = _installedVersions[id];
    if (installed == null) return false;
    try {
      if (compareVersions(installed, availableVersion) < 0) return true;
      final source = _installedSources[id];
      return availableLayoutVersion != null &&
          source?.uiLayoutVersion != availableLayoutVersion;
    } catch (_) {
      return false;
    }
  }

  void _openSettings(int id) {
    // First: try Isar sources (JS/Dart/APK extensions)
    final source = _installedSources[id];
    if (source != null) {
      context.push('/extension_detail', extra: source);
      return;
    }
    // Music extensions live in the drift DB, not Isar sources.
    final entry = _all.where((e) => e.id == id).firstOrNull;
    if (entry == null || !_isMusicPluginEntry(entry)) return;
    final plugin = _musicPluginFor(entry);
    if (plugin == null) return;
    _showMusicPluginConfigSheet(plugin);
  }

  void _showMusicPluginConfigSheet(PluginConfiguration config) {
    final cs = Theme.of(context).colorScheme;
    final notifier = ref.read(metadataPluginsProvider.notifier);
    final pluginsData = ref.read(metadataPluginsProvider).value;
    if (pluginsData == null) return;
    final isDefaultMetadata =
        pluginsData.defaultMetadataPluginConfig?.slug == config.slug;
    final isDefaultAudioSource =
        pluginsData.defaultAudioSourcePluginConfig?.slug == config.slug;
    final needsAuth = config.abilities.contains(PluginAbilities.authentication);
    final scrobbles = config.abilities.contains(PluginAbilities.scrobbling);

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                config.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${config.author} · v${config.version}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              if (config.abilities.contains(PluginAbilities.metadata))
                _SheetAction(
                  icon: Broken.discount_shape,
                  label: isDefaultMetadata
                      ? context.l10n.plugin_default_badge
                      : context.l10n.marketplace_topic_metadata,
                  active: isDefaultMetadata,
                  onTap: isDefaultMetadata
                      ? null
                      : () async {
                          await notifier.setDefaultMetadataPlugin(config);
                          if (ctx.mounted) Navigator.pop(ctx);
                          setState(() {});
                        },
                ),
              if (config.abilities.contains(PluginAbilities.audioSource))
                _SheetAction(
                  icon: Broken.musicnote,
                  label: isDefaultAudioSource
                      ? context.l10n.plugin_default_badge
                      : context.l10n.marketplace_topic_audio_source,
                  active: isDefaultAudioSource,
                  onTap: isDefaultAudioSource
                      ? null
                      : () async {
                          await notifier.setDefaultAudioSourcePlugin(config);
                          if (ctx.mounted) Navigator.pop(ctx);
                          setState(() {});
                        },
                ),
              if (needsAuth || scrobbles)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 6),
                  child: Row(
                    children: [
                      if (needsAuth)
                        Tooltip(
                          message: context.l10n.plugin_requires_authentication,
                          child: Icon(
                            Broken.login,
                            size: 15,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      if (needsAuth && scrobbles) const SizedBox(width: 10),
                      if (scrobbles)
                        Tooltip(
                          message: context.l10n.supports_scrobbling,
                          child: Icon(
                            Broken.musicnote,
                            size: 15,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              const Divider(height: 12),
              _SheetAction(
                icon: Broken.trash,
                label: context.l10n.uninstall,
                color: cs.error,
                onTap: () async {
                  await notifier.removePlugin(config);
                  await _refreshInstalled();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Compat filter strip ────────────────────────────────────────────────────────

  static String _repoShortLabel(String url) {
    if (url.contains('ferelking') || url.contains('watchtower-extensions')) {
      if (url.contains('/manga/')) return 'WT Manga';
      if (url.contains('/watch/')) return 'WT Watch';
      if (url.contains('/novel/')) return 'WT Novel';
      if (url.contains('/music/')) return 'WT Music';
      if (url.contains('/game/')) return 'WT Jeux';
      return 'Watchtower';
    }
    final parts = url.split('/');
    return parts.length >= 5 ? parts[4] : 'Repo';
  }

  int _activeFilterCount(int tab) {
    int n = 0;
    if (_repoFilter[tab] != null) n++;
    if (_langFilter[tab] != null) n++;
    if (_progLangFilter[tab] != null) n++;
    if (_installedOnly) n++;
    if (_withUpdatesOnly) n++;
    if (_sortBy != 'alpha') n++;
    return n;
  }

  void _clearFilters(int tab) {
    setState(() {
      _repoFilter.remove(tab);
      _langFilter.remove(tab);
      _progLangFilter.remove(tab);
      _installedOnly = false;
      _withUpdatesOnly = false;
      _sortBy = 'alpha';
    });
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    this.onTap,
    this.active = false,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = color ?? (active ? cs.primary : cs.onSurface);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: fg),
              ),
            ),
            if (active) Icon(Broken.tick_circle, size: 16, color: cs.primary),
          ],
        ),
      ),
    );
  }
}

class _PlayStoreCard extends StatelessWidget {
  final _ExtEntry entry;
  final bool installed;
  final bool hasUpdate;
  final bool busy;
  final VoidCallback onInstall;
  final VoidCallback? onSettings;
  final VoidCallback? onUninstall;
  const _PlayStoreCard({
    required this.entry,
    required this.installed,
    this.hasUpdate = false,
    required this.busy,
    required this.onInstall,
    this.onSettings,
    this.onUninstall,
  });

  String _slugify(String name) => name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  String _description(BuildContext context, ItemType t, String lang) {
    final l10n = context.l10n;
    final typeName = switch (t) {
      ItemType.anime => l10n.marketplace_kind_anime,
      ItemType.manga => l10n.marketplace_kind_manga,
      ItemType.novel => l10n.marketplace_kind_novel,
      ItemType.music => l10n.marketplace_kind_music,
      _ => l10n.marketplace_kind_default,
    };
    final langCode = _MarketplaceScreenState._langCode(lang);
    return l10n.marketplace_source_blurb(langCode, typeName);
  }

  String get _codeUrl {
    final url = entry.repoUrl;
    if (url.contains('ferelking242') || url.contains('watchtower-extensions'))
      return 'https://github.com/ferelking242/watchtower-extensions';
    return url;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final compatLabel = _MarketplaceScreenState._compatLabel(entry.compat);
    final langCode = _MarketplaceScreenState._langCode(entry.lang);
    final slug = _slugify(entry.name);
    final localizedDesc = entry.localizedDescription(
      Localizations.localeOf(context).toLanguageTag(),
    );
    final desc = localizedDesc.isNotEmpty
        ? localizedDesc
        : entry.description.isNotEmpty
        ? entry.description
        : _description(context, entry.contentType, entry.lang);

    return GestureDetector(
      onLongPress: (installed && onUninstall != null) ? onUninstall : null,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: installed
              ? cs.primaryContainer.withValues(alpha: 0.08)
              : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: installed
                ? cs.primary.withValues(alpha: 0.30)
                : cs.outlineVariant.withValues(alpha: 0.25),
            width: installed ? 1.2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: installed
                  ? cs.primary.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header row ──────────────────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ExtIcon(
                  iconUrl: entry.iconUrl,
                  itemType: entry.itemType,
                  size: 48,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.name,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (installed) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Broken.tick_circle,
                                    size: 12,
                                    color: cs.primary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    context.l10n.installed,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        slug,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // ── Action button ────────────────────────────────────
                _CardAction(
                  installed: installed,
                  hasUpdate: hasUpdate,
                  busy: busy,
                  onInstall: onInstall,
                  onSettings: onSettings,
                  onCode: () async {
                    final url = Uri.parse(_codeUrl);
                    await launchUrl(url, mode: LaunchMode.externalApplication);
                  },
                  onUninstall: onUninstall,
                  cs: cs,
                ),
              ],
            ),
            const SizedBox(height: 10),
            // ── Description ──────────────────────────────────────────
            Text(
              desc,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurfaceVariant,
                height: 1.45,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.star_outline_rounded,
                  size: 14,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.72),
                ),
                const SizedBox(width: 4),
                Text(
                  'v${entry.version}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                _MetaDot(color: cs.onSurfaceVariant),
                Text(
                  _formatMktSize(context.l10n, entry.sizeBytes),
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                _MetaDot(color: cs.onSurfaceVariant),
                Text(
                  langCode,
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // ── Tags ─────────────────────────────────────────────────
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _TagChip(label: langCode, cs: cs),
                _TagChip(label: compatLabel, cs: cs),
                if (entry.isNsfw)
                  _TagChip(
                    label: context.l10n.marketplace_tag_adult,
                    cs: cs,
                    color: Colors.red.shade400,
                  ),
                if (hasUpdate)
                  _TagChip(
                    label: context.l10n.browse_version_up(entry.version),
                    cs: cs,
                    color: Colors.orange.shade400,
                  ),
                ...entry.subCategories
                    .take(2)
                    .map((c) => _TagChip(label: c, cs: cs, color: cs.primary)),
                if (entry.requiresAccount)
                  _TagChip(
                    label: context.l10n.browse_account_required_chip,
                    cs: cs,
                    color: Colors.blue.shade400,
                  ),
                if (entry.hasDRM)
                  _TagChip(
                    label: context.l10n.browse_drm_chip,
                    cs: cs,
                    color: Colors.orange.shade600,
                  ),
                if (entry.paywall != 'free' && entry.paywall.isNotEmpty)
                  _TagChip(
                    label: entry.paywall,
                    cs: cs,
                    color: Colors.amber.shade600,
                  ),
                if (entry.isAggregator)
                  _TagChip(
                    label: context.l10n.marketplace_aggregator,
                    cs: cs,
                    color: cs.secondary,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaDot extends StatelessWidget {
  final Color color;
  const _MetaDot({required this.color});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 7),
    child: Text('•', style: TextStyle(fontSize: 11, color: color)),
  );
}

class _TagChip extends StatelessWidget {
  final String label;
  final ColorScheme cs;
  final Color? color;
  const _TagChip({required this.label, required this.cs, this.color});

  @override
  Widget build(BuildContext context) {
    final fg = color ?? cs.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: fg),
      ),
    );
  }
}

class _CardAction extends StatelessWidget {
  final bool installed;
  final bool hasUpdate;
  final bool busy;
  final VoidCallback onInstall;
  final VoidCallback? onSettings;
  final VoidCallback? onUninstall;
  final VoidCallback? onCode;
  final ColorScheme cs;
  const _CardAction({
    required this.installed,
    required this.hasUpdate,
    required this.busy,
    required this.onInstall,
    required this.onUninstall,
    required this.onSettings,
    required this.onCode,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return Container(
        width: 36,
        height: 36,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: CircularProgressIndicator(strokeWidth: 2.2, color: cs.primary),
      );
    }
    if (!installed) {
      return GestureDetector(
        onTap: onInstall,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: cs.primary.withValues(alpha: 0.20),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            Broken.document_download,
            size: 20,
            color: cs.onPrimaryContainer,
          ),
        ),
      );
    }
    if (hasUpdate) {
      return GestureDetector(
        onTap: onInstall,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.orange.shade700.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Broken.refresh_2,
            size: 20,
            color: Colors.orange.shade600,
          ),
        ),
      );
    }
    // Installed, no update → settings only
    return GestureDetector(
      onTap: onSettings,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Broken.setting_2, size: 18, color: cs.onSurfaceVariant),
      ),
    );
  }
}

// ─── Music plugins: manual install (injecté dans le tab Music) ─────────────

/// Manual music-plugin install shortcut for the Music tab.
///
/// The catalogue already lists every published `.smplug` plugin — install,
/// update and configuration included — so this section only exposes the one
/// thing the catalogue cannot: installing a `.smplug` that is not published
/// yet, by pasting its URL or picking a file from disk.
class _MusicPluginsSection extends ConsumerWidget {
  const _MusicPluginsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = MarketplacePalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: palette.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.library_music_rounded,
                  size: 16,
                  color: palette.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.l10n.plugins_music_title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.text,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: MusicPluginInstaller(),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _MiniCard extends StatelessWidget {
  final _ExtEntry entry;
  final bool installed;
  final bool hasUpdate;
  final bool busy;
  final VoidCallback onInstall;
  final VoidCallback? onSettings;
  const _MiniCard({
    required this.entry,
    required this.installed,
    this.hasUpdate = false,
    required this.busy,
    required this.onInstall,
    this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      width: 138,
      margin: const EdgeInsets.only(right: 10, bottom: 2),
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      decoration: BoxDecoration(
        color: installed
            ? cs.primaryContainer.withValues(alpha: 0.08)
            : cs.surfaceContainerLow.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: installed
              ? cs.primary.withValues(alpha: 0.35)
              : cs.outlineVariant.withValues(alpha: 0.20),
        ),
        boxShadow: [
          BoxShadow(
            color: installed
                ? cs.primary.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _ExtIcon(iconUrl: entry.iconUrl, itemType: entry.itemType, size: 54),
          const SizedBox(height: 8),
          Text(
            entry.name,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'v${entry.version}',
            style: TextStyle(
              fontSize: 10,
              color: cs.onSurfaceVariant.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // Settings button
              if (installed && onSettings != null)
                GestureDetector(
                  onTap: onSettings,
                  child: Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Broken.setting_2,
                      size: 15,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              // Install / Update / Installed button
              Expanded(
                child: SizedBox(
                  height: 30,
                  child: installed
                      ? hasUpdate
                            ? FilledButton(
                                onPressed: busy ? null : onInstall,
                                style: FilledButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  backgroundColor: Colors.orange.shade700,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                ),
                                child: busy
                                    ? const SizedBox(
                                        width: 10,
                                        height: 10,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.5,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        context.l10n.update,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                              )
                            : OutlinedButton(
                                onPressed: onSettings,
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  side: BorderSide(
                                    color: cs.primary.withValues(alpha: 0.4),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                ),
                                child: Icon(
                                  Broken.check,
                                  size: 14,
                                  color: cs.primary,
                                ),
                              )
                      : FilledButton(
                          onPressed: busy ? null : onInstall,
                          style: FilledButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: cs.primaryContainer,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          child: busy
                              ? SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                    color: cs.onPrimaryContainer,
                                  ),
                                )
                              : Icon(
                                  Broken.document_download,
                                  size: 15,
                                  color: cs.onPrimaryContainer,
                                ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Stats bar ─────────────────────────────────────────────────────────────────

// ─── Extension icon ─────────────────────────────────────────────────────────────

class _ExtIcon extends StatelessWidget {
  final String? iconUrl;
  final int itemType;
  final double size;
  const _ExtIcon({this.iconUrl, required this.itemType, required this.size});

  bool get _isSvg {
    final url = iconUrl ?? '';
    return url.endsWith('.svg') ||
        url.contains('simpleicons.org') ||
        url.contains('/svg/') ||
        url.contains('jsdelivr.net') && url.contains('/icons/');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = _MarketplaceScreenState._typeColor(itemType);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: iconUrl != null && iconUrl!.isNotEmpty
            ? _isSvg
                  ? SvgPicture.network(
                      iconUrl!,
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                      placeholderBuilder: (_) => _SkeletonShimmer(
                        width: size,
                        height: size,
                        radius: 12,
                      ),
                    )
                  : cachedNetworkImage(
                      imageUrl: iconUrl!,
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      loadingWidget: _SkeletonShimmer(
                        width: size,
                        height: size,
                        radius: 12,
                      ),
                      errorWidget: _fallback(cs, color),
                    )
            : _fallback(cs, color),
      ),
    );
  }

  Widget _fallback(ColorScheme cs, Color color) => Center(
    child: Icon(
      _MarketplaceScreenState._typeIcon(itemType),
      size: size * 0.48,
      color: color,
    ),
  );
}

// ─── Skeleton shimmer ────────────────────────────────────────────────────────

/// Placeholder shown while an icon downloads.
///
/// It used to own an [AnimationController]; a catalogue grid shows dozens of
/// them at once, so every pending icon cost a ticker and a repaint. A static
/// block reads the same and costs nothing.
class _SkeletonShimmer extends StatelessWidget {
  final double width, height, radius;
  const _SkeletonShimmer({
    required this.width,
    required this.height,
    this.radius = 8,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
    ),
  );
}

// ─── Repo Carousel ─────────────────────────────────────────────────────────────

class _MarketplaceSettingsSheet extends ConsumerWidget {
  final _MarketplaceScreenState state;
  const _MarketplaceSettingsSheet({required this.state});

  /// Summary line under the language row: the device language, the picked
  /// languages, or "all languages".
  String _languageSummary(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final selection = ref.watch(marketplaceLanguageFilterProvider);
    if (selection.contains(kMarketplaceAllLanguages)) {
      return l10n.marketplace_languages_all;
    }
    if (selection.isEmpty) {
      final device = describeMarketplaceLanguages(
        selection,
        Localizations.localeOf(context),
        marketplaceLanguageName,
      );
      return device.isEmpty
          ? l10n.marketplace_languages_all
          : '${l10n.marketplace_languages_device} · $device';
    }
    return describeMarketplaceLanguages(
      selection,
      Localizations.localeOf(context),
      marketplaceLanguageName,
    );
  }

  Future<void> _openLanguages(BuildContext context, WidgetRef ref) async {
    final available = catalogueLanguageTags(
      state._all.map((entry) => entry.languages),
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: MarketplaceLanguageSheet(available: available),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final showNsfw = ref.watch(showNSFWStateProvider);
    final autoUpdate = ref.watch(autoUpdateExtensionsStateProvider);
    final checkUpdates = ref.watch(checkForExtensionsUpdateStateProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.85,
      expand: false,
      builder: (_, sc) => Container(
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 14),
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                context.l10n.settings,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            Divider(
              height: 1,
              indent: 20,
              endIndent: 20,
              color: cs.outlineVariant.withValues(alpha: 0.5),
            ),
            Expanded(
              child: ListView(
                controller: sc,
                padding: const EdgeInsets.only(top: 8, bottom: 32),
                children: [
                  // ── Section : Comportement ─────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                    child: Text(
                      context.l10n.marketplace_settings_section_behavior,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.primary,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  _LightSettingsTile(
                    icon: Icons.update_rounded,
                    title: context.l10n.check_for_extension_updates,
                    subtitle: context.l10n.marketplace_check_updates_subtitle,
                    value: checkUpdates,
                    onChanged: (v) => ref
                        .read(checkForExtensionsUpdateStateProvider.notifier)
                        .set(v),
                  ),
                  _LightSettingsTile(
                    icon: Broken.refresh_2,
                    title: context.l10n.auto_extensions_updates,
                    subtitle: context.l10n.marketplace_auto_update_subtitle,
                    value: autoUpdate,
                    onChanged: (v) => ref
                        .read(autoUpdateExtensionsStateProvider.notifier)
                        .set(v),
                  ),
                  _LightSettingsTile(
                    icon: Icons.explicit_rounded,
                    title: context.l10n.marketplace_adult_content_title,
                    subtitle: context.l10n.marketplace_adult_content_subtitle,
                    value: showNsfw,
                    onChanged: (v) =>
                        ref.read(showNSFWStateProvider.notifier).set(v),
                  ),
                  _LightActionTile(
                    icon: Broken.global,
                    title: context.l10n.marketplace_languages_title,
                    subtitle: _languageSummary(context, ref),
                    onTap: () => _openLanguages(context, ref),
                  ),
                  Divider(
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                  // ── Section : Dépôts ───────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                    child: Text(
                      context.l10n.marketplace_settings_section_repositories,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.primary,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  _LightActionTile(
                    icon: Icons.folder_special_rounded,
                    title: context.l10n.marketplace_manage_repositories,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ExtensionRepositoriesScreen(),
                        ),
                      );
                    },
                  ),
                  Divider(
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                  // ── Section : Cache ────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                    child: Text(
                      context.l10n.marketplace_settings_section_cache,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.primary,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  _LightActionTile(
                    icon: Broken.refresh_2,
                    title: context.l10n.marketplace_reload_catalogue,
                    onTap: () {
                      Navigator.pop(context);
                      state._loadAll(bypassCache: true);
                    },
                  ),
                  _LightActionTile(
                    icon: Icons.cloud_sync_rounded,
                    title: context.l10n.marketplace_force_reload,
                    onTap: () {
                      Navigator.pop(context);
                      state._loadAll(bypassCache: true);
                    },
                  ),
                  Divider(
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                  // ── Section : Actions ──────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                    child: Text(
                      context.l10n.marketplace_settings_section_actions,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.primary,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: FilledButton.icon(
                      icon: const Icon(
                        Icons.download_for_offline_rounded,
                        size: 18,
                      ),
                      label: Text(context.l10n.marketplace_bulk_install),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        if (context.mounted) {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => _BulkInstallSheet(state: state),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Light tiles for redesigned settings sheet ────────────────────────────────

class _LightSettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _LightSettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SwitchListTile.adaptive(
      secondary: Icon(icon, size: 20, color: cs.onSurfaceVariant),
      title: Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 12,
          color: cs.onSurfaceVariant.withValues(alpha: 0.7),
        ),
      ),
      value: value,
      onChanged: onChanged,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
      dense: true,
    );
  }
}

class _LightActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  const _LightActionTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: cs.onSurfaceVariant),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Icon(Broken.arrow_right, size: 18, color: cs.outlineVariant),
          ],
        ),
      ),
    );
  }
}

// ─── Account dropdown overlay ─────────────────────────────────────────────────

class _SearchCategoryTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _SearchCategoryTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ),
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              child: Icon(icon, size: 26, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Filter chip button (Play Store style) ─────────────────────────────────────

class _MarketplaceFilterButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const _MarketplaceFilterButton({required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: context.l10n.filter,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        Broken.filter,
        size: 19,
        color: active ? cs.primary : cs.onSurface.withValues(alpha: 0.45),
      ),
    );
  }
}

// ─── Language grid picker sheet ────────────────────────────────────────────────

class _LangGridPickerSheet extends StatefulWidget {
  final List<String> langs;
  final String? selected;
  final ValueChanged<String?> onPick;
  const _LangGridPickerSheet({
    required this.langs,
    this.selected,
    required this.onPick,
  });
  @override
  State<_LangGridPickerSheet> createState() => _LangGridPickerSheetState();
}

class _LangGridPickerSheetState extends State<_LangGridPickerSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final all = ['all', ...widget.langs];
    final filtered = all.where((l) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return l.toLowerCase().contains(q) ||
          _MarketplaceScreenState._langDisplayName(l).toLowerCase().contains(q);
    }).toList();

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: cs.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(Icons.language_rounded, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  context.l10n.language,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                const Spacer(),
                if (widget.selected != null)
                  TextButton(
                    onPressed: () => widget.onPick(null),
                    style: TextButton.styleFrom(
                      foregroundColor: cs.error,
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text(
                      'Effacer',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(
                    Icons.search_rounded,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _query = v),
                      style: TextStyle(fontSize: 13, color: cs.onSurface),
                      decoration: InputDecoration(
                        hintText: context.l10n.marketplace_search_language_hint,
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.4,
              ),
              itemCount: filtered.length,
              itemBuilder: (_, i) {
                final l = filtered[i];
                final isAll = l == 'all';
                final sel = isAll
                    ? widget.selected == null
                    : widget.selected == l;
                return TvTapRow(
                  onTap: () => widget.onPick(isAll ? null : l),
                  borderRadius: 12,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    decoration: BoxDecoration(
                      color: sel
                          ? cs.primaryContainer
                          : cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: sel
                            ? cs.primary
                            : cs.outlineVariant.withValues(alpha: 0.4),
                        width: sel ? 1.5 : 1,
                      ),
                    ),
                    child: Center(
                      child: isAll
                          ? Text(
                              'Toutes',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: sel
                                    ? cs.onPrimaryContainer
                                    : cs.onSurfaceVariant,
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _MarketplaceScreenState._langFlag(l),
                                  style: const TextStyle(fontSize: 18),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  _MarketplaceScreenState._langDisplayName(l),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: sel
                                        ? cs.onPrimaryContainer
                                        : cs.onSurfaceVariant,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Prog lang badge ─────────────────────────────────────────────────────────

class _ProgLangBadge extends StatelessWidget {
  final Color color, textColor;
  final String label;
  const _ProgLangBadge({
    required this.color,
    required this.textColor,
    required this.label,
  });
  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Center(
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: textColor,
        ),
      ),
    ),
  );
}

class _AdvancedFilterSheet extends StatefulWidget {
  final _MarketplaceScreenState state;
  final int tab;
  final VoidCallback onChanged;
  const _AdvancedFilterSheet({
    required this.state,
    required this.tab,
    required this.onChanged,
  });

  @override
  State<_AdvancedFilterSheet> createState() => _AdvancedFilterSheetState();
}

class _AdvancedFilterSheetState extends State<_AdvancedFilterSheet> {
  late String _sortBy;
  late bool _installedOnly;
  late bool _withUpdatesOnly;

  @override
  void initState() {
    super.initState();
    _sortBy = widget.state._sortBy;
    _installedOnly = widget.state._installedOnly;
    _withUpdatesOnly = widget.state._withUpdatesOnly;
  }

  void _apply() {
    widget.state._sortBy = _sortBy;
    widget.state._installedOnly = _installedOnly;
    widget.state._withUpdatesOnly = _withUpdatesOnly;
    widget.onChanged();
  }

  void _resetAll() {
    setState(() {
      _sortBy = 'alpha';
      _installedOnly = false;
      _withUpdatesOnly = false;
    });
    widget.state._clearFilters(widget.tab);
    Navigator.pop(context);
  }

  Widget _section(String title, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Builder(
        builder: (ctx) => Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
            letterSpacing: 0.8,
          ),
        ),
      ),
      const SizedBox(height: 10),
      child,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final nActive = widget.state._activeFilterCount(widget.tab);

    return DraggableScrollableSheet(
      initialChildSize: 0.68,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 16,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    context.l10n.marketplace_advanced_filters,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                  const Spacer(),
                  if (nActive > 0)
                    TextButton(
                      onPressed: _resetAll,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        backgroundColor: cs.errorContainer.withValues(
                          alpha: 0.4,
                        ),
                        foregroundColor: cs.error,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        context.l10n.marketplace_clear_all_filters,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
            Expanded(
              child: ListView(
                controller: ctrl,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                children: [
                  // Sort section
                  _section(
                    'TRIER PAR',
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SortChip(
                          label: context.l10n.marketplace_sort_alpha,
                          icon: Icons.sort_by_alpha_rounded,
                          active: _sortBy == 'alpha',
                          onTap: () {
                            setState(() => _sortBy = 'alpha');
                            _apply();
                          },
                        ),
                        _SortChip(
                          label: context.l10n.marketplace_sort_installed,
                          icon: Icons.download_done_rounded,
                          active: _sortBy == 'installed',
                          onTap: () {
                            setState(() => _sortBy = 'installed');
                            _apply();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Show section
                  _section(
                    context.l10n.marketplace_section_show,
                    Column(
                      children: [
                        _FilterToggleTile(
                          icon: Icons.download_done_rounded,
                          label: context.l10n.marketplace_installed_only,
                          sub: context.l10n.marketplace_installed_only_sub,
                          value: _installedOnly,
                          onChanged: (v) {
                            setState(() {
                              _installedOnly = v;
                              if (v) _withUpdatesOnly = false;
                            });
                            _apply();
                          },
                          cs: cs,
                        ),
                        const SizedBox(height: 6),
                        _FilterToggleTile(
                          icon: Broken.refresh_2,
                          label: context.l10n.marketplace_updates_available,
                          sub: context.l10n.marketplace_updates_available_sub,
                          value: _withUpdatesOnly,
                          onChanged: (v) {
                            setState(() {
                              _withUpdatesOnly = v;
                              if (v) _installedOnly = false;
                            });
                            _apply();
                          },
                          cs: cs,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Active filters
                  if (nActive > 0) ...[
                    _section(
                      context.l10n.marketplace_section_active_filters,
                      _ActiveFiltersSummary(
                        state: widget.state,
                        tab: widget.tab,
                        cs: cs,
                        onClear: () {
                          setState(() {});
                          widget.onChanged();
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Apply button
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: const Color(0xFF4F46E5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Appliquer',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Sort chip ────────────────────────────────────────────────────────────────

class _SortChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _SortChip({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TvTapRow(
      onTap: onTap,
      borderRadius: 18,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? cs.primaryContainer : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: active
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.5),
            width: active ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Filter toggle tile ───────────────────────────────────────────────────────

class _FilterToggleTile extends StatelessWidget {
  final IconData icon;
  final String label, sub;
  final bool value;
  final ValueChanged<bool> onChanged;
  final ColorScheme cs;
  const _FilterToggleTile({
    required this.icon,
    required this.label,
    required this.sub,
    required this.value,
    required this.onChanged,
    required this.cs,
  });
  @override
  Widget build(BuildContext context) => TvTapRow(
    onTap: () => onChanged(!value),
    borderRadius: 12,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: value
            ? cs.primaryContainer.withValues(alpha: 0.5)
            : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value
              ? cs.primary.withValues(alpha: 0.5)
              : cs.outlineVariant.withValues(alpha: 0.4),
          width: value ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: value ? cs.primaryContainer : cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              icon,
              size: 16,
              color: value ? cs.onPrimaryContainer : cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: value ? cs.onPrimaryContainer : cs.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          _FToggle(value: value, cs: cs),
        ],
      ),
    ),
  );
}

class _FToggle extends StatelessWidget {
  final bool value;
  final ColorScheme cs;
  const _FToggle({required this.value, required this.cs});
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    width: 40,
    height: 24,
    decoration: BoxDecoration(
      color: value ? cs.primary : cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
    ),
    child: AnimatedAlign(
      duration: const Duration(milliseconds: 200),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: 18,
        height: 18,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: value
              ? cs.onPrimary
              : cs.onSurfaceVariant.withValues(alpha: 0.7),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 4,
            ),
          ],
        ),
      ),
    ),
  );
}

class _ActiveFiltersSummary extends StatelessWidget {
  final _MarketplaceScreenState state;
  final int tab;
  final ColorScheme cs;
  final VoidCallback onClear;
  const _ActiveFiltersSummary({
    required this.state,
    required this.tab,
    required this.cs,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final chips = <(String, VoidCallback)>[];
    final repo = state._repoFilter[tab];
    if (repo != null)
      chips.add((
        _MarketplaceScreenState._repoShortLabel(repo),
        () {
          state._repoFilter.remove(tab);
          onClear();
        },
      ));
    final lang = state._langFilter[tab];
    if (lang != null)
      chips.add((
        _MarketplaceScreenState._langCode(lang),
        () {
          state._langFilter.remove(tab);
          onClear();
        },
      ));
    final prog = state._progLangFilter[tab];
    if (prog != null)
      chips.add((
        _MarketplaceScreenState._compatLabel(prog),
        () {
          state._progLangFilter.remove(tab);
          onClear();
        },
      ));
    if (state._installedOnly)
      chips.add((
        context.l10n.marketplace_sort_installed,
        () {
          state._installedOnly = false;
          onClear();
        },
      ));
    if (state._withUpdatesOnly)
      chips.add((
        context.l10n.marketplace_with_updates_short,
        () {
          state._withUpdatesOnly = false;
          onClear();
        },
      ));
    if (state._sortBy != 'alpha')
      chips.add((
        'Tri: ${state._sortBy}',
        () {
          state._sortBy = 'alpha';
          onClear();
        },
      ));

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: chips
          .map(
            (c) => GestureDetector(
              onTap: c.$2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: cs.errorContainer.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      c.$1,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onErrorContainer,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: cs.onErrorContainer,
                    ),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

// ─── Marketplace skeleton loading ──────────────────────────────────────────────

// ─── Glass toast notification ─────────────────────────────────────────────────

// ─── Bulk Install Sheet ──────────────────────────────────────────────────────

class _BulkInstallSheet extends StatefulWidget {
  final _MarketplaceScreenState state;
  const _BulkInstallSheet({required this.state});

  @override
  State<_BulkInstallSheet> createState() => _BulkInstallSheetState();
}

class _BulkInstallSheetState extends State<_BulkInstallSheet> {
  final Set<String> _selLangs = {};
  final Set<ItemType> _selTypes = {};
  bool _running = false;
  int _done = 0;
  int _failed = 0;
  int _total = 0;

  static const _typeItems = [
    (ItemType.anime, Icons.live_tv_rounded, 'Watch'),
    (ItemType.manga, Icons.auto_stories_rounded, 'Manga'),
    (ItemType.novel, Icons.menu_book_rounded, 'Novel'),
    (ItemType.music, Icons.music_note_rounded, 'Music'),
    (ItemType.game, Icons.sports_esports_rounded, 'Games'),
  ];

  List<(String, int)> get _availLangs {
    final counts = <String, int>{};
    for (final e in widget.state._all) {
      if (!widget.state._installed.contains(e.id)) {
        counts[e.lang] = (counts[e.lang] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.map((e) => (e.key, e.value)).toList();
  }

  List<_ExtEntry> get _toInstall {
    var list = widget.state._all
        .where((e) => !widget.state._installed.contains(e.id))
        .toList();
    if (_selLangs.isNotEmpty)
      list = list.where((e) => _selLangs.contains(e.lang)).toList();
    if (_selTypes.isNotEmpty)
      list = list.where((e) => _selTypes.contains(e.contentType)).toList();
    return list;
  }

  Future<void> _start() async {
    final entries = List<_ExtEntry>.from(_toInstall);
    if (entries.isEmpty) return;
    setState(() {
      _running = true;
      _done = 0;
      _failed = 0;
      _total = entries.length;
    });
    await widget.state._installBulk(
      entries: entries,
      onProgress: (done, total, failed) {
        if (mounted)
          setState(() {
            _done = done;
            _total = total;
            _failed = failed;
          });
      },
    );
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final toInstall = _toInstall;
    final langs = _availLangs;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  Icon(
                    Icons.download_for_offline_rounded,
                    size: 20,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    context.l10n.marketplace_bulk_install,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                  const Spacer(),
                  if (!_running)
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: cs.onSurfaceVariant,
                        size: 20,
                      ),
                      onPressed: () => Navigator.pop(context),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                ],
              ),
            ),
            Divider(height: 16, color: cs.outline.withValues(alpha: 0.15)),
            Expanded(
              child: ListView(
                controller: ctrl,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                children: [
                  Text(
                    context.l10n.categories,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _typeItems.map<Widget>((
                      (ItemType, IconData, String) item,
                    ) {
                      final (type, icon, label) = item;
                      final sel = _selTypes.contains(type);
                      return GestureDetector(
                        onTap: _running
                            ? null
                            : () => setState(() {
                                sel
                                    ? _selTypes.remove(type)
                                    : _selTypes.add(type);
                              }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: sel
                                ? cs.primaryContainer
                                : cs.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: sel ? cs.primary : cs.outlineVariant,
                              width: sel ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                icon,
                                size: 13,
                                color: sel ? cs.primary : cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: sel ? cs.primary : cs.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text(
                        context.l10n.language,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _selLangs.isEmpty
                            ? context.l10n.marketplace_all_option
                            : '(${context.l10n.marketplace_selected_count(_selLangs.length)})',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: langs.take(40).map<Widget>(((String, int) item) {
                      final (lang, count) = item;
                      final sel = _selLangs.contains(lang);
                      final code = _MarketplaceScreenState._langCode(lang);
                      final flag = _MarketplaceScreenState._langFlag(lang);
                      return GestureDetector(
                        onTap: _running
                            ? null
                            : () => setState(() {
                                sel
                                    ? _selLangs.remove(lang)
                                    : _selLangs.add(lang);
                              }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: sel
                                ? cs.primaryContainer
                                : cs.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: sel ? cs.primary : cs.outlineVariant,
                              width: sel ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(flag, style: const TextStyle(fontSize: 14)),
                              const SizedBox(width: 5),
                              Text(
                                '$code ($count)',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: sel ? cs.primary : cs.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.30),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: cs.primary.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.l10n.marketplace_bulk_install_count(
                              toInstall.length,
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_running) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _total > 0 ? _done / _total : null,
                        minHeight: 6,
                        backgroundColor: cs.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation<Color>(cs.primary),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        context.l10n.marketplace_progress('$_done', '$_total') +
                            (_failed == 0
                                ? ''
                                : ' · ${context.l10n.marketplace_failed_count(_failed)}'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: _running
                        ? OutlinedButton.icon(
                            icon: const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            label: Text(
                              context.l10n.marketplace_installing_progress(
                                '$_done',
                                '$_total',
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: null,
                          )
                        : FilledButton.icon(
                            icon: const Icon(
                              Icons.download_for_offline_rounded,
                              size: 18,
                            ),
                            label: Text(
                              toInstall.isEmpty
                                  ? context.l10n.marketplace_nothing_to_install
                                  : context.l10n.marketplace_bulk_install_count(
                                      toInstall.length,
                                    ),
                            ),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: toInstall.isEmpty ? null : _start,
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WTToast extends StatefulWidget {
  final String message;
  final bool isError;
  final IconData? icon;
  final VoidCallback onDismiss;
  const _WTToast({
    required this.message,
    required this.onDismiss,
    this.isError = false,
    this.icon,
  });
  @override
  State<_WTToast> createState() => _WTToastState();
}

class _WTToastState extends State<_WTToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 1.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.forward();
    Future.delayed(const Duration(milliseconds: 2200), () async {
      if (!mounted) return;
      await _ctrl.reverse();
      widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.isError
        ? Colors.red.shade500
        : Colors.deepPurple.shade400;
    return Positioned(
      bottom: MediaQuery.of(context).viewInsets.bottom + 32,
      left: 32,
      right: 32,
      child: SlideTransition(
        position: _slide,
        child: FadeTransition(
          opacity: _fade,
          child: SafeArea(
            // No BackdropFilter: the panel is 94 % opaque, so the blur was
            // invisible while it forced the whole scene into a blur layer on
            // every install toast, right on top of the grid repainting under it.
            child: Builder(
              builder: (ctx) {
                final cs = Theme.of(ctx).colorScheme;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHigh.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.35),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.icon ??
                            (widget.isError
                                ? Broken.danger
                                : Icons.info_rounded),
                        size: 18,
                        color: accent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.message,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Plugin tab sliver ─────────────────────────────────────────────────────────
// Shows plugins from the Watchtower extensions registry in the Marketplace Plugin tab.

// ─── Engine card (binary engines: Aria2) ──────────────────────────────────────
// Shown at the top of the Plugin tab in the marketplace.

// ─── Binary tab ────────────────────────────────────────────────────────────────
// Marketplace plugins and downloadable runtime engines.

class _BinaryTab extends StatelessWidget {
  const _BinaryTab();

  @override
  Widget build(BuildContext context) {
    return const CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: 4)),
        SliverToBoxAdapter(child: PluginsSection()),
        // The music plugins are part of the same catalogue surface: they were
        // previously reachable only from the music settings page, so their real
        // logos never showed up in the Marketplace.
        SliverToBoxAdapter(child: _MusicPluginsSection()),
        SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
}

// ─── Play Store catalogue ─────────────────────────────────────────────────────
//
// This is deliberately a single, focused catalogue surface. The old
// marketplace contained several competing card systems; this one follows the
// mobile Play Store rhythm: compact header, swipeable category tabs, featured
// shelves, full-width app rows and a persistent bottom navigation bar.

class _PlayStoreMarketplaceView extends StatefulWidget {
  final List<_ExtEntry> entries;
  final Set<int> installed;
  final Map<int, String> installedVersions;
  final Map<int, Source> installedSources;
  final Map<int, bool> busy;
  final bool loading;
  final String? error;
  final bool initialSearch;
  final ItemType? initialItemType;
  final bool showNsfw;
  final VoidCallback onEnableNsfw;
  final VoidCallback onOpenSettings;
  final Future<void> Function(_ExtEntry entry) onInstall;
  final Future<void> Function(_ExtEntry entry) onUninstall;
  final ValueChanged<int> onSettings;
  final Future<void> Function() onRefresh;

  /// Short description of the active language filter ("Français", "Toutes les
  /// langues", …), shown on the language chip so the narrowed catalogue is
  /// never a mystery.
  final String languageSummary;

  /// Opens the language picker.
  final VoidCallback onOpenLanguages;

  const _PlayStoreMarketplaceView({
    required this.entries,
    required this.installed,
    required this.installedVersions,
    required this.installedSources,
    required this.busy,
    required this.loading,
    required this.error,
    required this.initialSearch,
    this.initialItemType,
    required this.showNsfw,
    required this.onEnableNsfw,
    required this.onOpenSettings,
    required this.onInstall,
    required this.onUninstall,
    required this.onSettings,
    required this.onRefresh,
    required this.languageSummary,
    required this.onOpenLanguages,
  });

  @override
  State<_PlayStoreMarketplaceView> createState() =>
      _PlayStoreMarketplaceViewState();
}

class _PlayStoreMarketplaceViewState extends State<_PlayStoreMarketplaceView> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  int _tab = 0;
  bool _searching = false;

  /// Television search: the 10-foot keypad supplies the text, and a 720p set
  /// swaps between the keypad and the pane instead of showing both.
  bool _tvKeyboardOpen = true;
  bool _tvAutocorrect = true;
  static const _tvAutocorrectKey = 'tv_marketplace_autocorrect';

  /// What the catalogue learned from the library, the history and the installed
  /// sources. Empty until the first load finishes, and stays empty when nothing
  /// is known, which hides the "recommended" block instead of guessing.
  MarketplaceTasteProfile _taste = MarketplaceTasteProfile.empty;

  /// Memoised result of the last ranking, with the inputs it was computed from.
  List<_ExtEntry>? _rankCacheSource;
  MarketplaceTasteProfile? _rankCacheTaste;
  int _rankCacheInstalled = -1;
  List<TasteMatch<_ExtEntry>> _rankCache = const [];

  /// Memoised views of the catalogue.
  ///
  /// The store front rebuilds on every focus move, install tick and keystroke,
  /// and each of the getters below used to scan and sort the whole catalogue
  /// (hundreds of sources) on every rebuild. They are keyed on the identity of
  /// the list they were built from, the same way the shelves are, so a rebuild
  /// costs a lookup while a catalogue reload still recomputes them.
  List<_ExtEntry>? _featuredSource;
  bool? _featuredNsfw;
  List<_ExtEntry> _featuredCache = const [];

  List<_ExtEntry>? _featuredTabSource;
  int _featuredTabIndex = -1;
  List<_ExtEntry> _featuredTabCache = const [];

  List<_ExtEntry>? _newestSource;
  List<_ExtEntry> _newestCache = const [];

  List<_ExtEntry>? _tagSource;
  List<String> _tagCache = const [];

  List<_ExtEntry>? _mediumSource;
  Map<CatalogMedium, List<_ExtEntry>> _mediumCache = const {};

  static int _tabForItemType(ItemType? type) => switch (type) {
    ItemType.anime => 1,
    ItemType.manga => 2,
    ItemType.music => 3,
    ItemType.game => 4,
    ItemType.novel => 5,
    ItemType.short => 6,
    _ => 0,
  };

  /// True once the current query has been submitted (Enter or a suggestion
  /// tap). Suggestions are a typing aid and step aside at that point, so the
  /// results list starts right under the field.
  bool _searchSubmitted = false;
  bool _searchFocused = false;

  /// Wraps the television results so the cursor can be handed to the grid
  /// once the query is submitted.
  final _tvResultsFocus = FocusNode(debugLabel: 'tv-marketplace-results');
  final List<String> _recentSearches = [];

  /// Result ordering and visibility, mirroring the catalogue tabs' filter menu.
  /// Applies to the search view only.
  MarketplaceSearchSort _sort = MarketplaceSearchSort.relevance;
  bool _installedOnly = false;
  bool _withUpdatesOnly = false;

  bool _hasUpdate(_ExtEntry entry) {
    final installed = widget.installedVersions[entry.id];
    if (installed == null) return false;
    try {
      if (compareVersions(installed, entry.version) < 0) return true;
    } catch (_) {
      return false;
    }
    final layoutVersion = entry.uiLayoutVersion;
    return layoutVersion != null &&
        layoutVersion.isNotEmpty &&
        widget.installedSources[entry.id]?.uiLayoutVersion != layoutVersion;
  }

  /// Colours for the current theme. Replaces the hard-coded dark constants the
  /// Marketplace used to paint itself with, so the light theme is actually
  /// light instead of a black page with white text.
  MarketplacePalette get _palette => MarketplacePalette.of(context);
  Color get _green => _palette.accent;
  Color get _surface => _palette.surface;
  Color get _surfaceHigh => _palette.surfaceHigh;
  Color get _muted => _palette.muted;

  static const _recentSearchKey = 'marketplace_recent_searches';
  static const _maxRecentSearches = 8;

  @override
  void initState() {
    super.initState();
    _tab = _tabForItemType(widget.initialItemType);
    _searchFocus.addListener(_handleSearchFocus);
    // The television keypad writes into the controller without touching the
    // phone field, so the page listens to the text itself.
    _searchController.addListener(_onSearchTextChanged);
    _loadRecentSearches();
    unawaited(_loadTvAutocorrect());
    if (widget.initialSearch) {
      _searching = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
    unawaited(_loadTaste());
  }

  @override
  void didUpdateWidget(covariant _PlayStoreMarketplaceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The profile is built from the catalogue and the installed set, so a new
    // catalogue (refresh, install) invalidates it.
    if (!identical(oldWidget.entries, widget.entries) ||
        oldWidget.installed.length != widget.installed.length) {
      unawaited(_loadTaste());
    }
  }

  void _onSearchTextChanged() {
    if (!mounted || !isTvUi(context)) return;
    setState(() {});
  }

  /// Rebuilds the recommendation profile from the installed sources, the
  /// library and the history. Bounded queries, so this is cheap enough to run
  /// once per catalogue load.
  Future<void> _loadTaste() async {
    final installedSeeds = <TasteSeed>[
      for (final entry in widget.entries)
        if (widget.installed.contains(entry.id))
          TasteSeed(
            itemType: entry.itemType,
            tags: _shelfBuilder.tagsOf(entry),
            language: entry.lang,
            weight: 2,
            label: entry.name,
          ),
    ];
    final profile = await loadMarketplaceTasteProfile(
      installedSeeds: installedSeeds,
    );
    if (!mounted) return;
    setState(() => _taste = profile);
  }

  Future<void> _loadRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_recentSearchKey);
      if (saved == null || saved.isEmpty || !mounted) return;
      setState(() {
        _recentSearches
          ..clear()
          ..addAll(saved.take(_maxRecentSearches));
      });
    } catch (_) {
      // Search history is a convenience; never block the marketplace on it.
    }
  }

  Future<void> _loadTvAutocorrect() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getBool(_tvAutocorrectKey);
      if (stored != null && mounted) setState(() => _tvAutocorrect = stored);
    } catch (_) {}
  }

  Future<void> _setTvAutocorrect(bool value) async {
    setState(() => _tvAutocorrect = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_tvAutocorrectKey, value);
    } catch (_) {}
  }

  Future<void> _persistRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentSearchKey, _recentSearches);
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchFocus.removeListener(_handleSearchFocus);
    _searchController.dispose();
    _searchFocus.dispose();
    _tvResultsFocus.dispose();
    super.dispose();
  }

  void _handleSearchFocus() {
    if (!mounted || _searchFocused == _searchFocus.hasFocus) return;
    setState(() => _searchFocused = _searchFocus.hasFocus);
  }

  // ── Derived catalogue views ────────────────────────────────────────────────
  //
  // [_visible] used to filter and sort the whole catalogue on every access, and
  // the page asks for it several times per frame (nsfw gate, rows, shelves).
  // With a few hundred extensions that is what made the page stutter on every
  // keystroke and tab switch. The result is now cached against the inputs that
  // can change it, and the sort compares precomputed keys instead of parsing
  // versions inside the comparator.

  String? _derivedKey;
  List<_ExtEntry>? _visibleCache;
  List<_ExtEntry>? _updatesCache;
  List<String>? _languagesCache;
  Map<String, int>? _languageCountsCache;
  final Map<int, List<CatalogShelfContent<_ExtEntry>>> _shelvesByTab = {};
  Object? _shelvesSource;
  bool? _shelvesNsfw;

  String get _derivedSignature => [
    identityHashCode(widget.entries),
    _tab,
    _searchController.text.trim().toLowerCase(),
    widget.showNsfw,
    identityHashCode(widget.installed),
    identityHashCode(widget.installedVersions),
    identityHashCode(widget.installedSources),
    _searching,
  ].join('|');

  void _ensureDerived() {
    final signature = _derivedSignature;
    if (signature == _derivedKey) return;
    _derivedKey = signature;

    final query = _searchController.text.trim().toLowerCase();
    final visible = <_ExtEntry>[];
    final updates = <_ExtEntry>[];
    final updateIds = <int>{};
    final counts = <String, int>{};
    for (final entry in widget.entries) {
      if (!widget.showNsfw && entry.isNsfw) continue;
      final language = entry.lang.toLowerCase();
      if (language.isNotEmpty) {
        counts[language] = (counts[language] ?? 0) + 1;
      }
      if (_hasUpdate(entry)) {
        updateIds.add(entry.id);
        updates.add(entry);
      }
      if (query.isNotEmpty && !entry.searchText.contains(query)) continue;
      // A query searches the whole catalogue: filtering by the tab the user
      // happened to open first is why searching "chartdrama" from Watch
      // returned nothing even though the Short source was published.
      if (query.isEmpty) {
        switch (_tab) {
          case 1:
          case 2:
          case 3:
          case 4:
          case 5:
          case 6:
          case _kTabPlugins:
            if (!_tabMatches(entry)) continue;
        }
      }
      visible.add(entry);
    }
    visible.sort((a, b) {
      final aNeedsUpdate = updateIds.contains(a.id);
      final bNeedsUpdate = updateIds.contains(b.id);
      if (aNeedsUpdate != bNeedsUpdate) return aNeedsUpdate ? -1 : 1;
      final rating = _playRating(b).compareTo(_playRating(a));
      if (rating != 0) return rating;
      return a.sortName.compareTo(b.sortName);
    });
    updates.sort((a, b) => a.sortName.compareTo(b.sortName));

    _visibleCache = visible;
    _updatesCache = updates;
    _languagesCache = counts.keys.toList()..sort();
    _languageCountsCache = counts;
  }

  List<_ExtEntry> get _visible {
    _ensureDerived();
    return _visibleCache ?? const [];
  }

  /// Results of the search view: [_visible] narrowed by the search filter menu
  /// and re-ordered by the chosen sort. Kept separate from [_visible] so the
  /// catalogue tabs keep their own deterministic ordering.
  List<_ExtEntry> get _searchResults {
    if (!_installedOnly &&
        !_withUpdatesOnly &&
        _sort == MarketplaceSearchSort.relevance) {
      return _visible;
    }
    return applyMarketplaceSearchFilters<_ExtEntry>(
      entries: _visible,
      sort: _sort,
      installedOnly: _installedOnly,
      withUpdatesOnly: _withUpdatesOnly,
      isInstalled: (entry) => widget.installed.contains(entry.id),
      hasUpdate: _hasUpdate,
      nameOf: (entry) => entry.name,
      addedAtMillis: (entry) => entry.addedAt?.millisecondsSinceEpoch ?? 0,
      ratingOf: _playRating,
    );
  }

  /// True when the current tab would only surface adult entries and the user
  /// has not opted in yet. The gate offers the one-tap opt-in instead of an
  /// empty list.
  bool get _needsNsfwGate {
    if (widget.showNsfw || _visible.isNotEmpty) return false;
    final query = _searchController.text.trim().toLowerCase();
    return widget.entries.any(
      (entry) =>
          entry.isNsfw &&
          _tabMatches(entry) &&
          (query.isEmpty || entry.searchText.contains(query)),
    );
  }

  bool _tabMatches(_ExtEntry entry) {
    // Routed on the raw `itemType`, not [ItemType]: subtitle providers publish
    // itemType 7, which the enum cannot represent and which would otherwise
    // fall through to the wrong tab. Legacy entries default their itemType to
    // `contentType.index`, so the mapping below is unchanged for them.
    switch (_tab) {
      case 1:
        return entry.itemType == 1 || entry.itemType == 7;
      case 2:
        return entry.itemType == 0;
      case 3:
        return entry.itemType == 3;
      case 4:
        return entry.itemType == 4;
      case 5:
        return entry.itemType == 2;
      case 6:
        return entry.itemType == 6;
      case _kTabPlugins:
        return false;
    }
    return true;
  }

  List<_ExtEntry> get _availableUpdates {
    _ensureDerived();
    return _updatesCache ?? const [];
  }

  static List<IconData> get _tabIcons => [
    for (final tab in MarketplaceTab.values) tab.icon,
  ];

  static List<String> _tabLabelsFor(AppLocalizations l10n) => [
    for (final tab in MarketplaceTab.values) tab.label(l10n),
  ];

  void _selectTab(int tab) {
    setState(() {
      _tab = tab;
      _searching = false;
    });
  }

  // ── Catalogue shelves ──────────────────────────────────────────────────────
  //
  // Shelves are declared once in [CatalogShelves] and resolved from the tags the
  // index publishes. Nothing here inspects an extension's name: a source is
  // shelved as manhwa because its catalogue says so, not because "manhwa"
  // happens to appear in its title.

  CatalogShelfBuilder<_ExtEntry>? _shelfCache;
  List<_ExtEntry>? _shelfCacheSource;

  /// Shelf resolver for the current catalogue.
  ///
  /// Cached against the catalogue list's identity, so the per-entry tag lists
  /// are computed once per catalogue load rather than once per rebuild. The
  /// parent passes a new list only when the catalogue itself changes.
  CatalogShelfBuilder<_ExtEntry> get _shelfBuilder {
    if (!identical(_shelfCacheSource, widget.entries)) {
      _shelfCacheSource = widget.entries;
      _shelfCache = CatalogShelfBuilder(widget.entries);
    }
    return _shelfCache!;
  }

  List<CatalogShelfContent<_ExtEntry>> _shelvesFor(
    List<CatalogShelfSpec> specs,
  ) {
    // Scope a tab's shelves to that tab's catalogue. Building them from the
    // whole catalogue let a watch shelf (`all: ['watch']`) match the short
    // sources, which share the watch tag, so the Short tab listed hundreds of
    // watch extensions.
    final source = _visible;
    if (!identical(_shelvesSource, source) ||
        _shelvesNsfw != widget.showNsfw) {
      _shelvesSource = source;
      _shelvesNsfw = widget.showNsfw;
      _shelvesByTab.clear();
    }
    // Shelves scan and sort the catalogue once per spec, so resolving them on
    // every rebuild was the second half of the marketplace stutter.
    return _shelvesByTab[_tab] ??= CatalogShelfBuilder<_ExtEntry>(
      source,
    ).shelves(specs, showNsfw: widget.showNsfw);
  }

  /// The shelves a catalogue tab is built from.
  ///
  /// The adult shelves are appended only once the user has opted in, which
  /// replaces the hard-coded "Midnight World" / "Midnight Library" rows the
  /// discovery page used to append by hand.
  List<CatalogShelfSpec> _specsForTab(int tab) {
    final base = switch (tab) {
      1 => CatalogShelves.watch,
      2 => CatalogShelves.read,
      3 => CatalogShelves.music,
      4 => CatalogShelves.game,
      5 => CatalogShelves.novel,
      6 => CatalogShelves.short,
      _ => const <CatalogShelfSpec>[],
    };
    if (!widget.showNsfw) return base;
    return [
      ...base,
      ...CatalogShelves.adult.where(
        (spec) => switch (tab) {
          1 => spec.medium == CatalogMedium.watch,
          2 || 5 => spec.medium == CatalogMedium.read,
          _ => false,
        },
      ),
    ];
  }

  /// One card, wired to the install state the screen already tracks.
  Widget _buildCatalogCard(_ExtEntry entry) {
    final l10n = context.l10n;
    final installed = widget.installed.contains(entry.id);
    return CatalogCard(
      entry: entry,
      tags: _shelfBuilder.tagsOf(entry),
      iconUrl: _mktIconUrl(entry.iconUrl),
      status: !installed
          ? CatalogCardStatus.available
          : _hasUpdate(entry)
          ? CatalogCardStatus.update
          : CatalogCardStatus.installed,
      isNew: _shelfBuilder.isNew(entry),
      busy: widget.busy[entry.id] == true,
      description: _playDescription(l10n, entry),
      onOpenSite: entry.siteUrl == null
          ? null
          : () => launchUrl(
              Uri.parse(entry.siteUrl!),
              mode: LaunchMode.externalApplication,
            ),
      onTap: () => _showDetails(entry),
      onInstall: () => widget.onInstall(entry),
      onSettings: installed ? () => widget.onSettings(entry.id) : null,
    );
  }

  /// Header plus 2 × 2 swipe grid for each shelf, as slivers.
  ///
  /// The shelves are laid out through a `SliverList` instead of one
  /// `SliverToBoxAdapter` per shelf: a sliver list only builds the rows near
  /// the viewport, so a tab with twelve shelves no longer constructs twelve
  /// headers and twelve grids before the first frame is drawn.
  List<Widget> _buildShelfSlivers(
    List<CatalogShelfContent<_ExtEntry>> shelves,
  ) {
    if (shelves.isEmpty) return const [];
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final shelf = shelves[index];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CatalogShelfHeader(
                spec: shelf.spec,
                count: shelf.entries.length,
                onSeeAll: () => _openShelfPage(shelf.spec, shelf.entries),
              ),
              CatalogShelfGrid(
                entries: shelf.entries,
                cardBuilder: (context, entry) =>
                    _buildCatalogCard(entry as _ExtEntry),
              ),
            ],
          );
        }, childCount: shelves.length, addAutomaticKeepAlives: false),
      ),
    ];
  }

  /// Specs previewed by the loading skeleton.
  ///
  /// They come from the tab's own declaration, so the placeholder shows the
  /// page the user is about to get and stays in sync when a shelf changes.
  List<CatalogShelfSpec> _skeletonSpecs() {
    if (_tab == 0) return CatalogShelves.forYou;
    return _specsForTab(_tab);
  }

  /// Every tag the current tab can be browsed by, in vocabulary order.
  ///
  /// Content, adult and genre tags only: a language is a filter, not a
  /// category, and "new"/"featured" are curation states the shelves already
  /// cover. Adult niches can only appear here for a user who opted into them,
  /// because the entries carrying them are not in `_visible` otherwise.
  List<String> _browseableTags() {
    final visible = _visible;
    if (identical(_tagSource, visible)) return _tagCache;
    final present = <String>{};
    for (final entry in visible) {
      for (final tag in _shelfBuilder.tagsOf(entry)) {
        if (CatalogTaxonomy.contentTags.contains(tag) ||
            CatalogTaxonomy.adultTags.contains(tag) ||
            CatalogTaxonomy.genreTags.contains(tag)) {
          present.add(tag);
        }
      }
    }
    _tagSource = visible;
    _tagCache = CatalogTaxonomy.orderTags(present);
    return _tagCache;
  }

  /// A chip cloud of categories, each opening its own page.
  ///
  /// The shelves answer "what is popular"; this answers "what genres exist",
  /// which a shelf list cannot, because a genre with three sources never
  /// reaches a shelf's minimum.
  Widget _buildCategoryChips() {
    final tags = _browseableTags();
    if (tags.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final palette = MarketplacePalette.of(context);
    return withCatalogTextScale(
      context,
      Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.marketplace_browse_by_category,
            style: TextStyle(
              color: palette.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _CategoryChip(
                label: '${marketplaceLanguageFlag('multilingual')} '
                    '${widget.languageSummary}',
                onTap: widget.onOpenLanguages,
                highlighted: true,
              ),
              for (final tag in tags)
                _CategoryChip(
                  label: CatalogTaxonomy.label(l10n, tag),
                  onTap: () => _openTagPage(tag),
                ),
            ],
          ),
        ],
      ),
      ),
    );
  }

  /// Opens the category page for a single tag.
  void _openTagPage(String tag) {
    final entries = _visible
        .where((entry) => _shelfBuilder.tagsOf(entry).contains(tag))
        .toList(growable: false);
    final spec = CatalogShelfSpec(
      id: 'tag_$tag',
      title: (l10n) => CatalogTaxonomy.label(l10n, tag),
      all: [tag],
      sort: CatalogSort.curated,
      minEntries: 1,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CatalogCategoryPage(
          spec: spec,
          entries: entries,
          isInstalled: (entry) => widget.installed.contains(entry.id),
          cardBuilder: (context, entry) =>
              _buildCatalogCard(entry as _ExtEntry),
        ),
      ),
    );
  }

  /// Opens the full grid for a shelf.
  ///
  /// The resolved entries are handed over as-is, so the page lists exactly what
  /// the shelf listed instead of filtering the catalogue a second time.
  void _openShelfPage(CatalogShelfSpec spec, List<_ExtEntry> entries) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CatalogCategoryPage(
          spec: spec,
          entries: entries,
          isInstalled: (entry) => widget.installed.contains(entry.id),
          cardBuilder: (context, entry) =>
              _buildCatalogCard(entry as _ExtEntry),
        ),
      ),
    );
  }

  /// Hero entries: the catalogue's explicitly featured sources.
  ///
  /// Ordered with the same comparator as the "featured" shelf, so the banner
  /// and the shelf beneath it never disagree about which source leads.
  List<_ExtEntry> get _featured {
    final entries = widget.entries;
    if (identical(_featuredSource, entries) && _featuredNsfw == widget.showNsfw) {
      return _featuredCache;
    }
    final builder = _shelfBuilder;
    final featured = entries
        .where((entry) => widget.showNsfw || !entry.isNsfw)
        .where((entry) => builder.tagsOf(entry).contains('featured'))
        .toList()
      ..sort(
        (a, b) => CatalogShelves.featured.compare(
          a,
          b,
          builder.tagsOf(a),
          builder.tagsOf(b),
        ),
      );
    _featuredSource = entries;
    _featuredNsfw = widget.showNsfw;
    _featuredCache = featured.isEmpty
        ? const []
        : featured.take(6).toList();
    return _featuredCache;
  }

  List<String> get _catalogueLanguages {
    _ensureDerived();
    return _languagesCache ?? const [];
  }

  /// Name suggestions for the current query, best matches first.
  ///
  /// Returns nothing while the field is empty so the discovery view can show
  /// history and popular categories instead of an arbitrary name dump.
  List<_ExtEntry> get _suggestionEntries {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    final scored = <({_ExtEntry entry, int score})>[];
    for (final entry in widget.entries) {
      if (!widget.showNsfw && entry.isNsfw) continue;
      final name = entry.name.toLowerCase();
      final int score;
      if (name == query) {
        score = 0;
      } else if (name.startsWith(query)) {
        score = 1;
      } else if (name.contains(query)) {
        score = 2;
      } else if (entry.searchText.contains(query)) {
        score = 3;
      } else {
        continue;
      }
      scored.add((entry: entry, score: score));
    }
    scored.sort((a, b) {
      final byScore = a.score.compareTo(b.score);
      if (byScore != 0) return byScore;
      return a.entry.name.toLowerCase().compareTo(b.entry.name.toLowerCase());
    });
    return scored.take(6).map((item) => item.entry).toList();
  }

  List<String> get _popularSearches {
    final l10n = context.l10n;
    final types = <ItemType, String>{
      ItemType.anime: l10n.catalog_tab_watch,
      ItemType.manga: l10n.catalog_tab_manga,
      ItemType.novel: l10n.catalog_tab_novels,
      ItemType.music: l10n.catalog_tab_music,
      ItemType.game: l10n.catalog_tab_games,
    };
    return types.entries
        .where(
          (entry) => widget.entries.any(
            (item) =>
                item.contentType == entry.key &&
                (widget.showNsfw || !item.isNsfw),
          ),
        )
        .map((entry) => entry.value)
        .toList();
  }

  void _setSearch(String value) {
    setState(() {
      // Editing the query brings the suggestions back: they describe what is
      // being typed, not what was searched.
      _searchSubmitted = false;
    });
  }

  void _recordSearch([String? term]) {
    final value = (term ?? _searchController.text).trim();
    if (value.isEmpty) return;
    setState(() {
      _recentSearches.removeWhere(
        (item) => item.toLowerCase() == value.toLowerCase(),
      );
      _recentSearches.insert(0, value);
      if (_recentSearches.length > _maxRecentSearches) {
        _recentSearches.removeRange(_maxRecentSearches, _recentSearches.length);
      }
    });
    _persistRecentSearches();
  }

  void _clearRecentSearches() {
    setState(_recentSearches.clear);
    _persistRecentSearches();
  }

  void _closeSearch() {
    _searchController.clear();
    _searchFocus.unfocus();
    setState(() {
      _searching = false;
      _searchSubmitted = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    // A television opens search as a page of its own: the 10-foot keypad and
    // the results cannot share a phone column, so the whole surface switches.
    final tv = isTvUi(context);
    if (tv && _searching) return _buildTvSearchPage(context);
    final width = MediaQuery.sizeOf(context).width;
    final page = Center(
      child: SizedBox(width: width, child: _buildMain(context)),
    );
    if (!tv) return page;
    // Only the television gets the ambient layer: it is a poster wall behind
    // the catalogue, and a phone has neither the pixels nor the contrast for it.
    final palette = MarketplacePalette.of(context);
    return TvAmbientBackdrop(
      background: palette.background,
      accent: _ambientAccent(palette),
      artworkUrl: _ambientArtwork(),
      child: page,
    );
  }

  /// Accent of the active tab, so the glow changes as the user swipes the tabs.
  Color _ambientAccent(MarketplacePalette palette) {
    const types = <MarketplaceTab, ItemType>{
      MarketplaceTab.watch: ItemType.anime,
      MarketplaceTab.manga: ItemType.manga,
      MarketplaceTab.music: ItemType.music,
      MarketplaceTab.games: ItemType.game,
      MarketplaceTab.novels: ItemType.novel,
      MarketplaceTab.short: ItemType.short,
    };
    if (_tab < 0 || _tab >= MarketplaceTab.values.length) return palette.accent;
    final type = types[MarketplaceTab.values[_tab]];
    return type == null ? palette.accent : palette.typeColor(type);
  }

  /// Artwork of the first featured source of the tab, used as the ambient
  /// poster wall. Null when the tab publishes no banner at all.
  String? _ambientArtwork() {
    for (final entry in _featuredForTab(_tab)) {
      final url = _bannerUrlFor(entry);
      if (url != null) return url;
    }
    return null;
  }

  Widget _buildMain(BuildContext context) {
    final l10n = context.l10n;
    return RefreshIndicator(
      color: _green,
      backgroundColor: _surfaceHigh,
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          // Search is a page, not a bar dropped into the catalogue: while it is
          // open the logo row and the tabs are gone, so the field and its
          // suggestions own the whole screen.
          //
          // The swap plays the Library app bar's transition (fade plus a
          // horizontal reveal, 220 ms), so opening search here looks like
          // opening it in the library.
          SliverToBoxAdapter(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  sizeFactor: animation,
                  axis: Axis.horizontal,
                  alignment: Alignment.centerLeft,
                  child: child,
                ),
              ),
              child: _searching
                  ? _buildSearchBar(key: const ValueKey('marketplace-search'))
                  : _buildHeader(key: const ValueKey('marketplace-header')),
            ),
          ),
          if (!_searching) _buildTabs(),
          if (!_searching && _tab == _kTabPlugins) ...[
            ..._buildPluginsSlivers(),
          ] else if (widget.error != null && widget.entries.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: _buildError())
          else if (widget.loading && widget.entries.isEmpty)
            SliverToBoxAdapter(
              child: CatalogShelvesSkeleton(specs: _skeletonSpecs()),
            )
          else if (!_searching && _needsNsfwGate) ...[
            SliverToBoxAdapter(child: _buildHero()),
            SliverToBoxAdapter(child: _buildNsfwGate()),
          ] else if (!_searching && _visible.isEmpty)
            // The Music tab can be empty of JavaScript extensions while still
            // having .smplug plugins to install, so keep its section visible.
            if (_tab == 3)
              const SliverToBoxAdapter(child: _MusicPluginsSection())
            else
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyCatalog(),
              )
          else if (!_searching && _tab == 0)
            ..._buildForYou()
          else if (!_searching) ...[
            ..._buildBannerCarousel(),
            ..._buildShelfSlivers(_shelvesFor(_specsForTab(_tab))),
            SliverToBoxAdapter(child: _buildCategoryChips()),
            SliverToBoxAdapter(
              child: _buildSectionTitle(
                l10n.marketplace_all_extensions(
                  _tabLabelsFor(context.l10n)[
                    _tab < MarketplaceTab.values.length
                        ? _tab
                        : MarketplaceTab.values.length - 1
                  ],
                ),
              ),
            ),
            _buildRows(_visible),
            // Music plugins (.smplug metadata/audio providers) live in the
            // music module; surface them here so the Music tab shows every
            // music extension in one place, install included.
            if (_tab == 3)
              const SliverToBoxAdapter(child: _MusicPluginsSection()),
          ] else ...[
            if (_searchController.text.isEmpty &&
                !_installedOnly &&
                !_withUpdatesOnly)
              SliverToBoxAdapter(child: _buildSearchDiscovery())
            else if (_searchResults.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyCatalog(),
              )
            else ...[
              // Suggestions are a typing aid: once the query is submitted they
              // would only repeat the first results, so they step aside.
              if (!_searchSubmitted) ..._buildSearchSuggestions(),
              SliverToBoxAdapter(
                child: _buildSectionTitle(
                  l10n.marketplace_search_results,
                  trailing: l10n.marketplace_search_results_count(
                    _searchResults.length,
                  ),
                ),
              ),
              _buildRows(_searchResults),
            ],
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }

  Widget _buildEmptyCatalog() {
    final searchHasQuery =
        _searching && _searchController.text.trim().isNotEmpty;
    final l10n = context.l10n;
    final title = searchHasQuery
        ? l10n.marketplace_empty_search_title
        : l10n.marketplace_empty_catalog_title;
    final subtitle = searchHasQuery
        ? l10n.marketplace_empty_search_hint
        : l10n.marketplace_empty_catalog_hint;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: l10n.marketplace_empty_semantics,
              child: Lottie.asset(
                'assets/animations/empty_box_partho.json',
                width: 190,
                height: 190,
                fit: BoxFit.contain,
                // A looping Lottie redraws forever, which a cheap TV box turns
                // into dropped frames while the user reads "no result".
                repeat: !isTvUi(context),
              ),
            ),
            SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: MarketplacePalette.of(context).text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: widget.onRefresh,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l10n.refresh),
            ),
          ],
        ),
      ),
    );
  }

  /// The Marketplace wears the Library's header, unchanged: same brand mark,
  /// same bell, same account button. The one difference is the icon in the
  /// search slot — the Library leaves it empty because its field sits under the
  /// tabs, while here it opens the search page.
  Widget _buildHeader({Key? key}) {
    return WatchtowerHeader(
      key: key,
      onSearch: _openSearch,
      accountOptions: Builder(builder: _buildAccountOptions),
    );
  }

  /// Rows appended to the shared account box: what the Marketplace adds to the
  /// account without owning a second account screen.
  Widget _buildAccountOptions(BuildContext sheetContext) {
    final l10n = context.l10n;
    void close() => Navigator.of(sheetContext).maybePop();
    return Column(
      children: [
        _AccountOption(
          icon: Icons.download_done_rounded,
          label: l10n.marketplace_manage_installed,
          onTap: () {
            close();
            _openInstalledExtensions();
          },
        ),
        const _NtfyToggleTile(),
        _AccountOption(
          icon: Broken.setting_2,
          label: l10n.marketplace_preferences,
          onTap: () {
            close();
            widget.onOpenSettings();
          },
        ),
        _AccountOption(
          icon: Icons.help_outline_rounded,
          label: l10n.marketplace_help_feedback,
          onTap: () {
            close();
            _showComingSoon(l10n.help);
          },
        ),
      ],
    );
  }

  /// Shows the installed set on its own: the search page with the "installed
  /// only" filter on and no query.
  void _openInstalledExtensions() {
    setState(() {
      _searching = true;
      _searchSubmitted = true;
      _installedOnly = true;
      _withUpdatesOnly = false;
      _tab = 0;
      _searchController.clear();
    });
  }

  /// Opens the full-page search.
  void _openSearch() {
    setState(() {
      _searching = true;
      _searchSubmitted = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  /// Full-page search chrome.
  ///
  /// Reuses the Library's animated field — focus glow, back chevron, clear
  /// button — so searching an extension feels like searching the library. The
  /// filter menu stays outside the field, as it is in the Library.
  Widget _buildSearchBar({Key? key}) {
    return Padding(
      key: key,
      padding: const EdgeInsets.fromLTRB(8, 10, 6, 4),
      child: Row(
        children: [
          Expanded(
            child: SeachFormTextField(
              controller: _searchController,
              focusNode: _searchFocus,
              hint: context.l10n.marketplace_search_hint,
              onChanged: _setSearch,
              onPressed: _closeSearch,
              onSuffixPressed: () {
                _searchController.clear();
                setState(() => _searchSubmitted = false);
              },
              onFieldSubmitted: (value) {
                _recordSearch(value);
                setState(() => _searchSubmitted = true);
                _searchFocus.unfocus();
              },
            ),
          ),
          _HeaderIcon(
            icon: Broken.microphone_2,
            size: 20,
            compact: true,
            onTap: _startSearchDictation,
            tooltip: context.l10n.marketplace_search_hint,
          ),
          _MarketplaceFilterButton(
            active:
                _sort != MarketplaceSearchSort.relevance ||
                _installedOnly ||
                _withUpdatesOnly,
            onTap: _showSearchFilterMenu,
          ),
        ],
      ),
    );
  }

  Future<void> _startSearchDictation() async {
    await startVoiceSearch(
      onResult: (words) {
        if (!mounted) return;
        _searchController
          ..text = words
          ..selection = TextSelection.collapsed(offset: words.length);
        _recordSearch(words);
        setState(() {});
      },
    );
  }

  // ── Television search ─────────────────────────────────────────────────────

  /// Search page of the television build, in YouTube's shape.
  ///
  /// While the query is being composed the completion column takes the left
  /// and the 10-foot keypad the right; the catalogue results are not shown
  /// yet, because a half-typed query ranks worse than the completions it is
  /// about to produce. Submitting (Enter, SEARCH, or a completion) drops both
  /// the keypad and the completions so the results can scroll across the whole
  /// width. On a 720p set one pane is on screen at a time and the header
  /// button switches between the keypad and the completions.
  Widget _buildTvSearchPage(BuildContext context) {
    // One measure for the whole page: the header's keypad button and the pane
    // split have to agree, or a set whose page is narrower than 900 dp would
    // split into a keypad with no way back to the completions.
    return LayoutBuilder(
      builder: (context, constraints) {
        final sidePanel = constraints.maxWidth >= 900;
        return Column(
          children: [
            _buildTvSearchHeader(context, sidePanel: sidePanel),
            Expanded(
              child: !_tvComposing
                  ? _buildTvSearchResults()
                  : sidePanel
                  ? _buildTvSearchPanes(constraints.maxWidth)
                  : _buildTvSearchSinglePane(),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTvSearchHeader(
    BuildContext context, {
    required bool sidePanel,
  }) {
    final l10n = context.l10n;
    final palette = MarketplacePalette.of(context);
    final filtersActive =
        _sort != MarketplaceSearchSort.relevance ||
        _installedOnly ||
        _withUpdatesOnly;
    // The keypad and the completions share one pane on a 720p set, so the
    // header owns the switch between them; while the results are up the same
    // button brings the composer back instead of doing nothing.
    final showSwitch = !sidePanel || !_tvComposing;
    final switchShowsResults = _tvComposing && _tvKeyboardOpen;
    return Row(
      children: [
        Expanded(
          child: SharedSearchHeader(
            controller: _searchController,
            readOnly: true,
            autofocus: false,
            hint: l10n.marketplace_search_hint,
            foregroundColor: palette.text,
            outlineColor: palette.border,
            onBack: _closeSearch,
            onChanged: _setSearch,
            onSubmit: _tvSubmit,
            onTvActivate: _tvComposing ? null : _openTvComposer,
          ),
        ),
        if (showSwitch)
          IconButton(
            tooltip: switchShowsResults ? 'Résultats' : 'Clavier',
            onPressed: _tvComposing
                ? () => setState(() => _tvKeyboardOpen = !_tvKeyboardOpen)
                : _openTvComposer,
            icon: Icon(
              !_tvComposing
                  ? Broken.keyboard
                  : _tvKeyboardOpen
                  ? Broken.search_normal_1
                  : Broken.keyboard,
              size: 22,
              color: palette.muted,
            ),
          ),
        TvAutocorrectPill(
          active: _tvAutocorrect,
          onChanged: _setTvAutocorrect,
        ),
        if (_tvQuery.isNotEmpty)
          IconButton(
            tooltip: l10n.marketplace_search_clear,
            onPressed: () => setState(() {
              _searchController.clear();
              _searchSubmitted = false;
            }),
            icon: Icon(Broken.edit_2, size: 22, color: palette.muted),
          ),
        if (isTvUi(context))
          _tvFilterMenu(context, filtersActive)
        else
          _MarketplaceFilterButton(
            active: filtersActive,
            onTap: _showSearchFilterMenu,
          ),
        const SizedBox(width: 10),
      ],
    );
  }

  /// Sort and visibility, as the floating overlay every other ten-foot screen
  /// uses. A modal bottom sheet is a phone component: from the sofa it covers
  /// the catalogue and its rows are awkward to reach with a D-pad.
  Widget _tvFilterMenu(BuildContext context, bool active) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return AdaptiveOverlayMenuButton(
      menuWidth: 300,
      trigger: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Icon(
          Broken.filter,
          size: 19,
          color: active ? cs.primary : cs.onSurface.withValues(alpha: 0.45),
        ),
      ),
      contentBuilder: (close) {
        void apply(VoidCallback change) {
          setState(change);
          close();
          // A filter narrows the results, so asking for one means asking to
          // see them: the composer steps aside instead of hiding the outcome.
          // With nothing typed there is no list to narrow yet, and the filter
          // is simply waiting for the next search.
          if (_searchController.text.trim().isNotEmpty) {
            _tvSubmit(_searchController.text);
          }
        }

        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdaptiveOverlaySection(title: l10n.marketplace_search_sort),
                for (final option in <(MarketplaceSearchSort, String, IconData)>[
                  (
                    MarketplaceSearchSort.relevance,
                    l10n.marketplace_search_recommended,
                    Icons.recommend_rounded,
                  ),
                  (
                    MarketplaceSearchSort.recent,
                    l10n.marketplace_sort_recent,
                    Icons.new_releases_rounded,
                  ),
                  (
                    MarketplaceSearchSort.installed,
                    l10n.marketplace_sort_installed,
                    Icons.download_done_rounded,
                  ),
                ])
                  AdaptiveOverlayItem(
                    icon: option.$3,
                    label: option.$2,
                    selected: _sort == option.$1,
                    onTap: () => apply(() => _sort = option.$1),
                  ),
                const AdaptiveOverlayDivider(),
                AdaptiveOverlayItem(
                  icon: Broken.bookmark,
                  label: l10n.marketplace_installed_only,
                  selected: _installedOnly,
                  onTap: () => apply(() {
                    _installedOnly = !_installedOnly;
                    if (_installedOnly) _withUpdatesOnly = false;
                  }),
                ),
                AdaptiveOverlayItem(
                  icon: Broken.refresh_2,
                  label: l10n.marketplace_updates_available,
                  selected: _withUpdatesOnly,
                  onTap: () => apply(() {
                    _withUpdatesOnly = !_withUpdatesOnly;
                    if (_withUpdatesOnly) _installedOnly = false;
                  }),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Completions on the left, 10-foot keypad on the right.
  Widget _buildTvSearchPanes(double maxWidth) {
    final keyboardWidth = (maxWidth * 0.5).clamp(480.0, 620.0).toDouble();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _buildTvSearchSuggestions()),
        SizedBox(
          width: keyboardWidth,
          child: TvFocusTextEntry(child: _buildTvKeyboard(sidePanel: true)),
        ),
      ],
    );
  }

  /// Composing on a 720p set: the keypad and the completions swap places.
  Widget _buildTvSearchSinglePane() {
    if (_tvKeyboardOpen) {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: TvFocusTextEntry(child: _buildTvKeyboard()),
        ),
      );
    }
    return Center(
      child: TvFocusTextEntry(child: _buildTvSearchSuggestions()),
    );
  }

  String get _tvQuery => _searchController.text.trim();

  /// True while the query is being composed: completions and keypad are on
  /// screen and the results wait. Submitting flips it, and so does clearing the
  /// field from the header.
  bool get _tvComposing => !_searchSubmitted;

  Widget _buildTvKeyboard({bool sidePanel = false}) {
    return TvSearchKeyboard(
      controller: _searchController,
      sidePanel: sidePanel,
      autocorrect: _tvAutocorrect,
      completion: _tvCompletion,
      onSubmit: () => _tvSubmit(_searchController.text),
    );
  }

  void _tvSubmit(String value) {
    final query = value.trim();
    if (query.isNotEmpty) _recordSearch(query);
    setState(() {
      _searchSubmitted = true;
      _tvKeyboardOpen = false;
    });
    _focusTvResults();
  }

  /// Back to the completions and the keypad, with the query kept: the header's
  /// button and tapping the field both land here once results are up.
  void _openTvComposer() {
    if (!mounted || _tvComposing) return;
    setState(() {
      _searchSubmitted = false;
      _tvKeyboardOpen = true;
    });
    // The keypad autofocuses its first key when it comes back.
  }

  /// Puts the remote's cursor on the first result, so OK opens it without the
  /// user hunting for the grid with the D-pad.
  void _focusTvResults() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scope = _tvResultsFocus;
      if (scope.hasFocus || scope.nearestScope?.hasFocus == true) return;
      TvFocusMover.focusFirstWithin(scope);
    });
  }

  /// Best name completion for what the keypad has typed. Space applies it.
  String? _tvCompletion(String text) {
    final typed = text.trim().toLowerCase();
    if (typed.isEmpty) return null;
    for (final entry in _tvRankedEntries(typed)) {
      final name = entry.name.toLowerCase();
      if (name != typed && name.startsWith(typed)) return entry.name;
    }
    return null;
  }

  Widget _buildTvSearchSuggestions() {
    return TitleSuggestionList(
      suggestions: _tvSuggestions(),
      typed: _searchController.text,
      onPick: _applySearch,
      trailingOf: (suggestion) {
        final entry = _tvEntryNamed(suggestion.title);
        if (entry == null) return null;
        return '${_playTypeLabel(context.l10n, entry)} · '
            '${entry.lang.toUpperCase()}';
      },
    );
  }

  Widget _buildTvSearchResults() {
    final l10n = context.l10n;
    final results = _searchResults;
    return Focus(
      key: const ValueKey('tv-search-results'),
      focusNode: _tvResultsFocus,
      canRequestFocus: false,
      skipTraversal: true,
      child: results.isEmpty
          ? _buildEmptyCatalog()
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildSectionTitle(
                    l10n.marketplace_search_results,
                    trailing: l10n.marketplace_search_results_count(
                      results.length,
                    ),
                  ),
                ),
                _buildRows(results),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
    );
  }

  /// Completion column: recent searches while nothing is typed, then the
  /// catalogue names that match, ranked by the same score the results use.
  List<TitleSuggestion> _tvSuggestions() {
    final out = <TitleSuggestion>[];
    final seen = <String>{};
    void add(String title, {bool history = false}) {
      final value = title.trim();
      final key = value.toLowerCase();
      if (key.isEmpty || !seen.add(key)) return;
      out.add(TitleSuggestion(value, fromHistory: history));
    }

    final typed = _tvQuery;
    if (typed.isEmpty) {
      for (final term in _recentSearches.take(5)) {
        add(term, history: true);
      }
      for (final entry in _tvRankedEntries('')) {
        add(entry.name);
      }
      return out;
    }
    final lower = typed.toLowerCase();
    for (final term in _recentSearches) {
      if (term.toLowerCase().contains(lower)) add(term, history: true);
    }
    for (final entry in _tvRankedEntries(typed)) {
      add(entry.name);
    }
    return out.take(8).toList(growable: false);
  }

  /// Catalogue names matching [typed], best first. An empty query lists the
  /// current tab alphabetically.
  List<_ExtEntry> _tvRankedEntries(String typed) {
    final pool = <_ExtEntry>[
      for (final entry in widget.entries)
        if (widget.showNsfw || !entry.isNsfw) entry,
    ];
    if (typed.isEmpty) {
      final sorted = pool..sort((a, b) => a.sortName.compareTo(b.sortName));
      return sorted.take(6).toList(growable: false);
    }
    final scored = <(int, String, _ExtEntry)>[];
    for (final entry in pool) {
      final score = titleMatchScore(typed, entry.name);
      if (score < 520) continue;
      scored.add((score, entry.name.toLowerCase(), entry));
    }
    scored.sort((a, b) {
      if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
      return a.$2.compareTo(b.$2);
    });
    return [
      for (final item in scored.take(8)) item.$3,
    ];
  }

  _ExtEntry? _tvEntryNamed(String title) {
    final key = title.trim().toLowerCase();
    for (final entry in widget.entries) {
      if (entry.name.trim().toLowerCase() == key) return entry;
    }
    return null;
  }

  /// Sort and visibility menu for the search results, matching the sort chips
  /// the catalogue tabs already offer.
  void _showSearchFilterMenu() {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cs.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Icon(Broken.filter, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Text(
                    context.l10n.marketplace_search_sort,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            RadioGroup<MarketplaceSearchSort>(
              groupValue: _sort,
              onChanged: (value) {
                Navigator.pop(ctx);
                if (value != null) setState(() => _sort = value);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option
                      in <(MarketplaceSearchSort, String, IconData)>[
                        (
                          MarketplaceSearchSort.relevance,
                          context.l10n.marketplace_search_recommended,
                          Icons.recommend_rounded,
                        ),
                        (
                          MarketplaceSearchSort.recent,
                          context.l10n.marketplace_sort_recent,
                          Icons.new_releases_rounded,
                        ),
                        (
                          MarketplaceSearchSort.installed,
                          context.l10n.marketplace_sort_installed,
                          Icons.download_done_rounded,
                        ),
                      ])
                    RadioListTile<MarketplaceSearchSort>(
                      value: option.$1,
                      title: Text(option.$2),
                      secondary: Icon(option.$3, color: cs.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            SwitchListTile(
              value: _installedOnly,
              onChanged: (value) {
                Navigator.pop(ctx);
                setState(() {
                  _installedOnly = value;
                  if (value) _withUpdatesOnly = false;
                });
              },
              title: Text(context.l10n.marketplace_installed_only),
              secondary: Icon(Broken.bookmark, color: cs.onSurfaceVariant),
            ),
            SwitchListTile(
              value: _withUpdatesOnly,
              onChanged: (value) {
                Navigator.pop(ctx);
                setState(() {
                  _withUpdatesOnly = value;
                  if (value) _installedOnly = false;
                });
              },
              title: Text(context.l10n.marketplace_updates_available),
              secondary: Icon(Broken.refresh_2, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildTabs() {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _MarketplaceTabHeaderDelegate(
        labels: _tabLabelsFor(context.l10n),
        icons: _tabIcons,
        selected: _tab,
        onSelected: _selectTab,
        extent: 48 * CatalogCardMetrics.scaleOf(context),
      ),
    );
  }

  Widget _buildHero() {
    return _buildHeroFor(_featuredForTab(_tab), _heroLabel(_tab));
  }

  /// Caption of the hero banner, so a tab-specific selection is not labelled as
  /// a catalogue-wide recommendation.
  String _heroLabel(int tab) {
    final l10n = context.l10n;
    return switch (tab) {
      1 => l10n.catalog_shelf_for_you_watch,
      2 || 5 => l10n.catalog_shelf_for_you_read,
      3 => l10n.catalog_shelf_music,
      4 => l10n.catalog_shelf_games,
      6 => 'Short dramas',
      _ => l10n.catalog_shelf_recommended,
    };
  }

  /// Hero entries for the active tab.
  ///
  /// The banner used to ignore the selected tab and always show the same
  /// catalogue-wide featured sources, so switching to Manga still advertised
  /// watch extensions. Each tab now leads with its own selection: the featured
  /// entries of that tab when the index declares any, otherwise the tab's
  /// entries in the same deterministic order as its shelves.
  List<_ExtEntry> _featuredForTab(int tab) {
    final visible = tab == 0 ? _featured : _visible;
    if (identical(_featuredTabSource, visible) && _featuredTabIndex == tab) {
      return _featuredTabCache;
    }
    List<_ExtEntry> result;
    if (tab == 0) {
      result = visible;
    } else {
      final builder = _shelfBuilder;
      final scoped = visible.where(_tabMatches).toList();
      final featured = scoped
          .where((entry) => builder.tagsOf(entry).contains('featured'))
          .toList();
      final source = featured.isNotEmpty ? featured : scoped;
      source.sort(
        (a, b) => CatalogShelves.featured.compare(
          a,
          b,
          builder.tagsOf(a),
          builder.tagsOf(b),
        ),
      );
      result = source;
    }
    _featuredTabSource = visible;
    _featuredTabIndex = tab;
    _featuredTabCache = result;
    return result;
  }

  Widget _buildHeroFor(List<_ExtEntry> sourceEntries, String label) {
    final l10n = context.l10n;
    final entries = sourceEntries.take(6).toList();
    if (entries.isEmpty) return const SizedBox(height: 8);
    final scale = CatalogCardMetrics.scaleOf(context);
    return SizedBox(
      height: 176 * scale,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        scrollDirection: Axis.horizontal,
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, index) {
          final entry = entries[index];
          final hero = MarketplacePalette.of(context);
          final colors = index.isEven
              ? [hero.heroStart, hero.heroEnd]
              : [hero.heroAlt.$1, hero.heroAlt.$2];
          // A phone shows one hero at a time; a wide screen shows two, so the
          // row reads as a selection instead of a lonely card pinned to the
          // left with half the width empty.
          final screen = MediaQuery.sizeOf(context).width;
          final heroWidth = screen >= 720
              ? (screen - 32 - 10) / 2
              : (screen - 32).clamp(280.0, 540.0).toDouble();
          return SizedBox(
            width: heroWidth,
            child: TvTapRow(
              onTap: () => _showDetails(entry),
              borderRadius: 18,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: colors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: 18,
                      top: 18,
                      child: _PlayStoreIcon(entry: entry, size: 82),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 116, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: hero.heroLabel,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            entry.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: hero.heroTitle,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _playDescription(l10n, entry),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: hero.heroSubtitle,
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The "Pour vous" discovery page.
  ///
  /// Ordered the way a store front reads: what is new, what fits this user, then
  /// one block per medium. The page used to open on a single banner and a wall
  /// of manga shelves, so a user who only watches films had to hunt for the
  /// Watch catalogue; now every medium owns a block, and the banner is a
  /// carousel instead of one static card.
  ///
  /// Every block is introduced by its own header: a title, a sentence saying
  /// what the block holds, the number of sources in it and a menu with the bulk
  /// actions (refresh the catalogue, install the whole block, open the list).
  List<Widget> _buildForYou() {
    final l10n = context.l10n;
    final updates = _availableUpdates;
    return <Widget>[
      if (updates.isNotEmpty) ...[
        SliverToBoxAdapter(child: _buildSectionTitle(l10n.updates)),
        _buildRows(updates),
      ],
      ..._buildBannerCarousel(),
      ..._buildNewExtensionsSection(),
      ..._buildRecommendedSection(),
      ..._buildMediumSections(),
      SliverToBoxAdapter(
        child: _buildSectionTitle(l10n.marketplace_explore_by_language),
      ),
      SliverToBoxAdapter(child: _buildLanguageExplorer()),
      SliverToBoxAdapter(
        child: _buildSectionTitle(l10n.marketplace_whole_catalogue),
      ),
      _buildRows(_visible),
    ];
  }

  /// The featured sources of the active tab, as a swiping banner.
  List<Widget> _buildBannerCarousel() {
    // Artwork first: a banner with a picture is what the carousel is for, and
    // the featured order is preserved among the two groups.
    final featured = _featuredForTab(_tab);
    final withArt = <_ExtEntry>[];
    final withoutArt = <_ExtEntry>[];
    for (final entry in featured) {
      (_bannerUrlFor(entry) == null ? withoutArt : withArt).add(entry);
    }
    final entries = [...withArt, ...withoutArt].take(6).toList();
    if (entries.isEmpty) return const [];
    final l10n = context.l10n;
    return [
      SliverToBoxAdapter(
        child: MarketplaceBannerCarousel(
          slides: [
            for (final entry in entries)
              MarketplaceBannerSlide(
                label: _heroLabel(_tab),
                name: entry.name,
                description: _playDescription(l10n, entry),
                bannerUrl: _bannerUrlFor(entry),
                icon: _PlayStoreIcon(entry: entry, size: 74),
                actionLabel: widget.installed.contains(entry.id)
                    ? l10n.home_open
                    : l10n.install,
              ),
          ],
          onTap: (index) => _showDetails(entries[index]),
        ),
      ),
    ];
  }

  /// Landscape artwork published beside a source icon, when the index has one.
  ///
  /// The extensions repository keeps banners at `assets/banners/<id>.png`, next
  /// to `assets/icons/<id>.png`, so the URL is derived from the icon URL
  /// instead of costing a second manifest fetch on every launch. A source
  /// without artwork keeps the gradient.
  String? _bannerUrlFor(_ExtEntry entry) {
    final icon = entry.iconUrl;
    if (icon == null || icon.isEmpty) return null;
    if (!icon.contains('/assets/icons/')) return null;
    return icon.replaceFirst('/assets/icons/', '/assets/banners/');
  }

  /// Every source inside the "new" window, newest first.
  List<_ExtEntry> _newestEntries() {
    final visible = _visible;
    if (identical(_newestSource, visible)) return _newestCache;
    final builder = _shelfBuilder;
    _newestCache = visible.where(builder.isNew).toList()
      ..sort((a, b) {
        final byDate = (b.addedAt ?? DateTime(0)).compareTo(
          a.addedAt ?? DateTime(0),
        );
        if (byDate != 0) return byDate;
        return a.sortName.compareTo(b.sortName);
      });
    _newestSource = visible;
    return _newestCache;
  }

  /// Label of the install action for [entry], as the lead tile shows it.
  String _actionLabelFor(_ExtEntry entry) {
    final l10n = context.l10n;
    if (!widget.installed.contains(entry.id)) return l10n.install;
    return _hasUpdate(entry) ? l10n.update : l10n.home_open;
  }

  /// What the lead tile's button does: install, update, open the settings of an
  /// installed source, or fall back to the details sheet.
  VoidCallback? _actionFor(_ExtEntry entry) {
    if (!widget.installed.contains(entry.id) || _hasUpdate(entry)) {
      return () => widget.onInstall(entry);
    }
    return () => widget.onSettings(entry.id);
  }

  /// The lead block of a section: a wide spotlight beside the grid, or the
  /// plain rail on a narrow screen. This is the pattern breaker: the page used
  /// to stack identical two-row grids and read as one long wall on a TV.
  Widget _buildLeadBlock(List<_ExtEntry> entries) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final leader = entries.first;
    return CatalogSpotlightBlock(
      leader: leader,
      rest: entries.skip(1).toList(growable: false),
      cardBuilder: (context, entry) => _buildCatalogCard(entry as _ExtEntry),
      iconUrl: _mktIconUrl(leader.iconUrl),
      description: _playDescription(context.l10n, leader),
      status: !widget.installed.contains(leader.id)
          ? CatalogCardStatus.available
          : _hasUpdate(leader)
          ? CatalogCardStatus.update
          : CatalogCardStatus.installed,
      busy: widget.busy[leader.id] == true,
      actionLabel: _actionLabelFor(leader),
      onTap: () => _showDetails(leader),
      onAction: _actionFor(leader),
    );
  }

  /// "New extensions": the block that leads the page.
  List<Widget> _buildNewExtensionsSection() {
    final fresh = _newestEntries();
    if (fresh.isEmpty) return const [];
    final shown = fresh.take(12).toList();
    final l10n = context.l10n;
    return [
      SliverToBoxAdapter(
        child: MarketplaceSectionHeader(
          title: l10n.marketplace_for_you_new,
          description: l10n.marketplace_for_you_new_desc,
          count: fresh.length,
          refreshLabel: l10n.marketplace_reload_catalogue,
          installAllLabel: l10n.marketplace_section_install_all,
          seeAllLabel: l10n.catalog_see_all,
          onRefresh: widget.onRefresh,
          onInstallAll: () => _installSection(shown),
          onSeeAll: () => _openShelfPage(
            CatalogShelfSpec(
              id: 'foryou_new_page',
              title: (l) => l.marketplace_for_you_new,
              sort: CatalogSort.newest,
              minEntries: 0,
            ),
            fresh,
          ),
        ),
      ),
      SliverToBoxAdapter(child: _buildLeadBlock(shown)),
    ];
  }

  /// "Recommended for you": what the taste profile ranks highest.
  ///
  /// Hidden until the profile has seen enough (three seeds): a recommendation
  /// built from a single library row would be noise dressed as advice.
  List<Widget> _buildRecommendedSection() {
    final taste = _taste;
    if (!taste.isUsable) return const [];
    final matches = _recommendedMatches(taste);
    if (matches.length < 3) return const [];
    final l10n = context.l10n;
    final entries = [for (final match in matches) match.entry];
    return [
      SliverToBoxAdapter(
        child: MarketplaceSectionHeader(
          title: l10n.marketplace_for_you_recommended,
          description: l10n.marketplace_for_you_recommended_desc,
          count: matches.length,
          refreshLabel: l10n.marketplace_reload_catalogue,
          seeAllLabel: l10n.catalog_see_all,
          onRefresh: widget.onRefresh,
          onSeeAll: () => _openShelfPage(
            CatalogShelfSpec(
              id: 'foryou_recommended_page',
              title: (l) => l.marketplace_for_you_recommended,
              minEntries: 0,
            ),
            entries,
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: MarketplaceTasteRail(
          cards: [
            for (final match in matches)
              MarketplaceTasteCard(
                name: match.entry.name,
                iconUrl: _mktIconUrl(match.entry.iconUrl),
                reason: _tasteReason(match),
                installed: widget.installed.contains(match.entry.id),
                hasUpdate: _hasUpdate(match.entry),
                busy: widget.busy[match.entry.id] == true,
                installLabel: l10n.install,
                updateLabel: l10n.update,
                installedLabel: l10n.home_open,
                onTap: () => _showDetails(match.entry),
                onInstall: () => widget.onInstall(match.entry),
              ),
          ],
        ),
      ),
    ];
  }

  /// Ranks the catalogue against the taste profile, skipping what is installed.
  ///
  /// The ranking is memoised on the catalogue list, the profile and the
  /// installed set: the page rebuilds on every scroll-driven state change, and
  /// re-ranking a few thousand sources each time is exactly the kind of work
  /// that made the Marketplace drop frames.
  List<TasteMatch<_ExtEntry>> _recommendedMatches(
    MarketplaceTasteProfile taste,
  ) {
    final visible = _visible;
    if (identical(_rankCacheSource, visible) &&
        identical(_rankCacheTaste, taste) &&
        _rankCacheInstalled == widget.installed.length) {
      return _rankCache;
    }
    final ranked = taste.rank<_ExtEntry>(
      visible,
      tagsOf: _shelfBuilder.tagsOf,
      itemTypeOf: (entry) => entry.itemType,
      nameOf: (entry) => entry.name,
      languagesOf: (entry) => [entry.lang, ...entry.languages],
      exclude: (entry) => widget.installed.contains(entry.id),
      limit: 10,
    );
    _rankCacheSource = visible;
    _rankCacheTaste = taste;
    _rankCacheInstalled = widget.installed.length;
    _rankCache = ranked;
    return ranked;
  }

  /// One line saying why a source was picked, or an empty string.
  String _tasteReason(TasteMatch<_ExtEntry> match) {
    final l10n = context.l10n;
    final source = match.becauseOf;
    if (source != null && source.isNotEmpty) {
      return l10n.marketplace_reason_source(source);
    }
    final tag = match.tag;
    if (tag != null) {
      return l10n.marketplace_reason_tag(CatalogTaxonomy.label(l10n, tag));
    }
    return '';
  }

  /// The visible catalogue grouped by medium, each block ordered like the
  /// tab's own shelves: curation first, then the most recent addition, so no
  /// block contradicts the tab behind it.
  ///
  /// Grouping, tagging and sorting the whole catalogue cost several full passes
  /// on every rebuild; they now happen once per catalogue load.
  Map<CatalogMedium, List<_ExtEntry>> get _entriesByMedium {
    final visible = _visible;
    if (identical(_mediumSource, visible)) return _mediumCache;
    final builder = _shelfBuilder;
    final byMedium = <CatalogMedium, List<_ExtEntry>>{};
    final tagsById = <int, List<String>>{};
    for (final entry in visible) {
      final medium = _mediumOf(entry);
      if (medium == null) continue;
      (byMedium[medium] ??= <_ExtEntry>[]).add(entry);
      tagsById[entry.id] = builder.tagsOf(entry);
    }
    for (final entries in byMedium.values) {
      entries.sort(
        (a, b) => CatalogShelves.featured.compare(
          a,
          b,
          tagsById[a.id] ?? const [],
          tagsById[b.id] ?? const [],
        ),
      );
    }
    _mediumSource = visible;
    _mediumCache = byMedium;
    return _mediumCache;
  }

  /// One block per medium, so the page covers watch, read, short, music and
  /// games instead of leading with manga.
  List<Widget> _buildMediumSections() {
    final l10n = context.l10n;
    final sections = <(String, String, CatalogMedium)>[
      (
        l10n.catalog_shelf_for_you_watch,
        l10n.marketplace_for_you_watch_desc,
        CatalogMedium.watch,
      ),
      (
        l10n.catalog_shelf_for_you_read,
        l10n.marketplace_for_you_read_desc,
        CatalogMedium.read,
      ),
      (
        l10n.home_mini_dramas,
        l10n.marketplace_for_you_short_desc,
        CatalogMedium.short,
      ),
      (
        l10n.catalog_shelf_music,
        l10n.marketplace_for_you_music_desc,
        CatalogMedium.music,
      ),
      (
        l10n.catalog_shelf_games,
        l10n.marketplace_for_you_games_desc,
        CatalogMedium.game,
      ),
    ];

    final widgets = <Widget>[];
    final byMedium = _entriesByMedium;
    for (final (title, description, medium) in sections) {
      final entries = byMedium[medium] ?? const <_ExtEntry>[];
      if (entries.length < kShelfMinEntries) continue;
      final shown = entries.take(12).toList();
      widgets.add(
        SliverToBoxAdapter(
          child: MarketplaceSectionHeader(
            title: title,
            description: description,
            count: entries.length,
            refreshLabel: l10n.marketplace_reload_catalogue,
            installAllLabel: l10n.marketplace_section_install_all,
            seeAllLabel: l10n.catalog_see_all,
            onRefresh: widget.onRefresh,
            onInstallAll: () => _installSection(shown),
            onSeeAll: () => _openShelfPage(
              CatalogShelfSpec(
                id: 'foryou_${medium.name}_page',
                title: (_) => title,
                medium: medium,
                minEntries: 0,
              ),
              entries,
            ),
          ),
        ),
      );
      widgets.add(SliverToBoxAdapter(child: _buildLeadBlock(shown)));
    }
    return widgets;
  }

  /// Medium a catalogue entry belongs to, mirroring the shelf rules.
  CatalogMedium? _mediumOf(_ExtEntry entry) => switch (entry.itemType) {
    1 || 7 => CatalogMedium.watch,
    0 || 2 || 5 => CatalogMedium.read,
    3 => CatalogMedium.music,
    4 => CatalogMedium.game,
    6 => CatalogMedium.short,
    _ => null,
  };

  /// Installs every source of a block that is not installed yet, behind a
  /// progress dialog so a bulk action cannot look like a frozen button.
  Future<void> _installSection(List<_ExtEntry> entries) async {
    final todo = entries
        .where((entry) => !widget.installed.contains(entry.id))
        .toList();
    if (todo.isEmpty) return;
    final l10n = context.l10n;
    final progress = ValueNotifier<(int, int)>((0, todo.length));
    final navigator = Navigator.of(context);
    final dialog = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(l10n.marketplace_bulk_install),
        content: ValueListenableBuilder<(int, int)>(
          valueListenable: progress,
          builder: (_, value, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: value.$2 == 0 ? null : value.$1 / value.$2,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.marketplace_installing_progress(value.$1, value.$2),
                style: const TextStyle(fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
    unawaited(navigator.push(dialog));
    try {
      // The parent owns installation (source row, notifications, busy state),
      // so a bulk action is its single-install path in small batches.
      var done = 0;
      for (var index = 0; index < todo.length; index += 3) {
        if (!mounted) break;
        await Future.wait([
          for (final entry in todo.skip(index).take(3))
            widget.onInstall(entry).catchError((_) {}).whenComplete(() {
              done++;
              progress.value = (done, todo.length);
            }),
        ]);
      }
    } finally {
      // Remove that exact route: a plain pop() could close whatever the user
      // navigated to while the installs were running. The notifier is left to
      // the collector instead of being disposed under the dialog's listener.
      if (dialog.isActive) navigator.removeRoute(dialog);
    }
  }

  Widget _buildLanguageExplorer() {
    final languages = _catalogueLanguages;
    if (languages.isEmpty) return const SizedBox.shrink();
    final scale = CatalogCardMetrics.scaleOf(context);
    return SizedBox(
      height: 124 * scale,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        scrollDirection: Axis.horizontal,
        itemCount: languages.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, index) {
          final language = languages[index];
          final count = _languageCountsCache?[language] ?? 0;
          return TvTapRow(
            onTap: () {
              _searchController.text = language;
              setState(() {
                _searching = true;
              });
              _searchFocus.requestFocus();
            },
            borderRadius: 16,
            semanticLabel: _MarketplaceScreenState._langDisplayName(language),
            child: Container(
              width: 132 * scale,
              padding: EdgeInsets.all(13 * scale),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _palette.border),
              ),
              child: withCatalogTextScale(
                context,
                Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _MarketplaceScreenState._langFlag(language),
                    style: const TextStyle(fontSize: 25),
                  ),
                  SizedBox(height: 5),
                  Text(
                    _MarketplaceScreenState._langDisplayName(language),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: MarketplacePalette.of(context).text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    context.l10n.marketplace_source_count(count),
                    style: TextStyle(color: _muted, fontSize: 10),
                  ),
                ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _applySearch(String value) {
    _searchController.text = value;
    _searchController.selection = TextSelection.collapsed(offset: value.length);
    _recordSearch(value);
    setState(() {
      _searching = true;
      _searchSubmitted = true;
      _tvKeyboardOpen = false;
    });
    // The keypad and the completions step aside; the cursor goes to the grid.
    _focusTvResults();
  }

  List<Widget> _buildPluginsSlivers() => const [
    SliverToBoxAdapter(child: SizedBox(height: 4)),
    SliverToBoxAdapter(child: PluginsSection()),
    SliverToBoxAdapter(child: _MusicPluginsSection()),
    SliverToBoxAdapter(child: SizedBox(height: 120)),
  ];

  Widget _buildSearchDiscovery() {
    final popular = _popularSearches;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_recentSearches.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: _searchDiscoveryTitle(
                    context.l10n.marketplace_recent_searches,
                  ),
                ),
                TextButton(
                  onPressed: _clearRecentSearches,
                  style: TextButton.styleFrom(
                    foregroundColor: _muted,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                  ),
                  child: Text(
                    context.l10n.marketplace_search_clear,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            ..._recentSearches.map(
              (term) => _SearchDiscoveryRow(
                icon: Icons.history_rounded,
                label: term,
                onTap: () => _applySearch(term),
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (popular.isNotEmpty) ...[
            _searchDiscoveryTitle(context.l10n.marketplace_popular_searches),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: popular
                  .map(
                    (term) => _SearchChip(
                      label: term,
                      onTap: () => _applySearch(term),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 18),
          ],
          _searchDiscoveryTitle(context.l10n.marketplace_browse_by_category),
          _buildCategories(compact: true),
        ],
      ),
    );
  }

  /// Inline name suggestions shown above the results while typing.
  List<Widget> _buildSearchSuggestions() {
    final l10n = context.l10n;
    final suggestions = _suggestionEntries;
    if (suggestions.isEmpty) return const [];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _searchDiscoveryTitle(
                context.l10n.marketplace_search_suggestions,
              ),
              const SizedBox(height: 2),
              ...suggestions.map(
                (entry) => _SearchDiscoveryRow(
                  icon: Icons.north_west_rounded,
                  label: entry.name,
                  trailing:
                      '${_playTypeLabel(l10n, entry)} · ${entry.lang.toUpperCase()}',
                  onTap: () => _applySearch(entry.name),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _searchDiscoveryTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        title,
        style: TextStyle(
          color: MarketplacePalette.of(context).text,
          fontSize: 15,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildSectionTitle(
    String title, {
    bool showArrow = false,
    String? trailing,
  }) {
    final scale = CatalogCardMetrics.scaleOf(context);
    return withCatalogTextScale(
      context,
      Padding(
      padding: EdgeInsets.fromLTRB(18, 16 * scale, 14, 10 * scale),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: MarketplacePalette.of(context).text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailing != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                trailing,
                style: TextStyle(color: _muted, fontSize: 12.5),
              ),
            ),
          if (showArrow)
            IconButton(
              onPressed: () => setState(() => _tab = 1),
              icon: Icon(Icons.arrow_forward_rounded, color: _muted),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
      ),
    );
  }

  /// The full catalogue of a tab, as the same 2-column grid the shelves use.
  Widget _buildRows(List<_ExtEntry> entries) {
    if (entries.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
          child: Text(
            context.l10n.catalog_shelf_empty,
            style: TextStyle(color: _muted, fontSize: 13, height: 1.35),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = CatalogCardMetrics.columnsFor(
            context,
            constraints.crossAxisExtent,
          );
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: CatalogCardMetrics.gapOf(context),
              crossAxisSpacing: CatalogCardMetrics.gapOf(context),
              mainAxisExtent: CatalogCardMetrics.cardHeightOf(context),
            ),
            itemCount: entries.length,
            itemBuilder: (context, index) => _buildCatalogCard(entries[index]),
          );
        },
      ),
    );
  }

  Widget _buildNsfwGate() {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 34),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _palette.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _palette.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                Icons.visibility_off_rounded,
                color: _palette.accentCyan,
                size: 32,
              ),
              const SizedBox(height: 10),
              Text(
                l10n.marketplace_nsfw_gate_title,
                style: TextStyle(
                  color: MarketplacePalette.of(context).text,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.marketplace_nsfw_gate_body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _palette.muted,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 15),
              FilledButton.tonal(
                onPressed: widget.onEnableNsfw,
                style: FilledButton.styleFrom(
                  foregroundColor: _palette.onAccent,
                  backgroundColor: _palette.accentCyan,
                ),
                child: Text(l10n.marketplace_nsfw_gate_show),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategories({bool compact = false}) {
    final l10n = context.l10n;
    final accents = _palette.typeAccents;
    final categories = [
      (Icons.live_tv_rounded, l10n.catalog_tab_watch, accents[0], 1),
      (Icons.auto_stories_rounded, l10n.catalog_tab_manga, accents[1], 2),
      (Icons.music_note_rounded, l10n.catalog_tab_music, accents[2], 3),
      (Icons.sports_esports_rounded, l10n.catalog_tab_games, accents[3], 4),
      (Icons.menu_book_rounded, l10n.catalog_tab_novels, accents[4], 5),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, compact ? 4 : 14, 16, 8),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: categories.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 2.35,
        ),
        itemBuilder: (_, index) {
          final category = categories[index];
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _selectTab(category.$4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  SizedBox(width: 12),
                  Icon(category.$1, color: category.$3, size: 27),
                  SizedBox(width: 9),
                  Text(
                    category.$2,
                    style: TextStyle(
                      color: MarketplacePalette.of(context).text,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildError() {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, color: _muted, size: 48),
            const SizedBox(height: 14),
            Text(
              l10n.marketplace_catalog_unavailable,
              style: TextStyle(
                color: MarketplacePalette.of(context).text,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.marketplace_check_connection,
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 13),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: widget.onRefresh,
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: _palette.onAccent,
              ),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }

  void _showDetails(_ExtEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (pageContext) => Scaffold(
          backgroundColor: _surface,
          appBar: AppBar(
            backgroundColor: _surface,
            foregroundColor: MarketplacePalette.of(context).text,
            title: Text(context.l10n.marketplace_details_title),
          ),
          body: _PlayStoreDetails(
            entry: entry,
            installed: widget.installed.contains(entry.id),
            installedVersion: widget.installedVersions[entry.id],
            hasUpdate: _hasUpdate(entry),
            busy: widget.busy[entry.id] == true,
            onSettings: widget.installed.contains(entry.id)
                ? () {
                    Navigator.pop(pageContext);
                    widget.onSettings(entry.id);
                  }
                : null,
            onInstall: () {
              Navigator.pop(pageContext);
              widget.onInstall(entry);
            },
            onUninstall: widget.installed.contains(entry.id)
                ? () {
                    Navigator.pop(pageContext);
                    widget.onUninstall(entry);
                  }
                : null,
          ),
        ),
      ),
    );
  }

  void _showComingSoon(String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.marketplace_coming_soon(label)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

String _playDescription(AppLocalizations l10n, _ExtEntry entry) {
  final localized = entry.localizedDescription(l10n.localeName);
  if (localized.isNotEmpty) return localized;
  if (entry.description.trim().isNotEmpty) return entry.description.trim();
  final language = entry.lang == 'fr'
      ? l10n.marketplace_lang_french
      : entry.lang == 'en'
      ? l10n.marketplace_lang_english
      : entry.lang == 'multi' || entry.lang == 'all'
      ? l10n.marketplace_lang_multilingual
      : entry.lang.toUpperCase();
  final kind = switch (entry.itemType) {
    1 => l10n.marketplace_kind_anime,
    0 => l10n.marketplace_kind_manga,
    2 => l10n.marketplace_kind_novel,
    3 => l10n.marketplace_kind_music,
    7 => l10n.marketplace_kind_subtitles,
    _ => l10n.marketplace_kind_default,
  };
  return l10n.marketplace_source_blurb(language, kind);
}

/// Content-type caption. Reuses the tab captions so a card, its detail page and
/// the tab it came from cannot disagree.
String _playTypeLabel(AppLocalizations l10n, _ExtEntry entry) =>
    switch (entry.itemType) {
      1 => l10n.catalog_tab_watch,
      0 => l10n.catalog_tab_manga,
      2 => l10n.catalog_tab_novels,
      3 => l10n.catalog_tab_music,
      6 => 'Short',
      7 => l10n.marketplace_type_subtitles,
      _ => l10n.catalog_tab_games,
    };

double _playRating(_ExtEntry entry) => entry.rating.clamp(0.0, 5.0);

int _playReviewCount(_ExtEntry entry) => entry.reviewCount;

String _playSize(AppLocalizations l10n, _ExtEntry entry) {
  if (entry.sizeBytes != null && entry.sizeBytes! > 0) {
    return _formatMktSize(l10n, entry.sizeBytes);
  }
  return l10n.marketplace_unknown_size;
}

String _playRatingLabel(_ExtEntry entry) =>
    _playRating(entry) > 0 ? _playRating(entry).toStringAsFixed(1) : '—';

String _playReviewLabel(AppLocalizations l10n, _ExtEntry entry) =>
    _playReviewCount(entry) > 0
    ? l10n.marketplace_reviews_count(_playReviewCount(entry))
    : l10n.marketplace_reviews_unavailable;

class _SearchDiscoveryRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? trailing;
  final VoidCallback onTap;

  const _SearchDiscoveryRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(icon, color: MarketplacePalette.of(context).muted, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: MarketplacePalette.of(context).text,
                  fontSize: 13,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              Text(
                trailing!,
                style: TextStyle(
                  color: MarketplacePalette.of(context).muted,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(width: 8),
            Icon(
              Icons.arrow_outward_rounded,
              color: MarketplacePalette.of(context).muted,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SearchChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: MarketplacePalette.of(context).surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: MarketplacePalette.of(context).border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: MarketplacePalette.of(context).text,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }
}

class _MarketplaceTabHeaderDelegate extends SliverPersistentHeaderDelegate {
  final List<String> labels;
  final List<IconData> icons;
  final int selected;
  final ValueChanged<int> onSelected;

  /// Strip height, grown by the ten-foot scale so a remote target stays usable.
  final double extent;

  _MarketplaceTabHeaderDelegate({
    required this.labels,
    required this.icons,
    required this.selected,
    required this.onSelected,
    this.extent = 48,
  });

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final palette = MarketplacePalette.of(context);
    final selectedColor = palette.accentCyan;
    final scale = CatalogCardMetrics.scaleOf(context);
    return withCatalogTextScale(
      context,
      DecoratedBox(
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(
          bottom: BorderSide(
            color: overlapsContent ? palette.border : Colors.transparent,
          ),
        ),
      ),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        scrollDirection: Axis.horizontal,
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 26),
        itemBuilder: (_, index) {
          final isSelected = index == selected;
          // TvTapRow is an InkWell with a gold ring on TV, a GestureDetector
          // everywhere else: a remote has to be able to reach the tab strip.
          return TvTapRow(
            onTap: () => onSelected(index),
            borderRadius: 10,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icons[index],
                      size: 15 * scale,
                      color: isSelected ? selectedColor : palette.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      labels[index],
                      style: TextStyle(
                        color: isSelected ? palette.text : palette.muted,
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: isSelected ? 34 : 0,
                  height: 3,
                  decoration: BoxDecoration(color: selectedColor),
                ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _MarketplaceTabHeaderDelegate oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.labels != labels ||
      oldDelegate.icons != icons ||
      oldDelegate.extent != extent ||
      oldDelegate.onSelected != onSelected;
}

class _PlayStoreDetails extends StatelessWidget {
  final _ExtEntry entry;
  final bool installed;
  final String? installedVersion;
  final bool hasUpdate;
  final bool busy;
  final VoidCallback onInstall;
  final VoidCallback? onSettings;
  final VoidCallback? onUninstall;

  const _PlayStoreDetails({
    required this.entry,
    required this.installed,
    this.installedVersion,
    this.hasUpdate = false,
    required this.busy,
    required this.onInstall,
    this.onSettings,
    this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PlayStoreIcon(entry: entry, size: 82),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.name,
                        style: TextStyle(
                          color: MarketplacePalette.of(context).text,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${_playTypeLabel(l10n, entry)} · ${entry.lang.toUpperCase()}',
                        style: TextStyle(
                          color: MarketplacePalette.of(context).muted,
                          fontSize: 12,
                        ),
                      ),
                      if (installed && installedVersion != null) ...[
                        const SizedBox(height: 5),
                        Text(
                          hasUpdate
                              ? l10n.marketplace_update_available(entry.version)
                              : l10n.marketplace_installed_version_label(
                                  installedVersion!,
                                ),
                          style: TextStyle(
                            color: hasUpdate
                                ? MarketplacePalette.of(context).accent
                                : MarketplacePalette.of(context).muted,
                            fontSize: 11,
                            fontWeight: hasUpdate
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                      SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            _playRatingLabel(entry),
                            style: TextStyle(
                              color: MarketplacePalette.of(context).text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.star_rounded,
                            color: MarketplacePalette.of(context).star,
                            size: 17,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _playReviewLabel(l10n, entry),
                            style: TextStyle(
                              color: MarketplacePalette.of(context).muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: busy || (!hasUpdate && installed)
                          ? null
                          : onInstall,
                      style: FilledButton.styleFrom(
                        backgroundColor: MarketplacePalette.of(context).accent,
                        foregroundColor: MarketplacePalette.of(
                          context,
                        ).onAccent,
                        disabledBackgroundColor: MarketplacePalette.of(
                          context,
                        ).disabledSurface,
                        disabledForegroundColor: MarketplacePalette.of(
                          context,
                        ).disabledText,
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              hasUpdate
                                  ? l10n.marketplace_update
                                  : installed
                                  ? l10n.marketplace_extension_installed
                                  : l10n.install,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ),
                if (installed && onSettings != null) ...[
                  const SizedBox(width: 10),
                  IconButton(
                    onPressed: onSettings,
                    tooltip: context.l10n.settings,
                    style: IconButton.styleFrom(
                      backgroundColor: MarketplacePalette.of(
                        context,
                      ).surfaceHighest,
                    ),
                    icon: Icon(
                      Broken.setting_2,
                      color: MarketplacePalette.of(context).muted,
                    ),
                  ),
                ],
              ],
            ),
            if (installed && onUninstall != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 44,
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onUninstall,
                  icon: const Icon(Broken.trash, size: 18),
                  label: Text(l10n.uninstall),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 25),
            Text(
              l10n.marketplace_about_extension,
              style: TextStyle(
                color: MarketplacePalette.of(context).text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            _ExpandableDescription(text: _playDescription(l10n, entry)),
            const SizedBox(height: 20),
            Text(
              l10n.marketplace_info_information,
              style: TextStyle(
                color: MarketplacePalette.of(context).text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Column(
              children: [
                _DetailInfoRow(
                  label: l10n.version,
                  value: installed && installedVersion != null
                      ? 'v$installedVersion · '
                            '${l10n.marketplace_available_version(entry.version)}'
                      : 'v${entry.version}',
                ),
                _DetailInfoRow(
                  label: l10n.marketplace_info_size,
                  value: _playSize(l10n, entry),
                ),
                _DetailInfoRow(
                  label: l10n.language,
                  value: entry.lang.toUpperCase(),
                ),
                _DetailInfoRow(
                  label: l10n.marketplace_info_technology,
                  value: entry.compat == SourceCodeLanguage.javascript
                      ? 'JavaScript'
                      : 'Watchtower',
                ),
                if (entry.requiresAccount)
                  _DetailInfoRow(
                    label: l10n.marketplace_info_access,
                    value: l10n.marketplace_access_required,
                  ),
                if (entry.hasDRM)
                  _DetailInfoRow(
                    label: l10n.marketplace_info_reading,
                    value: 'DRM',
                  ),
                if (entry.isAggregator)
                  _DetailInfoRow(
                    label: l10n.marketplace_info_catalog,
                    value: l10n.marketplace_aggregator,
                  ),
                if (entry.supportsComments)
                  _DetailInfoRow(
                    label: l10n.marketplace_info_community,
                    value: l10n.marketplace_comments,
                  ),
                if (entry.subCategories.isNotEmpty)
                  _DetailInfoRow(
                    label: l10n.marketplace_info_content,
                    value: entry.subCategories.join(' · '),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            if (entry.upstream.isNotEmpty) ...[
              Text(
                l10n.marketplace_info_repo,
                style: TextStyle(
                  color: MarketplacePalette.of(context).text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                entry.upstream,
                style: TextStyle(
                  color: MarketplacePalette.of(context).muted,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),
            ],
            Text(
              l10n.marketplace_official_repo_note,
              style: TextStyle(
                color: MarketplacePalette.of(
                  context,
                ).muted.withValues(alpha: 0.8),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailInfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: TextStyle(
                color: MarketplacePalette.of(context).muted,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: MarketplacePalette.of(context).text,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _AccountOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Icon(icon, color: MarketplacePalette.of(context).muted),
      title: Text(
        label,
        style: TextStyle(
          color: MarketplacePalette.of(context).text,
          fontSize: 14,
        ),
      ),
      trailing: Icon(
        Broken.arrow_right,
        color: MarketplacePalette.of(context).muted,
      ),
    );
  }
}

/// Account-screen switch for the ntfy crash signal. Kept next to the account
/// options so the toggle lives with the other settings entry points.
class _NtfyToggleTile extends StatefulWidget {
  const _NtfyToggleTile();

  @override
  State<_NtfyToggleTile> createState() => _NtfyToggleTileState();
}

class _NtfyToggleTileState extends State<_NtfyToggleTile> {
  bool _enabled = AppLogger.ntfyEnabled;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      secondary: Icon(
        Icons.notifications_active_rounded,
        color: MarketplacePalette.of(context).muted,
      ),
      title: Text(
        context.l10n.marketplace_ntfy_signals,
        style: TextStyle(
          color: MarketplacePalette.of(context).text,
          fontSize: 14,
        ),
      ),
      subtitle: Text(
        context.l10n.marketplace_ntfy_error_subtitle,
        style: TextStyle(
          color: MarketplacePalette.of(context).muted,
          fontSize: 12,
        ),
      ),
      value: _enabled,
      onChanged: (value) {
        setState(() => _enabled = value);
        AppLogger.setNtfyEnabled(value);
      },
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      dense: true,
    );
  }
}

/// A category pill: small, tappable, and deliberately lighter than a card.
class _CategoryChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  /// Filled with the accent colour: used for the active filter, which is a
  /// state rather than one more category.
  final bool highlighted;

  const _CategoryChip({
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = MarketplacePalette.of(context);
    return Material(
      color: highlighted
          ? palette.accent.withValues(alpha: 0.14)
          : palette.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: highlighted ? palette.accent : palette.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: highlighted ? palette.accent : palette.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;

  /// Tighter hit box for secondary actions, so the row fits a small phone.
  final bool compact;
  final String? tooltip;

  const _HeaderIcon({
    required this.icon,
    required this.onTap,
    this.size = 23,
    this.compact = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final button = IconButton(
      onPressed: onTap,
      icon: Icon(icon, color: MarketplacePalette.of(context).text, size: size),
      visualDensity: compact
          ? const VisualDensity(horizontal: -4, vertical: -4)
          : VisualDensity.compact,
      padding: compact ? const EdgeInsets.all(4) : null,
      constraints: compact
          ? const BoxConstraints.tightFor(width: 34, height: 34)
          : null,
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

class _PlayStoreIcon extends StatelessWidget {
  final _ExtEntry entry;
  final double size;
  const _PlayStoreIcon({required this.entry, required this.size});

  @override
  Widget build(BuildContext context) {
    final url = _mktIconUrl(entry.iconUrl);
    final isSvg =
        url != null &&
        (url.toLowerCase().contains('.svg') ||
            url.toLowerCase().contains('simpleicons.org'));
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.2),
      child: SizedBox(
        width: size,
        height: size,
        child: url == null || url.isEmpty
            ? _fallback(context)
            : isSvg
            ? SvgPicture.network(
                url,
                fit: BoxFit.contain,
                placeholderBuilder: (_) => _fallback(context),
                errorBuilder: (_, _, _) => _fallback(context),
              )
            : cachedSizedNetworkImage(
                context: context,
                imageUrl: url,
                width: size,
                height: size,
                fit: BoxFit.contain,
                loadingWidget: _fallback(context),
                errorWidget: _fallback(context),
              ),
      ),
    );
  }

  Widget _fallback(BuildContext context) {
    final words = entry.name.trim().split(RegExp(r'\s+'));
    final initials = words
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.substring(0, 1).toUpperCase())
        .join();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            MarketplacePalette.of(context).typeColor(entry.contentType),
            MarketplacePalette.of(context).surfaceHigh,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          initials.isEmpty ? '?' : initials,
          maxLines: 1,
          style: TextStyle(
            color: MarketplacePalette.of(context).onAccent,
            fontSize: size * 0.25,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
      ),
    );
  }
}

/// The extension's description, collapsed to four lines with a "see more".
///
/// The text is exactly what the index publishes and what the extension's own
/// settings page shows; the card never rewrites it, it only decides how much
/// of it fits before offering to expand.
class _ExpandableDescription extends StatefulWidget {
  final String text;

  const _ExpandableDescription({required this.text});

  @override
  State<_ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<_ExpandableDescription> {
  static const int _collapsedLines = 4;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final style = TextStyle(
      color: MarketplacePalette.of(context).muted,
      fontSize: 13,
      height: 1.45,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _collapsedLines,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _expanded ? null : _collapsedLines,
              overflow: _expanded
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
            ),
            if (overflows)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _expanded
                      ? l10n.catalog_card_see_less
                      : l10n.catalog_card_see_more,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

