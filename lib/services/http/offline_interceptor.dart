import 'package:http_interceptor/http_interceptor.dart';
import 'package:watchtower/services/anti_bot/browser_fetch.dart';
import 'package:watchtower/services/connectivity_service.dart';

/// Refuses extension requests immediately when the app knows it is offline.
///
/// Without this, every cached-screen rebuild that still asks for remote data
/// paid a 30–60 s socket timeout and made the UI feel frozen. Local addresses
/// are always allowed (remote server / extension tester).
class OfflineInterceptor extends InterceptorContract {
  OfflineInterceptor();

  @override
  Future<BaseRequest> interceptRequest({required BaseRequest request}) async {
    final host = request.url.host;
    if (host == 'localhost' || host == '127.0.0.1') return request;
    if (ConnectivityService.instance.isOffline) {
      throw const OfflineRequestError();
    }
    return request;
  }

  @override
  Future<BaseResponse> interceptResponse({
    required BaseResponse response,
  }) async => response;
}

/// Reattaches the MissAV referrer on a Surrit media request.
///
/// The CDN answers `403` with a 4545-byte "Attention Required" block whenever
/// the request carries no `missav.ws` Referer, and `200` with the playlist as
/// soon as one is present. The extension already sets it, but the value is only
/// as reliable as the call site that built it: `getHeaders(url)` keeps whatever
/// URL it is given, so an absolute media URL produces a `surrit.com` Referer,
/// which is refused exactly like a missing one.
///
/// This header is necessary but not sufficient: Surrit also fingerprints the
/// TLS stack, so a request from the Rust client is refused even with the right
/// referer while the same request from Dart's `HttpClient` is served. Both
/// halves are required — see the `useDartHttpClient` switch the JS bridge sets
/// for Surrit URLs.
///
/// Fixing the header here rather than only in the extension keeps playback
/// working for every path that reaches the CDN (player, downloader, HLS probe),
/// including entries already stored in a library with a stale header map.
class MissAvMediaRefererInterceptor extends InterceptorContract {
  MissAvMediaRefererInterceptor();

  @override
  Future<BaseRequest> interceptRequest({required BaseRequest request}) async {
    final url = request.url.toString();
    if (!BrowserFetchService.isMissAvMediaUrl(url)) return request;

    // `Referer` is a forbidden header name in `dart:io`, which stores it as
    // `referer`; an extension can send either casing.
    String? current;
    String? currentKey;
    for (final entry in request.headers.entries) {
      if (entry.key.toLowerCase() == 'referer') {
        current = entry.value;
        currentKey = entry.key;
        break;
      }
    }
    if (current != null && _isMissAvReferer(current)) return request;

    if (currentKey != null) request.headers.remove(currentKey);
    request.headers['Referer'] =
        BrowserFetchService.missAvMediaReferrer(url, request.headers) ??
            'https://missav.ws/';
    return request;
  }

  /// True when [referer] points at a MissAV page, which is the only shape the
  /// CDN accepts. A Surrit (or any other) referer is refused like a missing one.
  static bool _isMissAvReferer(String referer) {
    final uri = Uri.tryParse(referer.trim());
    if (uri == null || uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'missav.ws' || host.endsWith('.missav.ws');
  }

  @override
  Future<BaseResponse> interceptResponse({
    required BaseResponse response,
  }) async => response;
}
