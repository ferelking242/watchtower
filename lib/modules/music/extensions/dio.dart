import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:watchtower/modules/music/services/youtube_engine/cdn_http.dart';

/// One request per megabyte. The YouTube CDN throttles and then resets long
/// single connections, and it also drops parallel range requests from the same
/// address, so downloads walk the file in bounded ranges, one after another.
const _kRangeChunk = 1024 * 1024;
const _kMaxAttempts = 4;

extension ChunkDownloaderDioExtension on Dio {
  /// Downloads [urlPath] to [savePath], resuming range by range.
  ///
  /// Every request goes through [cdnGet] so it carries the user-agent matching
  /// the CDN's `c=` client and follows redirects by hand; a chunk that fails is
  /// retried from its first byte instead of losing the whole file.
  Future<Response> chunkDownload(
    String urlPath,
    dynamic savePath, {
    ProgressCallback? onReceiveProgress,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
    bool deleteOnError = true,
    FileAccessMode fileAccessMode = FileAccessMode.write,
    String lengthHeader = Headers.contentLengthHeader,
    Object? data,
    Options? options,
    int connections = 1,
  }) async {
    final target = File(savePath.toString());
    if (await target.exists()) {
      await target.delete();
    }
    await target.create(recursive: true);

    try {
      final probe = await cdnGet(
        this,
        urlPath,
        range: 'bytes=0-$_kRangeChunk-1',
        cancelToken: cancelToken,
      );

      if (!probe.isOk) {
        throw DioException(
          requestOptions: RequestOptions(path: urlPath),
          response: Response(
            requestOptions: RequestOptions(path: urlPath),
            statusCode: probe.statusCode,
          ),
          message: 'CDN answered ${probe.statusCode}',
        );
      }

      // A server that ignores the range header sends the whole file: that
      // response *is* the download.
      final total = _totalFrom(probe, urlPath);
      if (probe.statusCode != 206 || total == null) {
        return await _streamToFile(
          urlPath,
          target,
          probe,
          total: total,
          onReceiveProgress: onReceiveProgress,
          cancelToken: cancelToken,
        );
      }

      final sink = target.openWrite();
      var written = 0;
      try {
        // The probe already carries the first chunk of bytes.
        written += await _appendChunk(probe, sink);
        onReceiveProgress?.call(written, total);

        while (written < total) {
          if (cancelToken?.isCancelled ?? false) {
            throw DioException.requestCancelled(
              requestOptions: RequestOptions(path: urlPath),
              reason: 'Cancelled',
            );
          }
          final end = math.min(written + _kRangeChunk - 1, total - 1);
          final chunk = await _fetchRange(
            urlPath,
            'bytes=$written-$end',
            cancelToken: cancelToken,
          );
          written += await _appendChunk(chunk, sink);
          onReceiveProgress?.call(written, total);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      return Response(
        requestOptions: RequestOptions(path: urlPath),
        data: target,
        statusCode: 200,
        statusMessage: 'Downloaded $written/$total bytes',
      );
    } catch (e) {
      if (deleteOnError && await target.exists()) {
        await target.delete();
      }
      rethrow;
    }
  }

  /// Total size from `content-range` (`bytes 0-1023/12345`) or, when the server
  /// ignored the range, from `content-length`.
  int? _totalFrom(CdnResponse response, String urlPath) {
    final contentRange = response.headers.value('content-range');
    final rangeMatch = RegExp(r'/(\d+)\s*$').firstMatch(contentRange ?? '');
    if (rangeMatch != null) {
      final parsed = int.tryParse(rangeMatch.group(1)!);
      if (parsed != null && parsed > 0) return parsed;
    }
    if (response.statusCode == 206) return null;
    final length = int.tryParse(
      response.headers.value(Headers.contentLengthHeader) ?? '',
    );
    return (length != null && length > 0) ? length : null;
  }

  Future<CdnResponse> _fetchRange(
    String urlPath,
    String range, {
    CancelToken? cancelToken,
  }) async {
    DioException? lastError;
    for (var attempt = 1; attempt <= _kMaxAttempts; attempt++) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: urlPath),
          reason: 'Cancelled',
        );
      }
      try {
        final response = await cdnGet(
          this,
          urlPath,
          range: range,
          cancelToken: cancelToken,
        );
        if (response.isOk && response.statusCode == 206) return response;
        lastError = DioException(
          requestOptions: RequestOptions(path: urlPath),
          response: Response(
            requestOptions: RequestOptions(path: urlPath),
            statusCode: response.statusCode,
          ),
          message: 'Range request answered ${response.statusCode}',
        );
        await response.stream.drain<void>();
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) rethrow;
        lastError = e;
      } catch (e) {
        lastError = DioException(
          requestOptions: RequestOptions(path: urlPath),
          error: e,
        );
      }
      await Future<void>.delayed(Duration(milliseconds: 250 * attempt));
    }
    throw lastError!;
  }

  /// Buffers a whole chunk before writing it, so a connection dropped halfway
  /// through a range never leaves duplicated bytes in the file.
  Future<int> _appendChunk(CdnResponse response, IOSink sink) async {
    final buffer = BytesBuilder(copy: false);
    await for (final bytes in response.stream) {
      buffer.add(bytes);
    }
    final data = buffer.takeBytes();
    if (data.isNotEmpty) sink.add(data);
    return data.length;
  }

  /// Fallback for servers that refuse ranges: one streaming pass.
  Future<Response> _streamToFile(
    String urlPath,
    File target,
    CdnResponse first, {
    int? total,
    ProgressCallback? onReceiveProgress,
    CancelToken? cancelToken,
  }) async {
    final sink = target.openWrite();
    var written = 0;
    try {
      await for (final bytes in first.stream) {
        sink.add(bytes);
        written += bytes.length;
        onReceiveProgress?.call(written, total ?? 0);
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    return Response(
      requestOptions: RequestOptions(path: urlPath),
      data: target,
      statusCode: 200,
      statusMessage: 'Downloaded $written bytes',
    );
  }
}
