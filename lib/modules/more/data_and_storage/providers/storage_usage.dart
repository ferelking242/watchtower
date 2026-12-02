import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:watchtower/eval/model/m_bridge.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/services/cache_storage_manager.dart';
import 'package:watchtower/router/router.dart';
import 'package:watchtower/utils/extensions/others.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:watchtower/utils/constant.dart';
part 'storage_usage.g.dart';

@riverpod
class TotalChapterCacheSizeState extends _$TotalChapterCacheSizeState {
  @override
  String build() {
    _getTotalDiskSpace().then((value) {
      if (!ref.mounted) return;
      state = value.formattedFileSize();
    });
    return "0.00 B";
  }

  final _storage = StorageProvider();

  Future<void> clearCache({bool showToast = true}) async {
    String? msg;
    try {
      final dir = await _storage.getCacheDirectory('cacheimagemanga');
      await CacheStorageManager.instance.clearDirectory(dir);
      msg = "0.00 B";
    } catch (_) {}
    try {
      await _storage.deleteTmpDirectory();
    } catch (_) {}
    if (msg != null && showToast) {
      state = msg;
      botToast(
        navigatorKey.currentContext?.l10n.cache_cleared ?? "Cache cleared",
      );
    }
  }

  Future<int> _getTotalDiskSpace() async {
    try {
      return await _getdirectorySize(
        await _storage.getCacheDirectory('cacheimagemanga'),
      );
    } catch (_) {}
    return 0;
  }

  Future<int> _getdirectorySize(Directory directory) async {
    try {
      if (await directory.exists()) {
        var total = 0;
        // `lengthSync()` per entry meant one blocking syscall per cached image
        // on the UI isolate: a chapter cache with a few thousand files froze
        // the settings screen while it scrolled. The async read yields between
        // entries, so the cost is identical but the frames keep coming.
        await for (final entity in directory.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File) {
            try {
              total += await entity.length();
            } catch (_) {
              // Deleted between listing and stat — nothing to count.
            }
          }
        }
        return total;
      }
    } catch (_) {}
    return 0;
  }
}

@riverpod
class ClearChapterCacheOnAppLaunchState
    extends _$ClearChapterCacheOnAppLaunchState {
  @override
  bool build() {
    return (isar.settings.getSync(kSettingsId) ?? Settings()).clearChapterCacheOnAppLaunch ?? false;
  }

  void set(bool value) {
    final settings = isar.settings.getSync(kSettingsId);
    state = value;
    isar.writeTxnSync(
      () => isar.settings.putSync(
        settings!
          ..clearChapterCacheOnAppLaunch = value
          ..updatedAt = DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
