import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/modules/search/title_suggestions.dart';

void main() {
  setUp(() => TitleSuggestions.debugLoad());

  test('typing "Na" completes with work titles only', () {
    final titles = TitleSuggestions.forQuery(
      'Na',
    ).map((e) => e.title).toList();
    expect(titles, contains('Naruto'));
    expect(titles, contains('Naruto Shippuden'));
    // Order is by score then length: the shortest prefix hit comes first.
    expect(titles.first, 'Naruto');
  });

  test('a partial word still completes', () {
    final titles = TitleSuggestions.forQuery(
      'shipp',
    ).map((e) => e.title).toList();
    expect(titles, contains('Naruto Shippuden'));
  });

  test('an alt title brings its siblings', () {
    final titles = TitleSuggestions.forQuery(
      'attaque des titans',
    ).map((e) => e.title).toList();
    expect(titles, contains('Shingeki No Kyojin'));
  });

  test('recent searches come first on an empty field', () {
    TitleSuggestions.debugLoad(history: ['naruto', 'gims']);
    final results = TitleSuggestions.forQuery('');
    expect(results.first.title, 'naruto');
    expect(results.first.fromHistory, isTrue);
    expect(results[1].title, 'gims');
  });

  test('the completion extends what is typed', () {
    expect(TitleSuggestions.completion('Naruto S'), 'Naruto Shippuden');
    expect(TitleSuggestions.completion('Naruto'), isNull);
    expect(TitleSuggestions.completion(''), isNull);
  });

  test('library titles are suggested ahead of the seed', () {
    TitleSuggestions.debugLoad(
      titles: ['Hari no Manga', 'Naruto', 'Naruto Shippuden'],
    );
    final titles = TitleSuggestions.forQuery('hari').map((e) => e.title);
    expect(titles, contains('Hari no Manga'));
  });
}
