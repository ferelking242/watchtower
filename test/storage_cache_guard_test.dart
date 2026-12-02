import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/providers/storage_provider.dart';

void main() {
  test('cache paths are not treated as user data', () {
    expect(
      StorageProvider.isProtectedDataPath(
        '/data/user/0/com.watchtower.app/cache/cacheimagemanga',
      ),
      isFalse,
    );
    expect(
      StorageProvider.isProtectedDataPath('/tmp/watchtower/cacheimagecover'),
      isFalse,
    );
  });

  test('database, Hive root and backup folders are protected', () {
    expect(
      StorageProvider.isProtectedDataPath(
        '/data/user/0/com.watchtower.app/app_flutter',
      ),
      isTrue,
    );
    expect(
      StorageProvider.isProtectedDataPath('/storage/emulated/0/watchtower'),
      isTrue,
    );
    expect(
      StorageProvider.isProtectedDataPath('/tmp/watchtower/databases'),
      isTrue,
    );
    expect(
      StorageProvider.isProtectedDataPath(
        '/tmp/watchtower/databases/watchtowerDb.isar',
      ),
      isTrue,
    );
    expect(
      StorageProvider.isProtectedDataPath('/tmp/watchtower/.backup'),
      isTrue,
    );
  });
}
