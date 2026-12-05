import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';

/// Steps a restore walks through, in execution order.
enum RestorePhase {
  idle,
  reading,
  parsing,
  applying,
  extensions,
  migrating,
  finished,
  failed,
}

/// An extension the backup references but that is not installed locally.
///
/// [catalogueId] is set when the current repositories still list an extension
/// with the same name, which makes it installable; otherwise the extension is
/// only reported to the user (with a copyable list) because no source can be
/// found for it.
class RestoreMissingExtension {
  const RestoreMissingExtension({
    required this.name,
    required this.lang,
    this.catalogueId,
    this.repoName,
  });

  final String name;
  final String lang;
  final int? catalogueId;
  final String? repoName;

  bool get installable => catalogueId != null;

  String get label => lang.isEmpty ? name : '$name ($lang)';
}

/// Live state of the current restore, shared by the notification and the
/// in-app progress box.
class RestoreProgressState {
  const RestoreProgressState({
    this.phase = RestorePhase.idle,
    this.done = 0,
    this.total = 0,
    this.detail,
    this.missing = const [],
    this.report,
    this.error,
  });

  final RestorePhase phase;
  final int done;
  final int total;

  /// Free-form label for the current step (already localised).
  final String? detail;

  /// Extensions the backup asked for that are not installed.
  final List<RestoreMissingExtension> missing;

  /// Final summary, set once the restore and its repair pass are done.
  final RestoreReport? report;

  final String? error;

  bool get isRunning =>
      phase != RestorePhase.idle &&
      phase != RestorePhase.finished &&
      phase != RestorePhase.failed;

  bool get isFinished => phase == RestorePhase.finished;
  bool get isFailed => phase == RestorePhase.failed;

  /// `null` while the total is unknown (indeterminate bar).
  double? get fraction {
    if (total <= 0) return null;
    return (done / total).clamp(0.0, 1.0);
  }

  RestoreProgressState copyWith({
    RestorePhase? phase,
    int? done,
    int? total,
    String? detail,
    List<RestoreMissingExtension>? missing,
    RestoreReport? report,
    String? error,
    bool clearDetail = false,
    bool clearError = false,
  }) {
    return RestoreProgressState(
      phase: phase ?? this.phase,
      done: done ?? this.done,
      total: total ?? this.total,
      detail: clearDetail ? null : (detail ?? this.detail),
      missing: missing ?? this.missing,
      report: report ?? this.report,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class RestoreProgressNotifier extends Notifier<RestoreProgressState> {
  @override
  RestoreProgressState build() => const RestoreProgressState();

  void start() {
    state = const RestoreProgressState(
      phase: RestorePhase.reading,
      detail: null,
    );
  }

  void phase(RestorePhase phase, {String? detail}) {
    state = state.copyWith(phase: phase, detail: detail);
  }

  void progress({
    RestorePhase? phase,
    required int done,
    required int total,
    String? detail,
  }) {
    state = state.copyWith(
      phase: phase ?? state.phase,
      done: done,
      total: total,
      detail: detail,
    );
  }

  void setMissing(List<RestoreMissingExtension> missing) {
    state = state.copyWith(missing: missing);
  }

  void finish({RestoreReport? report}) {
    state = state.copyWith(
      phase: RestorePhase.finished,
      done: state.total,
      report: report,
      detail: null,
    );
  }

  void fail(String error) {
    state = state.copyWith(
      phase: RestorePhase.failed,
      error: error,
      detail: null,
    );
  }

  void reset() {
    state = const RestoreProgressState();
  }
}

final restoreProgressProvider =
    NotifierProvider<RestoreProgressNotifier, RestoreProgressState>(
      RestoreProgressNotifier.new,
    );

/// Compares a Mihon/Tachiyomi source name with a catalogue name.
///
/// Mihon stores the extension name verbatim, while Watchtower's catalogue
/// spelling can differ in case, accents, spaces or punctuation ("Hari Manga"
/// vs "Harimanga"). Normalising both sides is what lets a restored entry find
/// its extension instead of falling back to "Unknown".
bool mihonSourceNamesMatch(String a, String b) =>
    normalizeSourceName(a) == normalizeSourceName(b);

/// Lowercase, accent-free, alphanumeric-only form of a source name.
String normalizeSourceName(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[àáâãäå]'), 'a')
    .replaceAll(RegExp('[èéêë]'), 'e')
    .replaceAll(RegExp('[ìíîï]'), 'i')
    .replaceAll(RegExp('[òóôõö]'), 'o')
    .replaceAll(RegExp('[ùúûü]'), 'u')
    .replaceAll(RegExp('[ç]'), 'c')
    .replaceAll(RegExp('[^a-z0-9]+'), '');
