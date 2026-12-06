import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/services/http/m_client.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:watchtower/utils/constant.dart';
part 'browse_state_provider.g.dart';

@riverpod
class OnlyIncludePinnedSourceState extends _$OnlyIncludePinnedSourceState {
  @override
  bool build() {
    return (isar.settings.getSync(kSettingsId) ?? Settings()).onlyIncludePinnedSources!;
  }

  void set(bool value) {
    final settings = isar.settings.getSync(kSettingsId);
    state = value;
    isar.writeTxnSync(
      () => isar.settings.putSync(
        settings!
          ..onlyIncludePinnedSources = value
          ..updatedAt = DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

const _kUiPrefsBox = 'ui_prefs';
const _kShowNsfwKey = 'show_nsfw';

Box? get _uiPrefs =>
    Hive.isBoxOpen(_kUiPrefsBox) ? Hive.box(_kUiPrefsBox) : null;

bool _readShowNsfw() {
  final stored = _uiPrefs?.get(_kShowNsfwKey);
  if (stored is bool) return stored;
  // One-time migration from the legacy Isar Settings field. A corrupt Settings
  // record must not hide adult sources, so a failed read falls back to on.
  bool? legacy;
  try {
    legacy = isar.settings.getSync(kSettingsId)?.showNSFW;
  } catch (_) {}
  final value = legacy ?? true;
  try {
    _uiPrefs?.put(_kShowNsfwKey, value);
  } catch (_) {}
  return value;
}

@riverpod
class ShowNSFWState extends _$ShowNSFWState {
  @override
  bool build() => _readShowNsfw();

  void set(bool value) {
    // Hive is the source of truth: it survives a repair or restore of the
    // Isar Settings record, which is what used to turn this switch off on
    // every restart.
    try {
      _uiPrefs?.put(_kShowNsfwKey, value);
    } catch (_) {}
    // Best-effort mirror for backup/sync consumers that still read Settings.
    try {
      final settings = isar.settings.getSync(kSettingsId);
      if (settings != null) {
        isar.writeTxnSync(
          () => isar.settings.putSync(
            settings
              ..showNSFW = value
              ..updatedAt = DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }
    } catch (_) {}
    state = value;
  }
}

const _kWtExtBase =
    'https://raw.githubusercontent.com/ferelking242/watchtower-extensions/main';

List<Repo> _defaultMangaRepos() => [
  Repo(
    name: 'Watchtower Officiel – Manga',
    jsonUrl: '$_kWtExtBase/index/manga.json',
    website: 'https://github.com/ferelking242/watchtower-extensions',
  ),
];

List<Repo> _defaultAnimeRepos() => [
  Repo(
    name: 'Watchtower Officiel – Watch',
    jsonUrl: '$_kWtExtBase/index/watch.json',
    website: 'https://github.com/ferelking242/watchtower-extensions',
  ),
];

List<Repo> _defaultShortRepos() => [
  Repo(
    name: 'Watchtower Officiel – Short',
    jsonUrl: '$_kWtExtBase/index/short.json',
    website: 'https://github.com/ferelking242/watchtower-extensions',
  ),
];

List<Repo> _defaultNovelRepos() => [
  Repo(
    name: 'Watchtower Officiel – Novel',
    jsonUrl: '$_kWtExtBase/index/novel.json',
    website: 'https://github.com/ferelking242/watchtower-extensions',
  ),
];

List<Repo> _defaultGameRepos() => [
  Repo(
    name: 'Watchtower Officiel – Game',
    jsonUrl: '$_kWtExtBase/index/game.json',
    website: 'https://github.com/ferelking242/watchtower-extensions',
  ),
];

List<Repo> _defaultMusicRepos() => [
  Repo(
    name: 'Watchtower Officiel – Music',
    jsonUrl: '$_kWtExtBase/index/music.json',
    website: 'https://github.com/ferelking242/watchtower-extensions',
  ),
];

@riverpod
class ExtensionsRepoState extends _$ExtensionsRepoState {
  @override
  List<Repo> build(ItemType itemType) {
    final settings = (isar.settings.getSync(kSettingsId) ?? Settings());
    final existing = switch (itemType) {
      ItemType.manga => settings.mangaExtensionsRepo,
      ItemType.anime => settings.animeExtensionsRepo,
      ItemType.short => settings.shortExtensionsRepo,
      ItemType.novel => settings.novelExtensionsRepo,
      ItemType.game  => settings.gameExtensionsRepo,
      ItemType.music => settings.musicExtensionsRepo,
      ItemType.plugin => null,
    };
    if (existing != null) return existing;
    final defaults = _defaultsFor(itemType);
    Future.microtask(() => set(defaults));
    return defaults;
  }

  List<Repo> _defaultsFor(ItemType itemType) => switch (itemType) {
    ItemType.manga => _defaultMangaRepos(),
    ItemType.anime => _defaultAnimeRepos(),
    ItemType.short => _defaultShortRepos(),
    ItemType.novel => _defaultNovelRepos(),
    ItemType.game => _defaultGameRepos(),
    ItemType.music => _defaultMusicRepos(),
    ItemType.plugin => <Repo>[],
  };

  /// Puts the built-in repositories back when the list is empty.
  ///
  /// A Mihon restore overwrites the settings blob; an empty repo list then
  /// means "no catalogue at all", and every extension of the backup looks
  /// unpublished ("not published by any repository"). Returns true when a
  /// default list was written.
  bool ensureDefaults() {
    if (state.isNotEmpty) return false;
    final defaults = _defaultsFor(itemType);
    if (defaults.isEmpty) return false;
    set(defaults);
    return true;
  }

  void setVisibility(Repo repo, bool hidden) {
    final value = state.map((e) {
      if (e == repo) {
        e.hidden = hidden;
      }
      return e;
    }).toList();
    set(value);
  }

  void set(List<Repo> value) {
    final settings = (isar.settings.getSync(kSettingsId) ?? Settings());
    state = value;
    isar.writeTxnSync(() {
      final a = switch (itemType) {
        ItemType.manga => isar.settings.putSync(
          settings
            ..mangaExtensionsRepo = value
            ..updatedAt = DateTime.now().millisecondsSinceEpoch,
        ),
        ItemType.anime => isar.settings.putSync(
          settings
            ..animeExtensionsRepo = value
            ..updatedAt = DateTime.now().millisecondsSinceEpoch,
        ),
        ItemType.short => isar.settings.putSync(
          settings
            ..shortExtensionsRepo = value
            ..updatedAt = DateTime.now().millisecondsSinceEpoch,
        ),
        ItemType.novel => isar.settings.putSync(
          settings
            ..novelExtensionsRepo = value
            ..updatedAt = DateTime.now().millisecondsSinceEpoch,
        ),
        ItemType.game => isar.settings.putSync(
          settings
            ..gameExtensionsRepo = value
            ..updatedAt = DateTime.now().millisecondsSinceEpoch,
        ),
        ItemType.music => isar.settings.putSync(
          settings
            ..musicExtensionsRepo = value
            ..updatedAt = DateTime.now().millisecondsSinceEpoch,
        ),
        ItemType.plugin => 0,
      };
      a;
    });
    // Changing repository settings must not implicitly download every index.
    // Repository screens call an explicit refresh when the user requests it;
    // Browse itself only reads already-installed sources from Isar.
  }
}

@riverpod
class AutoUpdateExtensionsState extends _$AutoUpdateExtensionsState {
  @override
  bool build() {
    return (isar.settings.getSync(kSettingsId) ?? Settings()).autoExtensionsUpdates ?? false;
  }

  void set(bool value) {
    final settings = isar.settings.getSync(kSettingsId);
    state = value;
    isar.writeTxnSync(
      () => isar.settings.putSync(
        settings!
          ..autoExtensionsUpdates = value
          ..updatedAt = DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

@riverpod
class CheckForExtensionsUpdateState extends _$CheckForExtensionsUpdateState {
  @override
  bool build() {
    return (isar.settings.getSync(kSettingsId) ?? Settings()).checkForExtensionUpdates ?? true;
  }

  void set(bool value) {
    final settings = isar.settings.getSync(kSettingsId);
    state = value;
    isar.writeTxnSync(
      () => isar.settings.putSync(
        settings!
          ..checkForExtensionUpdates = value
          ..updatedAt = DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

@riverpod
Future<Repo?> getRepoInfos(Ref ref, {required String jsonUrl}) async {
  final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});

  Map<String, dynamic> infos = {};
  final match = RegExp(r'^(.*)/[^/]+\.json$').firstMatch(jsonUrl);

  final res = await http.get(Uri.parse(jsonUrl));
  if (!_checkValidUrl(res)) {
    return null;
  }

  if (match != null) {
    String url = match.group(1)!;
    final res = await http.get(Uri.parse("$url/repo.json"));
    if (res.statusCode == 200) {
      infos.addAll(jsonDecode(res.body));
    }
  }

  infos["jsonUrl"] = jsonUrl;
  return Repo.fromJson(infos);
}

bool _checkValidUrl(Response res) {
  try {
    final sourceList = (jsonDecode(res.body) as List).map(
      (e) => Source.fromJson(e),
    );
    if (sourceList.firstOrNull?.name == null) {
      return false;
    }
  } catch (err) {
    return false;
  }
  return true;
}

/// Always false — scanning state stub, reserved for future use.
/// Consumed by [_ScanStatusBar] in sources_screen.dart (currently no-op).
final extensionScanningProvider = Provider<bool>((ref) => false);

