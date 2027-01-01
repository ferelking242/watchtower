import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/eval/javascript/http.dart';
import 'package:watchtower/utils/retry.dart';

/// Regression tests for "download manga returns 0 pages".
///
/// A request that never reached the server (DNS, TLS, socket, timeout) is
/// answered by the HTTP bridge with `statusCode: 0` plus the reason, and the
/// `Client` shim in JS throws it back as a marked error. Losing that marker
/// anywhere on the way up turns a network blip into "the extension returned 0
/// pages": a terminal download failure that only a manual retry could clear.
void main() {
  const socketReason =
      "ClientException with SocketException: Failed host lookup: "
      "'www.harimanga.co.uk' (OS Error: No address associated with hostname, "
      'errno = 7)';

  group('transport error marker', () {
    test('extracts the reason QuickJS prefixes with "Error:"', () {
      expect(
        transportErrorFromJsMessage(
          'Error: WATCHTOWER_NETWORK: $socketReason',
        ),
        socketReason,
      );
    });

    test('extracts the reason without any prefix', () {
      expect(
        transportErrorFromJsMessage('WATCHTOWER_NETWORK: $socketReason'),
        socketReason,
      );
    });

    test('keeps only the first line of a multi-line error', () {
      expect(
        transportErrorFromJsMessage(
          'Error: WATCHTOWER_NETWORK: $socketReason\n  at getPageList (x.js:1)',
        ),
        socketReason,
      );
    });

    test('never invents a transport error for an extension JS bug', () {
      expect(
        transportErrorFromJsMessage(
          'TypeError: cannot read property "select" of undefined',
        ),
        isNull,
      );
    });

    test('falls back to a readable reason when the marker carries none', () {
      expect(
        transportErrorFromJsMessage('Error: WATCHTOWER_NETWORK:   '),
        'network request failed',
      );
    });
  });

  group('ExtensionTransportError', () {
    test('renders as the transport message so callers can classify it', () {
      final error = ExtensionTransportError(socketReason);

      expect(error.toString(), socketReason);
      // The page-list fetch is retried on transient failures: the message has
      // to keep looking like the socket error it came from.
      expect(isTransientError(error), isTrue);
      expect(error.toString().toLowerCase(), contains('failed host lookup'));
    });
  });
}
