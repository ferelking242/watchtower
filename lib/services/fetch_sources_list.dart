import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as rawHttp;
import 'package:isar_community/isar.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/services/connectivity_service.dart';
import 'package:watchtower/services/http/m_client.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/modules/more/settings/general/extension_cookie_manager_screen.dart'
    show autoRegisterExtensionCookieSlot;
import 'package:watchtower/services/layout_downloader.dart';
import 'package:watchtower/services/layout_registry.dart';
import 'package:watchtower/services/extension_page_cache.dart';
import 'package:watchtower/services/extension_catalog_notifications.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:watchtower/utils/concurrency.dart';
import 'package:watchtower/utils/retry.dart';

// ── Web proxy helper ─────────────────────────────────────────────────────────
// Sur Flutter web, toutes les requêtes cross-origin sont bloquées par CORS.
// Cette fonction envoie les requêtes via le Cloudflare Worker proxy qui fait
// la requête côté serveur et renvoie le résultat.

const _kWebProxyUrl = 'https://watchtower-proxy.aivos-dev.workers.dev/proxy';

/// Effectue un GET via le proxy CF Workers sur Flutter web.
/// Retourne le body texte de la réponse cible.
Future<rawHttp.Response> _webProxyGet(String url) async {
  final proxyRes = await rawHttp
      .post(
        Uri.parse(_kWebProxyUrl),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({'method': 'GET', 'url': url, 'headers': {}}),
      )
      .timeout(const Duration(seconds: 25));
  if (proxyRes.statusCode != 200) {
    throw Exception('Proxy error ${proxyRes.statusCode} for $url');
  }
  if (proxyRes.body.isEmpty) {
    throw Exception('Proxy returned empty body for $url');
  }
  final Map<String, dynamic> json;
  try {
    json = jsonDecode(proxyRes.body) as Map<String, dynamic>;
  } on FormatException catch (e) {
    throw Exception(
      'Proxy invalid JSON for $url (len=${proxyRes.body.length}): $e',
    );
  }
  if (json.containsKey('error')) {
    throw Exception('Proxy returned error: ${json['error']} for $url');
  }
  final targetStatus = json['statusCode'] as int? ?? 200;
  final targetBody = json['body'] as String? ?? '';
  final targetHeaders =
      (json['headers'] as Map?)?.map(
        (k, v) => MapEntry(k.toString(), v.toString()),
      ) ??
      <String, String>{};
  return rawHttp.Response(targetBody, targetStatus, headers: targetHeaders);
}

// ── Index response cache ─────────────────────────────────────────────────────
//
// `fetchSourcesList` is called from many places (browse screen rebuilds,
// settings open, manual refresh). Without coalescing, opening the
// extensions tab fires 2-3 identical requests within seconds. We cache
// the raw index body for [_indexCacheTtl] and de-duplicate concurrent
// in-flight requests so only one HTTP call hits the network at a time.
const Duration _indexCacheTtl = Duration(seconds: 30);

/// Index bodies above this size are decoded on a worker isolate.
const int _isolateDecodeThreshold = 256 * 1024;
final Map<String, _IndexCacheEntry> _indexCache = {};
final Map<String, Future<String>> _indexInflight = {};

class _IndexCacheEntry {
  final String body;
  final DateTime fetchedAt;
  _IndexCacheEntry(this.body, this.fetchedAt);
}

Future<String> _fetchIndexBody({
  required String url,
  required dynamic http,
  required bool forceRefresh,
}) async {
  final now = DateTime.now();
  final cached = _indexCache[url];
  if (!forceRefresh &&
      cached != null &&
      now.difference(cached.fetchedAt) < _indexCacheTtl) {
    return cached.body;
  }
  final inflight = _indexInflight[url];
  if (inflight != null) return inflight;

  // While offline every call paid for a 20s timeout (and retried), because the
  // browse screen rebuilds call this several times. Serve the last known index
  // instead, and fail fast when there is nothing to serve.
  if (ConnectivityService.instance.isOffline) {
    if (cached != null) return cached.body;
    throw Exception('offline — extension index unavailable');
  }

  final future = () async {
    rawHttp.Response req;
    if (kIsWeb) {
      // GitHub raw content and most CDN extension indices support CORS
      // (Access-Control-Allow-Origin: *).  Try a direct GET first — this
      // avoids the proxy JSON-wrapping overhead that truncates large
      // index files and produces "Unexpected end of JSON input".
      try {
        final direct = await rawHttp
            .get(
              Uri.parse(url),
              headers: {'Accept': 'application/json, text/plain, */*'},
            )
            .timeout(const Duration(seconds: 20));
        if (direct.statusCode == 200 && direct.body.isNotEmpty) {
          req = direct;
        } else {
          throw Exception('direct fetch status ${direct.statusCode}');
        }
      } catch (_) {
        // CORS blocked or server error — fall back to proxy.
        req = await _webProxyGet(url);
      }
    } else {
      req = await retry(() async {
        final response = await http.get(Uri.parse(url));
        if (response.statusCode >= 500) {
          throw HttpStatusException(response.statusCode, url);
        }
        return response;
      });
    }
    final body = utf8.decode(req.bodyBytes);
    _indexCache[url] = _IndexCacheEntry(body, DateTime.now());
    return body;
  }();
  _indexInflight[url] = future;
  try {
    return await future;
  } finally {
    _indexInflight.remove(url);
  }
}

Future<void> fetchSourcesList({
  int? id,
  required bool refresh,
  required bool autoUpdateExtensions,
  required ItemType itemType,
  required Repo? repo,
}) async {
  final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
  final url = repo?.jsonUrl;
  if (url == null) return;

  AppLogger.log(
    'Fetching index | repo=${repo?.name ?? url} | type=$itemType '
    '(refresh=$refresh)',
    tag: LogTag.repo,
  );

  final body = await _fetchIndexBody(
    url: url,
    http: http,
    forceRefresh: refresh,
  );
  final sourceList = await _mapIndexBody(body, itemType);

  if (id != null) {
    final matchingSource = sourceList.firstWhere(
      (source) => source.id == id,
      orElse: () => Source(),
    );
    if (matchingSource.id != null &&
        (matchingSource.sourceCodeUrl ?? '').isNotEmpty) {
      AppLogger.log(
        'Installing "${matchingSource.name}" v${matchingSource.version} | repo=${repo?.name}',
        tag: LogTag.extension_,
      );
      try {
        await _updateSource(matchingSource, repo, itemType);
        AppLogger.log(
          'Install OK: "${matchingSource.name}"',
          tag: LogTag.extension_,
        );
      } catch (e, st) {
        AppLogger.log(
          'Install FAILED: "${matchingSource.name}"',
          logLevel: LogLevel.error,
          tag: LogTag.extension_,
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    } else {
      AppLogger.log(
        'Install skipped — no matching source found for id=$id',
        logLevel: LogLevel.warning,
        tag: LogTag.extension_,
      );
      throw StateError(
        'No matching extension found for id=$id in ${repo?.jsonUrl ?? 'the repository'}',
      );
    }
  } else {
    // ── Batch mode: one bulk DB read instead of N individual reads ────────────
    // This replaces O(n) individual isar.sources.get() calls with a single
    // query + in-memory lookup, which eliminates the main UI-freeze cause
    // when processing large extension index files.
    final allExisting = await isar.sources
        .filter()
        .itemTypeEqualTo(itemType)
        .findAll();
    // Hydration (base64 + JSON decode of the metadata blob) used to run for
    // every row of the item type on the UI isolate: a few thousand decodes per
    // refresh, which is the 2 s freeze seen while the catalogue loads. Only
    // the rows that are about to be written back need it, because
    // `persistedAdditionalParams` rebuilds the blob from the hydrated fields.
    final existingMap = <int, Source>{
      for (final s in allExisting)
        if (s.id != null) s.id!: s,
    };

    final toAdd = <Source>[];
    final toVersionBump = <Source>[];
    final toAutoUpdate = <Source>[];

    for (final source in sourceList) {
      if (source.id == null) continue;
      final existing = existingMap[source.id!];
      if (existing == null) {
        toAdd.add(source);
        continue;
      }
      final versionBumped =
          compareVersions(existing.version ?? '', source.version ?? '') < 0;
      final layoutVersionBumped =
          source.uiLayoutVersion != null &&
          source.uiLayoutVersion != existing.uiLayoutVersion;
      // A re-pin without a version bump is still a new revision of the code:
      // the index may announce the same version while pointing at a different
      // commit. Without this, such a fix is published but never downloaded.
      final revisionChanged = extensionRevisionChanged(
        existing.sourceCodeUrl,
        source.sourceCodeUrl,
      );
      final shouldUpdate =
          (existing.isAdded ?? false) &&
          (versionBumped || layoutVersionBumped || revisionChanged);
      if (!shouldUpdate) continue;
      if (autoUpdateExtensions) {
        toAutoUpdate.add(source);
      } else {
        existing.hydrateExtendedMetadata();
        if (layoutVersionBumped) {
          existing.pendingUiLayoutVersion = source.uiLayoutVersion;
        }
        if (versionBumped) {
          existing.versionLast = source.version;
        }
        // Keep `sourceCodeUrl` on the installed pin until the download
        // happens: the auto-update pass detects the pending revision by
        // comparing that pin with the catalogue. The pending revision only
        // drives the Updates screen badge.
        if (revisionChanged) {
          existing.pendingSourceRevision = _sourceCodeRevision(
            source.sourceCodeUrl ?? '',
          );
        }
        existing.additionalParams = existing.persistedAdditionalParams;
        toVersionBump.add(existing);
      }
    }

    // Single transaction to register all new sources (isAdded = false)
    if (toAdd.isNotEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final built = toAdd
          .map(
            (s) => Source()
              ..sourceCodeUrl = s.sourceCodeUrl
              ..id = s.id
              ..sourceCode = ''
              ..apiUrl = s.apiUrl ?? ''
              ..baseUrl = s.baseUrl ?? ''
              ..dateFormat = s.dateFormat ?? ''
              ..dateFormatLocale = s.dateFormatLocale ?? ''
              ..hasCloudflare = s.hasCloudflare ?? false
              ..iconUrl = s.iconUrl
              ..typeSource = s.typeSource ?? ''
              ..lang = s.lang
              ..isNsfw = s.isNsfw ?? false
              ..name = s.name
              ..version = s.version
              ..versionLast = s.version
              ..itemType = itemType
              ..sourceCodeLanguage = s.sourceCodeLanguage
              ..isFullData = s.isFullData ?? false
              ..appMinVerReq = s.appMinVerReq ?? ''
              ..isAdded = false
              ..isActive = true
              ..isPinned = false
              ..lastUsed = false
              ..isObsolete = false
              ..isLocal = false
              ..notes = s.notes
              ..additionalParams = s.persistedAdditionalParams
              ..uiLayout = s.uiLayout
              ..uiLayoutVersion = s.uiLayoutVersion
              ..subCategories = s.subCategories
              ..supportsComments = s.supportsComments
              ..requiresAccount = s.requiresAccount
              ..supportsLogin = s.supportsLogin
              ..hasDRM = s.hasDRM
              ..isAggregator = s.isAggregator
              ..paywall = s.paywall
              ..upstream = s.upstream
              ..videoQualities = s.videoQualities
              ..contentSubtype = s.contentSubtype
              ..repo = repo
              ..updatedAt = now
              ..hydrateExtendedMetadata(),
          )
          .toList();
      await isar.writeTxn(() async => isar.sources.putAll(built));
      AppLogger.log(
        'Registered ${built.length} new source(s) from "${repo?.name}"',
        tag: LogTag.repo,
      );
    }

    // Single transaction for version-only bumps
    if (toVersionBump.isNotEmpty) {
      await isar.writeTxn(() async => isar.sources.putAll(toVersionBump));
      unawaited(
        WatchtowerNotificationService.instance.showExtensionUpdates(
          toVersionBump,
        ),
      );
    }

    // Auto-updates still need individual downloads. Each source is an
    // independent host/runtime, so downloading them one at a time was pure
    // wall-clock waste; run a bounded pool instead (Isar serializes the
    // resulting write transactions on its own).
    await forEachParallel(toAutoUpdate, kNetworkConcurrency, (source) async {
      AppLogger.log(
        'Auto-updating "${source.name}" | repo=${repo?.name}',
        tag: LogTag.extension_,
      );
      try {
        await _updateSource(source, repo, itemType);
        if (source.id != null) {
          await ExtensionCatalogNotifications.dismissPendingUpdate(
            id: source.id!,
            itemType: itemType,
          );
        }
        AppLogger.log(
          'Auto-update OK: "${source.name}"',
          tag: LogTag.extension_,
        );
      } catch (e, st) {
        AppLogger.log(
          'Auto-update FAILED: "${source.name}"',
          logLevel: LogLevel.error,
          tag: LogTag.extension_,
          error: e,
          stackTrace: st,
        );
      }
    }, propagateErrors: false);
  }

  try {
    final newlyPublished = await ExtensionCatalogNotifications.observeCatalog(
      catalogUrl: url,
      entries: sourceList
          .where((source) => source.id != null)
          .map(
            (source) => ExtensionPublicationNotice(
              id: source.id!,
              name: source.name ?? 'Extension',
              itemType: source.itemType,
              version: source.version ?? '',
              lang: source.lang ?? '',
              iconUrl: source.iconUrl,
            ),
          ),
    );
    if (newlyPublished.isNotEmpty) {
      unawaited(
        WatchtowerNotificationService.instance.showNewExtensions(
          newlyPublished,
        ),
      );
    }
  } catch (error, stackTrace) {
    AppLogger.log(
      'Could not track newly published extensions for ${repo?.name}',
      logLevel: LogLevel.warning,
      tag: LogTag.repo,
      error: error,
      stackTrace: stackTrace,
    );
  }

  checkIfSourceIsObsolete(sourceList, repo!, itemType);
}

/// Re-fetches one already installed extension from its owning repository.
/// This is shared by the Marketplace and the in-app/native update
/// notifications so both paths install the JS, catalogue metadata and UI
/// layout through the same transaction.
Future<void> installExtensionUpdate(Source source) async {
  final id = source.id;
  final repo = source.repo;
  if (id == null || repo == null) {
    throw StateError(
      'Le dépôt de ${source.name ?? 'cette extension'} est introuvable.',
    );
  }
  await fetchSourcesList(
    id: id,
    refresh: true,
    autoUpdateExtensions: true,
    itemType: source.itemType,
    repo: repo,
  );
  final installed = await isar.sources.get(id);
  if (installed == null ||
      installed.isAdded != true ||
      (installed.sourceCode ?? '').trim().isEmpty) {
    throw StateError(
      'Le JavaScript de ${source.name ?? 'cette extension'} n’est pas installé.',
    );
  }
  if (source.uiLayout?.isNotEmpty == true &&
      installed.uiLayout?.isNotEmpty != true) {
    throw StateError(
      'Le layout JSON de ${source.name ?? 'cette extension'} est absent.',
    );
  }
  if (source.uiLayout?.isNotEmpty == true) {
    await LayoutRegistry.instance.load(installed);
    if (!LayoutRegistry.instance.has(installed)) {
      throw StateError(
        'Le layout JSON de ${source.name ?? 'cette extension'} n’est pas lisible.',
      );
    }
  }
  final expectsMetadata =
      (source.subCategories?.isNotEmpty ?? false) ||
      (source.contentSubtype?.isNotEmpty ?? false);
  if (expectsMetadata &&
      (installed.subCategories?.isNotEmpty != true ||
          installed.contentSubtype?.isNotEmpty != true)) {
    throw StateError(
      'Les métadonnées de catégories de ${source.name ?? 'cette extension'} '
      'n’ont pas été installées.',
    );
  }
}

/// Whether the catalogue entry carries a different code revision than the
/// installed copy.
///
/// Catalogue entries are pinned to a commit (`…@<sha>/src/…`) precisely so a
/// rewrite always yields a new URL. But an author who edits an extension and
/// forgets to bump `version` leaves the index announcing the *same* version on
/// a *new* SHA: the version comparison then sees nothing to do and the fix
/// never reaches the app. That is the 2026-10-26 Harimanga bug — 0.4.12 was
/// published pointing at the 0.4.11 code, so every cover kept its placeholder.
/// Treating a changed pin as an update closes the loop without trusting the
/// author to remember the bump.
bool extensionRevisionChanged(String? installed, String? candidate) {
  final a = installed?.trim() ?? '';
  final b = candidate?.trim() ?? '';
  if (a.isEmpty || b.isEmpty || a == b) return false;
  final revisionA = _sourceCodeRevision(a);
  final revisionB = _sourceCodeRevision(b);
  // Only a revision-level change counts. Two URLs that differ merely by host
  // (a fork, a jsDelivr ↔ raw swap) serve the same bytes and must not trigger
  // a re-download on every catalogue refresh.
  return revisionA != null && revisionB != null && revisionA != revisionB;
}

/// Extracts the pinned revision from a `…/@<rev>/src/…` source URL, or `null`
/// when the URL carries no revision segment.
String? _sourceCodeRevision(String url) {
  final match = RegExp(r'@([^/@]+)/(?:src|ui-layouts)/').firstMatch(url);
  return match?.group(1);
}

bool hasPendingExtensionUpdate(Source source) {
  source.hydrateExtendedMetadata();
  final codeUpdate =
      source.version != null &&
      source.versionLast != null &&
      compareVersions(source.version!, source.versionLast!) < 0;
  return codeUpdate ||
      source.pendingUiLayoutVersion?.isNotEmpty == true ||
      source.pendingSourceRevision?.isNotEmpty == true;
}

String extensionUpdateLabel(Source source) {
  source.hydrateExtendedMetadata();
  final codeUpdate =
      source.version != null &&
      source.versionLast != null &&
      compareVersions(source.version!, source.versionLast!) < 0;
  final layout = source.pendingUiLayoutVersion;
  if (codeUpdate && layout?.isNotEmpty == true) {
    return 'v${source.versionLast} + UI $layout';
  }
  if (codeUpdate) return 'v${source.versionLast}';
  if (layout?.isNotEmpty == true) return 'UI $layout';
  // A re-pin without a version bump carries no version to show, but it is a
  // real code update the user can install.
  if (source.pendingSourceRevision?.isNotEmpty == true) return 'code mis à jour';
  return 'mise à jour';
}

/// Stable identity of the update currently offered for [source].
///
/// Combines the target code version and the pending layout version, so the
/// Notifications screen can tell "the update the user already acknowledged"
/// apart from "a newer update for the same extension". Used as the key of the
/// acknowledged-updates ledger in [ExtensionCatalogNotifications].
String extensionUpdateSignature(Source source) {
  source.hydrateExtendedMetadata();
  final code = source.versionLast?.trim() ?? '';
  final layout = source.pendingUiLayoutVersion?.trim() ?? '';
  return '${source.itemType.index}:${source.id ?? -1}:$code|$layout';
}

Future<void> _updateSource(
  Source source,
  Repo? repo,
  ItemType itemType,
) async {
  if (source.id != null) {
    extensionPageCache.invalidateSource(source);
  }
  AppLogger.log(
    'Downloading source code for "${source.name}" | url=${source.sourceCodeUrl}',
    tag: LogTag.extension_,
  );
  final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
  // Cache-bust : ajoute ?_=<epoch_ms> pour forcer un cache-miss sur raw.githubusercontent.com.
  // IMPORTANT: on utilise la concaténation (+) et non l'interpolation Dart ('\${...}')
  // car \$ est un escape Dart qui produit le texte littéral '\${...}' — pas le timestamp.
  final _rawUrl = source.sourceCodeUrl!;
  final _bustUrl = _rawUrl.contains('?')
      ? _rawUrl
      : _rawUrl + '?_=' + DateTime.now().millisecondsSinceEpoch.toString();
  final req = kIsWeb
      ? await _webProxyGet(_bustUrl)
      : await http.get(Uri.parse(_bustUrl));
  AppLogger.log(
    'Source code downloaded | status=${req.statusCode} | size=${req.bodyBytes.length}B | "${source.name}"',
    logLevel: req.statusCode == 200 ? LogLevel.info : LogLevel.error,
    tag: LogTag.extension_,
  );
  if (req.statusCode != 200) {
    throw Exception(
      'Download failed for "${source.name}": HTTP ${req.statusCode}',
    );
  }
  final sourceCode = req.body;

  Map<String, String> headers = {};
  source.sourceCode = sourceCode;
  try {
    headers = await getIsolateService.get<Map<String, String>>(
      source: source,
      serviceType: 'getHeaders',
    );
  } catch (e) {
    AppLogger.log(
      'getHeaders failed for "${source.name}" (non-fatal): $e',
      logLevel: LogLevel.warning,
      tag: LogTag.extension_,
      error: e,
      stackTrace: StackTrace.current,
    );
    headers = {};
  }

  final updatedSource = Source()
    ..headers = jsonEncode(headers)
    ..isAdded = true
    ..isActive = source.isActive ?? true
    ..isPinned = source.isPinned ?? false
    ..sourceCode = sourceCode
    ..sourceCodeUrl = source.sourceCodeUrl
    ..id = source.id
    ..apiUrl = source.apiUrl
    ..baseUrl = source.baseUrl
    ..dateFormat = source.dateFormat
    ..dateFormatLocale = source.dateFormatLocale
    ..hasCloudflare = source.hasCloudflare
    ..iconUrl = source.iconUrl
    ..typeSource = source.typeSource
    ..lang = source.lang
    ..isNsfw = source.isNsfw
    ..name = source.name
    ..version = source.version
    ..versionLast = source.version
    ..itemType = itemType
    ..isFullData = source.isFullData ?? false
    ..appMinVerReq = source.appMinVerReq
    ..sourceCodeLanguage = source.sourceCodeLanguage
    ..subCategories = source.subCategories
    ..supportsComments = source.supportsComments
    ..requiresAccount = source.requiresAccount
    ..supportsLogin = source.supportsLogin
    ..hasDRM = source.hasDRM
    ..isAggregator = source.isAggregator
    ..paywall = source.paywall
    ..upstream = source.upstream
    ..videoQualities = source.videoQualities
    ..contentSubtype = source.contentSubtype
    ..additionalParams = source.persistedAdditionalParams
    ..isObsolete = false
    ..notes = source.notes
    ..uiLayout = source.uiLayout
    ..uiLayoutVersion = source.uiLayoutVersion
    ..repo = repo
    ..updatedAt = DateTime.now().millisecondsSinceEpoch
    ..hydrateExtendedMetadata();

  if (source.uiLayout?.isNotEmpty == true) {
    final layoutSaved = await LayoutDownloader.instance.download(source);
    if (!layoutSaved) {
      throw StateError(
        'Le layout UI de ${source.name} n’a pas pu être installé.',
      );
    }
  }
  await isar.writeTxn(() async => isar.sources.put(updatedSource));
  unawaited(autoRegisterExtensionCookieSlot(updatedSource));
}

Future<void> _addNewSource(Source source, Repo? repo, ItemType itemType) async {
  AppLogger.log(
    'Registering new source "${source.name}" v${source.version} | lang=${source.lang}',
    logLevel: LogLevel.debug,
    tag: LogTag.extension_,
  );
  final newSource = Source()
    ..sourceCodeUrl = source.sourceCodeUrl
    ..id = source.id
    ..sourceCode = source.sourceCode
    ..apiUrl = source.apiUrl
    ..baseUrl = source.baseUrl
    ..dateFormat = source.dateFormat
    ..dateFormatLocale = source.dateFormatLocale
    ..hasCloudflare = source.hasCloudflare
    ..iconUrl = source.iconUrl
    ..typeSource = source.typeSource
    ..lang = source.lang
    ..isNsfw = source.isNsfw
    ..name = source.name
    ..version = source.version
    ..versionLast = source.version
    ..itemType = itemType
    ..sourceCodeLanguage = source.sourceCodeLanguage
    ..isFullData = source.isFullData ?? false
    ..appMinVerReq = source.appMinVerReq
    ..isObsolete = false
    ..subCategories = source.subCategories
    ..supportsComments = source.supportsComments
    ..requiresAccount = source.requiresAccount
    ..supportsLogin = source.supportsLogin
    ..hasDRM = source.hasDRM
    ..isAggregator = source.isAggregator
    ..paywall = source.paywall
    ..upstream = source.upstream
    ..videoQualities = source.videoQualities
    ..contentSubtype = source.contentSubtype
    ..additionalParams = source.persistedAdditionalParams
    ..notes = source.notes
    ..uiLayout = source.uiLayout
    ..uiLayoutVersion = source.uiLayoutVersion
    ..repo = repo
    ..updatedAt = DateTime.now().millisecondsSinceEpoch;
  if (source.uiLayout?.isNotEmpty == true) {
    final layoutSaved = await LayoutDownloader.instance.download(source);
    if (!layoutSaved) {
      throw StateError(
        'Le layout UI de ${source.name} n’a pas pu être installé.',
      );
    }
  }
  await isar.writeTxn(() async => isar.sources.put(newSource));
  unawaited(autoRegisterExtensionCookieSlot(newSource));
}

Future<void> checkIfSourceIsObsolete(
  List<Source> sourceList,
  Repo repo,
  ItemType itemType,
) async {
  // On web the mock Isar ignores all filter clauses (itemType, isLocal, etc.)
  // so the query returns every source in the store, not just the ones for
  // this repo/itemType. Running the obsolete-check with a polluted list
  // would incorrectly mark valid sources as obsolete, causing them to
  // disappear from the extension list. Skip it entirely on web.
  if (kIsWeb) return;
  if (sourceList.isEmpty) return;

  // isar_community can reject filters on nullable bool properties at
  // runtime. Read the collection without a filter and apply the equivalent
  // predicates in Dart.
  final sources = (await isar.sources.where().findAll())
      .where((source) => source.itemType == itemType && source.isLocal == false)
      .toList();

  if (sources.isEmpty) return;

  final sourceIds = sourceList
      .where((e) => e.id != null)
      .map((e) => e.id!)
      .toSet();

  if (sourceIds.isEmpty) return;

  final toUpdate = <Source>[];
  for (var source in sources) {
    final isNowObsolete =
        !sourceIds.contains(source.id) && source.repo?.jsonUrl == repo.jsonUrl;

    if (source.isObsolete != isNowObsolete) {
      source.isObsolete = isNowObsolete;
      source.updatedAt = DateTime.now().millisecondsSinceEpoch;
      toUpdate.add(source);
    }
  }
  if (toUpdate.isEmpty) return;

  await isar.writeTxn(() => isar.sources.putAll(toUpdate));
}

int compareVersions(String version1, String version2) {
  final v1Parts = version1.split('.');
  final v2Parts = version2.split('.');
  final maxLength = v1Parts.length > v2Parts.length
      ? v1Parts.length
      : v2Parts.length;

  for (var i = 0; i < maxLength; i++) {
    final v1Value = i < v1Parts.length ? (int.tryParse(v1Parts[i]) ?? 0) : 0;
    final v2Value = i < v2Parts.length ? (int.tryParse(v2Parts[i]) ?? 0) : 0;

    final comparison = v1Value.compareTo(v2Value);
    if (comparison != 0) return comparison;
  }

  return 0;
}

String _convertLang(dynamic e) {
  final lang = e['lang'];
  if (lang is String) {
    switch (lang) {
      case "‎العربية":
        return "ar";
      case "中文, 汉语, 漢語":
        return "zh";
      case "English":
        return "en";
      case "Français":
        return "fr";
      case "Bahasa Indonesia":
        return "id";
      case "日本語":
        return "ja";
      case "조선말, 한국어":
        return "ko";
      case "Polski":
        return "pl";
      case "Português":
        return "pt";
      case "Русский":
        return "ru";
      case "Español":
        return "es";
      case "ไทย":
        return "th";
      case "Türkçe":
        return "tr";
      case "Українська":
        return "uk";
      case "Tiếng Việt":
        return "vi";
      default:
        return "all";
    }
  }
  return "all";
}

/// Maps an extension index body to [Source] rows. Large bodies are mapped on a
/// worker isolate; [Source.fromJson] hydrates the metadata envelope there too.
Future<List<Source>> _mapIndexBody(String body, ItemType itemType) async {
  final info = await PackageInfo.fromPlatform();

  // Both the JSON decode and the per-entry `Source.fromJson` (which hydrates
  // the metadata envelope) are CPU-bound. Mapping a 1.9 MB watch index on the
  // UI isolate froze the reader for ~2.5 s, so run the whole map in a worker.
  if (body.length <= _isolateDecodeThreshold) {
    return _mapIndexBodySync(body, itemType, info.version);
  }
  return compute(_mapIndexBodyInIsolate, (body, itemType, info.version));
}

List<Source> _mapIndexBodyInIsolate((String, ItemType, String) args) {
  final (body, itemType, appVersion) = args;
  return _mapIndexBodySync(body, itemType, appVersion);
}

List<Source> _mapIndexBodySync(
  String body,
  ItemType itemType,
  String appVersion,
) {
  final decoded = _decodeIndexList(body);
  return decoded
      .expand((e) sync* {
        if (e['id'] is String &&
            e['name'] != null &&
            e['site'] != null &&
            e['lang'] != null &&
            e['version'] != null &&
            e['url'] != null &&
            e['iconUrl'] != null) {
          final src = Source.fromJson(e)
            ..apiUrl = ''
            ..appMinVerReq = ''
            ..dateFormat = ''
            ..dateFormatLocale = ''
            ..hasCloudflare = false
            ..headers = ''
            ..isActive = true
            ..isAdded = false
            ..isFullData = false
            ..isNsfw = false
            ..isPinned = false
            ..lastUsed = false
            ..sourceCode = ''
            ..typeSource = ''
            ..versionLast = '0.0.1'
            ..isObsolete = false
            ..isLocal = false
            ..lang = _convertLang(e)
            ..baseUrl = e['site']
            ..sourceCodeUrl = e['url']
            ..sourceCodeLanguage = SourceCodeLanguage.javascript
            ..itemType = ItemType.novel
            ..notes = "";
          src.id = 'lnreader-plugin-"${src.name}"."${src.lang}"'.hashCode;
          yield src;
        } else {
          yield Source.fromJson(e)..isActive = true;
        }
      })
      .where(
        (source) =>
            source.itemType == itemType &&
            (source.appMinVerReq == null ||
                source.appMinVerReq!.isEmpty ||
                compareVersions(appVersion, source.appMinVerReq!) > -1),
      )
      .toList();
}

/// Loads a repository index without writing anything to the database.
///
/// The restore flow uses it to find out whether an extension referenced by a
/// backup is still published, and under which id it can be installed.
Future<List<Source>> loadRepoCatalogue({
  required Repo? repo,
  required ItemType itemType,
  bool refresh = false,
}) async {
  final url = repo?.jsonUrl;
  if (url == null) return const [];
  final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
  final body = await _fetchIndexBody(
    url: url,
    http: http,
    forceRefresh: refresh,
  );
  return _mapIndexBody(body, itemType);
}

List<dynamic> _decodeIndexList(String body) => jsonDecode(body) as List<dynamic>;
