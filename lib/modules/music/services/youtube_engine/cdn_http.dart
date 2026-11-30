import 'dart:async';

import 'package:dio/dio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// The YouTube CDN answers 403 when the user-agent does not match the client
/// encoded in the URL's `c=` parameter, and it drops connections that ask for
/// an unbounded body. Everything that pulls bytes from the CDN (streaming and
/// downloads alike) has to go through these two rules.
final _cdnClients = [
  YoutubeApiClient.ios,
  YoutubeApiClient.android,
  YoutubeApiClient.androidVr,
  YoutubeApiClient.mweb,
  YoutubeApiClient.safari,
];

/// User-agent matching the `c=` client of [url], falling back to the Android
/// one (the default client the engine asks for).
String youtubeCdnUserAgent(String url) {
  try {
    final c = Uri.parse(url).queryParameters['c']?.toUpperCase();
    if (c != null) {
      for (final client in _cdnClients) {
        final payload = client.payload['context']?['client'];
        final name = (payload?['clientName'] as String?)?.toUpperCase();
        if (name == c) {
          final ua = payload?['userAgent'] as String?;
          if (ua != null) return ua;
        }
      }
    }
  } catch (_) {}
  return YoutubeApiClient.android.payload['context']?['client']?['userAgent']
          as String? ??
      'com.google.android.youtube/19.09.38 (Linux; U; Android 11) gzip';
}

/// A streaming response whose redirects were followed by hand.
class CdnResponse {
  final int statusCode;
  final Headers headers;
  final Stream<List<int>> stream;
  final String finalUrl;

  CdnResponse({
    required this.statusCode,
    required this.headers,
    required this.stream,
    required this.finalUrl,
  });

  bool get isOk => statusCode >= 200 && statusCode < 300;
}

/// GET [url] following redirects manually.
///
/// Dio swaps the `user-agent` for its own `Dart/…` value when it follows a
/// redirect and googlevideo answers that with 403, so every hop is issued here
/// with the user-agent matching that hop's own `c=` client.
Future<CdnResponse> cdnGet(
  Dio dio,
  String url, {
  String? range,
  CancelToken? cancelToken,
  int maxRedirects = 8,
}) async {
  var current = url;
  for (var hop = 0; hop <= maxRedirects; hop++) {
    final response = await dio.get<ResponseBody>(
      current,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        followRedirects: false,
        receiveTimeout: const Duration(minutes: 5),
        sendTimeout: const Duration(seconds: 30),
        headers: {
          'user-agent': youtubeCdnUserAgent(current),
          'range': ?range,
        },
        validateStatus: (status) => status != null && status < 400,
      ),
    );

    final status = response.statusCode ?? 0;
    if (status < 300 || status >= 400 || response.data == null) {
      return CdnResponse(
        statusCode: status,
        headers: response.headers,
        stream: response.data!.stream,
        finalUrl: current,
      );
    }

    final location = response.headers.value('location');
    await response.data!.stream.drain<void>();
    if (location == null) {
      return CdnResponse(
        statusCode: status,
        headers: response.headers,
        stream: const Stream<List<int>>.empty(),
        finalUrl: current,
      );
    }
    current = Uri.parse(current).resolve(location).toString();
  }
  throw DioException(
    requestOptions: RequestOptions(path: url),
    response: Response(
      requestOptions: RequestOptions(path: url),
      statusCode: 310,
    ),
    message: 'Too many redirects while fetching the CDN stream',
  );
}
