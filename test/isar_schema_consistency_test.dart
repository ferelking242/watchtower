import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Isar core lays a collection out in the order of its property **names**
/// and returns the offsets in that order, while the generated code indexes them
/// by property **id**. Ids therefore have to follow the alphabetical order of
/// the names; any other numbering silently shifts every field on write.
///
/// `Download` shipped with ids in declaration order, so every stored row decoded
/// as a permutation of itself (`succeeded` read back as `downloadedBytes`,
/// `title` as `null`) and the download queue threw `RangeError (end)` on every
/// read. This test keeps a hand-edited schema from reaching a build again.
void main() {
  // Same bug, not fixed yet: fixing a schema relayouts the rows already on
  // disk, so these two need their own migration. `Source` covers the extension
  // UI layout fields, `LocalIndexedItem` the local indexer audio metadata.
  const knownBroken = {
    'lib/models/source.g.dart',
    'lib/local_indexer/models/local_indexed_item.g.dart',
  };

  test('generated Isar schemas number their properties alphabetically', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.g.dart'))
        .toList();

    final failures = <String>[];
    var checked = 0;

    for (final file in files) {
      if (knownBroken.contains(file.path)) continue;
      final source = file.readAsStringSync();
      for (final block in _propertyBlocks(source)) {
        final properties = [
          for (final match in _propertyPattern.allMatches(block))
            (name: match.group(1)!, id: int.parse(match.group(2)!)),
        ]..sort((a, b) => a.name.compareTo(b.name));
        if (properties.isEmpty) continue;
        checked++;

        final wrong = [
          for (var i = 0; i < properties.length; i++)
            if (properties[i].id != i)
              '${properties[i].name}=${properties[i].id} (expected $i)',
        ];
        if (wrong.isNotEmpty) {
          failures.add('${file.path}: ${wrong.join(', ')}');
        }
      }
    }

    expect(checked, greaterThan(20), reason: 'no schemas were inspected');
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}

final _propertyPattern = RegExp(r"r'(\w+)': PropertySchema\(\s*id: (\d+),");

/// Every `properties: { ... }` literal, one per collection and embedded schema.
Iterable<String> _propertyBlocks(String source) sync* {
  var index = 0;
  while (true) {
    final start = source.indexOf('properties: {', index);
    if (start < 0) return;
    final end = source.indexOf('\n  },', start);
    if (end < 0) return;
    yield source.substring(start, end);
    index = end + 1;
  }
}
