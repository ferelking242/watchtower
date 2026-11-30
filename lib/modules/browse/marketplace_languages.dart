import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/catalog_taxonomy.dart';
import 'package:watchtower/providers/l10n_providers.dart';

/// Sentinel stored in the selection when the user asked for every language.
///
/// The selection is a set of canonical language tags (`french`, `english`…).
/// An **empty** set is not "nothing": it means "follow the device language",
/// which is the default and the reason a French user does not see Brazilian
/// extensions on first launch.
const String kMarketplaceAllLanguages = '*';

/// Language preference for the Marketplace catalogue.
///
/// Stored in SharedPreferences rather than the Isar `Settings` row: adding a
/// field there needs a build_runner pass, and this is a UI preference the
/// catalogue can read before the database opens.
class MarketplaceLanguageNotifier extends Notifier<Set<String>> {
  static const _kKey = 'marketplace_languages';

  @override
  Set<String> build() {
    _load();
    return const {};
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_kKey);
      if (saved == null) return;
      final next = saved.toSet();
      if (next.isNotEmpty && !setEquals(next, state)) state = next;
    } catch (_) {
      // A missing preference is the documented default, never an error.
    }
  }

  /// Replaces the whole selection. Empty means "device language".
  Future<void> set(Set<String> languages) async {
    state = Set.unmodifiable(languages);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (languages.isEmpty) {
        await prefs.remove(_kKey);
      } else {
        await prefs.setStringList(_kKey, languages.toList());
      }
    } catch (_) {}
  }

  /// Adds or removes one language, leaving the "all" sentinel alone.
  Future<void> toggle(String language) async {
    if (state.contains(kMarketplaceAllLanguages)) {
      return set({language});
    }
    final next = {...state};
    if (!next.remove(language)) next.add(language);
    await set(next);
  }

  Future<void> selectAll() => set({kMarketplaceAllLanguages});

  Future<void> followDevice() => set(const {});
}

final marketplaceLanguageFilterProvider =
    NotifierProvider<MarketplaceLanguageNotifier, Set<String>>(
      MarketplaceLanguageNotifier.new,
    );

/// Canonical language tags the catalogue is allowed to show.
///
/// An empty result means "no language filter" — the user asked for every
/// language, or the device language is not in the vocabulary and filtering on
/// it would hide the whole catalogue.
Set<String> effectiveMarketplaceLanguages(Set<String> selection, Locale? locale) {
  if (selection.contains(kMarketplaceAllLanguages)) return const {};
  if (selection.isNotEmpty) return selection;
  final tag = CatalogTaxonomy.languageTagFor(locale?.languageCode ?? '');
  return tag == null ? const {} : {tag};
}

/// True when an entry may be listed under [allowed].
///
/// Multilingual entries always pass: a source that declares "all languages"
/// serves the user's language too. An entry that declares no known language is
/// kept as well, because hiding it would be a guess about its content.
bool marketplaceEntryMatchesLanguages(
  Iterable<String> declaredCodes,
  Set<String> allowed,
) {
  if (allowed.isEmpty) return true;
  if (allowed.contains('multilingual')) return true;
  final tags = <String>{};
  for (final code in declaredCodes) {
    final tag = CatalogTaxonomy.languageTagFor(code);
    if (tag != null) tags.add(tag);
  }
  if (tags.isEmpty) return true;
  if (tags.contains('multilingual')) return true;
  return tags.any(allowed.contains);
}

/// Canonical language tags present in a catalogue, in vocabulary order.
///
/// Vocabulary order (not alphabetical) keeps the picker stable between runs and
/// puts the most common languages first, matching the tag order the cards use.
List<String> catalogueLanguageTags(Iterable<Iterable<String>> declared) {
  final present = <String>{};
  for (final codes in declared) {
    for (final code in codes) {
      final tag = CatalogTaxonomy.languageTagFor(code);
      if (tag != null) present.add(tag);
    }
  }
  return CatalogTaxonomy.languageTags
      .where(present.contains)
      .toList(growable: false);
}

/// One-line description of a selection, for the settings row.
String describeMarketplaceLanguages(
  Set<String> selection,
  Locale? locale,
  String Function(String tag) nameOf,
) {
  if (selection.contains(kMarketplaceAllLanguages)) return '*';
  if (selection.isEmpty) {
    final tag = CatalogTaxonomy.languageTagFor(locale?.languageCode ?? '');
    return tag == null ? '' : nameOf(tag);
  }
  final names = selection.map(nameOf).toList()..sort();
  return names.join(', ');
}

/// Flag emoji for a canonical language tag.
String marketplaceLanguageFlag(String tag) {
  const flags = <String, String>{
    'multilingual': '\u{1F310}',
    'french': '\u{1F1EB}\u{1F1F7}',
    'english': '\u{1F1EC}\u{1F1E7}',
    'spanish': '\u{1F1EA}\u{1F1F8}',
    'german': '\u{1F1E9}\u{1F1EA}',
    'italian': '\u{1F1EE}\u{1F1F9}',
    'portuguese': '\u{1F1E7}\u{1F1F7}',
    'japanese': '\u{1F1EF}\u{1F1F5}',
    'korean': '\u{1F1F0}\u{1F1F7}',
    'chinese': '\u{1F1E8}\u{1F1F3}',
    'arabic': '\u{1F1F8}\u{1F1E6}',
    'russian': '\u{1F1F7}\u{1F1FA}',
    'turkish': '\u{1F1F9}\u{1F1F7}',
    'thai': '\u{1F1F9}\u{1F1ED}',
    'indonesian': '\u{1F1EE}\u{1F1E9}',
    'hindi': '\u{1F1EE}\u{1F1F3}',
    'vietnamese': '\u{1F1FB}\u{1F1F3}',
    'polish': '\u{1F1F5}\u{1F1F1}',
    'dutch': '\u{1F1F3}\u{1F1F1}',
  };
  return flags[tag] ?? '\u{1F5FA}';
}

/// Display name for a canonical language tag, in the language itself.
String marketplaceLanguageName(String tag) {
  const names = <String, String>{
    'multilingual': 'Multilingual',
    'french': 'Fran\u00e7ais',
    'english': 'English',
    'spanish': 'Espa\u00f1ol',
    'german': 'Deutsch',
    'italian': 'Italiano',
    'portuguese': 'Portugu\u00eas',
    'japanese': '\u65e5\u672c\u8a9e',
    'korean': '\ud55c\uad6d\uc5b4',
    'chinese': '\u4e2d\u6587',
    'arabic': '\u0639\u0631\u0628\u064a',
    'russian': '\u0420\u0443\u0441\u0441\u043a\u0438\u0439',
    'turkish': 'T\u00fcrk\u00e7e',
    'thai': '\u0e20\u0e32\u0e29\u0e32\u0e44\u0e17\u0e22',
    'indonesian': 'Bahasa Indonesia',
    'hindi': '\u0939\u093f\u0928\u094d\u0926\u0940',
    'vietnamese': 'Ti\u1ebfng Vi\u1ec7t',
    'polish': 'Polski',
    'dutch': 'Nederlands',
  };
  return names[tag] ?? tag;
}

/// Bottom sheet where the user picks which languages the catalogue shows.
///
/// Default is "device language" — one tap away, and the only state that is not
/// persisted, so a fresh install always starts there. Selecting several
/// languages at once is the point: a user who wants French *and* English ticks
/// both.
class MarketplaceLanguageSheet extends ConsumerWidget {
  /// Canonical language tags present in the current catalogue, in vocabulary
  /// order. The device language is always offered even when the catalogue has
  /// nothing in it yet, so the default is visible.
  final List<String> available;

  const MarketplaceLanguageSheet({super.key, required this.available});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final selection = ref.watch(marketplaceLanguageFilterProvider);
    final notifier = ref.read(marketplaceLanguageFilterProvider.notifier);
    final deviceTag = CatalogTaxonomy.languageTagFor(
      Localizations.localeOf(context).languageCode,
    );
    final all = selection.contains(kMarketplaceAllLanguages);
    final languages = <String>[
      if (deviceTag != null && !available.contains(deviceTag)) deviceTag,
      ...available,
    ];

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
            child: Row(
              children: [
                Icon(Broken.global, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.marketplace_languages_title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Broken.close_circle, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              l10n.marketplace_languages_hint,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                CheckboxListTile(
                  value: selection.isEmpty,
                  onChanged: (_) => notifier.followDevice(),
                  secondary: const Icon(Broken.mobile, size: 20),
                  title: Text(l10n.marketplace_languages_device),
                  subtitle: deviceTag == null
                      ? null
                      : Text(
                          '${marketplaceLanguageFlag(deviceTag)} '
                          '${marketplaceLanguageName(deviceTag)}',
                        ),
                ),
                CheckboxListTile(
                  value: all,
                  onChanged: (_) => notifier.selectAll(),
                  secondary: const Icon(Broken.global, size: 20),
                  title: Text(l10n.marketplace_languages_all),
                ),
                const Divider(height: 1),
                for (final tag in languages)
                  CheckboxListTile(
                    value: all || selection.contains(tag),
                    onChanged: all
                        ? (_) => notifier.set({tag})
                        : (_) => notifier.toggle(tag),
                    secondary: Text(
                      marketplaceLanguageFlag(tag),
                      style: const TextStyle(fontSize: 18),
                    ),
                    title: Text(marketplaceLanguageName(tag)),
                    subtitle: tag == deviceTag
                        ? Text(
                            l10n.marketplace_languages_device_badge,
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.primary,
                            ),
                          )
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
