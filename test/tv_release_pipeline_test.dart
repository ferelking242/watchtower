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

  // The feed serves televisions with a 32-bit userspace only: one Gradle leg.
  test('a single 32-bit television APK is built and published', () {
    expect(workflow, contains('armeabi-v7a'));
    expect(workflow, isNot(contains('flutter_target: android-arm64')));
    expect(workflow, isNot(contains('rust_target: aarch64-linux-android')));
    // The APK must record the commit, otherwise the app cannot tell a newer
    // build from the one already installed.
    expect('TV_BUILD_SHA'.allMatches(workflow).length, greaterThanOrEqualTo(1));
    expect(workflow, contains('flutter_target: android-arm'));
    expect(workflow, contains('watchtower-tv-\${{ matrix.tag }}.apk'));
  });

  test('the updater asks for the file named after its own ABI', () {
    expect(updater, contains("'watchtower-tv-\$assetTag.apk'"));
    expect(updater, contains('Abi.androidArm'));
    // A 64-bit television used to get its own APK; it now falls back to the
    // armv7 file instead of finding nothing.
    expect(updater, contains("'watchtower-tv-armv7a.apk'"));
  });

  test('the TV release is a full release with notes, not a test build', () {
    final publish = workflow.substring(workflow.indexOf('Publish android-tv-latest'));
    expect(publish, isNot(contains('--prerelease')));
    expect(publish, contains('--notes-file'));
    expect(publish, contains('make_latest=false'));
  });
}
