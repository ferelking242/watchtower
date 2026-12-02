/// Plain data handed to the update UI.
///
/// Screens never import `app_updater`: the package reads files and installs
/// native packages, so it is not compiled for the web target. These models
/// keep the same shape on both targets.
class UpdateInfoView {
  const UpdateInfoView({
    required this.currentVersion,
    this.latestVersion,
    this.releaseNotes,
    this.sizeBytes,
    this.publishedAt,
    this.releaseUrl,
    this.updateAvailable = false,
    this.phase = 'idle',
    this.progress,
    this.partialBytes = 0,
    this.error,
    this.filePath,
  });

  final String currentVersion;
  final String? latestVersion;
  final String? releaseNotes;
  final int? sizeBytes;
  final DateTime? publishedAt;

  /// Web page of the release on the code host, when the source exposes it.
  final String? releaseUrl;
  final bool updateAvailable;

  /// `idle`, `checking`, `available`, `downloading`, `paused`,
  /// `readyToInstall`, `installing`, `installed`, `upToDate` or `failed`.
  final String phase;

  /// 0..1 while downloading.
  final double? progress;

  /// Bytes already on disk from an interrupted transfer; the next download
  /// continues from there instead of starting over.
  final int partialBytes;
  final Object? error;

  /// APK already downloaded and waiting to be installed, when the package
  /// remembered one.
  final String? filePath;

  bool get isDownloading => phase == 'downloading';

  /// A transfer was interrupted and can continue where it stopped.
  bool get canResume => partialBytes > 0 && !isDownloading && !isReady;
  bool get isChecking => phase == 'checking';
  bool get isPaused => phase == 'paused';
  bool get isReady => phase == 'readyToInstall' || phase == 'installed';

  /// A transfer is running or waiting to be resumed.
  bool get isTransferring => isDownloading || isPaused;

  UpdateInfoView copyWith({
    String? currentVersion,
    String? latestVersion,
    String? releaseNotes,
    int? sizeBytes,
    DateTime? publishedAt,
    String? releaseUrl,
    bool? updateAvailable,
    String? phase,
    double? progress,
    int? partialBytes,
    Object? error,
    String? filePath,
  }) {
    return UpdateInfoView(
      currentVersion: currentVersion ?? this.currentVersion,
      latestVersion: latestVersion ?? this.latestVersion,
      releaseNotes: releaseNotes ?? this.releaseNotes,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      publishedAt: publishedAt ?? this.publishedAt,
      releaseUrl: releaseUrl ?? this.releaseUrl,
      updateAvailable: updateAvailable ?? this.updateAvailable,
      phase: phase ?? this.phase,
      progress: progress ?? this.progress,
      partialBytes: partialBytes ?? this.partialBytes,
      error: error ?? this.error,
      filePath: filePath ?? this.filePath,
    );
  }
}

/// One past release, shown in the history section of the update page.
class UpdateHistoryEntry {
  const UpdateHistoryEntry({
    required this.version,
    this.publishedAt,
    this.notes,
    this.isCurrent = false,
  });

  final String version;
  final DateTime? publishedAt;
  final String? notes;
  final bool isCurrent;
}
