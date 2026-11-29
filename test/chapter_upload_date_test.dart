import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/utils/date.dart';

void main() {
  group('parseExtensionDate', () {
    test('accepts epoch milliseconds', () {
      expect(parseExtensionDate('1700000000000')!.year, 2023);
    });

    test('accepts epoch seconds', () {
      expect(parseExtensionDate('1700000000')!.year, 2023);
    });

    test('accepts an ISO date', () {
      final date = parseExtensionDate('2020-11-30')!;
      expect([date.year, date.month, date.day], [2020, 11, 30]);
    });

    test('accepts a day-first date', () {
      final date = parseExtensionDate('30/11/2020')!;
      expect([date.year, date.month, date.day], [2020, 11, 30]);
    });

    test('leaves site-formatted text unparsed', () {
      expect(parseExtensionDate('2 jours'), isNull);
      expect(parseExtensionDate('hier'), isNull);
    });

    test('returns null for empty or invalid input', () {
      expect(parseExtensionDate(null), isNull);
      expect(parseExtensionDate('  '), isNull);
      expect(parseExtensionDate('abc'), isNull);
    });
  });
}
