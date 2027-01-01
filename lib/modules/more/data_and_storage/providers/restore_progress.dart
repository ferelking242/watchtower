import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';

/// Steps a restore walks through, in execution order.
enum RestorePhase {
  idle,
  reading,
  parsing,
  applying,
  extensions,
  migrating,
  finished,
  failed,
}

/// Where one extension named by the backup stands right now.
enum RestoreSourceState { pending, installing, installed, failed, unavailable }

/// A cover carried by the backup, shown on the extension card.
class RestoreCoverPreview {
  const RestoreCoverPreview({required this.title, this.url});

  final String title;
  final String? url;
}

/// Live row for the Extensions tab: one per extension the backup names.
///
/// The counts come from the backup, so the list is complete before the write
/// starts and an extension that never gets installed stays visible instead of
/// disappearing with its titles.
class RestoreSourceProgress {
  const RestoreSourceProgress({
    required this.name,
    this.lang = '',
    this.mangaCount = 0,
    this.chapterCount = 0,
    this.historyCount = 0,
    this.readCount = 0,
    this.state = RestoreSourceState.pending,
    this.error,
    this.migratedCount = 0,
    this.repairedCoverCount = 0,
    this.unresolvedCount = 0,
    this.iconUrl,
    this.previews = const [],
    this.previewTotal = 0,
  });

  final String name;
  final String lang;
  final int mangaCount;
  final int chapterCount;
  final int historyCount;
  final int readCount;
  final RestoreSourceState state;

  /// Why the install failed, when it did.
  final String? error;

  final int migratedCount;
  final int repairedCoverCount;
  final int unresolvedCount;

  /// Extension logo, from the installed source or its catalogue entry.
  final String? iconUrl;

  /// First covers of the extension, for the card strip.
  final List<RestoreCoverPreview> previews;

  /// How many titles of this extension actually carry a cover.
  final int previewTotal;

  String get label => lang.isEmpty ? name : '$name ($lang)';

  bool get isInstalled => state == RestoreSourceState.installed;

  RestoreSourceProgress copyWith({
    String? lang,
    int? mangaCount,
    int? chapterCount,
    int? historyCount,
    int? readCount,
    RestoreSourceState? state,
    String? error,
    bool clearError = false,
    int? migratedCount,
    int? repairedCoverCount,
    int? unresolvedCount,
    String? iconUrl,
    List<RestoreCoverPreview>? previews,
    int? previewTotal,
  }) {
    return RestoreSourceProgress(
      name: name,
      lang: lang ?? this.lang,
      mangaCount: mangaCount ?? this.mangaCount,
      chapterCount: chapterCount ?? this.chapterCount,
      historyCount: historyCount ?? this.historyCount,
      readCount: readCount ?? this.readCount,
      state: state ?? this.state,
      error: clearError ? null : (error ?? this.error),
      migratedCount: migratedCount ?? this.migratedCount,
      repairedCoverCount: repairedCoverCount ?? this.repairedCoverCount,
      unresolvedCount: unresolvedCount ?? this.unresolvedCount,
      iconUrl: iconUrl ?? this.iconUrl,
      previews: previews ?? this.previews,
      previewTotal: previewTotal ?? this.previewTotal,
    );
  }
}

/// One line of the restore's live log, shown in the Historique tab.
enum RestoreLogLevel { info, success, warning, error }

class RestoreLogEntry {
  RestoreLogEntry(this.message, {this.level = RestoreLogLevel.info})
    : at = DateTime.now();

  final DateTime at;
  final String message;
  final RestoreLogLevel level;
}

/// An extension the backup references but that is not installed locally.
///
/// [catalogueId] is set when the current repositories still list an extension
/// with the same name, which makes it installable; otherwise the extension is
/// only reported to the user (with a copyable list) because no source can be
/// found for it.
class RestoreMissingExtension {
  const RestoreMissingExtension({
    required this.name,
    required this.lang,
    this.catalogueId,
    this.repoName,
    this.iconUrl,
    this.siteUrl,
  });

  final String name;
  final String lang;
  final int? catalogueId;
  final String? repoName;
  final String? iconUrl;

  /// The extension's main site: the catalogue's `baseUrl` when a repository
  /// still lists it, otherwise a guess built from the name so the card can
  /// still show where it lives.
  final String? siteUrl;

  bool get installable => catalogueId != null;

  String get label => lang.isEmpty ? name : '$name ($lang)';
}

/// Best guess of an extension's main site, for the ones no repository
/// publishes any more.
///
/// Mihon stores whatever the extension declared, and those names usually carry
/// the domain (`Mangas-Origines.fr`, `NHentai.xxx`); a plain name (`Harimanga`)
/// gets the usual `.com`. The guess is only used to show a link the user can
/// check before asking for the extension.
String? guessExtensionSite(String name) {
  final cleaned = name.replaceAll(RegExp(r'\([^)]*\)'), ' ').trim();
  if (cleaned.isEmpty) return null;
  final domain = RegExp(
    r'([a-z0-9][a-z0-9-]{1,62})\.([a-z]{2,6})\b',
    caseSensitive: false,
  ).firstMatch(cleaned);
  if (domain != null) return 'https://${domain.group(0)!.toLowerCase()}';
  final slug = cleaned.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
  if (slug.length < 3) return null;
  return 'https://$slug.com';
}

/// Site icon for an extension no repository ships an icon for.
String? faviconForSite(String? site) {
  if (site == null || site.isEmpty) return null;
  final host = Uri.tryParse(site)?.host;
  if (host == null || host.isEmpty) return null;
  return 'https://icons.duckduckgo.com/ip3/$host.ico';
}

/// Live state of the current restore, shared by the notification and the
/// in-app progress page.
class RestoreProgressState {
  const RestoreProgressState({
    this.phase = RestorePhase.idle,
    this.done = 0,
    this.total = 0,
    this.detail,
    this.missing = const [],
    this.sources = const [],
    this.log = const [],
    this.report,
    this.error,
  });

  final RestorePhase phase;
  final int done;
  final int total;

  /// Free-form label for the current step (already localised).
  final String? detail;

  /// Extensions the backup asked for that are not installed.
  final List<RestoreMissingExtension> missing;

  /// Every extension the backup names, with its live install state.
  final List<RestoreSourceProgress> sources;

  /// Oldest first. Capped by the notifier so a huge library cannot grow it
  /// without bound.
  final List<RestoreLogEntry> log;

  /// Final summary, set once the restore and its repair pass are done.
  final RestoreReport? report;

  final String? error;

  bool get isRunning =>
      phase != RestorePhase.idle &&
      phase != RestorePhase.finished &&
      phase != RestorePhase.failed;

  bool get isFinished => phase == RestorePhase.finished;
  bool get isFailed => phase == RestorePhase.failed;

  /// Share of the *whole* restore, `null` when the job has no measurable step.
  ///
  /// Each phase restarts its own counter (`done`/`total` counts mangas while
  /// importing, then extensions while installing, then repair entries), so the
  /// raw ratio jumped back to 0% at every hand-over and the ring looked jammed.
  /// Every phase therefore owns a slice of the bar and only moves inside it;
  /// the number then only ever goes up, which is what a progress ring means.
  double? get fraction {
    const slices = <RestorePhase, (double, double)>{
      RestorePhase.idle: (0.0, 0.0),
      RestorePhase.reading: (0.02, 0.05),
      RestorePhase.parsing: (0.05, 0.10),
      RestorePhase.applying: (0.10, 0.72),
      RestorePhase.extensions: (0.72, 0.88),
      RestorePhase.migrating: (0.88, 1.0),
    };
    if (phase == RestorePhase.finished) return 1;
    final slice = slices[phase];
    if (slice == null) return null;
    if (total <= 0) return slice.$1;
    final step = (done / total).clamp(0.0, 1.0);
    return (slice.$1 + (slice.$2 - slice.$1) * step).clamp(0.0, 1.0);
  }

  int get installedSourceCount =>
      sources.where((source) => source.isInstalled).length;

  int get failedSourceCount => sources
      .where(
        (source) =>
            source.state == RestoreSourceState.failed ||
            source.state == RestoreSourceState.unavailable,
      )
      .length;

  RestoreProgressState copyWith({
    RestorePhase? phase,
    int? done,
    int? total,
    String? detail,
    List<RestoreMissingExtension>? missing,
    List<RestoreSourceProgress>? sources,
    List<RestoreLogEntry>? log,
    RestoreReport? report,
    String? error,
    bool clearDetail = false,
    bool clearError = false,
  }) {
    return RestoreProgressState(
      phase: phase ?? this.phase,
      done: done ?? this.done,
      total: total ?? this.total,
      detail: clearDetail ? null : (detail ?? this.detail),
      missing: missing ?? this.missing,
      sources: sources ?? this.sources,
      log: log ?? this.log,
      report: report ?? this.report,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class RestoreProgressNotifier extends Notifier<RestoreProgressState> {
  static const _maxLogEntries = 300;

  @override
  RestoreProgressState build() => const RestoreProgressState();

  void start() {
    state = const RestoreProgressState(
      phase: RestorePhase.reading,
      detail: null,
    );
  }

  void phase(RestorePhase phase, {String? detail}) {
    state = state.copyWith(phase: phase, detail: detail);
  }

  void progress({
    RestorePhase? phase,
    required int done,
    required int total,
    String? detail,
  }) {
    state = state.copyWith(
      phase: phase ?? state.phase,
      done: done,
      total: total,
      detail: detail,
    );
  }

  void setMissing(List<RestoreMissingExtension> missing) {
    state = state.copyWith(missing: missing);
  }

  /// Replaces the extension list, usually with the tallies of the backup.
  void setSources(List<RestoreSourceProgress> sources) {
    state = state.copyWith(sources: sources);
  }

  /// Moves one extension to [next]. Unknown names are ignored: an extension
  /// listed by the repositories but absent from the backup has nothing to
  /// restore.
  void sourceState(
    String name,
    RestoreSourceState next, {
    String? error,
    int? migratedCount,
    int? repairedCoverCount,
    int? unresolvedCount,
  }) {
    final key = normalizeSourceName(name);
    if (key.isEmpty) return;
    var found = false;
    final sources = <RestoreSourceProgress>[
      for (final source in state.sources)
        if (normalizeSourceName(source.name) == key)
          () {
            found = true;
            return source.copyWith(
              state: next,
              error: error,
              clearError: error == null,
              migratedCount: migratedCount,
              repairedCoverCount: repairedCoverCount,
              unresolvedCount: unresolvedCount,
            );
          }()
        else
          source,
    ];
    if (!found) return;
    state = state.copyWith(sources: sources);
  }

  /// Attaches the logo of one extension once it is known (installed source or
  /// catalogue entry).
  void sourceIcon(String name, String? iconUrl) {
    final url = (iconUrl ?? '').trim();
    if (url.isEmpty) return;
    final key = normalizeSourceName(name);
    if (key.isEmpty) return;
    var found = false;
    final sources = <RestoreSourceProgress>[
      for (final source in state.sources)
        if (normalizeSourceName(source.name) == key)
          () {
            found = true;
            return source.copyWith(iconUrl: url);
          }()
        else
          source,
    ];
    if (!found) return;
    state = state.copyWith(sources: sources);
  }

  void log(String message, {RestoreLogLevel level = RestoreLogLevel.info}) {
    if (message.trim().isEmpty) return;
    final entries = [...state.log, RestoreLogEntry(message, level: level)];
    state = state.copyWith(
      log: entries.length > _maxLogEntries
          ? entries.sublist(entries.length - _maxLogEntries)
          : entries,
    );
  }

  void finish({RestoreReport? report}) {
    state = state.copyWith(
      phase: RestorePhase.finished,
      done: state.total,
      report: report,
      sources: report == null ? state.sources : _sourcesFromReport(report),
      detail: null,
    );
  }

  void fail(String error) {
    state = state.copyWith(
      phase: RestorePhase.failed,
      error: error,
      detail: null,
    );
  }

  void reset() {
    state = const RestoreProgressState();
  }

  List<RestoreSourceProgress> _sourcesFromReport(RestoreReport report) {
    final live = {
      for (final source in state.sources) normalizeSourceName(source.name): source,
    };
    return [
    for (final source in report.sources)
      RestoreSourceProgress(
        name: source.name,
        lang: source.lang,
        mangaCount: source.mangaCount,
        chapterCount: source.chapterCount,
        historyCount: source.historyCount,
        readCount: source.readCount,
        migratedCount: source.migratedCount,
        repairedCoverCount: source.repairedCoverCount,
        unresolvedCount: source.unresolvedCount,
        state: source.installed || source.installedNow
            ? RestoreSourceState.installed
            : RestoreSourceState.unavailable,
        iconUrl: live[normalizeSourceName(source.name)]?.iconUrl,
        previews: live[normalizeSourceName(source.name)]?.previews ?? const [],
        previewTotal:
            live[normalizeSourceName(source.name)]?.previewTotal ?? 0,
      ),
    ];
  }
}

final restoreProgressProvider =
    NotifierProvider<RestoreProgressNotifier, RestoreProgressState>(
      RestoreProgressNotifier.new,
    );

/// Compares a Mihon/Tachiyomi source name with a catalogue name.
///
/// Mihon stores the extension name verbatim, while Watchtower's catalogue
/// spelling can differ in case, accents, spaces or punctuation ("Hari Manga"
/// vs "Harimanga"). Normalising both sides is what lets a restored entry find
/// its extension instead of falling back to "Unknown".
bool mihonSourceNamesMatch(String a, String b) =>
    normalizeSourceName(a) == normalizeSourceName(b);

/// Source name without the decorations Mihon extensions like to add.
///
/// Mihon stores whatever the extension declared — `nHentai.com (unoriginal)`,
/// `NHentai.xxx`, `Mangas-Origines.fr` — while the catalogue lists `NHentai`
/// or `Mangas Origines`. Stripping the parentheses, the TLD and the
/// "original" markers lets the restore find the extension instead of
/// reporting it as unpublished.
String baseSourceName(String name) {
  var value = name.toLowerCase();
  value = value.replaceAll(RegExp(r'\([^)]*\)'), ' ');
  value = value.replaceAll(
    RegExp(r'\.(com|net|org|xxx|io|co|to|fr|lol|cc|me)\b'),
    ' ',
  );
  value = value.replaceAll(RegExp(r'\b(unoriginal|original)\b'), ' ');
  return normalizeSourceName(value);
}

/// Lowercase, accent-free, alphanumeric-only form of a source name.
String normalizeSourceName(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[àáâãäå]'), 'a')
    .replaceAll(RegExp('[èéêë]'), 'e')
    .replaceAll(RegExp('[ìíîï]'), 'i')
    .replaceAll(RegExp('[òóôõö]'), 'o')
    .replaceAll(RegExp('[ùúûü]'), 'u')
    .replaceAll(RegExp('[ç]'), 'c')
    .replaceAll(RegExp('[^a-z0-9]+'), '');
