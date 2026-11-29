import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/mass_migration/services/mass_migration_service.dart';

void main() {
  test('cleans underscores and adds a short title variant', () {
    final queries = buildMassMigrationQueriesForTitle(
      'Monster Musume_ Everyday Life with Monster Girls',
    );

    expect(
      queries,
      contains('Monster Musume Everyday Life with Monster Girls'),
    );
    expect(queries, contains('Monster Musume'));
  });

  test('tries apostrophe and trailing punctuation variants', () {
    final queries = buildMassMigrationQueriesForTitle(
      "I'm Not a Soccer Genius!",
    );

    expect(queries, contains('Im Not a Soccer Genius'));
    expect(queries, contains('I m Not a Soccer Genius'));
  });

  test('adds prefixes for long titles', () {
    final queries = buildMassMigrationQueriesForTitle(
      "I'll Start by Changing My Husband Through a Plunder Marriage",
    );

    expect(queries, contains('Ill Start by Changing My Husband'));
    expect(queries, contains('Ill Start by Changing'));
  });
}
