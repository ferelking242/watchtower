import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/more/about/update_page.dart';

void main() {
  test('drops the CI trailer from a release body', () {
    const raw = '''
### 🐛 Corrections

- fix(playback): keep the HLS master

APK Android arm64 construit depuis `main`.

SHA-256 : abc123
Taille : 57770161 octets (exactement — un fichier plus petit est tronqué).

**Comparaison** : https://github.com/o/r/compare/a...b
''';
    final cleaned = cleanReleaseNotes(raw);
    expect(cleaned, contains('### 🐛 Corrections'));
    expect(cleaned, contains('- fix(playback): keep the HLS master'));
    expect(cleaned, isNot(contains('SHA-256')));
    expect(cleaned, isNot(contains('APK Android')));
    expect(cleaned, isNot(contains('Comparaison')));
    expect(cleaned, isNot(contains('Taille :')));
  });

  test('drops the duplicated Nouveautés heading', () {
    final cleaned = cleanReleaseNotes('## Nouveautés\n\n- one change\n');
    expect(cleaned, '- one change');
  });

  test('drops the generated title and build line from history notes', () {
    const raw = '''
# Watchtower 8.1.613

Build automatique depuis `main` — commit `902d1d7` — 2026-11-24.

## ✨ Nouveautés

- feat(reader): screen lock
''';
    final cleaned = cleanReleaseNotes(raw);
    expect(cleaned, startsWith('## ✨ Nouveautés'));
    expect(cleaned, contains('- feat(reader): screen lock'));
    expect(cleaned, isNot(contains('Watchtower 8.1.613')));
    expect(cleaned, isNot(contains('Build automatique')));
  });

  test('returns an empty string for empty notes', () {
    expect(cleanReleaseNotes('  \n '), isEmpty);
  });

  test('a marked-up TV release shows only its changelog', () {
    const raw = '''
## Watchtower Android TV — 23/12/2026 03:59 UTC

APK signé, compilé depuis `main` (commit `27d2e9d`).

<!-- changelog:start -->
### Nouveautés
- fix(tv): installable update for every TV
- feat(settings): two-pane hub on television and desktop
<!-- changelog:end -->

### Téléchargements

| Appareil | Fichier | Taille | SHA-256 |
| TV 64-bit | `watchtower-tv-arm64.apk` | 77 Mo | `abc` |

1. Télécharge l'APK ci-dessus.

SHA: 27d2e9df729256f2cf91baf827aef5bce46cf9ce
''';
    final cleaned = cleanReleaseNotes(raw);
    expect(cleaned, contains('- fix(tv): installable update for every TV'));
    expect(cleaned, contains('two-pane hub'));
    expect(cleaned, isNot(contains('adb install')));
    expect(cleaned, isNot(contains('SHA:')));
    expect(cleaned, isNot(contains('watchtower-tv-arm64.apk')));
    expect(cleaned, isNot(contains('Nouveautés')));
  });

  test('keeps the emoji sections of the release template', () {
    const body = '''
## Watchtower Android TV — 23/12/2026 05:01 UTC

<!-- changelog:start -->
### ✨ Nouveautés
- **tv** · Search page with title suggestions

### ⚙️ Changements
—

### 🧩 Corrections
- **tv** · Show the 10-foot layout on every build

### 📦 Et dans le build précédent — 4e02150 · 23/12/2026
- ✨ **tv** · Readable 10-foot UI
<!-- changelog:end -->

SHA: abcdef123456
''';
    final notes = cleanReleaseNotes(body);
    expect(notes, contains('✨ Nouveautés'));
    expect(notes, contains('🧩 Corrections'));
    expect(notes, contains('Search page with title suggestions'));
    expect(notes, contains('Et dans le build précédent'));
    // Empty sections are placeholders only on GitHub.
    expect(notes, isNot(contains('⚙️ Changements')));
    // The only em dash left is the one inside the history heading.
    expect(notes.split('\n').where((line) => line.trim() == '—'), isEmpty);
    expect(notes, isNot(contains('SHA:')));
  });
}
