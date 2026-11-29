import 'dart:async';
import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/widgets/custom_extended_image_provider.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/utils/headers.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Sidecar kept next to a downloaded series.
///
/// A `Download` row already remembers the poster, but the local import path
/// only sees a folder of files. Without this file a reinstalled app rebuilt the
/// series as `source: local` with an empty cover, which is why the Watch
/// library showed white artwork and "Fourni par local".
///
/// The cover bytes live inside this same JSON file (base64), so a downloaded
/// series keeps its real cover offline without a second image file.
const kSeriesMetadataFile = '.watchtower.json';

const int _maxCoverBytes = 5 * 1024 * 1024;

class SeriesMetadata {
  const SeriesMetadata({
    required this.name,
    required this.source,
    required this.sourceId,
    required this.lang,
    required this.imageUrl,
    required this.link,
    required this.itemType,
    this.coverBytes,
    this.author,
    this.artist,
    this.description,
    this.genre,
    this.status,
    this.dateAdded,
    this.lastUpdate,
  });

  final String? name;
  final String? source;
  final int? sourceId;
  final String? lang;
  final String? imageUrl;
  final String? link;
  final ItemType itemType;
  final Uint8List? coverBytes;
  final String? author;
  final String? artist;
  final String? description;
  final List<String>? genre;
  final Status? status;
  final int? dateAdded;
  final int? lastUpdate;

  bool get hasOrigin =>
      (source ?? '').isNotEmpty &&
      source != 'local' &&
      source != 'archive' &&
      source != 'autre';

  factory SeriesMetadata.fromManga(Manga manga, {Uint8List? coverBytes}) =>
      SeriesMetadata(
        name: manga.name,
        source: manga.source,
        sourceId: manga.sourceId,
        lang: manga.lang,
        imageUrl: manga.imageUrl,
        link: manga.link,
        itemType: manga.itemType,
        coverBytes: coverBytes ?? _bytesFromManga(manga),
        author: manga.author,
        artist: manga.artist,
        description: manga.description,
        genre: manga.genre,
        status: manga.status,
        dateAdded: manga.dateAdded,
        lastUpdate: manga.lastUpdate,
      );

  factory SeriesMetadata.fromJson(Map<String, dynamic> json) => SeriesMetadata(
    name: json['name'] as String?,
    source: json['source'] as String?,
    sourceId: (json['sourceId'] as num?)?.toInt(),
    lang: json['lang'] as String?,
    imageUrl: json['imageUrl'] as String?,
    link: json['link'] as String?,
    itemType: ItemType.values[(json['itemType'] as num?)?.toInt() ?? 0],
    coverBytes: _decodeCover(json['cover']),
    author: json['author'] as String?,
    artist: json['artist'] as String?,
    description: json['description'] as String?,
    genre: (json['genre'] as List?)?.whereType<String>().toList(),
    status: json['status'] is num
        ? Status.values[(json['status'] as num).toInt().clamp(
            0,
            Status.values.length - 1,
          )]
        : null,
    dateAdded: (json['dateAdded'] as num?)?.toInt(),
    lastUpdate: (json['lastUpdate'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'version': 2,
    'name': name,
    'source': source,
    'sourceId': sourceId,
    'lang': lang,
    'imageUrl': imageUrl,
    'link': link,
    'itemType': itemType.index,
    'cover': coverBytes == null ? null : base64Encode(coverBytes!),
    'author': author,
    'artist': artist,
    'description': description,
    'genre': genre,
    'status': status?.index,
    'dateAdded': dateAdded,
    'lastUpdate': lastUpdate,
  };

  /// Applies the remembered origin/cover onto a locally rebuilt series.
  ///
  /// [keepLink] keeps the on-disk folder as `link` for an imported local
  /// series; the original tracker URL would otherwise make the reader look in
  /// the wrong place.
  void applyTo(Manga manga, {bool keepLink = false}) {
    if (coverBytes != null && coverBytes!.isNotEmpty) {
      manga.customCoverImage = coverBytes;
    }
    if ((imageUrl ?? '').isNotEmpty) {
      manga.imageUrl = imageUrl;
      manga.customCoverFromTracker ??= imageUrl;
    }
    if (hasOrigin) {
      manga.source = source;
      manga.sourceId = sourceId;
      manga.lang = lang ?? manga.lang;
    }
    if ((author ?? '').isNotEmpty) manga.author = author;
    if ((artist ?? '').isNotEmpty) manga.artist = artist;
    if ((description ?? '').isNotEmpty) manga.description = description;
    if (genre != null && genre!.isNotEmpty) manga.genre = genre;
    if (status != null) manga.status = status!;
    manga.dateAdded ??= dateAdded;
    manga.lastUpdate ??= lastUpdate;
    if (!keepLink && (link ?? '').isNotEmpty) manga.link = link;
  }
}

Uint8List? _bytesFromManga(Manga manga) {
  final bytes = manga.customCoverImage;
  if (bytes == null || bytes.isEmpty) return null;
  return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
}

Uint8List? _decodeCover(dynamic value) {
  if (value is! String || value.isEmpty) return null;
  try {
    final bytes = base64Decode(value);
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

/// Writes the single sidecar kept inside the series folder.
///
/// The cover is embedded in the JSON as base64. When the manga has no cover
/// bytes yet, the existing image-cache entry is reused first, then the cover
/// URL is fetched with the extension's headers.
Future<void> writeSeriesMetadata(
  Manga manga, {
  String? folderPath,
  Uint8List? coverBytes,
  String? fallbackCoverUrl,
  bool fetchCover = true,
}) async {
  try {
    final dir = folderPath != null
        ? Directory(folderPath)
        : await StorageProvider().getMangaMainDirectoryFor(manga);
    if (dir == null) return;

    final existing = await readSeriesMetadata(dir.path);
    var bytes = coverBytes ?? _bytesFromManga(manga) ?? existing?.coverBytes;
    final coverUrl = (manga.imageUrl ?? '').trim().isNotEmpty
        ? manga.imageUrl!.trim()
        : (existing?.imageUrl ?? '').trim();
    if ((bytes == null || bytes.isEmpty) && fetchCover) {
      final urls = <String>{
        if (coverUrl.isNotEmpty) coverUrl,
        if ((fallbackCoverUrl ?? '').trim().isNotEmpty)
          fallbackCoverUrl!.trim(),
      };
      for (final url in urls) {
        bytes = await loadSeriesCoverBytes(
          url,
          headers: _headersForManga(manga),
          source: manga.source,
          lang: manga.lang,
          sourceId: manga.sourceId,
        );
        if (bytes != null) break;
      }
    }
    if (bytes != null && (bytes.isEmpty || bytes.length > _maxCoverBytes)) {
      bytes = null;
    }

    final json = jsonEncode(
      SeriesMetadata.fromManga(manga, coverBytes: bytes).toJson(),
    );
    await dir.create(recursive: true);
    await File(p.join(dir.path, kSeriesMetadataFile)).writeAsString(json);
  } catch (error) {
    AppLogger.log(
      'series metadata write failed',
      logLevel: LogLevel.debug,
      tag: LogTag.download,
      error: error,
    );
  }
}

/// Reads the sidecar for [folderPath], falling back to the `.backup` copy.
Future<SeriesMetadata?> readSeriesMetadata(String folderPath) async {
  try {
    final local = File(p.join(folderPath, kSeriesMetadataFile));
    if (await local.exists()) {
      return _decode(await local.readAsString());
    }
    final backup = await _backupDirectory();
    if (backup == null) return null;
    final copy = File(
      p.join(backup.path, 'series_${_folderKey(folderPath)}.json'),
    );
    if (await copy.exists()) return _decode(await copy.readAsString());
  } catch (error) {
    AppLogger.log(
      'series metadata read failed',
      logLevel: LogLevel.debug,
      tag: LogTag.download,
      error: error,
    );
  }
  return null;
}

/// Returns cover bytes through the app's image pipeline, which reuses the
/// persistent cover cache and the extension's headers before going to network.
Future<Uint8List?> readCachedCoverBytes(
  String url, {
  Map<String, String>? headers,
  String? source,
  String? lang,
  int? sourceId,
}) async {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;
  try {
    final provider = CustomExtendedNetworkImageProvider(
      trimmed,
      headers:
          headers ??
          _headersForSource(source: source, lang: lang, sourceId: sourceId),
      cache: true,
    );
    final bytes = await provider.getNetworkImageData();
    if (bytes != null &&
        bytes.length >= 32 &&
        bytes.length <= _maxCoverBytes &&
        _looksLikeImage(bytes)) {
      return bytes;
    }
  } catch (error) {
    AppLogger.log(
      'series cover cache read failed',
      logLevel: LogLevel.debug,
      tag: LogTag.download,
      error: error,
    );
  }
  return null;
}

/// Loads a cover through the image cache first, then a direct HTTP fetch.
Future<Uint8List?> loadSeriesCoverBytes(
  String url, {
  Map<String, String>? headers,
  String? source,
  String? lang,
  int? sourceId,
}) async {
  final cached = await readCachedCoverBytes(
    url,
    headers: headers,
    source: source,
    lang: lang,
    sourceId: sourceId,
  );
  if (cached != null) return cached;
  return fetchSeriesCoverBytes(
    url,
    headers: headers,
    source: source,
    lang: lang,
    sourceId: sourceId,
  );
}

/// Loads a cover from the image cache first, then the network.
Future<Uint8List?> fetchSeriesCoverBytes(
  String url, {
  Map<String, String>? headers,
  String? source,
  String? lang,
  int? sourceId,
}) async {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;
  try {
    final requestHeaders =
        headers ??
        ((source ?? '').isEmpty
            ? null
            : headersForSource(
                source: source!,
                lang: lang ?? '',
                sourceId: sourceId,
              ));
    final response = await http
        .get(Uri.parse(trimmed), headers: requestHeaders)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final bytes = response.bodyBytes;
    if (bytes.length < 32 ||
        bytes.length > _maxCoverBytes ||
        !_looksLikeImage(bytes)) {
      return null;
    }
    return bytes;
  } catch (error) {
    AppLogger.log(
      'series cover fetch failed',
      logLevel: LogLevel.debug,
      tag: LogTag.download,
      error: error,
    );
    return null;
  }
}

Map<String, String>? _headersForManga(Manga manga) => _headersForSource(
  source: manga.source,
  lang: manga.lang,
  sourceId: manga.sourceId,
);

Map<String, String>? _headersForSource({
  String? source,
  String? lang,
  int? sourceId,
}) {
  final name = (source ?? '').trim();
  if (name.isEmpty || name == 'local' || name == 'archive') return null;
  try {
    final headers = headersForSource(
      source: name,
      lang: lang ?? '',
      sourceId: sourceId,
    );
    return headers.isEmpty ? null : headers;
  } catch (_) {
    return null;
  }
}

bool _looksLikeImage(Uint8List bytes) {
  if (bytes.length < 12) return false;
  if (bytes[0] == 0xFF && bytes[1] == 0xD8) return true; // JPEG
  if (bytes[0] == 0x89 && bytes[1] == 0x50) return true; // PNG
  if (bytes[0] == 0x47 && bytes[1] == 0x49) return true; // GIF
  if (bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45) {
    return true; // WEBP
  }
  if (bytes[0] == 0x42 && bytes[1] == 0x4D) return true; // BMP
  final brand = String.fromCharCodes(bytes.sublist(4, 12));
  if (brand.contains('ftyp') &&
      (brand.contains('avif') || brand.contains('heic'))) {
    return true;
  }
  // Some CDNs serve a valid image with an unknown header; only reject markup.
  return bytes[0] != 0x3C;
}

SeriesMetadata? _decode(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! Map<String, dynamic>) return null;
  return SeriesMetadata.fromJson(decoded);
}

Future<Directory?> _backupDirectory() async {
  final base = await StorageProvider().getDefaultDirectory();
  if (base == null) return null;
  return Directory(p.join(base.path, 'download', '.backup'));
}

/// FNV-1a (32-bit) over the normalized folder path: stable across launches
/// and safe as a file name on every platform, web included.
String _folderKey(String path) {
  var hash = 0x811c9dc5;
  for (final unit in p.normalize(path).codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16);
}
