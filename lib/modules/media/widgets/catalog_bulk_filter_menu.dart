import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/models/manga.dart' show ItemType;
import 'package:watchtower/modules/media/widgets/bulk_download_formats.dart'
    show formatVideoBytes;

/// Sorting offered by the bulk-download sheet.
enum BulkSort {
  catalogue('Ordre du catalogue'),
  nameAsc('Nom A → Z'),
  nameDesc('Nom Z → A'),
  durationDesc('Durée ↓'),
  durationAsc('Durée ↑'),
  sizeDesc('Poids ↓'),
  sizeAsc('Poids ↑'),
  episodesDesc('Épisodes ↓'),
  selectedDesc('Sélection ↓');

  const BulkSort(this.label);

  final String label;
}

/// Duration buckets the sheet can filter on.
enum BulkDurationFilter {
  under1('Moins d’1 min'),
  oneTo5('1 à 5 min'),
  fiveTo20('5 à 20 min'),
  over20('Plus de 20 min'),
  unknown('Durée inconnue');

  const BulkDurationFilter(this.label);

  final String label;

  bool matches(Duration? duration) {
    if (this == unknown) return duration == null;
    if (duration == null) return false;
    return switch (this) {
      under1 => duration < const Duration(minutes: 1),
      oneTo5 => duration >= const Duration(minutes: 1) &&
          duration <= const Duration(minutes: 5),
      fiveTo20 => duration > const Duration(minutes: 5) &&
          duration <= const Duration(minutes: 20),
      over20 => duration > const Duration(minutes: 20),
      unknown => false,
    };
  }
}

/// Weight buckets the sheet can filter on (weight of ONE video).
enum BulkSizeFilter {
  under50('Moins de 50 MB'),
  fiftyTo200('50 à 200 MB'),
  twoHundredTo1G('200 MB à 1 GB'),
  over1G('Plus d’1 GB'),
  unknown('Poids inconnu');

  const BulkSizeFilter(this.label);

  final String label;

  bool matches(int? bytes) {
    const mb = 1024 * 1024;
    if (this == unknown) return bytes == null;
    if (bytes == null) return false;
    return switch (this) {
      under50 => bytes < 50 * mb,
      fiftyTo200 => bytes >= 50 * mb && bytes <= 200 * mb,
      twoHundredTo1G => bytes > 200 * mb && bytes <= 1024 * mb,
      over1G => bytes > 1024 * mb,
      unknown => false,
    };
  }
}

/// Everything the user can narrow and order the batch with.
@immutable
class CatalogBulkFilter {
  const CatalogBulkFilter({
    this.query = '',
    this.sort = BulkSort.catalogue,
    this.durations = const {},
    this.sizes = const {},
    this.formats = const {},
    this.onlyFailed = false,
    this.onlyDownloaded = false,
    this.onlyUnselected = false,
  });

  final String query;
  final BulkSort sort;
  final Set<BulkDurationFilter> durations;
  final Set<BulkSizeFilter> sizes;

  /// Resolution labels (`360p`, `MP4 SD`…) the entry must publish.
  final Set<String> formats;

  /// Keep the entries whose format list could not be read.
  final bool onlyFailed;

  /// Keep the entries that already have a resolution in the library.
  final bool onlyDownloaded;

  /// Keep the entries with no episode selected.
  final bool onlyUnselected;

  bool get hasFilters =>
      query.trim().isNotEmpty ||
      durations.isNotEmpty ||
      sizes.isNotEmpty ||
      formats.isNotEmpty ||
      onlyFailed ||
      onlyDownloaded ||
      onlyUnselected;

  /// Number of active narrowing rules, shown next to the filter icon.
  int get activeCount =>
      (query.trim().isEmpty ? 0 : 1) +
      (durations.isEmpty ? 0 : 1) +
      (sizes.isEmpty ? 0 : 1) +
      (formats.isEmpty ? 0 : 1) +
      (onlyFailed ? 1 : 0) +
      (onlyDownloaded ? 1 : 0) +
      (onlyUnselected ? 1 : 0);

  CatalogBulkFilter copyWith({
    String? query,
    BulkSort? sort,
    Set<BulkDurationFilter>? durations,
    Set<BulkSizeFilter>? sizes,
    Set<String>? formats,
    bool? onlyFailed,
    bool? onlyDownloaded,
    bool? onlyUnselected,
  }) {
    return CatalogBulkFilter(
      query: query ?? this.query,
      sort: sort ?? this.sort,
      durations: durations ?? this.durations,
      sizes: sizes ?? this.sizes,
      formats: formats ?? this.formats,
      onlyFailed: onlyFailed ?? this.onlyFailed,
      onlyDownloaded: onlyDownloaded ?? this.onlyDownloaded,
      onlyUnselected: onlyUnselected ?? this.onlyUnselected,
    );
  }

  /// Drops every narrowing rule, keeping the order and the search text.
  CatalogBulkFilter withoutFilters() => CatalogBulkFilter(
    query: query,
    sort: sort,
  );

  CatalogBulkFilter toggleDuration(BulkDurationFilter bucket) => copyWith(
    durations: durations.contains(bucket)
        ? ({...durations}..remove(bucket))
        : {...durations, bucket},
  );

  CatalogBulkFilter toggleSize(BulkSizeFilter bucket) => copyWith(
    sizes: sizes.contains(bucket) ? ({...sizes}..remove(bucket)) : {...sizes, bucket},
  );

  CatalogBulkFilter toggleFormat(String format) => copyWith(
    formats: formats.contains(format)
        ? ({...formats}..remove(format))
        : {...formats, format},
  );
}

/// One entry, reduced to what filtering and sorting need. Keeps
/// [applyCatalogBulkFilter] independent of the sheet's private row type.
@immutable
class BulkFilterFacts {
  const BulkFilterFacts({
    required this.name,
    this.duration,
    this.perVideoBytes,
    this.chapters = 1,
    this.selected = 0,
    this.qualities = const {},
    this.downloaded = false,
    this.failed = false,
  });

  final String name;
  final Duration? duration;
  final int? perVideoBytes;
  final int chapters;
  final int selected;
  final Set<String> qualities;
  final bool downloaded;
  final bool failed;
}

/// Duration published by a catalogue entry.
///
/// Extensions have no dedicated duration field on an entry: the XNXX/XVideos
/// families put it in the description ("Duration: 9:50"), and a listing that
/// ships its episodes outright carries it on the chapter. Parsing the page
/// data is what lets the sheet show and sort on a duration without spending a
/// request per entry.
Duration? bulkDurationOf(Object? source) {
  final String? raw;
  if (source is MManga) {
    final chapters = source.chapters ?? const <MChapter>[];
    raw = chapters.isNotEmpty && chapters.first.duration != null
        ? chapters.first.duration
        : source.description;
  } else if (source is MChapter) {
    raw = source.duration;
  } else {
    raw = source?.toString();
  }
  return parseBulkDuration(raw);
}

/// Parses `9:50`, `1:02:33`, `12 min`, `1 h 5 min` or `45 sec` into a
/// [Duration]. Returns null when no duration can be read.
Duration? parseBulkDuration(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return null;

  final clock = RegExp(
    r'(\d{1,2}):(\d{2})(?::(\d{2}))?(?!\d)',
  ).firstMatch(text);
  if (clock != null) {
    final a = int.parse(clock.group(1)!);
    final b = int.parse(clock.group(2)!);
    final c = clock.group(3);
    return c == null
        ? Duration(minutes: a, seconds: b)
        : Duration(hours: a, minutes: b, seconds: int.parse(c));
  }

  // "1h05": a bare hour marker glued to the minutes.
  final glued = RegExp(r'(\d{1,2})\s*h\s*(\d{2})(?!\d)', caseSensitive: false)
      .firstMatch(text);
  if (glued != null) {
    return Duration(
      hours: int.parse(glued.group(1)!),
      minutes: int.parse(glued.group(2)!),
    );
  }

  final hours = RegExp(r'(\d+)\s*(?:h|hr|heures?)\b', caseSensitive: false)
      .firstMatch(text);
  final minutes = RegExp(r'(\d+)\s*(?:m|min|minutes?)\b', caseSensitive: false)
      .firstMatch(text);
  final seconds = RegExp(r'(\d+)\s*(?:s|sec|secondes?)\b', caseSensitive: false)
      .firstMatch(text);
  if (hours == null && minutes == null && seconds == null) return null;
  return Duration(
    hours: hours == null ? 0 : int.parse(hours.group(1)!),
    minutes: minutes == null ? 0 : int.parse(minutes.group(1)!),
    seconds: seconds == null ? 0 : int.parse(seconds.group(1)!),
  );
}

/// Lower-cases and strips the accents so "Cul" matches "cúl" and "Café"
/// matches "cafe" — catalogue titles are full of both.
String foldForSearch(String value) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    final index = from.indexOf(char);
    buffer.write(index == -1 ? char : to[index]);
  }
  return buffer.toString().trim();
}

/// Applies [filter] to [items] and returns the rows to show, in order.
List<T> applyCatalogBulkFilter<T>(
  List<T> items,
  BulkFilterFacts Function(T) facts,
  CatalogBulkFilter filter,
) {
  final query = foldForSearch(filter.query);
  final kept = <T>[];
  for (final item in items) {
    final entry = facts(item);
    if (query.isNotEmpty && !foldForSearch(entry.name).contains(query)) {
      continue;
    }
    if (filter.durations.isNotEmpty) {
      final matches = filter.durations.any((b) => b.matches(entry.duration));
      if (!matches) continue;
    }
    if (filter.sizes.isNotEmpty) {
      final matches = filter.sizes.any((b) => b.matches(entry.perVideoBytes));
      if (!matches) continue;
    }
    if (filter.formats.isNotEmpty) {
      final matches = entry.qualities.any(filter.formats.contains);
      if (!matches) continue;
    }
    if (filter.onlyFailed && !entry.failed) continue;
    if (filter.onlyDownloaded && !entry.downloaded) continue;
    if (filter.onlyUnselected && entry.selected != 0) continue;
    kept.add(item);
  }

  final sorted = [...kept];
  int compareUnknownLast(int? a, int? b, {required bool ascending}) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return ascending ? a.compareTo(b) : b.compareTo(a);
  }

  switch (filter.sort) {
    case BulkSort.catalogue:
      break;
    case BulkSort.nameAsc:
      sorted.sort(
        (a, b) => foldForSearch(
          facts(a).name,
        ).compareTo(foldForSearch(facts(b).name)),
      );
    case BulkSort.nameDesc:
      sorted.sort(
        (a, b) => foldForSearch(
          facts(b).name,
        ).compareTo(foldForSearch(facts(a).name)),
      );
    case BulkSort.durationDesc:
      sorted.sort(
        (a, b) => compareUnknownLast(
          facts(a).duration?.inSeconds,
          facts(b).duration?.inSeconds,
          ascending: false,
        ),
      );
    case BulkSort.durationAsc:
      sorted.sort(
        (a, b) => compareUnknownLast(
          facts(a).duration?.inSeconds,
          facts(b).duration?.inSeconds,
          ascending: true,
        ),
      );
    case BulkSort.sizeDesc:
      sorted.sort(
        (a, b) => compareUnknownLast(
          facts(a).perVideoBytes,
          facts(b).perVideoBytes,
          ascending: false,
        ),
      );
    case BulkSort.sizeAsc:
      sorted.sort(
        (a, b) => compareUnknownLast(
          facts(a).perVideoBytes,
          facts(b).perVideoBytes,
          ascending: true,
        ),
      );
    case BulkSort.episodesDesc:
      sorted.sort((a, b) => facts(b).chapters.compareTo(facts(a).chapters));
    case BulkSort.selectedDesc:
      sorted.sort((a, b) => facts(b).selected.compareTo(facts(a).selected));
  }
  return sorted;
}

/// Size label of one video, for the filter panel preview.
String bulkSizeLabel(int? bytes) => formatVideoBytes(bytes) ?? '—';

/// Filter + sort panel of the bulk-download sheet.
///
/// Same drill-down as the library's "Filter & Sort": each level swaps the panel
/// content and shows a "‹ Retour" header, inside the glass panel that
/// [AdaptiveOverlayMenuButton] already renders.
class CatalogBulkFilterMenu extends StatefulWidget {
  const CatalogBulkFilterMenu({
    super.key,
    required this.filter,
    required this.formats,
    required this.onChanged,
    required this.onSelectAll,
    required this.onClearSelection,
    this.itemType,
  });

  final CatalogBulkFilter filter;

  /// Type of the source being downloaded. Duration, weight and resolution only
  /// exist for video, so a manga or music batch must not offer them.
  final ItemType? itemType;

  /// Resolutions the batch really publishes (from the extensions).
  final List<String> formats;

  final ValueChanged<CatalogBulkFilter> onChanged;
  final VoidCallback onSelectAll;
  final VoidCallback onClearSelection;

  @override
  State<CatalogBulkFilterMenu> createState() => _CatalogBulkFilterMenuState();
}

enum _Level { root, sort, filter, duration, size, format }

class _CatalogBulkFilterMenuState extends State<CatalogBulkFilterMenu> {
  late CatalogBulkFilter _filter = widget.filter;
  _Level _level = _Level.root;

  bool get _showsVideoFilters => widget.itemType == ItemType.anime;

  static bool _isVideoSort(BulkSort sort) =>
      sort == BulkSort.durationDesc ||
      sort == BulkSort.durationAsc ||
      sort == BulkSort.sizeDesc ||
      sort == BulkSort.sizeAsc;

  void _update(CatalogBulkFilter next) {
    setState(() => _filter = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: switch (_level) {
        _Level.root => _buildRoot(context),
        _Level.sort => _buildSort(context),
        _Level.filter => _buildFilter(context),
        _Level.duration => _buildDuration(context),
        _Level.size => _buildSize(context),
        _Level.format => _buildFormat(context),
      },
    );
  }

  Widget _header(BuildContext context, String title, VoidCallback onBack) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onBack,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(Broken.arrow_left_2, size: 16, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required String label,
    IconData? icon,
    String? value,
    bool selected = false,
    bool chevron = false,
    VoidCallback? onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 16,
                color: selected ? cs.primary : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? cs.primary : cs.onSurface,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (value != null)
              Text(
                value,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11),
              ),
            if (selected)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Broken.tick_circle, size: 15, color: cs.primary),
              ),
            if (chevron)
              Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: cs.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }

  Widget _divider(BuildContext context) => Divider(
    height: 10,
    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
  );

  Widget _buildRoot(BuildContext context) {
    final active = _filter.activeCount;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(
          context,
          label: 'Tout sélectionner',
          icon: Broken.tick_circle,
          onTap: widget.onSelectAll,
        ),
        _row(
          context,
          label: 'Tout désélectionner',
          icon: Broken.close_circle,
          onTap: widget.onClearSelection,
        ),
        _divider(context),
        _row(
          context,
          label: 'Trier',
          icon: Broken.sort,
          value: _filter.sort.label,
          chevron: true,
          onTap: () => setState(() => _level = _Level.sort),
        ),
        _row(
          context,
          label: 'Filtrer',
          icon: Broken.filter,
          value: active == 0 ? null : '$active',
          chevron: true,
          onTap: () => setState(() => _level = _Level.filter),
        ),
        if (_filter.hasFilters)
          _row(
            context,
            label: 'Réinitialiser les filtres',
            icon: Broken.refresh,
            onTap: () => _update(_filter.withoutFilters()),
          ),
      ],
    );
  }

  Widget _buildSort(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, 'Trier', () => setState(() => _level = _Level.root)),
        for (final sort in BulkSort.values)
          if (_showsVideoFilters || !_isVideoSort(sort))
            _row(
            context,
            label: sort.label,
            selected: _filter.sort == sort,
            onTap: () {
              _update(_filter.copyWith(sort: sort));
              setState(() => _level = _Level.root);
            },
          ),
      ],
    );
  }

  Widget _buildFilter(BuildContext context) {
    String? summary(bool any, int count, String single) =>
        count == 0 ? null : (count == 1 ? single : '$count');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, 'Filtrer', () => setState(() => _level = _Level.root)),
        if (_showsVideoFilters)
          _row(
            context,
            label: 'Durée',
          icon: Broken.timer,
          value: summary(
            _filter.durations.isNotEmpty,
            _filter.durations.length,
            _filter.durations.first.label,
          ),
          chevron: true,
          onTap: () => setState(() => _level = _Level.duration),
        ),
        if (_showsVideoFilters)
          _row(
            context,
            label: 'Poids',
          icon: Broken.weight,
          value: summary(
            _filter.sizes.isNotEmpty,
            _filter.sizes.length,
            _filter.sizes.first.label,
          ),
          chevron: true,
          onTap: () => setState(() => _level = _Level.size),
        ),
        if (_showsVideoFilters && widget.formats.isNotEmpty)
          _row(
            context,
            label: 'Format',
            icon: Broken.video,
            value: summary(
              _filter.formats.isNotEmpty,
              _filter.formats.length,
              _filter.formats.first,
            ),
            chevron: true,
            onTap: () => setState(() => _level = _Level.format),
          ),
        _divider(context),
        _row(
          context,
          label: 'Format illisible seulement',
          icon: Broken.warning_2,
          selected: _filter.onlyFailed,
          onTap: () => _update(_filter.copyWith(onlyFailed: !_filter.onlyFailed)),
        ),
        _row(
          context,
          label: 'Déjà téléchargé',
          icon: Broken.tick_square,
          selected: _filter.onlyDownloaded,
          onTap: () =>
              _update(_filter.copyWith(onlyDownloaded: !_filter.onlyDownloaded)),
        ),
        _row(
          context,
          label: 'Sans sélection',
          icon: Broken.close_square,
          selected: _filter.onlyUnselected,
          onTap: () => _update(
            _filter.copyWith(onlyUnselected: !_filter.onlyUnselected),
          ),
        ),
        if (_filter.hasFilters)
          _row(
            context,
            label: 'Réinitialiser les filtres',
            icon: Broken.refresh,
            onTap: () => _update(_filter.withoutFilters()),
          ),
      ],
    );
  }

  Widget _buildDuration(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, 'Durée', () => setState(() => _level = _Level.filter)),
        for (final bucket in BulkDurationFilter.values)
          _row(
            context,
            label: bucket.label,
            selected: _filter.durations.contains(bucket),
            onTap: () => _update(_filter.toggleDuration(bucket)),
          ),
      ],
    );
  }

  Widget _buildSize(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, 'Poids', () => setState(() => _level = _Level.filter)),
        for (final bucket in BulkSizeFilter.values)
          _row(
            context,
            label: bucket.label,
            selected: _filter.sizes.contains(bucket),
            onTap: () => _update(_filter.toggleSize(bucket)),
          ),
      ],
    );
  }

  Widget _buildFormat(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(
          context,
          'Format',
          () => setState(() => _level = _Level.filter),
        ),
        for (final format in widget.formats)
          _row(
            context,
            label: format,
            selected: _filter.formats.contains(format),
            onTap: () => _update(_filter.toggleFormat(format)),
          ),
      ],
    );
  }
}
