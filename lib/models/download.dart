import 'package:isar_community/isar.dart';
import 'package:watchtower/models/chapter.dart';

part 'download.g.dart';

@collection
@Name("Download")
class Download {
  Id? id;

  int? succeeded;

  int? failed;

  int? total;

  bool? isDownload;

  bool? isStartDownload;

  /// Exact transfer counters. The legacy succeeded/total fields remain in KB
  /// for backwards-compatible queue rendering, while these fields preserve the
  /// server's real Content-Length and resume offset across process restarts.
  int? downloadedBytes;
  int? totalBytes;

  String? title;
  String? quality;
  String? posterUrl;
  String? filePath;
  String? status;

  /// Series snapshot taken when the download is queued.
  ///
  /// The library lets the user delete a series (which removes its `Manga` and
  /// `Chapter` rows) while its downloads stay on disk. Without these copies the
  /// queue could no longer name the series, resolve its extension (and therefore
  /// the Referer its CDN needs for the cover), or group the chapters together —
  /// everything fell back to "Autre" with a placeholder cover. They also let the
  /// scheduler rebuild a transient `Manga` so an unfinished chapter can still
  /// resume after its row is gone.
  int? seriesId;
  String? seriesName;
  String? sourceName;
  int? sourceId;
  String? sourceLang;
  int? itemType;

  final chapter = IsarLink<Chapter>();

  Download({
    this.id = 0,
    required this.succeeded,
    required this.failed,
    required this.total,
    required this.isDownload,
    required this.isStartDownload,
    this.downloadedBytes,
    this.totalBytes,
    this.title,
    this.quality,
    this.posterUrl,
    this.filePath,
    this.status,
    this.seriesId,
    this.seriesName,
    this.sourceName,
    this.sourceId,
    this.sourceLang,
    this.itemType,
  });
  Download.fromJson(Map<String, dynamic> json) {
    failed = json['failed'];
    id = json['id'];
    isDownload = json['isDownload'];
    isStartDownload = json['isStartDownload'];
    succeeded = json['succeeded'];
    total = json['total'];
    downloadedBytes = json['downloadedBytes'];
    totalBytes = json['totalBytes'];
    title = json['title'];
    quality = json['quality'];
    posterUrl = json['posterUrl'];
    filePath = json['filePath'];
    status = json['status'];
    seriesId = json['seriesId'];
    seriesName = json['seriesName'];
    sourceName = json['sourceName'];
    sourceId = json['sourceId'];
    sourceLang = json['sourceLang'];
    itemType = json['itemType'];
  }

  Map<String, dynamic> toJson() => {
    'failed': failed,
    'id': id,
    'isDownload': isDownload,
    'isStartDownload': isStartDownload,
    'succeeded': succeeded,
    'total': total,
    'downloadedBytes': downloadedBytes,
    'totalBytes': totalBytes,
    'title': title,
    'quality': quality,
    'posterUrl': posterUrl,
    'filePath': filePath,
    'status': status,
    'seriesId': seriesId,
    'seriesName': seriesName,
    'sourceName': sourceName,
    'sourceId': sourceId,
    'sourceLang': sourceLang,
    'itemType': itemType,
  };
}
