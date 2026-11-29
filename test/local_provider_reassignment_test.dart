import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:watchtower/modules/library/services/local_provider_reassignment.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('watchtower_reassign_');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('moves a series folder to the extension directory', () async {
    final source = Directory(p.join(root.path, 'download', 'local', 'Series'));
    await Directory(p.join(source.path, 'Episode 1')).create(recursive: true);
    await File(
      p.join(source.path, 'Episode 1', '001.jpg'),
    ).writeAsString('page');
    await File(p.join(source.path, 'episode 2.mp4')).writeAsString('video');

    final target = Directory(
      p.join(root.path, 'download', 'Source (FR)', 'Series'),
    );
    await moveSeriesFolder(source, target);

    expect(await source.exists(), isFalse);
    expect(
      await File(p.join(target.path, 'Episode 1', '001.jpg')).readAsString(),
      'page',
    );
    expect(
      await File(p.join(target.path, 'episode 2.mp4')).readAsString(),
      'video',
    );
  });

  test('merges into an existing extension folder', () async {
    final source = Directory(p.join(root.path, 'download', 'local', 'Series'));
    await source.create(recursive: true);
    await File(p.join(source.path, 'episode 1.mp4')).writeAsString('new');

    final target = Directory(
      p.join(root.path, 'download', 'Source (FR)', 'Series'),
    );
    await target.create(recursive: true);
    await File(p.join(target.path, 'poster.jpg')).writeAsString('poster');

    await moveSeriesFolder(source, target);

    expect(await source.exists(), isFalse);
    expect(
      await File(p.join(target.path, 'poster.jpg')).readAsString(),
      'poster',
    );
    expect(
      await File(p.join(target.path, 'episode 1.mp4')).readAsString(),
      'new',
    );
  });

  test('does nothing when source and target are the same folder', () async {
    final source = Directory(p.join(root.path, 'Series'));
    await source.create(recursive: true);
    await File(p.join(source.path, 'episode 1.mp4')).writeAsString('video');

    await moveSeriesFolder(source, source);

    expect(
      await File(p.join(source.path, 'episode 1.mp4')).readAsString(),
      'video',
    );
  });
}
