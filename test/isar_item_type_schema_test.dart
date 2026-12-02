import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/models/manga.dart';

/// Guards the generated Isar enum maps against a stale `build_runner` output.
///
/// The checked-in `*.g.dart` files predated `ItemType.plugin` and
/// `ItemType.short`, so an installed Short source was written as `6` and read
/// back as `ItemType.manga`. Browse → Short then reported "Aucune source
/// installée" even though the install had succeeded. Regenerating is the real
/// fix; this test fails loudly if a future regeneration is skipped again.
void main() {
  const generated = [
    'lib/models/source.g.dart',
    'lib/models/manga.g.dart',
    'lib/models/category.g.dart',
    'lib/models/history.g.dart',
    'lib/models/track.g.dart',
  ];

  test('ItemType.short keeps its stored index', () {
    expect(ItemType.short.index, 6);
    expect(ItemType.values[6], ItemType.short);
  });

  test('every generated ItemType enum map knows short', () {
    for (final path in generated) {
      final source = File(path).readAsStringSync();
      expect(source, contains("'short': 6"), reason: path);
      expect(source, contains('6: ItemType.short'), reason: path);
    }
  });
}
