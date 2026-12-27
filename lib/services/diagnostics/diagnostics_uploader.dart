/// Automatic crash-report delivery to GitHub.
///
/// The app has no backend, so a report is committed to a private repository
/// through the Contents API: one file per report, one commit each. Every launch
/// sends one, and an uncaught error sends another, so a build that dies on open
/// still leaves a trace even when the process never reaches a screen.
///
/// The token is compiled in scrambled and split across three constants, so it
/// never appears as a readable literal in the binary, and a build can still
/// override it with `--dart-define=WT_DIAG_TOKEN=...`. It is never logged nor
/// persisted. Without a token the uploader is inert: the report stays on the
/// device and the app behaves exactly as before.
///
/// Scrambling is not secrecy: anyone who reverses the snapshot can recover the
/// credential. Keep the token scoped to `contents:write` on the diagnostics
/// repository alone, so an extracted copy cannot touch anything else.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:watchtower/services/device_capabilities.dart';
import 'package:watchtower/utils/log/logger.dart';

import 'diagnostics_service.dart';

class DiagnosticsUploader {
  DiagnosticsUploader._();

  static final DiagnosticsUploader instance = DiagnosticsUploader._();

  // ── Build-time configuration ──────────────────────────────────────────────
  static const String _repo = String.fromEnvironment(
    'WT_DIAG_REPO',
    defaultValue: 'ferelking242/watchtower-diagnostics',
  );
  // Scrambled at build time: base64 of (token XOR "watchtower-diag-v1"), cut in
  // three so `strings` finds nothing usable. Regenerate with
  // `scripts/diag_token.py` when the token is rotated.
  static const List<String> _tokenParts = [
    'EAkEPBEVChMgP05dDj',
    'ZSFE5hLgQlUQEjAQEmC',
    '0kBOi1WYUd3ESw/Fw==',
  ];
  static const String _tokenKey = 'watchtower-diag-v1';

  static String get _token {
    const fromBuild = String.fromEnvironment('WT_DIAG_TOKEN');
    if (fromBuild.isNotEmpty) return fromBuild;
    try {
      final raw = base64Decode(_tokenParts.join());
      final key = _tokenKey.codeUnits;
      return String.fromCharCodes([
        for (var i = 0; i < raw.length; i++) raw[i] ^ key[i % key.length],
      ]);
    } catch (_) {
      return '';
    }
  }
  static const String _branch = String.fromEnvironment(
    'WT_DIAG_BRANCH',
    defaultValue: 'main',
  );

  /// True when this build was given a token and a repository. Checked before
  /// every network call, so an unconfigured build costs nothing.
  bool get configured => _token.isNotEmpty && _repo.contains('/');

  /// Where the report lands, for the log line and the settings screen.
  String get destination => _repo;

  // ── Cadence ───────────────────────────────────────────────────────────────
  // A launch report is delayed so it never competes with the first frame; a
  // crash inside that window is still covered by the next launch, which reports
  // that the previous session died.
  static const Duration _launchDelay = Duration(seconds: 5);
  static const Duration _errorDebounce = Duration(seconds: 10);
  static const Duration _minGapBetweenErrorReports = Duration(minutes: 5);
  static const int _maxErrorReportsPerSession = 3;
  static const Duration _requestTimeout = Duration(seconds: 25);

  // ── Payload budget ────────────────────────────────────────────────────────
  // The point of the upload is the crash trail, not the whole day: a 30 MB log
  // would cost the user mobile data and time out. 512 KB of the newest lines
  // always contains the end of the previous session and this launch.
  static const int _maxLogBytes = 512 * 1024;
  static const int _maxLogLines = 4000;

  bool _started = false;
  bool _disabled = false;
  Future<bool>? _inFlight;
  Timer? _errorTimer;
  String? _pendingError;
  int _errorReports = 0;
  DateTime? _lastErrorReportAt;

  String _installId = 'unknown';
  int _launchCount = 0;
  File? _stateFile;
  String? _lastStatus;
  DateTime? _lastUploadAt;

  /// Human-readable outcome of the last attempt, for the settings screen.
  String? get lastStatus => _lastStatus;
  DateTime? get lastUploadAt => _lastUploadAt;
  String get installId => _installId;

  /// Called once from `main` after [DiagnosticsService.start]. Never awaited on
  /// the startup path: the first report goes out [launchDelay] later.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    if (!configured) {
      AppLogger.log(
        'Automatic diagnostics off: this build carries no WT_DIAG_TOKEN',
        logLevel: LogLevel.debug,
        tag: LogTag.ui,
      );
      return;
    }
    try {
      await _loadState();
    } catch (error) {
      // A missing or read-only app dir must not switch diagnostics off: the
      // install id falls back to a per-launch value and the report still goes
      // out with whatever the logger holds.
      AppLogger.log(
        'Diagnostics state unavailable ($error) — reporting with defaults',
        logLevel: LogLevel.warning,
        tag: LogTag.ui,
      );
    }
    AppLogger.log(
      'Automatic diagnostics → $_repo (install $_installId, '
      'launch #$_launchCount)',
      logLevel: LogLevel.info,
      tag: LogTag.ui,
    );
    // A build that dies three seconds after the first frame never reaches a
    // delayed report, so an app that just died sends straight away.
    final delay = DiagnosticsService.instance.uncleanStreak > 0
        ? Duration.zero
        : _launchDelay;
    unawaited(
      Future<void>.delayed(delay, () {
        unawaited(uploadNow(kind: 'launch'));
      }),
    );
  }

  /// Records an uncaught error. Debounced: a widget that throws on every frame
  /// must not turn into a commit storm.
  void noteError(String source, Object error) {
    if (!_started || _disabled) return;
    if (_errorReports >= _maxErrorReportsPerSession) return;
    final now = DateTime.now();
    final last = _lastErrorReportAt;
    if (last != null && now.difference(last) < _minGapBetweenErrorReports) {
      return;
    }
    _lastErrorReportAt = now;
    _errorReports++;
    final text = error.toString();
    _pendingError = '$source: ${text.length > 400 ? '${text.substring(0, 400)}…' : text}';
    _errorTimer ??= Timer(_errorDebounce, () {
      _errorTimer = null;
      final reason = _pendingError;
      _pendingError = null;
      unawaited(uploadNow(kind: 'error', reason: reason));
    });
  }

  /// Sends a report now. Concurrent callers share one request.
  Future<bool> uploadNow({required String kind, String? reason}) {
    if (!configured || _disabled) return Future<bool>.value(false);
    final running = _inFlight;
    if (running != null) return running;
    final future = _upload(kind: kind, reason: reason);
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<bool> _upload({
    required String kind,
    String? reason,
    bool isRetry = false,
  }) async {
    try {
      final body = await _compose(kind: kind, reason: reason);
      final bytes = utf8.encode(body);
      final path = 'devices/$_installId/${_stamp()}-$kind.log';
      final response = await http
          .put(
            Uri.parse('https://api.github.com/repos/$_repo/contents/$path'),
            headers: {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'Watchtower-Diagnostics',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $_token',
            },
            body: jsonEncode({
              'message':
                  'diag: $kind $_installId ${DateTime.now().toIso8601String()}',
              'branch': _branch,
              'content': base64Encode(bytes),
            }),
          )
          .timeout(_requestTimeout);

      final ok = response.statusCode == 200 || response.statusCode == 201;
      if (ok) {
        _lastUploadAt = DateTime.now();
        _lastStatus = 'envoyé (${_kib(bytes.length)})';
        AppLogger.log(
          'Diagnostics $kind sent to $_repo (${_kib(bytes.length)})',
          logLevel: LogLevel.info,
          tag: LogTag.ui,
        );
      } else {
        _lastStatus = 'échec HTTP ${response.statusCode}';
        AppLogger.log(
          'Diagnostics $kind rejected (${response.statusCode}): '
          '${_clip(response.body, 160)}',
          logLevel: LogLevel.warning,
          tag: LogTag.ui,
        );
        // A revoked token or a renamed repository will never recover during
        // this run; stop retrying instead of failing on every launch screen.
        if (response.statusCode == 401 ||
            response.statusCode == 403 ||
            response.statusCode == 404) {
          _disabled = true;
        }
      }
      return ok;
    } catch (error) {
      // One retry: a television that has just come out of standby drops the
      // first TLS connection often enough to lose every report.
      if (!isRetry) {
        final retried = await _upload(
          kind: kind,
          reason: reason,
          isRetry: true,
        );
        if (retried) return true;
      }
      _lastStatus = 'hors ligne';
      AppLogger.log(
        'Diagnostics $kind upload failed: $error',
        logLevel: LogLevel.debug,
        tag: LogTag.ui,
      );
      return false;
    }
  }

  // ── Report ────────────────────────────────────────────────────────────────

  Future<String> _compose({required String kind, String? reason}) async {
    final now = DateTime.now();
    final out = StringBuffer()
      ..writeln('Watchtower diagnostics')
      ..writeln('kind: $kind')
      ..writeln('sent: ${now.toIso8601String()}')
      ..writeln('install: $_installId (launch #$_launchCount)');
    if (reason != null && reason.isNotEmpty) {
      out.writeln('trigger: $reason');
    }

    final ids = await _deviceIds();
    out.writeln('device ids:');
    for (final entry in ids.entries) {
      out.writeln('  ${entry.key}: ${entry.value}');
    }

    out
      ..writeln()
      ..writeln(DiagnosticsService.instance.buildReport());

    final tail = await _logTail();
    if (tail.isNotEmpty) {
      out
        ..writeln()
        ..writeln('log file tail:')
        ..writeln(tail);
    }

    // The logger sanitises every line before it reaches the file, but a stack
    // trace or an HTTP dump can still carry the upload token itself.
    final text = sanitizeLogText(out.toString());
    return _token.isEmpty ? text : text.replaceAll(_token, '[redacted-token]');
  }

  /// Everything that identifies the install and the hardware, so a crash that
  /// only happens on one model, one RAM tier or one OS build is obvious.
  Future<Map<String, String>> _deviceIds() async {
    final ids = <String, String>{
      'app': await _appVersion(),
      'install_id': _installId,
      'launch_count': '$_launchCount',
      'os': Platform.operatingSystem,
      'os_version': Platform.operatingSystemVersion,
      'locale': Platform.localeName,
      'timezone_offset': '${DateTime.now().timeZoneOffset.inMinutes}min',
      'cpu_cores': '${Platform.numberOfProcessors}',
      'physical_memory_mb': '${DeviceCapabilities.physicalMemoryMB}',
      'ram_tier': DeviceCapabilities.ramTier,
    };
    try {
      final view = WidgetsBinding.instance.platformDispatcher.views.isNotEmpty
          ? WidgetsBinding.instance.platformDispatcher.views.first
          : null;
      if (view != null) {
        final size = view.physicalSize;
        ids['screen'] = '${size.width.round()}x${size.height.round()}'
            '@${view.devicePixelRatio}';
      }
    } catch (_) {}
    if (kIsWeb) return ids;
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final a = await info.androidInfo;
        ids.addAll({
          'android_id': a.id,
          'manufacturer': a.manufacturer,
          'brand': a.brand,
          'model': a.model,
          'device': a.device,
          'product': a.product,
          'board': a.board,
          'hardware': a.hardware,
          'android_release': a.version.release,
          'android_sdk': '${a.version.sdkInt}',
          'android_incremental': a.version.incremental,
          'fingerprint': a.fingerprint,
          'abis': a.supportedAbis.join(','),
          'physical_device': '${a.isPhysicalDevice}',
        });
      } else if (Platform.isIOS) {
        final i = await info.iosInfo;
        ids.addAll({
          'idfv': i.identifierForVendor ?? '',
          'model': i.model,
          'machine': i.utsname.machine,
          'system': '${i.systemName} ${i.systemVersion}',
          'physical_device': '${i.isPhysicalDevice}',
        });
      } else if (Platform.isMacOS) {
        final m = await info.macOsInfo;
        ids.addAll({'model': m.model, 'arch': m.arch, 'host': m.computerName});
      } else if (Platform.isWindows) {
        final w = await info.windowsInfo;
        ids.addAll({'model': w.productName, 'build': '${w.buildNumber}'});
      } else if (Platform.isLinux) {
        final l = await info.linuxInfo;
        ids.addAll({'model': l.prettyName, 'machine': l.machineId ?? ''});
      }
    } catch (error) {
      ids['device_info_error'] = '$error';
    }
    return ids;
  }

  Future<String> _appVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return '${info.version}+${info.buildNumber} (${info.packageName})';
    } catch (_) {
      return '?';
    }
  }

  /// Newest daily log file, last [maxLogLines] lines within [maxLogBytes].
  Future<String> _logTail() async {
    final dirPath = AppLogger.sessionsDirPath;
    if (dirPath == null) return '';
    try {
      final dir = Directory(dirPath);
      if (!await dir.exists()) return '';
      File? newest;
      DateTime newestAt = DateTime.fromMillisecondsSinceEpoch(0);
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.log')) continue;
        final stat = await entity.stat();
        if (stat.modified.isAfter(newestAt)) {
          newestAt = stat.modified;
          newest = entity;
        }
      }
      if (newest == null) return '';
      final handle = await newest.open();
      try {
        final length = await handle.length();
        final from = length > _maxLogBytes ? length - _maxLogBytes : 0;
        await handle.setPosition(from);
        final bytes = await handle.read(length - from);
        final lines = utf8.decode(bytes, allowMalformed: true).split('\n');
        final kept = lines.length > _maxLogLines
            ? lines.sublist(lines.length - _maxLogLines)
            : lines;
        return kept.join('\n');
      } finally {
        await handle.close();
      }
    } catch (_) {
      return '';
    }
  }

  // ── Local identity ────────────────────────────────────────────────────────

  Future<void> _loadState() async {
    final dir = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'diagnostics'),
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    _stateFile = File(p.join(dir.path, 'upload_identity.json'));
    Map<String, Object?> state = const {};
    try {
      if (await _stateFile!.exists()) {
        final decoded = jsonDecode(await _stateFile!.readAsString());
        if (decoded is Map<String, Object?>) state = decoded;
      }
    } catch (_) {}
    final stored = state['installId'];
    _installId = stored is String && stored.isNotEmpty ? stored : _newId();
    _launchCount = (state['launchCount'] is int)
        ? state['launchCount'] as int
        : 0;
    _launchCount++;
    try {
      await _stateFile!.writeAsString(
        jsonEncode({'installId': _installId, 'launchCount': _launchCount}),
        flush: true,
      );
    } catch (_) {}
  }

  static String _newId() {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static String _stamp() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    return '${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}${two(now.second)}'
        '-${three(now.millisecond)}';
  }

  static String _kib(int bytes) =>
      bytes >= 1024 ? '${(bytes / 1024).toStringAsFixed(1)} KiB' : '$bytes B';

  static String _clip(String value, int max) =>
      value.length <= max ? value : '${value.substring(0, max)}…';
}
