import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Android TV feed and its release must agree: the workflow is what names
/// the APKs, the updater is what downloads them, and a mismatch leaves a
/// television with a build it cannot install.
void main() {
  final workflow = File('.github/workflows/build-android-tv.yml').readAsStringSync();
  final updater = File(
    'lib/services/app_updater/app_update_service.dart',
  ).readAsStringSync();

  test('both television architectures are built and published', () {
    expect(workflow, contains('arm64-v8a'));
    expect(workflow, contains('armeabi-v7a'));
    // Each APK must record the commit, otherwise the app cannot tell a newer
    // build from the one already installed.
    expect('TV_BUILD_SHA'.allMatches(workflow).length, greaterThanOrEqualTo(1));
    expect(workflow, contains('flutter_target: android-arm64'));
    expect(workflow, contains('flutter_target: android-arm'));
  });

  test('the updater asks for the file named after its own ABI', () {
    for (final tag in ['arm64', 'armv7a']) {
      expect(workflow, contains('watchtower-tv-\${{ matrix.tag }}.apk'));
      expect(updater, contains("'watchtower-tv-\$assetTag.apk'"));
    }
    expect(updater, contains('Abi.androidArm64'));
    expect(updater, contains('Abi.androidArm'));
  });

  test('the TV release is a full release with notes, not a test build', () {
    final publish = workflow.substring(workflow.indexOf('Publish android-tv-latest'));
    expect(publish, isNot(contains('--prerelease')));
    expect(publish, contains('--notes-file'));
    expect(publish, contains('make_latest=false'));
  });
}
