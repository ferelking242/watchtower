/// What one extension contributed to a restored library.
///
/// Mihon stores the extension name, so the restore report is grouped by that
/// name even when the extension is not installed: "20 titles from Harimanga"
/// is the line the user needs to decide whether the import is complete.
class RestoreSourceReport {
  const RestoreSourceReport({
    required this.name,
    required this.lang,
    required this.mangaCount,
    required this.chapterCount,
    required this.historyCount,
    required this.readCount,
    required this.withCoverCount,
    this.installed = false,
    this.installedNow = false,
    this.installable = false,
    this.migratedCount = 0,
    this.unresolvedCount = 0,
    this.repairedCoverCount = 0,
  });

  /// Extension name exactly as the backup stored it.
  final String name;

  final String lang;

  /// Library entries that came from this extension.
  final int mangaCount;

  final int chapterCount;

  /// History rows restored for those entries.
  final int historyCount;

  /// Chapters flagged as read.
  final int readCount;

  /// Entries whose backup row carried a cover URL.
  final int withCoverCount;

  /// The extension is installed and can serve requests after the restore.
  final bool installed;

  /// The extension was missing and has been installed during this restore.
  final bool installedNow;

  /// A repository still publishes this extension.
  final bool installable;

  /// Entries moved to another extension because this one is gone.
  final int migratedCount;

  /// Entries with no usable provider and no migration match.
  final int unresolvedCount;

  /// Entries whose cover URL was recovered by calling the extension.
  final int repairedCoverCount;

  RestoreSourceStatus get status {
    if (unresolvedCount > 0) return RestoreSourceStatus.unresolved;
    if (migratedCount >= mangaCount) return RestoreSourceStatus.migrated;
    if (installedNow) return RestoreSourceStatus.installedNow;
    return RestoreSourceStatus.installed;
  }

  String get label => lang.isEmpty ? name : '$name ($lang)';

  RestoreSourceReport copyWith({
    int? mangaCount,
    int? chapterCount,
    int? historyCount,
    int? readCount,
    int? withCoverCount,
    bool? installed,
    bool? installedNow,
    bool? installable,
    int? migratedCount,
    int? unresolvedCount,
    int? repairedCoverCount,
  }) {
    return RestoreSourceReport(
      name: name,
      lang: lang,
      mangaCount: mangaCount ?? this.mangaCount,
      chapterCount: chapterCount ?? this.chapterCount,
      historyCount: historyCount ?? this.historyCount,
      readCount: readCount ?? this.readCount,
      withCoverCount: withCoverCount ?? this.withCoverCount,
      installed: installed ?? this.installed,
      installedNow: installedNow ?? this.installedNow,
      installable: installable ?? this.installable,
      migratedCount: migratedCount ?? this.migratedCount,
      unresolvedCount: unresolvedCount ?? this.unresolvedCount,
      repairedCoverCount: repairedCoverCount ?? this.repairedCoverCount,
    );
  }
}

enum RestoreSourceStatus { installed, installedNow, migrated, unresolved }

/// A restored entry that no extension could serve and no other source matched.
///
/// Mihon shows only the extension id for these rows; the report keeps the
/// title and the stored link so the user can search for the title by hand.
class RestoreUnresolvedEntry {
  const RestoreUnresolvedEntry({
    required this.title,
    required this.sourceName,
    required this.link,
  });

  final String title;
  final String sourceName;
  final String link;
}

/// Final summary of a Mihon/Tachiyomi import.
///
/// Built from the parsed backup (so the counts do not depend on the write
/// transaction) and completed by the repair pass with the extensions installed
/// and the entries migrated away from dead providers.
class RestoreReport {
  const RestoreReport({
    required this.mangaCount,
    required this.chapterCount,
    required this.historyCount,
    required this.readCount,
    required this.bookmarkedCount,
    required this.withCoverCount,
    required this.sources,
    this.installedNowCount = 0,
    this.migratedCount = 0,
    this.repairedCoverCount = 0,
    this.unresolved = const [],
    this.failedInstalls = const [],
    this.elapsed = Duration.zero,
  });

  final int mangaCount;
  final int chapterCount;
  final int historyCount;
  final int readCount;
  final int bookmarkedCount;

  /// Entries that arrived with a cover URL.
  final int withCoverCount;

  final List<RestoreSourceReport> sources;

  /// Extensions installed during this restore.
  final int installedNowCount;

  /// Entries moved to another extension.
  final int migratedCount;

  /// Entries whose cover was recovered from the extension.
  final int repairedCoverCount;

  final List<RestoreUnresolvedEntry> unresolved;

  /// Extensions the restore could not install (not published by any repo).
  final List<String> failedInstalls;

  final Duration elapsed;

  int get providerCount => sources.length;

  int get installedProviderCount =>
      sources.where((source) => source.installed || source.installedNow).length;

  int get unresolvedCount => unresolved.length;

  bool get hasRepairs =>
      installedNowCount > 0 || migratedCount > 0 || repairedCoverCount > 0;
}
