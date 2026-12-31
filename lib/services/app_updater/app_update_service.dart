import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:app_updater/app_updater.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/core/config/app_config.dart';
import 'package:watchtower/services/device_capabilities.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/services/app_updater/update_models.dart';
import 'package:watchtower/services/silent_installer_service.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Bridges `app_updater` with Watchtower's notification and install services.
///
/// The package decides when a build exists, when to download it and when to
/// install it. Watchtower keeps ownership of the platform bits: the Android
/// notification with its "Installer" action and the APK intent.
class WatchtowerUpdateNotifier implements UpdateNotifier {
  const WatchtowerUpdateNotifier();

  WatchtowerNotificationService get _notifications =>
      WatchtowerNotificationService.instance;

  @override
  Future<void> showUpdateAvailable(UpdateState state) async {
    final version = state.info?.latestVersion ?? state.candidate?.version;
    if (version == null) return;
    await _notifications.showAppUpdateAvailable(
      version: version,
      sizeBytes:
          state.info?.updateSizeBytes ??
          state.candidate?.artifactFor()?.sizeBytes,
      releaseUrl: state.candidate?.releaseUrl,
      resumeFromBytes: state.partialBytes,
    );
  }

  @override
  Future<void> showDownloadProgress(UpdateState state) async {
    final total = state.info?.updateSizeBytes ?? 0;
    final progress = state.progress;
    await _notifications.showDownloadProgress(
      total > 0 && progress != null ? (progress * total).round() : 0,
      total,
      version: state.info?.latestVersion ?? state.candidate?.version,
    );
  }

  @override
  @override
  Future<void> showPaused(UpdateState state) async =>
      _notifications.showPaused(version: state.candidate?.version);

  @override
  Future<void> showReadyToInstall(UpdateState state) async {
    final prepared = state.prepared;
    if (prepared == null) return;
    await _notifications.showDownloadComplete(
      version: prepared.version,
      filePath: prepared.file.path,
    );
  }

  @override
  Future<void> cancel() => _notifications.cancelUpdateNotification();

  @override
  Future<void> showError(UpdateState state) async {
    AppLogger.log(
      'app_updater: ${state.error}',
      logLevel: LogLevel.warning,
      tag: LogTag.network,
    );
    await _notifications.showAppUpdateFailed(message: '${state.error}');
  }
}

/// Installs the downloaded APK, silently when a privileged installer is set up.
class WatchtowerUpdateInstaller implements UpdateInstaller {
  static const _channel = MethodChannel('com.watchtower.app.apk_install');

  @override
  Future<bool> canInstallInBackground() async {
    if (!Platform.isAndroid) return false;
    try {
      final status = await SilentInstallerService.instance.checkStatus();
      return status == SilentInstallStatus.active;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> install(PreparedUpdate update) async {
    if (!Platform.isAndroid) return false;
    try {
      if (await canInstallInBackground()) {
        return await SilentInstallerService.instance.installFile(
          update.file.path,
        );
      }
      final launched = await _channel.invokeMethod<bool>('installApk', {
        'filePath': update.file.path,
      });
      if (launched != true) {
        AppLogger.log(
          'app_updater: the installer did not launch for ${update.file.path} '
          '(missing file or "install unknown apps" not granted)',
          logLevel: LogLevel.warning,
          tag: LogTag.network,
        );
      }
      return launched ?? false;
    } catch (e) {
      AppLogger.log(
        'app_updater install failed: $e',
        logLevel: LogLevel.warning,
        tag: LogTag.network,
      );
      return false;
    }
  }
}


/// Update flow for the rolling Android TV release.
///
/// The generic sources deliberately ignore `tv` builds, and the rolling tag
/// carries no semantic version. This service reads the `android-tv-latest`
/// release directly, compares the commit embedded in the APK with the one in
/// the release notes, and downloads the armv7 APK to the update folder.
class _TvUpdateService {
  static const String _owner = 'ferelking242';
  static const String _repo = 'watchtower';
  static const String _tag = 'android-tv-latest';

  /// The release ships the armv7 APK. The file is still chosen from the ABI the
  /// running build was compiled for, never from a fixed name, so a television
  /// that reports a different userspace keeps a sensible fallback.
  String get assetTag {
    switch (Abi.current()) {
      case Abi.androidArm64:
        return 'arm64';
      case Abi.androidArm:
        return 'armv7a';
      case Abi.androidX64:
        return 'x86_64';
      default:
        return 'universal';
    }
  }

  /// ABI of the running build, spelled the way the updater matches asset
  /// names (`watchtower-android-8.2.0-arm64.apk`). Without it every asset
  /// matched, so a 32-bit device was offered the 64-bit APK and vice versa.
  static String get deviceAbi {
    switch (Abi.current()) {
      case Abi.androidArm64:
        return 'arm64-v8a';
      case Abi.androidArm:
        return 'armeabi-v7a';
      case Abi.androidX64:
        return 'x86_64';
      default:
        return '';
    }
  }

  /// Preferred file names, best match first. The feed now ships `armv7a` only,
  /// so the older names are kept for releases that still carried them and the
  /// 32-bit file serves every television that runs a 64-bit userspace.
  List<String> get _assetCandidates => [
    'watchtower-tv-$assetTag.apk',
    'watchtower-tv-universal.apk',
    'watchtower-tv-armv7a.apk',
    'watchtower-tv-arm64.apk',
  ];

  String _assetName = 'watchtower-tv-universal.apk';
  static const String _downloadedShaKey = 'tv_update_downloaded_sha';
  static const String _installedShaKey = 'tv_update_installed_sha';

  final StreamController<UpdateInfoView> _events =
      StreamController<UpdateInfoView>.broadcast();
  UpdateInfoView _state = const UpdateInfoView(
    currentVersion: '',
    phase: 'idle',
  );
  _TvRelease? _release;
  PreparedUpdate? _prepared;
  http.Client? _client;
  bool _downloading = false;
  bool _paused = false;
  bool _cancelled = false;

  Stream<UpdateInfoView> get updates => _events.stream;
  UpdateInfoView get current => _state;

  Future<UpdateInfoView> checkNow() async {
    _emit(_with(phase: 'checking'));
    var currentVersion = '';
    try {
      currentVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    try {
      final response = await http
          .get(
            Uri.parse(
              'https://api.github.com/repos/$_owner/$_repo/releases/tags/$_tag',
            ),
            headers: _headers(),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw StateError('GitHub a répondu ${response.statusCode}');
      }
      final release = jsonDecode(response.body) as Map<String, dynamic>;
      final assets = ((release['assets'] as List?) ?? const [])
          .whereType<Map>()
          .map((asset) => asset.cast<String, dynamic>())
          .toList(growable: false);
      Map<String, dynamic>? asset;
      for (final wanted in _assetCandidates) {
        for (final candidate in assets) {
          if (candidate['name'] == wanted) {
            asset = candidate;
            _assetName = wanted;
            break;
          }
        }
        if (asset != null) break;
      }
      if (asset == null) {
        // Nothing matched by architecture: take whichever TV APK exists rather
        // than offering nothing at all.
        for (final candidate in assets) {
          final name = (candidate['name'] ?? '').toString().toLowerCase();
          if (name.endsWith('.apk') && name.contains('tv')) {
            asset = candidate;
            _assetName = candidate['name'].toString();
            break;
          }
        }
      }
      final url = asset?['browser_download_url']?.toString();
      if (url == null || url.isEmpty) {
        throw StateError('APK TV absent de la release');
      }
      final body = release['body']?.toString() ?? '';
      final sha = _shaFrom(body);
      final publishedAt = DateTime.tryParse(
        release['published_at']?.toString() ?? '',
      );
      final size = (asset?['size'] as num?)?.toInt();
      final version = sha == null
          ? (release['name']?.toString() ?? 'Android TV')
          : '${currentVersion.isEmpty ? 'TV' : currentVersion}+'
                '${sha.substring(0, sha.length < 7 ? sha.length : 7)}';
      _release = _TvRelease(
        version: version,
        sha: sha,
        url: url,
        sizeBytes: size,
        publishedAt: publishedAt,
        notes: body,
        pageUrl: release['html_url']?.toString(),
      );
      final available = await _isNewer(sha);
      final file = await _targetFile();
      final part = _partFile(file);
      final downloadedSha = await _preference(_downloadedShaKey);
      final hasPart = await part.exists();
      if (!available) {
        // The release is already installed; a leftover download or partial
        // file would otherwise offer the same build again.
        if (await file.exists()) await file.delete();
        if (hasPart) await part.delete();
        return _emit(
          _with(
            phase: 'upToDate',
            updateAvailable: false,
            sizeBytes: size,
            latestVersion: currentVersion,
            releaseNotes: body,
            publishedAt: publishedAt,
            releaseUrl: _release!.pageUrl,
            currentVersion: currentVersion,
          ),
        );
      }
      final hasComplete =
          await file.exists() &&
          !hasPart &&
          downloadedSha != null &&
          sha != null &&
          _sameSha(downloadedSha, sha);
      if (hasComplete) {
        _prepared = PreparedUpdate(
          file: file,
          version: version,
          releaseNotes: body,
        );
        return _emit(
          _with(
            phase: 'readyToInstall',
            updateAvailable: true,
            filePath: file.path,
            sizeBytes: size,
            latestVersion: version,
            releaseNotes: body,
            publishedAt: publishedAt,
            releaseUrl: _release!.pageUrl,
            currentVersion: currentVersion,
            progress: 1,
          ),
        );
      }
      if (await file.exists() && !hasPart) await file.delete();
      final partialBytes = hasPart ? await part.length() : 0;
      return _emit(
        _with(
          phase: available ? 'available' : 'upToDate',
          updateAvailable: available,
          partialBytes: partialBytes,
          sizeBytes: size,
          latestVersion: available ? version : currentVersion,
          releaseNotes: body,
          publishedAt: publishedAt,
          releaseUrl: _release!.pageUrl,
          currentVersion: currentVersion,
        ),
      );
    } catch (error) {
      return _emit(
        _with(
          phase: 'failed',
          error: error,
          currentVersion: currentVersion,
        ),
      );
    }
  }

  Future<UpdateInfoView> downloadNow() async {
    if (_downloading) return _state;
    if (_release == null) {
      await checkNow();
      if (_release == null) return _state;
    }
    final release = _release!;
    final file = await _targetFile();
    final part = _partFile(file);
    var existing = await part.exists() ? await part.length() : 0;
    _downloading = true;
    _paused = false;
    _cancelled = false;
    final client = http.Client();
    _client = client;
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(release.url));
      if (existing > 0) request.headers['Range'] = 'bytes=$existing-';
      final response = await client.send(request);
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw StateError('Téléchargement HTTP ${response.statusCode}');
      }
      final append = response.statusCode == 206 && existing > 0;
      if (!append) {
        existing = 0;
        if (await part.exists()) await part.delete();
      }
      final total = (response.contentLength ?? 0) + existing;
      sink = part.openWrite(mode: append ? FileMode.append : FileMode.write);
      var received = existing;
      var lastPercent = -1;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        final percent = total > 0 ? (received * 100 ~/ total) : 0;
        if (percent != lastPercent) {
          lastPercent = percent;
          _emit(
            _with(
              phase: 'downloading',
              progress: total > 0 ? received / total : null,
              partialBytes: received,
              updateAvailable: true,
            ),
          );
        }
      }
      await sink.close();
      sink = null;
      if (await file.exists()) await file.delete();
      await part.rename(file.path);
      _prepared = PreparedUpdate(
        file: file,
        version: release.version,
        releaseNotes: release.notes,
      );
      if (release.sha != null) {
        try {
          await (await SharedPreferences.getInstance()).setString(
            _downloadedShaKey,
            release.sha!,
          );
        } catch (_) {}
      }
      return _emit(
        _with(
          phase: 'readyToInstall',
          updateAvailable: true,
          progress: 1,
          filePath: file.path,
        ),
      );
    } catch (error) {
      try {
        await sink?.close();
      } catch (_) {}
      final onDisk = await part.exists() ? await part.length() : 0;
      if (_cancelled) {
        if (await part.exists()) await part.delete();
        return _emit(_with(phase: 'idle', updateAvailable: true));
      }
      if (_paused) {
        return _emit(
          _with(
            phase: 'paused',
            updateAvailable: true,
            partialBytes: onDisk,
          ),
        );
      }
      return _emit(
        _with(
          phase: 'failed',
          updateAvailable: true,
          partialBytes: onDisk,
          error: error,
        ),
      );
    } finally {
      _downloading = false;
      _client = null;
      client.close();
    }
  }

  void pauseDownload() {
    if (!_downloading) return;
    _paused = true;
    _client?.close();
  }

  Future<UpdateInfoView> resumeDownload() => downloadNow();

  void cancelDownload() {
    if (!_downloading) return;
    _cancelled = true;
    _client?.close();
  }

  Future<bool> installNow() async {
    var prepared = _prepared;
    if (prepared == null) {
      final file = await _targetFile();
      if (!await file.exists()) return false;
      prepared = PreparedUpdate(
        file: file,
        version: _release?.version ?? '',
        releaseNotes: _release?.notes,
      );
      _prepared = prepared;
    }
    _emit(
      _with(
        phase: 'installing',
        updateAvailable: true,
        filePath: prepared.file.path,
      ),
    );
    final started = await WatchtowerUpdateInstaller().install(prepared);
    final sha = _release?.sha;
    if (started && sha != null) {
      try {
        await (await SharedPreferences.getInstance()).setString(
          _installedShaKey,
          sha,
        );
      } catch (_) {}
    }
    _emit(
      _with(
        phase: started ? 'installed' : 'readyToInstall',
        updateAvailable: true,
        filePath: prepared.file.path,
      ),
    );
    return started;
  }

  Future<PreparedUpdate?> pendingUpdate() async {
    if (_prepared != null) return _prepared;
    final file = await _targetFile();
    if (!await file.exists()) return null;
    _prepared = PreparedUpdate(
      file: file,
      version: _release?.version ?? '',
      releaseNotes: _release?.notes,
    );
    return _prepared;
  }

  void clearPending() => _prepared = null;

  Future<void> dispose() async {
    _client?.close();
    await _events.close();
  }

  Future<bool> _isNewer(String? sha) async {
    if (sha == null) return true;
    const buildSha = String.fromEnvironment('TV_BUILD_SHA');
    if (buildSha.isNotEmpty) return !_sameSha(buildSha, sha);
    final installed = await _preference(_installedShaKey);
    if (installed != null) return !_sameSha(installed, sha);
    final downloaded = await _preference(_downloadedShaKey);
    if (downloaded != null) return !_sameSha(downloaded, sha);
    return true;
  }

  Future<String?> _preference(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<File> _targetFile() async {
    final dir = await StorageProvider().updateDirectory();
    return File(p.join(dir.path, _assetName));
  }

  File _partFile(File file) => File('${file.path}.part');

  Map<String, String> _headers() => <String, String>{
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'Watchtower-TV',
    if (AppConfig.githubToken.isNotEmpty)
      'Authorization': 'Bearer ${AppConfig.githubToken}',
  };

  static String? _shaFrom(String body) {
    final match = RegExp(
      r'^\s*SHA\s*:\s*([0-9a-f]{7,40})\s*$',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(body);
    return match?.group(1)?.toLowerCase();
  }

  static bool _sameSha(String a, String b) {
    final x = a.toLowerCase();
    final y = b.toLowerCase();
    final length = x.length < y.length ? x.length : y.length;
    return length >= 7 && x.substring(0, 7) == y.substring(0, 7);
  }

  UpdateInfoView _with({
    String? phase,
    bool? updateAvailable,
    double? progress,
    int partialBytes = 0,
    int? sizeBytes,
    String? latestVersion,
    String? releaseNotes,
    DateTime? publishedAt,
    String? releaseUrl,
    String? currentVersion,
    String? filePath,
    Object? error,
  }) {
    return UpdateInfoView(
      currentVersion: currentVersion ?? _state.currentVersion,
      latestVersion: latestVersion ?? _state.latestVersion,
      releaseNotes: releaseNotes ?? _state.releaseNotes,
      sizeBytes: sizeBytes ?? _state.sizeBytes,
      publishedAt: publishedAt ?? _state.publishedAt,
      releaseUrl: releaseUrl ?? _state.releaseUrl,
      updateAvailable: updateAvailable ?? _state.updateAvailable,
      phase: phase ?? _state.phase,
      progress: progress,
      partialBytes: partialBytes,
      error: error,
      filePath: filePath,
    );
  }

  UpdateInfoView _emit(UpdateInfoView state) {
    _state = state;
    if (!_events.isClosed) _events.add(state);
    return state;
  }
}

class _TvRelease {
  const _TvRelease({
    required this.version,
    required this.sha,
    required this.url,
    required this.sizeBytes,
    required this.publishedAt,
    required this.notes,
    required this.pageUrl,
  });

  final String version;
  final String? sha;
  final String url;
  final int? sizeBytes;
  final DateTime? publishedAt;
  final String? notes;
  final String? pageUrl;
}

/// Watchtower's entry point to `app_updater`.
///
/// Sources, in order: the app_updater CI feed (when the build embeds
/// `APP_UPDATER_URL`), GitHub Actions artifacts (only with a token) and GitHub
/// Releases. The newest version wins, and a failing source is ignored.
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  static const String _owner = 'ferelking242';
  static const String _repo = 'watchtower';

  /// Set by CI (`--dart-define=APP_UPDATER_URL=...`) when the build was
  /// published to an app_updater server. Empty for plain builds.
  static const String _ciFeedUrl = String.fromEnvironment('APP_UPDATER_URL');
  static const String _ciFeedToken = String.fromEnvironment(
    'APP_UPDATER_TOKEN',
  );

  AppUpdateController? _controller;
  _TvUpdateService? _tvInstance;
  bool _launchChecked = false;

  AppUpdateController get controller => _controller ??= _buildController();

  _TvUpdateService get _tv => _tvInstance ??= _TvUpdateService();

  /// The rolling TV APK has its own feed: the generic sources reject `tv`
  /// assets and would otherwise offer the arm64 phone build.
  bool get _isTv =>
      Platform.isAndroid &&
      (DeviceCapabilities.isTelevision ||
          const String.fromEnvironment('TV_BUILD_SHA').isNotEmpty);

  String? get _token =>
      AppConfig.githubToken.isEmpty ? null : AppConfig.githubToken;

  AppUpdateController _buildController() {
    final controller = AppUpdateController(
      source: CompositeUpdateSource([
        // The CI feed is the fastest path: the build is announced as soon as
        // it is green, with the exact version it was compiled with.
        if (_ciFeedUrl.isNotEmpty)
          CiFeedSource(
            endpoint: Uri.parse(_ciFeedUrl),
            appId: _repo,
            token: _ciFeedToken.isEmpty ? null : _ciFeedToken,
          ),
        // GitHub refuses anonymous artifact downloads, so this source only
        // runs when the build embeds a read token.
        if (_token != null)
          GitHubArtifactsSource(
            owner: _owner,
            repo: _repo,
            workflow: 'build-android-arm64.yml',
            branch: 'main',
            token: _token,
          ),
        // The rolling `android-latest` release is a prerelease and carries the
        // version in the asset name, so prereleases must be considered here.
        GitHubReleasesSource(
          owner: _owner,
          repo: _repo,
          token: _token,
          includePrereleases: true,
        ),
      ]),
      notifier: const WatchtowerUpdateNotifier(),
      installer: WatchtowerUpdateInstaller(),
      preferencesPrefix: 'watchtower',
      workDirProvider: () => StorageProvider().updateDirectory(),
      options: AutoUpdateOptions(
        enabledByDefault: false,
        interval: const Duration(hours: 6),
        // A check only announces the build; the download starts when the user
        // taps "Télécharger" in the app or on the notification.
        downloadOnLaunch: false,
        installWhenReady: false,
        channel: 'stable',
        // Only offer the APK built for this device's ABI: an armv7 phone must
        // never be handed the arm64 file (and the reverse).
        abi: _TvUpdateService.deviceAbi,
        platform: DeviceCapabilities.isTelevision
            ? UpdatePlatform.androidTv
            : UpdatePlatform.android,
      ),
    );
    controller.states.listen((state) {
      if (state.phase == UpdatePhase.failed && state.error != null) {
        AppLogger.log(
          'app_updater state failed: ${state.error}',
          logLevel: LogLevel.warning,
          tag: LogTag.network,
        );
      }
    });
    return controller;
  }

  Future<bool> isAutoUpdateEnabled() => controller.isAutoUpdateEnabled();

  Future<void> setAutoUpdateEnabled(bool enabled) =>
      controller.setAutoUpdateEnabled(enabled);

  /// Called once at startup. Does nothing while the switch is off.
  Future<void> checkOnLaunch() async {
    if (_launchChecked) return;
    _launchChecked = true;
    try {
      if (_isTv) {
        if (!await controller.isAutoUpdateEnabled()) return;
        final info = await _tv.checkNow();
        if (info.updateAvailable && info.phase == 'available') {
          await WatchtowerNotificationService.instance.showAppUpdateAvailable(
            version: info.latestVersion ?? 'Android TV',
            sizeBytes: info.sizeBytes,
            releaseUrl: info.releaseUrl,
            resumeFromBytes: info.partialBytes,
          );
        }
        return;
      }
      await controller.checkOnLaunch();
      // The switch survives restarts, the timer does not: resume the periodic
      // check so the user keeps being told about new builds.
      if (await controller.isAutoUpdateEnabled()) controller.startPeriodic();
    } catch (e) {
      AppLogger.log(
        'app_updater launch check failed: $e',
        logLevel: LogLevel.warning,
        tag: LogTag.network,
      );
    }
  }

  /// Name of the last [UpdatePhase], for the About screen. Null until the
  /// first check ran.
  String? get lastPhaseName => _controller?.state.phase.name;

  /// Every state change, mapped to the plain model used by the UI.
  Stream<UpdateInfoView> get updates =>
      _isTv ? _tv.updates : controller.states.map(_viewOf);

  /// Latest known state, without running a check. Used when the update screen
  /// is opened from a notification while a download is already running.
  UpdateInfoView get current =>
      _isTv ? _tv.current : _viewOf(controller.state);

  UpdateInfoView _viewOf(UpdateState state) {
    final info = state.info;
    final candidate = state.candidate;
    return UpdateInfoView(
      currentVersion: info?.currentVersion ?? '',
      latestVersion: info?.latestVersion ?? candidate?.version,
      releaseNotes: info?.releaseNotes ?? candidate?.releaseNotes,
      sizeBytes: info?.updateSizeBytes ?? candidate?.artifactFor()?.sizeBytes,
      publishedAt: info?.releaseDate ?? candidate?.publishedAt,
      releaseUrl: candidate?.releaseUrl,
      updateAvailable: state.updateAvailable,
      phase: state.phase.name,
      progress: state.progress,
      partialBytes: state.partialBytes,
      error: state.error,
      filePath: state.prepared?.file.path,
    );
  }

  /// Checks immediately, bypassing the switch and the interval.
  Future<UpdateInfoView> checkNow() async {
    AppLogger.log(
      'app_updater: feed=${_isTv ? 'android-tv' : 'android'} '
          'abi=${_tv.assetTag} television=${DeviceCapabilities.isTelevision} '
          'tvBuild=${const String.fromEnvironment('TV_BUILD_SHA').isNotEmpty}',
      logLevel: LogLevel.info,
      tag: LogTag.network,
    );
    if (_isTv) return _tv.checkNow();
    final state = await controller.check(manual: true, force: true);
    return _viewOf(state);
  }

  /// Downloads the candidate found by [checkNow] and reports progress on
  /// [updates]. Resumes from the bytes already received when the previous run
  /// was paused or interrupted.
  Future<UpdateInfoView> downloadNow() async {
    if (_isTv) return _tv.downloadNow();
    final state = await controller.download();
    return _viewOf(state);
  }

  /// Stops the transfer at the next chunk; the file stays resumable.
  void pauseDownload() {
    if (_isTv) {
      _tv.pauseDownload();
      return;
    }
    controller.pauseDownload();
  }

  /// Continues from the byte where [pauseDownload] stopped.
  Future<UpdateInfoView> resumeDownload() async {
    if (_isTv) return _tv.resumeDownload();
    final state = await controller.resumeDownload();
    return _viewOf(state);
  }

  /// Aborts the transfer and deletes the partial file.
  void cancelDownload() {
    if (_isTv) {
      _tv.cancelDownload();
      return;
    }
    controller.cancelDownload();
  }

  /// Installs the downloaded build (silent when the platform allows it).
  ///
  /// Falls back to the file saved by the previous download, so it also works
  /// from a notification after the app was restarted.
  Future<bool> installNow() => _isTv ? _tv.installNow() : controller.install();

  /// APK downloaded and waiting to be installed, if any.
  Future<PreparedUpdate?> pendingUpdate() =>
      _isTv ? _tv.pendingUpdate() : controller.pendingUpdate();

  /// Forgets the downloaded build; the file stays in the update folder.
  Future<void> clearPending() async {
    if (_isTv) {
      _tv.clearPending();
      return;
    }
    await controller.clearPrepared();
  }

  /// Checks and announces the build; nothing is downloaded until the user
  /// accepts it. Kept for callers that only want the notification.
  Future<void> checkAndAnnounce() async {
    await controller.check(manual: true);
  }

  /// Installs the file downloaded by [checkAndDownload].
  Future<bool> installPending() => controller.install();

  /// Recent releases, newest first, for the history section.
  Future<List<UpdateHistoryEntry>> history({int limit = 10}) async {
    final uri = Uri.parse(
      'https://api.github.com/repos/$_owner/$_repo/releases?per_page=$limit',
    );
    try {
      final response = await http.get(
        uri,
        headers: <String, String>{
          'Accept': 'application/vnd.github+json',
          if (_token != null) 'Authorization': 'Bearer $_token',
        },
      );
      if (response.statusCode != 200) return const [];
      final releases = jsonDecode(response.body);
      if (releases is! List) return const [];

      final installed = await controller.currentVersion();
      final entries = <UpdateHistoryEntry>[];
      for (final raw in releases.whereType<Map>()) {
        final release = raw.cast<String, dynamic>();
        if (release['draft'] == true) continue;
        final version = _releaseVersion(release);
        if (version == null) continue;
        entries.add(
          UpdateHistoryEntry(
            version: version,
            publishedAt: DateTime.tryParse(
              release['published_at']?.toString() ?? '',
            ),
            notes: release['body']?.toString(),
            isCurrent: VersionUtils.compare(version, installed) == 0,
          ),
        );
      }
      return entries;
    } catch (_) {
      return const [];
    }
  }

  /// Version of a release: from its tag, else from its asset names
  /// (`android-latest` carries the version in the APK name).
  ///
  /// Only a dotted version counts: the TV rolling release ships
  /// `watchtower-tv-arm64.apk`, and reading `64` out of it put a fake "64"
  /// entry at the top of the history.
  static String? _releaseVersion(Map<String, dynamic> release) {
    final fromTag = VersionUtils.fromFileName(release['tag_name']?.toString());
    if (fromTag != null) return fromTag;
    final assets = (release['assets'] as List?) ?? const [];
    for (final asset in assets.whereType<Map>()) {
      final version = VersionUtils.fromFileName(asset['name']?.toString());
      if (version != null) return version;
    }
    return null;
  }

  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
    await _tvInstance?.dispose();
    _tvInstance = null;
  }
}
