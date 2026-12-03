import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:path/path.dart' as p;
import 'package:watchtower/local_indexer/metadata/local_media_metadata.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/models/local_work.dart';
import 'package:watchtower/local_indexer/normalizer/social_source.dart';

/// Serialised formats the Smart Library can write.
enum LocalExportFormat {
  json('json', 'JSON'),
  markdown('md', 'Markdown'),
  csv('csv', 'CSV'),
  text('txt', 'Text');

  const LocalExportFormat(this.extension, this.label);

  final String extension;
  final String label;
}

/// A work flattened with its catalogue match, ready to be rendered.
class _ExportWork {
  final LocalWork work;
  final LocalMediaMetadata? metadata;

  const _ExportWork(this.work, this.metadata);

  String get displayTitle {
    // A music work is an album; its metadata record describes the first
    // track, so the album name is the work title.
    final catalogue = work.isMusic
        ? metadata?.album?.trim()
        : metadata?.title.trim();
    return catalogue != null && catalogue.isNotEmpty ? catalogue : work.title;
  }

  SocialSource? get socialSource {
    if (!work.isSocial) return null;
    return SocialSource.fromKey(work.canonicalKey) ??
        SocialSource.detect(work.files.first.filePath);
  }

  Map<String, dynamic> toJson() => {
    'title': work.title,
    'displayTitle': displayTitle,
    'catalogueTitle': metadata?.title,
    'canonicalKey': work.canonicalKey,
    'kind': work.kind.name,
    'socialSource': socialSource?.label,
    'isSeries': work.isSeries,
    'season': work.season,
    'seasons': work.seasons,
    'fileCount': work.fileCount,
    'totalSize': work.totalSize,
    'episodes': work.episodes,
    'missingEpisodes': work.missingEpisodes,
    'metadata': metadata?.toJson(),
    'files': [for (final file in work.files) _fileJson(file)],
  };

  static Map<String, dynamic> _fileJson(LocalIndexedItem item) => {
    'title': item.title,
    'episodeKey': item.episodeKey,
    'season': item.season,
    'episode': item.episode,
    'chapter': item.chapter,
    'volume': item.volume,
    'quality': item.quality,
    'codec': item.codec,
    'language': item.language,
    'releaseGroup': item.releaseGroup,
    'artist': item.artist,
    'album': item.album,
    'durationSeconds': item.durationSeconds,
    'filePath': item.filePath,
    'fileName': p.basename(item.filePath),
    'fileSize': item.fileSize,
    'modifiedAt': item.modifiedAt,
    'confidence': item.confidence,
  };
}

/// Writes the Smart Library index to portable files.
///
/// The export carries the series grouping itself — canonical key, season,
/// present episodes and the gaps between them — so another tool can rebuild
/// the same works instead of receiving a flat list of paths.
class LocalLibraryExporter {
  LocalLibraryExporter._();

  static const _csvColumns = [
    'workTitle',
    'catalogueTitle',
    'canonicalKey',
    'kind',
    'socialSource',
    'season',
    'isSeries',
    'episodeKey',
    'missingEpisodes',
    'fileTitle',
    'fileName',
    'filePath',
    'fileSize',
    'quality',
    'language',
    'artist',
    'album',
    'metadataProvider',
    'metadataId',
    'metadataYear',
  ];

  /// Exports [works] into [directory], one file per requested format.
  ///
  /// Returns the files written, in the same order as [formats].
  static Future<List<File>> export({
    required Iterable<LocalWork> works,
    required Set<LocalExportFormat> formats,
    required Directory directory,
    required String prefix,
  }) async {
    if (formats.isEmpty) return const [];
    await directory.create(recursive: true);

    final store = LocalMediaMetadataStore.instance;
    Future<_ExportWork> recordFor(LocalWork work) async => _ExportWork(
      work,
      work.files.isEmpty ? null : await store.get(work.files.first),
    );
    final records = await Future.wait([
      for (final work in works) recordFor(work),
    ]);

    final stamp = _timestamp(DateTime.now());
    final written = <File>[];
    for (final format in formats) {
      final file = File(
        p.join(directory.path, '$prefix-$stamp.${format.extension}'),
      );
      await file.writeAsString(_render(format, records), flush: true);
      written.add(file);
    }
    return written;
  }

  static String _render(
    LocalExportFormat format,
    List<_ExportWork> records,
  ) => switch (format) {
    LocalExportFormat.json => _json(records),
    LocalExportFormat.markdown => _markdown(records),
    LocalExportFormat.csv => _csv(records),
    LocalExportFormat.text => _text(records),
  };

  static String _json(List<_ExportWork> records) {
    final files = records.fold<int>(0, (sum, r) => sum + r.work.fileCount);
    final payload = {
      'generator': 'Watchtower Smart Library',
      'exportedAt': DateTime.now().toIso8601String(),
      'summary': {
        'works': records.length,
        'files': files,
        'series': records.where((r) => r.work.isSeries).length,
        'movies': records.where((r) => r.work.kind == LocalMediaKind.movie).length,
        'social': records.where((r) => r.work.isSocial).length,
        'adult': records.where((r) => r.work.isAdult).length,
      },
      'works': [for (final record in records) record.toJson()],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static String _markdown(List<_ExportWork> records) {
    final buffer = StringBuffer()
      ..writeln('# Watchtower Smart Library')
      ..writeln()
      ..writeln('Exported ${DateTime.now().toIso8601String()}')
      ..writeln()
      ..writeln('${records.length} works');
    for (final record in records) {
      final work = record.work;
      buffer
        ..writeln()
        ..writeln('## ${record.displayTitle}');
      final facts = <String>[
        work.kind.name,
        if (record.socialSource != null) record.socialSource!.label,
        if (work.isSeries) work.seasonLabel,
        '${work.fileCount} files',
        if (work.missingEpisodes.isNotEmpty)
          'missing ${_episodeList(work.missingEpisodes)}',
      ];
      buffer.writeln(facts.join(' · '));
      final metadata = record.metadata;
      if (metadata != null) {
        final details = <String>[
          metadata.provider,
          if (metadata.year != null) '${metadata.year}',
          if (metadata.externalUrl != null) metadata.externalUrl!,
        ];
        buffer
          ..writeln()
          ..writeln(details.join(' · '));
        if (metadata.overview != null && metadata.overview!.isNotEmpty) {
          buffer
            ..writeln()
            ..writeln(metadata.overview!);
        }
      }
      buffer
        ..writeln()
        ..writeln('| Episode | File | Quality | Language |')
        ..writeln('| --- | --- | --- | --- |');
      for (final file in work.files) {
        buffer.writeln(
          '| ${_cell(file.episodeKey)} | ${_cell(p.basename(file.filePath))} '
          '| ${_cell(file.quality ?? '')} | ${_cell(file.language ?? '')} |',
        );
      }
    }
    return buffer.toString();
  }

  static String _csv(List<_ExportWork> records) {
    final buffer = StringBuffer()..writeln(_csvColumns.join(','));
    for (final record in records) {
      final work = record.work;
      final metadata = record.metadata;
      final missing = _episodeList(work.missingEpisodes);
      for (final file in work.files) {
        buffer.writeln(
          [
            record.displayTitle,
            metadata?.title ?? '',
            work.canonicalKey,
            work.kind.name,
            record.socialSource?.label ?? '',
            work.season?.toString() ?? '',
            work.isSeries.toString(),
            file.episodeKey,
            missing,
            file.title,
            p.basename(file.filePath),
            file.filePath,
            file.fileSize.toString(),
            file.quality ?? '',
            file.language ?? '',
            file.artist ?? '',
            file.album ?? '',
            metadata?.provider ?? '',
            metadata?.externalId?.toString() ?? '',
            metadata?.year?.toString() ?? '',
          ].map(_csvField).join(','),
        );
      }
    }
    return buffer.toString();
  }

  static String _text(List<_ExportWork> records) {
    final buffer = StringBuffer()
      ..writeln('Watchtower Smart Library')
      ..writeln('Exported ${DateTime.now().toIso8601String()}')
      ..writeln('${records.length} works');
    for (final record in records) {
      final work = record.work;
      buffer
        ..writeln()
        ..writeln(record.displayTitle);
      buffer.writeln(
        '  ${work.kind.name}'
        '${record.socialSource != null ? ' (${record.socialSource!.label})' : ''}'
        '${work.isSeries ? ' · ${work.seasonLabel}' : ''}'
        ' · ${work.fileCount} files'
        '${work.missingEpisodes.isNotEmpty ? ' · missing ${_episodeList(work.missingEpisodes)}' : ''}',
      );
      for (final file in work.files) {
        final episode = file.episodeKey.isEmpty ? '' : '${file.episodeKey} ';
        buffer.writeln('  - $episode${p.basename(file.filePath)}');
      }
    }
    return buffer.toString();
  }

  static String _episodeList(List<int> episodes) =>
      episodes.map((e) => 'E${e.toString().padLeft(2, '0')}').join(', ');

  static String _cell(String value) =>
      value.replaceAll('|', r'\|').replaceAll('\n', ' ');

  static String _csvField(String value) {
    if (!value.contains(RegExp(r'[",\n\r]'))) return value;
    return '"${value.replaceAll('"', '""')}"';
  }

  static String _timestamp(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}${two(value.month)}${two(value.day)}-'
        '${two(value.hour)}${two(value.minute)}${two(value.second)}';
  }
}
