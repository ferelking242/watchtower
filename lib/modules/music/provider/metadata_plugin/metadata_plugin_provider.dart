import 'package:watchtower/modules/music/collections/riverpod_compat.dart';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:watchtower/modules/music/models/database/database.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/provider/database/database.dart';
import 'package:watchtower/modules/music/provider/youtube_engine/youtube_engine.dart';
import 'package:watchtower/modules/music/services/dio/dio.dart';
import 'package:watchtower/modules/music/services/logger/logger.dart';
import 'package:watchtower/modules/music/services/metadata/errors/exceptions.dart';
import 'package:watchtower/modules/music/services/metadata/metadata.dart';
import 'package:watchtower/modules/music/utils/service_utils.dart';
import 'package:archive/archive.dart';
import 'package:pub_semver/pub_semver.dart';

final allowedDomainsRegex = RegExp(
  r"^(https?:\/\/)?(www\.)?(github\.com|codeberg\.org)\/.+",
);

class MetadataPluginState {
  final List<PluginConfiguration> plugins;
  final int defaultMetadataPlugin;
  final int defaultAudioSourcePlugin;

  const MetadataPluginState({
    this.plugins = const [],
    this.defaultMetadataPlugin = -1,
    this.defaultAudioSourcePlugin = -1,
  });

  PluginConfiguration? get defaultMetadataPluginConfig {
    if (defaultMetadataPlugin < 0 || defaultMetadataPlugin >= plugins.length) {
      return null;
    }
    return plugins[defaultMetadataPlugin];
  }

  PluginConfiguration? get defaultAudioSourcePluginConfig {
    if (defaultAudioSourcePlugin < 0 ||
        defaultAudioSourcePlugin >= plugins.length) {
      return null;
    }
    return plugins[defaultAudioSourcePlugin];
  }

  factory MetadataPluginState.fromJson(Map<String, dynamic> json) {
    return MetadataPluginState(
      plugins: (json["plugins"] as List<dynamic>)
          .map((e) => PluginConfiguration.fromJson(e))
          .toList(),
      defaultMetadataPlugin: json["default_metadata_plugin"] ?? -1,
      defaultAudioSourcePlugin: json['default_audio_source_plugin'] ?? -1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "plugins": plugins.map((e) => e.toJson()).toList(),
      "default_metadata_plugin": defaultMetadataPlugin,
      "default_audio_source_plugin": defaultAudioSourcePlugin,
    };
  }

  MetadataPluginState copyWith({
    List<PluginConfiguration>? plugins,
    int? defaultMetadataPlugin,
    int? defaultAudioSourcePlugin,
  }) {
    return MetadataPluginState(
      plugins: plugins ?? this.plugins,
      defaultMetadataPlugin:
          defaultMetadataPlugin ?? this.defaultMetadataPlugin,
      defaultAudioSourcePlugin:
          defaultAudioSourcePlugin ?? this.defaultAudioSourcePlugin,
    );
  }
}

class _PluginEntry {
  const _PluginEntry({
    required this.config,
    required this.selectedForMetadata,
    required this.selectedForAudioSource,
  });

  final PluginConfiguration config;
  final bool selectedForMetadata;
  final bool selectedForAudioSource;
}

class MetadataPluginNotifier extends AsyncNotifier<MetadataPluginState> {
  AppDatabase get database => ref.read(databaseProvider);

  @override
  build() async {
    final database = ref.watch(databaseProvider);

    // Run bundled-plugin installation first, BEFORE subscribing to changes,
    // so the subscription callback never fires with intermediate data that
    // overwrites the correct default selection.
    final plugins = await database.pluginsTable.select().get();
    var pluginState = await toStatePlugins(plugins);
    await _loadDefaultPlugins(pluginState);

    // Now subscribe — only future DB mutations will update state.
    // Use asyncMap to serialize: setDefaultMetadataPlugin does two DB writes
    // (clear all → set target). A plain async listener races: the first
    // event (no-default) can overwrite the second (correct-default).
    final subscription = database.pluginsTable
        .select()
        .watch()
        .asyncMap((event) => toStatePlugins(event))
        .listen((newState) {
          state = AsyncValue.data(newState);
        });
    ref.onDispose(() => subscription.cancel());

    // Re-read so the returned state reflects any bundled-plugin inserts.
    final pluginsAfter = await database.pluginsTable.select().get();
    return await toStatePlugins(pluginsAfter);
  }

  static bool _isLegacyYoutubeMusic(PluginConfiguration config) {
    if (config.name.toLowerCase() != 'youtube music') return false;
    try {
      return Version.parse(config.version).major == 0;
    } catch (_) {
      return false;
    }
  }

  Future<MetadataPluginState> toStatePlugins(
    List<PluginsTableData> plugins,
  ) async {
    final entries = <_PluginEntry>[];

    for (final plugin in plugins) {
      final pluginConfig = PluginConfiguration(
        name: plugin.name,
        author: plugin.author,
        description: plugin.description,
        version: plugin.version,
        entryPoint: plugin.entryPoint,
        pluginApiVersion: plugin.pluginApiVersion,
        repository: plugin.repository,
        apis: plugin.apis
            .map(
              (e) => PluginApis.values.firstWhereOrNull((api) => api.name == e),
            )
            .nonNulls
            .toList(),
        abilities: plugin.abilities
            .map(
              (e) => PluginAbilities.values.firstWhereOrNull(
                (ability) => ability.name == e,
              ),
            )
            .nonNulls
            .toList(),
      );

      final pluginExtractionDir = await _getPluginExtractionDir(pluginConfig);
      final pluginJsonFile = File(
        join(pluginExtractionDir.path, "plugin.json"),
      );
      final pluginBinaryFile = File(
        join(pluginExtractionDir.path, "plugin.out"),
      );

      if (!await pluginExtractionDir.exists() ||
          !await pluginJsonFile.exists() ||
          !await pluginBinaryFile.exists()) {
        // Delete the plugin entry from DB if the plugin files are not there.
        await database.pluginsTable.deleteOne(plugin);
        continue;
      }

      // Purge stub/marker plugins (e.g. placeholders published in the
      // marketplace repo whose plugin.out is a "WTPLUG_STUB" marker, not real
      // Hetu bytecode). Keeping them would poison the default selection and
      // every load attempt would fail with "plugin bytecode is invalid".
      final binaryBytes = await pluginBinaryFile.readAsBytes();
      final isStub =
          binaryBytes.length < 100 ||
          (binaryBytes.length >= 11 &&
              String.fromCharCodes(binaryBytes.take(11)) == "WTPLUG_STUB");
      if (isStub) {
        try {
          await pluginExtractionDir.delete(recursive: true);
        } catch (_) {}
        await database.pluginsTable.deleteOne(plugin);
        continue;
      }

      // The catalogue once carried a renumbered "YouTube Music" 0.1.x build
      // that wrapped the login page and duplicated the bundled audio source.
      // It cannot play without credentials and shadows the real 1.0.0
      // metadata provider, so drop it from the installed set.
      if (_isLegacyYoutubeMusic(pluginConfig)) {
        await database.pluginsTable.deleteOne(plugin);
        continue;
      }

      entries.add(
        _PluginEntry(
          config: pluginConfig,
          selectedForMetadata: plugin.selectedForMetadata,
          selectedForAudioSource: plugin.selectedForAudioSource,
        ),
      );
    }

    // The marketplace used to list two builds of the same provider (a legacy
    // JS plugin and the current Hetu one), so the installed list showed
    // "Deezer" or "YouTube Music" twice. Keep one row per plugin name: the copy
    // that fills a slot wins, otherwise the newest version.
    final unique = <String, _PluginEntry>{};
    for (final entry in entries) {
      final key = entry.config.name.toLowerCase();
      final existing = unique[key];
      unique[key] = existing == null ? entry : _preferEntry(existing, entry);
    }

    final pluginConfigs = <PluginConfiguration>[];
    int defaultMetadataPlugin = -1;
    int defaultAudioSourcePlugin = -1;

    for (final entry in unique.values) {
      pluginConfigs.add(entry.config);

      if (entry.selectedForMetadata) {
        defaultMetadataPlugin = pluginConfigs.length - 1;
      }
      if (entry.selectedForAudioSource) {
        defaultAudioSourcePlugin = pluginConfigs.length - 1;
      }
    }

    return MetadataPluginState(
      plugins: pluginConfigs,
      defaultMetadataPlugin: defaultMetadataPlugin,
      defaultAudioSourcePlugin: defaultAudioSourcePlugin,
    );
  }

  _PluginEntry _preferEntry(_PluginEntry a, _PluginEntry b) {
    final aHoldsSlot = a.selectedForMetadata || a.selectedForAudioSource;
    final bHoldsSlot = b.selectedForMetadata || b.selectedForAudioSource;
    if (aHoldsSlot != bHoldsSlot) return bHoldsSlot ? b : a;

    try {
      return Version.parse(b.config.version) > Version.parse(a.config.version)
          ? b
          : a;
    } catch (_) {
      return a;
    }
  }

  Future<void> _loadDefaultPlugins(MetadataPluginState pluginState) async {
    // Bundled plugins shipped with the app (real Hetu bytecode, API 2.0.0).
    // They provide the out-of-the-box experience: YouTube Audio as the audio
    // source and Musicbrainz/Listenbrainz as the metadata provider. The
    // Marketplace stays the single place to install extra plugins.
    const plugins = <String>[
      'spotube-plugin-youtube-audio',
      'spotube-plugin-musicbrainz-listenbrainz',
    ];

    for (final plugin in plugins) {
      ByteData byteData;
      try {
        byteData = await rootBundle.load(
          "assets/plugins/$plugin/plugin.smplug",
        );
      } catch (_) {
        // Bundled plugin asset not found — skip silently.  The user can
        // install plugins manually from the plugin repository page.
        continue;
      }
      PluginConfiguration pluginConfig;
      try {
        pluginConfig = await extractPluginArchive(
          byteData.buffer.asUint8List(),
        );
      } catch (_) {
        // Corrupt or incompatible bundled plugin — skip silently.
        continue;
      }
      final migrated = await _adoptRenamedAuthor(pluginConfig);

      bool freshlyAdded = false;
      try {
        await addPlugin(pluginConfig);
        freshlyAdded = true;
      } on MetadataPluginException catch (e) {
        if (e.errorCode == MetadataPluginErrorCode.duplicatePlugin) {
          if (await isPluginUpdate(pluginConfig)) {
            final oldConfig = pluginState.plugins.firstWhereOrNull(
              (p) => p.slug == pluginConfig.slug,
            );
            if (oldConfig == null) continue;
            final isDefaultMetadata =
                oldConfig == pluginState.defaultMetadataPluginConfig;
            final isDefaultAudioSource =
                oldConfig == pluginState.defaultAudioSourcePluginConfig;

            await removePlugin(pluginConfig);
            await addPlugin(pluginConfig);

            if (isDefaultMetadata) {
              await setDefaultMetadataPlugin(pluginConfig);
            }
            if (isDefaultAudioSource) {
              await setDefaultAudioSourcePlugin(pluginConfig);
            }
          }
          // Plugin already at same version — mark as freshly available so the
          // auto-set block below can still repair a missing default selection.
          freshlyAdded = true;
        }
        // Any other exception (API mismatch, invalid bytecode, stub, etc.)
        // — skip this bundled plugin silently so the rest can still load.
      } catch (_) {
        // Unknown exception — skip this bundled plugin silently.
      }

      // Auto-set this bundled plugin as the default when:
      // (a) no default audio-source plugin is configured yet,
      // (b) the plugin exists in DB but was never selected (e.g. corrupted state), or
      // (c) it just replaced an install that was published under another author
      //     and held this slot — the user already chose this plugin.
      if (freshlyAdded &&
          pluginConfig.abilities.contains(PluginAbilities.audioSource) &&
          (pluginState.defaultAudioSourcePlugin < 0 || migrated.audioSource)) {
        try {
          await setDefaultAudioSourcePlugin(pluginConfig);
        } catch (_) {}
      }

      // Same repair for the metadata plugin slot.
      if (freshlyAdded &&
          pluginConfig.abilities.contains(PluginAbilities.metadata) &&
          (pluginState.defaultMetadataPlugin < 0 || migrated.metadata)) {
        try {
          await setDefaultMetadataPlugin(pluginConfig);
        } catch (_) {}
      }
    }
  }

  /// Removes a previous install of the same plugin that was published under a
  /// different author, and reports which default slots it held.
  ///
  /// Plugins are identified by name + author, so a rebranded build (the bundled
  /// MusicBrainz plugin moved from the upstream author to `Watchtower`) looked
  /// like a brand-new plugin: the old copy stayed installed and kept the
  /// default slot, so the user kept running the stale bytecode — the one that
  /// surfaced `DioException … 401` in the Music Hub — while the fixed build sat
  /// unused next to it. Renaming the author is the same plugin, so the old
  /// install is dropped and its slots are handed to the new build.
  Future<({bool metadata, bool audioSource})> _adoptRenamedAuthor(
    PluginConfiguration bundled,
  ) async {
    final previous =
        await (database.pluginsTable.select()..where(
              (tbl) =>
                  tbl.name.equals(bundled.name) &
                  tbl.entryPoint.equals(bundled.entryPoint) &
                  tbl.author.equals(bundled.author).not(),
            ))
            .get();

    var metadata = false;
    var audioSource = false;

    for (final record in previous) {
      metadata = metadata || record.selectedForMetadata;
      audioSource = audioSource || record.selectedForAudioSource;

      final oldConfig = PluginConfiguration(
        name: record.name,
        author: record.author,
        description: record.description,
        version: record.version,
        entryPoint: record.entryPoint,
        pluginApiVersion: record.pluginApiVersion,
        repository: record.repository,
        apis: const [],
        abilities: const [],
      );
      final oldDir = await _getPluginExtractionDir(oldConfig);
      if (oldDir.existsSync()) {
        try {
          await oldDir.delete(recursive: true);
        } catch (_) {}
      }
      await database.pluginsTable.deleteOne(record);
    }

    return (metadata: metadata, audioSource: audioSource);
  }

  Uri _getGithubReleasesUrl(String repoUrl) {
    final parsedUri = Uri.parse(repoUrl);
    final uri = parsedUri.replace(
      host: "api.github.com",
      pathSegments: ["repos", ...parsedUri.pathSegments, "releases"],
      queryParameters: {"per_page": "1", "page": "1"},
    );

    return uri;
  }

  Uri _getCodebergeReleasesUrl(String repoUrl) {
    final parsedUri = Uri.parse(repoUrl);
    final uri = parsedUri.replace(
      pathSegments: [
        "api",
        "v1",
        "repos",
        ...parsedUri.pathSegments,
        "releases",
      ],
      queryParameters: {"limit": "1", "page": "1"},
    );

    return uri;
  }

  Future<String> _getPluginDownloadUrl(Uri uri) async {
    AppLogger.log.i("Getting plugin download URL from: $uri");
    final Response<dynamic> res;
    try {
      res = await globalDio.getUri(
        uri,
        options: Options(
          responseType: ResponseType.json,
          // Accept all status codes so we can provide a proper error message
          // instead of letting Dio throw DioException [bad response] on 403/404.
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (e) {
      AppLogger.log.e("DioException fetching releases: $e");
      throw MetadataPluginException.failedToGetRelease();
    }

    if (res.statusCode != 200) {
      throw MetadataPluginException.failedToGetRelease();
    }
    final releases = res.data as List;
    if (releases.isEmpty) {
      throw MetadataPluginException.noReleasesFound();
    }
    final latestRelease = releases.first;
    final downloadUrl = (latestRelease["assets"] as List).firstWhere(
      (asset) => (asset["name"] as String).endsWith(".smplug"),
    )["browser_download_url"];
    if (downloadUrl == null) {
      throw MetadataPluginException.assetUrlNotFound();
    }
    return downloadUrl;
  }

  /// Root directory where all metadata plugins are stored.
  Future<Directory> _getPluginRootDir() async => Directory(
    join((await getApplicationSupportDirectory()).path, "metadata-plugins"),
  );

  /// Directory where the plugin will be extracted.
  /// This is a unique directory for each plugin version.
  /// It is used to avoid conflicts when multiple versions of the same plugin are installed
  Future<Directory> _getPluginExtractionDir(PluginConfiguration plugin) async {
    final pluginDir = await _getPluginRootDir();
    final pluginExtractionDirPath = join(
      pluginDir.path,
      "${ServiceUtils.sanitizeFilename(plugin.author)}-${ServiceUtils.sanitizeFilename(plugin.name)}-${plugin.version}",
    );
    return Directory(pluginExtractionDirPath);
  }

  Future<PluginConfiguration> extractPluginArchive(List<int> bytes) async {
    final archive = ZipDecoder().decodeBytes(bytes);
    final pluginJson = archive.firstWhereOrNull(
      (file) => file.isFile && file.name == "plugin.json",
    );

    if (pluginJson == null) {
      throw MetadataPluginException.pluginConfigJsonNotFound();
    }
    final pluginConfig = PluginConfiguration.fromJson(
      jsonDecode(utf8.decode(pluginJson.content as List<int>))
          as Map<String, dynamic>,
    );

    // Reject placeholder "stub" plugins (e.g. an entry published in a
    // marketplace repo before its real implementation exists). Their
    // plugin.out is a marker, not real Hetu bytecode, so installing them
    // would silently break the "no default provider" screen afterwards.
    final pluginOut = archive.firstWhereOrNull(
      (file) => file.isFile && file.name == "plugin.out",
    );
    if (pluginOut != null) {
      final head = pluginOut.content as List<int>;
      if (head.length >= 11 &&
          String.fromCharCodes(head.take(11)) == "WTPLUG_STUB") {
        throw MetadataPluginException.invalidPluginByteCode();
      }
    }

    final pluginDir = await _getPluginRootDir();
    await pluginDir.create(recursive: true);

    final pluginExtractionDir = await _getPluginExtractionDir(pluginConfig);

    for (final file in archive) {
      if (file.isFile) {
        final filename = file.name;
        final data = file.content as List<int>;
        final extractedFile = File(join(pluginExtractionDir.path, filename));
        await extractedFile.create(recursive: true);
        await extractedFile.writeAsBytes(data);
      }
    }

    return pluginConfig;
  }

  /// Downloads, extracts & caches the plugin from the given URL and returns the plugin config.
  ///
  /// Accepted URL formats:
  ///  • Direct `.smplug` URL (raw.githubusercontent.com, CDN, etc.) → downloaded as-is.
  ///  • GitHub / Codeberg repo HTML page → the latest release asset is resolved via API.
  Future<PluginConfiguration> downloadAndCachePlugin(String url) async {
    String pluginDownloadUrl = url;

    // Check whether the URL points to a supported VCS hosting page
    // (GitHub / Codeberg) rather than a direct binary download.
    // We detect this by doing a cheap HEAD request and inspecting Content-Type.
    // If the HEAD itself fails (network error, DNS, etc.) we wrap into a proper
    // MetadataPluginException so the UI never sees a raw DioException.
    final bool isSupportedWebsite;
    try {
      final headRes = await globalDio.head(
        url,
        options: Options(validateStatus: (_) => true, followRedirects: true),
      );
      // Dio normalises header names to lowercase.
      final contentType =
          headRes.headers.value(Headers.contentTypeHeader) ??
          headRes.headers.value("content-type") ??
          "";
      isSupportedWebsite =
          contentType.startsWith("text/html") &&
          allowedDomainsRegex.hasMatch(url);
    } on DioException catch (e) {
      AppLogger.log.e("HEAD request failed for plugin URL: $e");
      throw MetadataPluginException.pluginDownloadFailed();
    }

    if (isSupportedWebsite) {
      if (url.contains("github.com")) {
        final uri = _getGithubReleasesUrl(url);
        pluginDownloadUrl = await _getPluginDownloadUrl(uri);
      } else if (url.contains("codeberg.org")) {
        final uri = _getCodebergeReleasesUrl(url);
        pluginDownloadUrl = await _getPluginDownloadUrl(uri);
      } else {
        throw MetadataPluginException.unsupportedPluginDownloadWebsite();
      }
    }

    // Download, extract and cache the plugin binary.
    final pluginDir = await _getPluginRootDir();
    await pluginDir.create(recursive: true);

    final Response<dynamic> pluginRes;
    try {
      pluginRes = await globalDio.get(
        pluginDownloadUrl,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          receiveTimeout: const Duration(seconds: 60),
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (e) {
      AppLogger.log.e("Download request failed for plugin: $e");
      throw MetadataPluginException.pluginDownloadFailed();
    }

    if ((pluginRes.statusCode ?? 500) > 299) {
      throw MetadataPluginException.pluginDownloadFailed();
    }

    return await extractPluginArchive(pluginRes.data as List<int>);
  }

  bool validatePluginApiCompatibility(PluginConfiguration plugin) {
    final configPluginApiVersion = Version.parse(plugin.pluginApiVersion);
    final appPluginApiVersion = MetadataPlugin.pluginApiVersion;

    // Plugin API's major version must match the app's major version
    if (configPluginApiVersion.major != appPluginApiVersion.major) {
      return false;
    }
    return configPluginApiVersion >= appPluginApiVersion;
  }

  void _assertPluginApiCompatibility(PluginConfiguration plugin) {
    if (!validatePluginApiCompatibility(plugin)) {
      throw MetadataPluginException.pluginApiVersionMismatch();
    }
  }

  Future<void> addPlugin(PluginConfiguration plugin) async {
    _assertPluginApiCompatibility(plugin);

    final pluginRes =
        await (database.pluginsTable.select()
              ..where(
                (tbl) =>
                    tbl.name.equals(plugin.name) &
                    tbl.author.equals(plugin.author),
              )
              ..limit(1))
            .get();

    if (pluginRes.isNotEmpty) {
      throw MetadataPluginException.duplicatePlugin();
    }

    // Query DB directly for an existing default of each type (state may be
    // stale). The rule the user expects: the first metadata plugin installed
    // becomes the default metadata provider, the first audio source becomes
    // the default audio source. A later plugin must NOT silently steal the
    // slot — the user changes it from Hub > Music > Settings > Plugins.
    final existingDefaultMetadata =
        await (database.pluginsTable.select()
              ..where((tbl) => tbl.selectedForMetadata.equals(true)))
            .get();
    final existingDefaultAudioSource =
        await (database.pluginsTable.select()
              ..where((tbl) => tbl.selectedForAudioSource.equals(true)))
            .get();

    await database.pluginsTable.insertOne(
      PluginsTableCompanion.insert(
        name: plugin.name,
        author: plugin.author,
        description: plugin.description,
        version: plugin.version,
        entryPoint: plugin.entryPoint,
        apis: plugin.apis.map((e) => e.name).toList(),
        abilities: plugin.abilities.map((e) => e.name).toList(),
        pluginApiVersion: Value(plugin.pluginApiVersion),
        repository: Value(plugin.repository),
        // Auto-set as default when no default of this type is selected yet.
        selectedForMetadata: Value(
          existingDefaultMetadata.isEmpty &&
              plugin.abilities.contains(PluginAbilities.metadata),
        ),
        selectedForAudioSource: Value(
          existingDefaultAudioSource.isEmpty &&
              plugin.abilities.contains(PluginAbilities.audioSource),
        ),
      ),
    );
  }

  /// Replaces a plugin's database record without deleting the extracted files.
  ///
  /// `downloadAndCachePlugin` has already written the new archive to the
  /// plugin's extraction directory. Calling `removePlugin` here would delete
  /// those freshly downloaded files when the old and new plugin share an
  /// identity, which made successful updates appear broken on the next load.
  Future<void> replacePlugin(
    PluginConfiguration oldPlugin,
    PluginConfiguration updatedPlugin,
  ) async {
    _assertPluginApiCompatibility(updatedPlugin);
    if (oldPlugin.name != updatedPlugin.name) {
      throw MetadataPluginException.invalidPluginConfiguration();
    }

    final matches =
        await (database.pluginsTable.select()
              ..where((tbl) => tbl.name.equals(oldPlugin.name)))
            .get();
    if (matches.isEmpty) {
      await addPlugin(updatedPlugin);
      return;
    }

    // Match the exact installed row when the author still agrees, but allow an
    // update to rename the author: the old YouTube Music build was published
    // under a different author and must still be replaceable.
    final oldRecord =
        matches.firstWhereOrNull(
          (record) => record.author == oldPlugin.author,
        ) ??
        matches.first;
    await (database.pluginsTable.update()
          ..where(
            (tbl) =>
                tbl.name.equals(oldRecord.name) &
                tbl.author.equals(oldRecord.author),
          ))
        .write(
          PluginsTableCompanion(
            author: Value(updatedPlugin.author),
            description: Value(updatedPlugin.description),
            version: Value(updatedPlugin.version),
            entryPoint: Value(updatedPlugin.entryPoint),
            apis: Value(updatedPlugin.apis.map((api) => api.name).toList()),
            abilities: Value(
              updatedPlugin.abilities.map((ability) => ability.name).toList(),
            ),
            pluginApiVersion: Value(updatedPlugin.pluginApiVersion),
            repository: Value(updatedPlugin.repository),
            selectedForMetadata: Value(
              oldRecord.selectedForMetadata &&
                  updatedPlugin.abilities.contains(PluginAbilities.metadata),
            ),
            selectedForAudioSource: Value(
              oldRecord.selectedForAudioSource &&
                  updatedPlugin.abilities.contains(PluginAbilities.audioSource),
            ),
          ),
        );
  }

  Future<void> removePlugin(PluginConfiguration plugin) async {
    final pluginExtractionDir = await _getPluginExtractionDir(plugin);

    if (pluginExtractionDir.existsSync()) {
      await pluginExtractionDir.delete(recursive: true);
    }
    await database.pluginsTable.deleteWhere(
      (tbl) => tbl.name.equals(plugin.name) & tbl.author.equals(plugin.author),
    );

    // Same here, if the removed plugin is the default plugin
    // set the first available plugin as the default plugin
    // only when there is 1 remaining plugin
    if (state.valueOrNull?.defaultMetadataPluginConfig == plugin) {
      final remainingPlugins =
          state.valueOrNull?.plugins.where(
            (p) =>
                p.slug != plugin.slug &&
                p.abilities.contains(PluginAbilities.metadata),
          ) ??
          [];
      final replacement = remainingPlugins.firstOrNull;
      if (replacement != null) {
        await setDefaultMetadataPlugin(replacement);
      }
    }

    if (state.valueOrNull?.defaultAudioSourcePluginConfig == plugin) {
      final remainingPlugins =
          state.valueOrNull?.plugins.where(
            (p) =>
                p.slug != plugin.slug &&
                p.abilities.contains(PluginAbilities.audioSource),
          ) ??
          [];
      final replacement = remainingPlugins.firstOrNull;
      if (replacement != null) {
        await setDefaultAudioSourcePlugin(replacement);
      }
    }
  }

  Future<bool> isPluginUpdate(PluginConfiguration newPlugin) async {
    final pluginRes =
        await (database.pluginsTable.select()
              ..where(
                (tbl) =>
                    tbl.name.equals(newPlugin.name) &
                    tbl.author.equals(newPlugin.author),
              )
              ..limit(1))
            .get();

    if (pluginRes.isEmpty) {
      return false;
    }

    final oldPlugin = pluginRes.first;

    // The plugin's own `version` is what a rebuild bumps when a bug is fixed
    // (e.g. the Spotify browse null-credentials guard). `pluginApiVersion`
    // only moves when the host API breaks, so comparing it alone made a
    // rebuilt `.smplug` look "already up to date" and the fix never reached
    // installed plugins.
    if (_isNewerVersion(newPlugin.version, oldPlugin.version)) {
      return true;
    }

    final oldPluginApiVersion = Version.parse(oldPlugin.pluginApiVersion);
    final newPluginApiVersion = Version.parse(newPlugin.pluginApiVersion);

    return newPluginApiVersion > oldPluginApiVersion;
  }

  bool _isNewerVersion(String candidate, String current) {
    try {
      return Version.parse(candidate) > Version.parse(current);
    } catch (_) {
      final a = candidate.split('.');
      final b = current.split('.');
      for (var i = 0; i < a.length || i < b.length; i++) {
        final x = i < a.length ? (int.tryParse(a[i]) ?? 0) : 0;
        final y = i < b.length ? (int.tryParse(b[i]) ?? 0) : 0;
        if (x != y) return x > y;
      }
      return false;
    }
  }

  Future<void> updatePlugin(
    PluginConfiguration plugin,
    PluginUpdateAvailable update,
  ) async {
    final isDefaultMetadata =
        plugin == state.valueOrNull?.defaultMetadataPluginConfig;
    final isDefaultAudioSource =
        plugin == state.valueOrNull?.defaultAudioSourcePluginConfig;
    final pluginUpdatedConfig = await downloadAndCachePlugin(
      update.downloadUrl,
    );

    if (pluginUpdatedConfig.name != plugin.name ||
        pluginUpdatedConfig.author != plugin.author) {
      throw MetadataPluginException.invalidPluginConfiguration();
    }
    _assertPluginApiCompatibility(pluginUpdatedConfig);

    await replacePlugin(plugin, pluginUpdatedConfig);

    if (isDefaultMetadata) {
      await setDefaultMetadataPlugin(pluginUpdatedConfig);
    }
    if (isDefaultAudioSource) {
      await setDefaultAudioSourcePlugin(pluginUpdatedConfig);
    }
  }

  Future<void> setDefaultMetadataPlugin(PluginConfiguration plugin) async {
    assert(
      plugin.abilities.contains(PluginAbilities.metadata),
      "Must be a metadata plugin",
    );

    await database.pluginsTable.update().write(
      const PluginsTableCompanion(selectedForMetadata: Value(false)),
    );

    await (database.pluginsTable.update()..where(
          (tbl) =>
              tbl.name.equals(plugin.name) & tbl.author.equals(plugin.author),
        ))
        .write(const PluginsTableCompanion(selectedForMetadata: Value(true)));
  }

  Future<void> setDefaultAudioSourcePlugin(PluginConfiguration plugin) async {
    assert(
      plugin.abilities.contains(PluginAbilities.audioSource),
      "Must be an audio-source plugin",
    );

    await database.pluginsTable.update().write(
      const PluginsTableCompanion(selectedForAudioSource: Value(false)),
    );

    await (database.pluginsTable.update()..where(
          (tbl) =>
              tbl.name.equals(plugin.name) & tbl.author.equals(plugin.author),
        ))
        .write(
          const PluginsTableCompanion(selectedForAudioSource: Value(true)),
        );
  }

  Future<Uint8List> getPluginByteCode(PluginConfiguration plugin) async {
    final pluginExtractionDirPath = await _getPluginExtractionDir(plugin);

    final libraryFile = File(join(pluginExtractionDirPath.path, "plugin.out"));

    if (!libraryFile.existsSync()) {
      throw MetadataPluginException.pluginByteCodeFileNotFound();
    }

    return await libraryFile.readAsBytes();
  }

  Future<File?> getLogoPath(PluginConfiguration plugin) async {
    final pluginExtractionDirPath = await _getPluginExtractionDir(plugin);

    final logoFile = File(join(pluginExtractionDirPath.path, "logo.png"));

    if (!logoFile.existsSync()) {
      return null;
    }

    return logoFile;
  }
}

final metadataPluginsProvider =
    AsyncNotifierProvider<MetadataPluginNotifier, MetadataPluginState>(
      MetadataPluginNotifier.new,
    );

final metadataPluginProvider = FutureProvider<MetadataPlugin?>((ref) async {
  final pluginsState = await ref.watch(
    metadataPluginsProvider.selectAsync((data) => data),
  );
  final youtubeEngine = ref.read(youtubeEngineProvider);

  var defaultPlugin = pluginsState.defaultMetadataPluginConfig;

  // Auto-select first available metadata plugin when no default is set
  if (defaultPlugin == null && pluginsState.plugins.isNotEmpty) {
    final firstMetadata = pluginsState.plugins.firstWhere(
      (p) => p.abilities.contains(PluginAbilities.metadata),
      orElse: () => pluginsState.plugins.first,
    );
    if (firstMetadata.abilities.contains(PluginAbilities.metadata)) {
      defaultPlugin = firstMetadata;
      // Persist the auto-selection so it sticks across rebuilds
      try {
        final notifier = ref.read(metadataPluginsProvider.notifier);
        await notifier.setDefaultMetadataPlugin(firstMetadata);
      } catch (_) {}
    }
  }

  if (defaultPlugin == null) {
    return null;
  }

  try {
    final pluginsNotifier = ref.read(metadataPluginsProvider.notifier);
    final pluginByteCode = await pluginsNotifier.getPluginByteCode(
      defaultPlugin,
    );

    return await MetadataPlugin.create(
      youtubeEngine,
      defaultPlugin,
      pluginByteCode,
    );
  } catch (error, stack) {
    AppLogger.log.e(
      "Metadata plugin '${defaultPlugin.slug}' failed to load",
      error: error,
      stackTrace: stack,
    );
    // Degrade gracefully instead of rethrowing: consumers await
    // `metadataPluginProvider.future`, so a throw escapes the provider
    // as an unhandled zone error and crashes the app (watchtower ntfy
    // reports). First try the next usable metadata plugin so metadata
    // still works even if the configured plugin is stub/incompatible.
    final pluginsNotifier = ref.read(metadataPluginsProvider.notifier);
    for (final candidate in pluginsState.plugins) {
      if (identical(candidate, defaultPlugin)) continue;
      if (!candidate.abilities.contains(PluginAbilities.metadata)) continue;
      try {
        final candidateByteCode = await pluginsNotifier.getPluginByteCode(
          candidate,
        );
        final plugin = await MetadataPlugin.create(
          youtubeEngine,
          candidate,
          candidateByteCode,
        );
        // Persist the working fallback so it sticks across rebuilds.
        try {
          await pluginsNotifier.setDefaultMetadataPlugin(candidate);
        } catch (_) {}
        return plugin;
      } catch (_) {
        // try the next candidate
      }
    }
    return null;
  }
});

/// A loaded audio-source plugin paired with the configuration it was loaded
/// from, so callers can identify it by [PluginConfiguration.slug] after the
/// plugin instance has been created.
class AudioSourceBackend {
  final MetadataPlugin plugin;
  final PluginConfiguration config;

  const AudioSourceBackend({required this.plugin, required this.config});
}

/// Orders the audio-source plugin configurations by priority: the
/// user-selected default first, then every other installed audio-source plugin
/// in stable plugin-list order. Non-audio-source plugins are ignored, and the
/// default is never duplicated.
List<PluginConfiguration> orderAudioSourceConfigs(MetadataPluginState state) {
  final ordered = <PluginConfiguration>[];
  final defaultConfig = state.defaultAudioSourcePluginConfig;
  if (defaultConfig != null &&
      defaultConfig.abilities.contains(PluginAbilities.audioSource)) {
    ordered.add(defaultConfig);
  }
  for (final plugin in state.plugins) {
    if (!plugin.abilities.contains(PluginAbilities.audioSource)) continue;
    if (ordered.any((p) => p.slug == plugin.slug)) continue;
    ordered.add(plugin);
  }
  return ordered;
}

/// Ordered list of usable audio-source backends: the user-selected default
/// first, then every other installed audio-source plugin. Playback walks this
/// list so a provider that fails at resolution time (dead, rate-limited,
/// region-locked, or removed) is transparently replaced by the next one
/// instead of aborting the whole track.
///
/// Plugins that fail to load (missing bytecode, API mismatch, stub) are logged
/// and skipped rather than poisoning the list.
final audioSourceBackendsProvider = FutureProvider<List<AudioSourceBackend>>((
  ref,
) async {
  final pluginsState = await ref.watch(
    metadataPluginsProvider.selectAsync((data) => data),
  );
  final youtubeEngine = ref.watch(youtubeEngineProvider);
  final notifier = ref.read(metadataPluginsProvider.notifier);

  // Auto-select the first audio-source plugin when no default is configured so
  // playback works out of the box; persist it so the choice survives rebuilds.
  if (pluginsState.defaultAudioSourcePluginConfig == null) {
    final firstAudioSource = pluginsState.plugins.firstWhereOrNull(
      (p) => p.abilities.contains(PluginAbilities.audioSource),
    );
    if (firstAudioSource != null) {
      try {
        await notifier.setDefaultAudioSourcePlugin(firstAudioSource);
      } catch (_) {}
    }
  }

  final backends = <AudioSourceBackend>[];
  for (final config in orderAudioSourceConfigs(pluginsState)) {
    try {
      final byteCode = await notifier.getPluginByteCode(config);
      final plugin = await MetadataPlugin.create(
        youtubeEngine,
        config,
        byteCode,
      );
      backends.add(AudioSourceBackend(plugin: plugin, config: config));
    } catch (error, stack) {
      AppLogger.log.e(
        "Audio source plugin '${config.slug}' failed to load",
        error: error,
        stackTrace: stack,
      );
    }
  }

  return backends;
});

/// The primary audio-source plugin: the first backend in the ordered list.
/// Kept for callers that only need "the" audio source (quality presets, auth,
/// support text); playback itself uses [audioSourceBackendsProvider] so it can
/// fall back to the remaining providers.
final audioSourcePluginProvider = FutureProvider<MetadataPlugin?>((ref) async {
  final backends = await ref.watch(audioSourceBackendsProvider.future);
  return backends.firstOrNull?.plugin;
});
