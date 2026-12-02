import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/services/app_updater/update_models.dart';

void main() {
  test('a partial transfer offers a resume action', () {
    const view = UpdateInfoView(
      currentVersion: '8.1.169',
      latestVersion: '8.1.1122',
      updateAvailable: true,
      phase: 'available',
      sizeBytes: 8192,
      partialBytes: 4096,
    );

    expect(view.canResume, isTrue);
  });

  test('a running transfer and a downloaded build do not offer resume', () {
    const downloading = UpdateInfoView(
      currentVersion: '8.1.169',
      phase: 'downloading',
      sizeBytes: 8192,
      partialBytes: 4096,
    );
    const ready = UpdateInfoView(
      currentVersion: '8.1.169',
      phase: 'readyToInstall',
      sizeBytes: 8192,
      partialBytes: 4096,
    );
    const fresh = UpdateInfoView(
      currentVersion: '8.1.169',
      phase: 'available',
      sizeBytes: 8192,
    );

    expect(downloading.canResume, isFalse);
    expect(ready.canResume, isFalse);
    expect(fresh.canResume, isFalse);
  });

  test('cancelling a paused transfer clears the resume state', () {
    const paused = UpdateInfoView(
      currentVersion: '8.1.169',
      phase: 'paused',
      sizeBytes: 8192,
      partialBytes: 4096,
    );

    final cancelled = paused.copyWith(phase: 'available', partialBytes: 0);

    expect(cancelled.canResume, isFalse);
    expect(cancelled.partialBytes, 0);
  });
}
