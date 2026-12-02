import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/local_indexer/engine/indexer_engine.dart';

void main() {
  group('IndexerEngine.isMissingPath', () {
    test('keeps a file that still exists', () async {
      final dir = await Directory.systemTemp.createTemp('watchtower-probe');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/episode.mkv')..writeAsStringSync('x');

      expect(await IndexerEngine.isMissingPath(file.path), isFalse);
    });

    test('drops a file that no longer exists', () async {
      final dir = await Directory.systemTemp.createTemp('watchtower-probe');
      addTearDown(() => dir.delete(recursive: true));

      expect(
        await IndexerEngine.isMissingPath('${dir.path}/gone.mkv'),
        isTrue,
      );
    });

    test('drops a stale MediaStore row', () async {
      expect(
        await IndexerEngine.isMissingPath(
          'content://media/external/video/media/42',
        ),
        isTrue,
      );
    });
  });
}
