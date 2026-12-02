import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_updater/app_updater.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:watchtower/core/config/app_config.dart';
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
  bool _launchChecked = false;

  AppUpdateController get controller => _controller ??= _buildController();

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
            workflow: 'build-release.yml',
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
      options: const AutoUpdateOptions(
        enabledByDefault: false,
        interval: Duration(hours: 6),
        // A check only announces the build; the download starts when the user
        // taps "Télécharger" in the app or on the notification.
        downloadOnLaunch: false,
        installWhenReady: false,
        channel: 'stable',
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
  Stream<UpdateInfoView> get updates => controller.states.map(_viewOf);

  /// Latest known state, without running a check. Used when the update screen
  /// is opened from a notification while a download is already running.
  UpdateInfoView get current => _viewOf(controller.state);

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
    final state = await controller.check(manual: true, force: true);
    return _viewOf(state);
  }

  /// Downloads the candidate found by [checkNow] and reports progress on
  /// [updates]. Resumes from the bytes already received when the previous run
  /// was paused or interrupted.
  Future<UpdateInfoView> downloadNow() async {
    final state = await controller.download();
    return _viewOf(state);
  }

  /// Stops the transfer at the next chunk; the file stays resumable.
  void pauseDownload() => controller.pauseDownload();

  /// Continues from the byte where [pauseDownload] stopped.
  Future<UpdateInfoView> resumeDownload() async {
    final state = await controller.resumeDownload();
    return _viewOf(state);
  }

  /// Aborts the transfer and deletes the partial file.
  void cancelDownload() => controller.cancelDownload();

  /// Installs the downloaded build (silent when the platform allows it).
  ///
  /// Falls back to the file saved by the previous download, so it also works
  /// from a notification after the app was restarted.
  Future<bool> installNow() => controller.install();

  /// APK downloaded and waiting to be installed, if any.
  Future<PreparedUpdate?> pendingUpdate() => controller.pendingUpdate();

  /// Forgets the downloaded build; the file stays in the update folder.
  Future<void> clearPending() => controller.clearPrepared();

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
  }
}
