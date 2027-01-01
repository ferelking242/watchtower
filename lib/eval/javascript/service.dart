import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:watchtower/stubs/js_runtime_exports.dart';
import 'package:watchtower/stubs/js_bytecode_stub.dart'
    if (dart.library.ffi) 'package:watchtower/stubs/js_bytecode_native.dart'
    as js_bytecode;
import 'package:watchtower/eval/javascript/dom_selector.dart';
import 'package:watchtower/eval/javascript/extractors.dart';
import 'package:watchtower/eval/javascript/http.dart';
import 'package:watchtower/eval/javascript/js_polyfills.dart';
import 'package:watchtower/eval/javascript/preferences.dart';
import 'package:watchtower/eval/javascript/runtime_config.dart';
import 'package:watchtower/eval/javascript/utils.dart';
import 'package:watchtower/services/http/persisted_request_metadata.dart';
import 'package:watchtower/eval/model/filter.dart';
import 'package:watchtower/eval/model/extension_account.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/eval/model/m_pages.dart';
import 'package:watchtower/eval/model/source_preference.dart';
import 'package:watchtower/models/page.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/utils/log/logger.dart';

import '../interface.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Structured log helpers — routes directly into AppLogger so that every
// extension method call (getPopular, getDetail, getVideoList …) is visible
// in the in-app log overlay and written to the session log file.
//
// All four helpers are free functions so they can be called from the
// top-level helpers below without a class instance.
// ─────────────────────────────────────────────────────────────────────────────
void _extLog(String level, String msg) {
  // The isolate bridge already logs the call start (`→`) and end (`←`); the
  // per-method entry lines (`MKissa[en] · getDetail origin=…`) duplicate them.
  // Keep result lines (`… → 12 items`), warnings and errors.
  if (level == 'INFO' && msg.contains(' · ') && !msg.contains('→')) return;
  final lvl = switch (level) {
    'ERROR' => LogLevel.error,
    'WARN' => LogLevel.warning,
    'INFO' => LogLevel.info,
    _ => LogLevel.debug,
  };
  AppLogger.log(msg, logLevel: lvl, tag: LogTag.extension_);
}

void _extDebug(String msg) => _extLog('DEBUG', msg);
void _extInfo(String msg) => _extLog('INFO', msg);
void _extWarn(String msg) => _extLog('WARN', msg);
void _extError(String msg) => _extLog('ERROR', msg);

/// Truncate long strings for log readability.
String _t(String s, [int max = 100]) =>
    s.length <= max ? s : '${s.substring(0, max)}…';

/// One-line cover summary for a returned list: how many items carry a
/// non-empty `imageUrl`, the hosts seen, and the first few titles whose
/// `imageUrl` is empty. A card with an empty field and a card whose download
/// failed both render the placeholder, so this line tells the two apart
/// without guessing.
String _coverSummary(List<MManga>? list) {
  if (list == null || list.isEmpty) return 'covers 0/0';
  var withUrl = 0;
  final hosts = <String, int>{};
  final empty = <String>[];
  for (final m in list) {
    final u = m.imageUrl?.trim();
    if (u == null || u.isEmpty) {
      if (empty.length < 3) empty.add(m.name ?? '<sans nom>');
      continue;
    }
    withUrl++;
    final host = Uri.tryParse(u)?.host ?? '?';
    hosts[host] = (hosts[host] ?? 0) + 1;
  }
  final buf = StringBuffer('covers $withUrl/${list.length}');
  if (hosts.isNotEmpty) {
    final sorted = hosts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    buf.write(' · ${sorted.map((e) => '${e.key}×${e.value}').join(', ')}');
  }
  if (empty.isNotEmpty) {
    buf.write(' · ⚠ imageUrl vide: ${empty.join(' | ')}');
  }
  return buf.toString();
}

class JsExtensionService implements ExtensionService {
  static const _maxBytecodeCacheEntries = 32;
  static const _maxBytecodeCacheBytes = 32 * 1024 * 1024;
  static final LinkedHashMap<String, Uint8List> _bytecodeCache =
      LinkedHashMap<String, Uint8List>();
  static int _bytecodeCacheBytes = 0;

  late JavascriptRuntime runtime;
  @override
  late Source source;
  bool _isInitialized = false;
  late JsDomSelector _jsDomSelector;

  JsExtensionService(this.source);

  /// Human-readable identifier used in every log line: "ZinManga[fr]".
  String get _id => '${source.name ?? source.id}[${source.lang ?? "?"}]';

  String _bytecodeCacheKey(String script) {
    final digest = crypto.sha256.convert(utf8.encode(script)).toString();
    return '${source.id}|${source.version}|${source.versionLast}|'
        '${source.updatedAt}|$digest';
  }

  static Uint8List? _takeCachedBytecode(String key) {
    final bytecode = _bytecodeCache.remove(key);
    if (bytecode == null) return null;
    _bytecodeCache[key] = bytecode;
    return bytecode;
  }

  static void _removeCachedBytecode(String key) {
    final bytecode = _bytecodeCache.remove(key);
    if (bytecode != null) _bytecodeCacheBytes -= bytecode.length;
  }

  static void _storeBytecode(String key, Uint8List bytecode) {
    if (bytecode.isEmpty || bytecode.length > _maxBytecodeCacheBytes) return;

    _removeCachedBytecode(key);
    while (_bytecodeCache.isNotEmpty &&
        (_bytecodeCache.length >= _maxBytecodeCacheEntries ||
            _bytecodeCacheBytes + bytecode.length > _maxBytecodeCacheBytes)) {
      final oldestKey = _bytecodeCache.keys.first;
      _removeCachedBytecode(oldestKey);
    }

    final copy = Uint8List.fromList(bytecode);
    _bytecodeCache[key] = copy;
    _bytecodeCacheBytes += copy.length;
  }

  void _init() {
    if (_isInitialized) return;
    _extDebug('$_id · init START');
    // Creating the engine installs the FFI callback trampoline, which is the
    // first point where a native fault can kill the process with no Dart
    // unwind. Get the trail on disk before handing control over.
    AppLogger.flushSync();
    runtime = getJavascriptRuntime(
      stackSize: JsRuntimeConfig.stackSizeBytes,
      timeout: JsRuntimeConfig.executionTimeoutMs,
      memoryLimit: JsRuntimeConfig.memoryLimitBytes,
      gcThreshold: JsRuntimeConfig.gcThresholdBytes,
    );
    // QuickJS ships no URL/URLSearchParams; extensions build their request
    // URLs with `new URL(path, baseUrl)`, so install them before any source
    // code runs.
    runtime.evaluate(kJsUrlPolyfill);
    JsHttpClient(runtime, sourceId: source.id).init();
    _jsDomSelector = JsDomSelector(runtime)..init();
    JsUtils(runtime, sourceId: source.id).init();
    JsVideosExtractors(runtime).init();
    JsPreferences(runtime, source).init();
    final sourceJson = jsonEncode(source.toMSource().toJson());

    runtime.evaluate('''
class MProvider {
    get source() {
        return $sourceJson;
    }
    get supportsLatest() {
        throw new Error("supportsLatest not implemented");
    }
    getHeaders(url) {
        throw new Error("getHeaders not implemented");
    }
    async getPopular(page) {
        throw new Error("getPopular not implemented");
    }
    async getLatestUpdates(page) {
        throw new Error("getLatestUpdates not implemented");
    }
    async search(query, page, filters) {
        throw new Error("search not implemented");
    }
    async getDetail(url) {
        throw new Error("getDetail not implemented");
    }
    async getPageList() {
        throw new Error("getPageList not implemented");
    }
    async getVideoList(url) {
        throw new Error("getVideoList not implemented");
    }
    async getHtmlContent(name, url) {
        throw new Error("getHtmlContent not implemented");
    }
    async cleanHtmlContent(html) {
        throw new Error("cleanHtmlContent not implemented");
    }
    getFilterList() {
        throw new Error("getFilterList not implemented");
    }
    getSourcePreferences() {
        throw new Error("getSourcePreferences not implemented");
    }
    async getCustomList(id, page) {
        throw new Error("getCustomList not implemented for id: " + id);
    }
    async getRecommendations(url) { return []; }
    async getComments(url) { return []; }
    async getSuggestions(query) { return []; }
    async getAccount() { return null; }
    async getFavorites() { return []; }
    async getSubscription() { return null; }
    async getPremiumStatus() { return null; }
    // ── Generic search/filter fallback helpers ──────────────────────────────
    // Available on every extension via `this.fallbackSearch(...)` and
    // `this.safeApplyFilters(...)` so extensions that have no native search
    // or filter support (or only partial support) can still behave
    // correctly instead of ignoring the query or crashing.
    _normalizeForSearch(s) {
        return String(s || "")
            .toLowerCase()
            .normalize("NFD")
            .replace(/[\\u0300-\\u036f]/g, "");
    }
    fallbackSearch(list, query, keys) {
        const q = this._normalizeForSearch(query).trim();
        if (!Array.isArray(list) || !q) return list || [];
        const fields = Array.isArray(keys) && keys.length ? keys : ["name", "title"];
        return list.filter((item) => {
            if (!item) return false;
            return fields.some((k) => this._normalizeForSearch(item[k]).includes(q));
        });
    }
    // Applies a list of {type, values/filterList} style filters to a list of
    // items, skipping any filter whose shape/predicate isn't understood or
    // whose accessor throws — so one unsupported filter never blocks or
    // crashes the whole search.
    safeApplyFilters(list, filters, predicate) {
        if (!Array.isArray(list)) return [];
        if (!Array.isArray(filters) || !filters.length || typeof predicate !== "function") {
            return list;
        }
        return list.filter((item) => {
            try {
                return predicate(item, filters);
            } catch (e) {
                return true;
            }
        });
    }
}
async function jsonStringify(fn) {
    return JSON.stringify(await fn());
}
// extLog(level, msg) — extension JS code can call this to emit structured
// logs into the in-app overlay at the correct level (info/warn/error/debug).
function extLog(level, msg) {
    sendMessage("ext_log", JSON.stringify([String(level), String(msg)]));
}
''');
    // Bridge: JS extLog(level, msg) → Dart _extLog → AppLogger
    runtime.onMessage('ext_log', (dynamic args) {
      if (args is List && args.length >= 2) {
        _extLog(
          (args[0] as String?)?.toUpperCase() ?? 'DEBUG',
          args[1]?.toString() ?? '',
        );
      }
      return null;
    });
    String _normalizeJsExtensionCode(String code) {
      final buf = StringBuffer();
      bool inSingle = false, inDouble = false, inBack = false;
      bool inLineComment = false, inBlockComment = false, inRegex = false;
      bool regexInClass = false;
      String? prev;
      for (var i = 0; i < code.length; i++) {
        final ch = code[i];
        final next = i + 1 < code.length ? code[i + 1] : '';
        if (inLineComment) {
          buf.write(ch);
          if (ch == '\n') inLineComment = false;
        } else if (inBlockComment) {
          buf.write(ch);
          if (ch == '*' && next == '/') {
            buf.write(next);
            i++;
            inBlockComment = false;
          }
        } else if (inSingle) {
          buf.write(ch);
          if (ch == '\\' && next.isNotEmpty) {
            buf.write(next);
            i++;
          } else if (ch == "'") {
            inSingle = false;
          }
        } else if (inDouble) {
          buf.write(ch);
          if (ch == '\\' && next.isNotEmpty) {
            buf.write(next);
            i++;
          } else if (ch == '"') {
            inDouble = false;
          }
        } else if (inBack) {
          buf.write(ch);
          if (ch == '\\' && next.isNotEmpty) {
            buf.write(next);
            i++;
          } else if (ch == '`') {
            inBack = false;
          }
        } else if (inRegex) {
          if (ch == '\\' && next.isNotEmpty) {
            buf.write(ch);
            buf.write(next);
            i++;
          } else if (ch == '[') {
            regexInClass = true;
            buf.write(ch);
          } else if (ch == ']') {
            regexInClass = false;
            buf.write(ch);
          } else if (ch == '/' && !regexInClass) {
            inRegex = false;
            buf.write(ch);
          } else if (ch == '\n' ||
              ch == '\r' ||
              ch.codeUnitAt(0) == 0x2028 ||
              ch.codeUnitAt(0) == 0x2029) {
            buf.write('\\n');
          } else {
            buf.write(ch);
          }
        } else {
          if (ch == '/' && next == '/') {
            inLineComment = true;
            buf.write(ch);
          } else if (ch == '/' && next == '*') {
            inBlockComment = true;
            buf.write(ch);
          } else if (ch == "'") {
            inSingle = true;
            buf.write(ch);
          } else if (ch == '"') {
            inDouble = true;
            buf.write(ch);
          } else if (ch == '`') {
            inBack = true;
            buf.write(ch);
          } else if (ch == '/') {
            final p = prev ?? '';
            const continuators = {
              '',
              '(',
              ',',
              '=',
              ':',
              '[',
              '!',
              '&',
              '|',
              '?',
              '{',
              '}',
              ';',
              '+',
              '-',
              '*',
              '%',
              '<',
              '>',
              '^',
              '~',
              '\n',
            };
            if (continuators.contains(p)) {
              inRegex = true;
              regexInClass = false;
            }
            buf.write(ch);
          } else {
            buf.write(ch);
          }
        }
        if (ch.trim().isNotEmpty) prev = ch;
      }
      return buf.toString();
    }

    final extensionScript =
        '${_normalizeJsExtensionCode(source.sourceCode ?? '')}\n'
        'var extention = new DefaultExtension();\n'
        // Older/imported extensions reference the conventional `main` alias.
        // Without it every call died with "Undefined variable: main" even
        // though the extension itself was fine.
        'if (typeof main === "undefined") { var main = extention; }';
    final _initResult = _evaluateExtensionScript(extensionScript);
    if (_initResult.isError) {
      _extError(
        '$_id · init FAILED ← JS CRASH (bug in extension code): ${_initResult.stringResult}',
      );
      throw Exception(
        'Extension "$_id" failed to initialise: ${_initResult.stringResult}',
      );
    }
    _isInitialized = true;
    _extDebug('$_id · init OK');
  }

  JsEvalResult _evaluateExtensionScript(String script) {
    if (kIsWeb) return runtime.evaluate(script);

    // Entering QuickJS is the one step in the app that can end the process in
    // native code with no Dart unwind. Flush first so the log already holds
    // everything that led here.
    AppLogger.flushSync();

    final cacheKey = _bytecodeCacheKey(script);
    final cachedBytecode = _takeCachedBytecode(cacheKey);
    final Uint8List bytecode;
    if (cachedBytecode != null) {
      bytecode = cachedBytecode;
      _extDebug('$_id · bytecode cache HIT (${bytecode.length} bytes)');
    } else {
      try {
        final compiledBytecode = js_bytecode.compileJs(
          runtime,
          script,
          'extension-${source.id ?? source.name ?? "unknown"}.js',
        );
        if (compiledBytecode.isEmpty) {
          throw StateError('QuickJS returned empty bytecode');
        }
        bytecode = compiledBytecode;
        _storeBytecode(cacheKey, bytecode);
        _extDebug('$_id · bytecode compiled (${bytecode.length} bytes)');
      } catch (error) {
        _extWarn(
          '$_id · bytecode compile unavailable; using source evaluation: $error',
        );
        return runtime.evaluate(script);
      }
    }

    late final JsEvalResult result;
    try {
      result = js_bytecode.evalBytecode(runtime, bytecode);
    } catch (error) {
      _removeCachedBytecode(cacheKey);
      _extWarn(
        '$_id · bytecode evaluation unavailable; retrying source evaluation: $error',
      );
      return runtime.evaluate(script);
    }
    if (result.isError) {
      _removeCachedBytecode(cacheKey);
      _extWarn('$_id · cached bytecode rejected; retrying source evaluation');
      return runtime.evaluate(script);
    }
    return result;
  }

  @override
  void dispose() {
    if (!_isInitialized) return;
    _isInitialized = false;
    try {
      _jsDomSelector.dispose();
    } catch (_) {}
    // Releasing the native engine is mandatory. Leaving it alive kept the
    // FFI trampoline installed after Dart had dropped every reference to this
    // service: the orphaned runtime could still run a pending promise job and
    // call `js_channel`, which then jumped into a freed Dart callback — the
    // `libqjs.so (js_channel+100)` SIGSEGV with a null fault address.
    try {
      runtime.dispose();
    } catch (error) {
      _extWarn('$_id · engine release failed: $error');
    }
    _extDebug('$_id · disposed');
  }

  @override
  Map<String, String> getHeaders() {
    return _extensionCall<Map>(
      'getHeaders(${jsonEncode(source.baseUrl ?? '')})',
      {},
    ).toMapStringString!;
  }

  @override
  bool get supportsLatest {
    return _extensionCall<bool>('supportsLatest', true);
  }

  @override
  String get sourceBaseUrl {
    return source.baseUrl!;
  }

  // ── Browse operations ────────────────────────────────────────────────────

  @override
  Future<MPages> getPopular(int page) async {
    _extInfo('$_id · getPopular page=$page');
    final result = MPages.fromJson(
      await _extensionCallAsync('getPopular($page)'),
    );
    final popCount = result.list?.length ?? 0;
    if (popCount == 0) {
      _extWarn(
        '$_id · getPopular page=$page → 0 items ← extension returned empty list',
      );
    } else {
      _extInfo(
        '$_id · getPopular page=$page → $popCount items  hasNext=${result.hasNextPage}  ${_coverSummary(result.list)}',
      );
    }
    return result;
  }

  @override
  Future<MPages> getLatestUpdates(int page) async {
    _extInfo('$_id · getLatestUpdates page=$page');
    final result = MPages.fromJson(
      await _extensionCallAsync('getLatestUpdates($page)'),
    );
    final latCount = result.list?.length ?? 0;
    if (latCount == 0) {
      _extWarn(
        '$_id · getLatestUpdates page=$page → 0 items ← extension returned empty list',
      );
    } else {
      _extInfo(
        '$_id · getLatestUpdates page=$page → $latCount items  hasNext=${result.hasNextPage}  ${_coverSummary(result.list)}',
      );
    }
    return result;
  }

  @override
  Future<MPages> search(String query, int page, List<dynamic> filters) async {
    _extInfo(
      '$_id · search q="${_t(query, 60)}" page=$page filters=${filters.length}',
    );
    final result = MPages.fromJson(
      await _extensionCallAsync(
        'search(${jsonEncode(query)},$page,${jsonEncode(filterValuesListToJson(filters))})',
      ),
    );
    final srchCount = result.list?.length ?? 0;
    if (srchCount == 0) {
      _extWarn(
        '$_id · search q="${_t(query, 60)}" → 0 items ← extension returned empty list',
      );
    } else {
      _extInfo(
        '$_id · search q="${_t(query, 60)}" → $srchCount items  hasNext=${result.hasNextPage}  ${_coverSummary(result.list)}',
      );
    }
    return result;
  }

  // ── Detail & content operations ──────────────────────────────────────────

  @override
  Future<MManga> getDetail(String url) async {
    _extInfo('$_id · getDetail origin=${safeUrlOriginForLog(url)}');
    final result = MManga.fromJson(
      await _extensionCallAsync('getDetail(${jsonEncode(url)})'),
    );
    final chapCount = result.chapters?.length ?? 0;
    if (chapCount == 0) {
      _extWarn(
        '$_id · getDetail → name="${result.name}"  chapters=0 ← no chapters returned; check JS getDetail()',
      );
    } else {
      _extInfo('$_id · getDetail → name="${result.name}"  chapters=$chapCount');
    }
    return result;
  }

  @override
  Future<List<PageUrl>> getPageList(String url) async {
    _extInfo('$_id · getPageList origin=${safeUrlOriginForLog(url)}');
    final pages = LinkedHashSet<PageUrl>(
      equals: (a, b) => a.url == b.url,
      hashCode: (p) => p.url.hashCode,
    );

    for (final e in await _extensionCallAsync<List>(
      'getPageList(${jsonEncode(url)})',
    )) {
      if (e != null) {
        final page = e is String
            ? PageUrl(e.trim())
            : PageUrl.fromJson((e as Map).toMapStringDynamic!);
        pages.add(page);
      }
    }

    final result = pages.toList();
    if (result.isEmpty) {
      _extWarn(
        '$_id · getPageList → 0 pages ← extension returned empty list; '
        'check JS getPageList() or the chapter URL passed to it',
      );
    } else {
      _extInfo(
        '$_id · getPageList → ${result.length} pages  '
        'origin[0]=${safeUrlOriginForLog(result.first.url)}',
      );
      if (result.length > 1) {
        _extDebug(
          '$_id · getPageList  origin[last]='
          '${safeUrlOriginForLog(result.last.url)}',
        );
      }
    }
    return result;
  }

  @override
  Future<List<Video>> getVideoList(String url) async {
    _extInfo('$_id · getVideoList origin=${safeUrlOriginForLog(url)}');
    final videos = LinkedHashSet<Video>(
      equals: (a, b) => a.url == b.url && a.originalUrl == b.originalUrl,
      hashCode: (v) => Object.hash(v.url, v.originalUrl),
    );

    int _vidSkipped = 0;
    for (final element in await _extensionCallAsync<List>(
      'getVideoList(${jsonEncode(url)})',
    )) {
      // Older extensions advertised the watch page as a "Web player" entry so
      // the in-app browser would open it, but Video has no kind field: mpv got
      // HTML, never decoded a frame, and the watchdog failed the chapter ~20 s
      // later. Drop those entries here so a stale extension cannot stall
      // playback; the player then reports "no source" immediately.
      final rawKind = element['kind'] ?? element['type'];
      final kind = rawKind?.toString().toLowerCase() ?? '';
      if (kind == 'webview') {
        _vidSkipped++;
        _extWarn(
          '$_id · getVideoList  dropped webview entry '
          '← Video has no webview support; mpv would be handed HTML and hang',
        );
        continue;
      }
      // A source that has no `kind` field can still return the watch page as
      // its only "stream" — the same HTML the player was opened from. mpv then
      // probes 200 and waits forever for a first frame, so the chapter fails
      // ~20 s later with no usable error. Drop any entry pointing back at the
      // page itself unless it carries a media extension.
      final entryUrl = element['url']?.toString() ?? '';
      if (entryUrl.isNotEmpty &&
          entryUrl == url &&
          !_looksLikeMediaUrl(entryUrl)) {
        _vidSkipped++;
        _extWarn(
          '$_id · getVideoList  dropped page-as-stream entry '
          '← entry points at the watch page, not a media URL; '
          'mpv would probe 200 and never decode a frame',
        );
        continue;
      }
      if (element['url'] != null && element['originalUrl'] != null) {
        videos.add(Video.fromJson(element));
      } else {
        _vidSkipped++;
        _extWarn(
          '$_id · getVideoList  skipped entry missing url/originalUrl: '
          '${element.toString().length > 120 ? element.toString().substring(0, 120) + "…" : element}',
        );
      }
    }

    final result = videos.toList();
    if (_vidSkipped > 0 && result.isEmpty) {
      _extError(
        '$_id · getVideoList → 0 usable videos ($_vidSkipped entries unusable: '
        'webview kind or null url/originalUrl) '
        '← check JS getVideoList() — this causes infinite-loading',
      );
    } else if (result.isEmpty) {
      _extError(
        '$_id · getVideoList → 0 videos ← extension returned empty list; '
        'check JS getVideoList() or the episode URL — this causes infinite-loading',
      );
    } else {
      _extInfo(
        '$_id · getVideoList → ${result.length} video(s)'
        '${_vidSkipped > 0 ? "  ($_vidSkipped skipped — null url)" : ""}',
      );
      for (var i = 0; i < result.length; i++) {
        _extDebug(
          '$_id · getVideoList  [${i + 1}] quality="${result[i].quality}"  '
          'origin=${safeUrlOriginForLog(result[i].originalUrl)}',
        );
      }
    }
    return result;
  }

  /// True when [url] carries an extension mpv can demux: HLS playlists,
  /// progressive video containers and DASH manifests. Used to tell a real
  /// stream apart from an entry that only echoes the page URL.
  static bool _looksLikeMediaUrl(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    return path.endsWith('.m3u8') ||
        path.endsWith('.mpd') ||
        path.endsWith('.mp4') ||
        path.endsWith('.mkv') ||
        path.endsWith('.webm') ||
        path.endsWith('.ts') ||
        path.endsWith('.mov') ||
        path.endsWith('.avi');
  }

  // ── LN / HTML content operations ─────────────────────────────────────────

  @override
  Future<String> getHtmlContent(String name, String url) async {
    _extDebug(
      '$_id · getHtmlContent name="$name" origin=${safeUrlOriginForLog(url)}',
    );
    _init();
    final res = (await runtime.handlePromise(
      await runtime.evaluateAsync(
        'jsonStringify(() => extention.getHtmlContent(${jsonEncode(name)}, ${jsonEncode(url)}))',
      ),
    )).stringResult;
    _extDebug('$_id · getHtmlContent → ${res.length} chars');
    return res;
  }

  @override
  Future<String> cleanHtmlContent(String html) async {
    _extDebug('$_id · cleanHtmlContent input=${html.length} chars');
    _init();
    final res = (await runtime.handlePromise(
      await runtime.evaluateAsync(
        'jsonStringify(() => extention.cleanHtmlContent(${jsonEncode(html)}))',
      ),
    )).stringResult;
    _extDebug('$_id · cleanHtmlContent → ${res.length} chars');
    return res;
  }

  // ── Filter / preference / custom-list operations ─────────────────────────

  @override
  FilterList getFilterList([String? context]) {
    List<dynamic> list;
    try {
      final call = context == null
          ? 'getFilterList()'
          : 'getFilterList(${jsonEncode(context)})';
      list = fromJsonFilterValuesToList(_extensionCall(call, []));
    } catch (e) {
      _extWarn('$_id · getFilterList FAILED ← $e');
      list = [];
    }
    return FilterList(list);
  }

  @override
  List<SourcePreference> getSourcePreferences() {
    try {
      return _extensionCall(
        'getSourcePreferences()',
        [],
      ).map((e) => SourcePreference.fromJson(e)..sourceId = source.id).toList();
    } catch (e) {
      _extWarn('$_id · getSourcePreferences FAILED ← $e');
      return [];
    }
  }

  @override
  Future<List<String>> getSuggestions(String query) async {
    try {
      final result = await _extensionCallAsync<List>(
        'getSuggestions(' + jsonEncode(query) + ')',
      );
      return result.map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getRecommendations(String url) async {
    _extInfo(
      '$_id · getRecommendations origin=${safeUrlOriginForLog(url)}',
    );
    try {
      final raw = await _extensionCallAsync<List>(
        'getRecommendations(' + jsonEncode(url) + ')',
      );
      return raw
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    } catch (e) {
      _extWarn('$_id · getRecommendations FAILED <- $e');
      return [];
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getComments(String url) async {
    _extInfo('$_id · getComments origin=${safeUrlOriginForLog(url)}');
    try {
      final raw = await _extensionCallAsync<List>(
        'getComments(' + jsonEncode(url) + ')',
      );
      return raw
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    } catch (e) {
      _extWarn('$_id · getComments FAILED <- $e');
      return [];
    }
  }

  @override
  Future<ExtensionAccount?> getAccount() async {
    final raw = await _extensionCallAsync<dynamic>('getAccount()');
    if (raw == null) return null;
    if (raw is! Map) {
      throw FormatException(
        'Extension getAccount() must return an object or null',
      );
    }
    return ExtensionAccount.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<List<Map<String, dynamic>>> getFavorites() async {
    final raw = await _extensionCallAsync<List>('getFavorites()');
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>?> getSubscription() async {
    final raw = await _extensionCallAsync<dynamic>('getSubscription()');
    if (raw == null) return null;
    if (raw is! Map) {
      throw FormatException(
        'Extension getSubscription() must return an object or null',
      );
    }
    return Map<String, dynamic>.from(raw);
  }

  @override
  Future<bool?> getPremiumStatus() async {
    final raw = await _extensionCallAsync<dynamic>('getPremiumStatus()');
    if (raw == null) return null;
    if (raw is! bool) {
      throw FormatException(
        'Extension getPremiumStatus() must return a boolean or null',
      );
    }
    return raw;
  }

  @override
  Future<MPages> getCustomList(String id, int page) async {
    _extInfo('$_id · getCustomList id="$id" page=$page');
    final result = MPages.fromJson(
      await _extensionCallAsync('getCustomList(${jsonEncode(id)},$page)'),
    );
    final clCount = result.list?.length ?? 0;
    if (clCount == 0) {
      _extWarn(
        '$_id · getCustomList id="$id" → 0 items ← extension returned empty list',
      );
    } else {
      _extInfo(
        '$_id · getCustomList id="$id" → $clCount items  ${_coverSummary(result.list)}',
      );
    }
    return result;
  }

  // ── Low-level runtime helpers ─────────────────────────────────────────────

  T _extensionCall<T>(String call, T def) {
    _init();
    try {
      final res = runtime.evaluate('JSON.stringify(extention.$call)');
      return jsonDecode(res.stringResult) as T;
    } catch (_) {
      if (def != null) return def;
      rethrow;
    }
  }

  /// Invokes an async JS method, measures wall-clock time, and emits
  /// structured log lines that clearly identify WHERE a failure occurred:
  ///
  ///   "JS CRASH"          → bug is in the extension JS code
  ///   "JSON parse FAILED" → extension returned malformed data (JS bug)
  ///   "empty result"      → extension JS returned undefined/null (JS bug)
  ///
  /// Any SocketException / HttpException that surfaces here comes from the
  /// HTTP layer (JsHttpClient) and is a network error, not a JS logic bug.
  Future<T> _extensionCallAsync<T>(String call) async {
    _init();
    // Same reason as _evaluateExtensionScript: the promise is driven by native
    // callbacks, so make sure the log is on disk before handing control over.
    AppLogger.flushSync();
    final sw = Stopwatch()..start();
    final method = call.contains('(')
        ? call.substring(0, call.indexOf('('))
        : call;

    final promised = await runtime.handlePromise(
      await runtime.evaluateAsync('jsonStringify(() => extention.$call)'),
    );
    sw.stop();

    if (promised.isError) {
      // A request that never reached the server (DNS, TLS, socket, timeout) is
      // a network failure, not an extension bug: report it as such so callers
      // can retry it and so the log stops blaming the extension JS.
      final transportError = transportErrorFromJsMessage(promised.stringResult);
      if (transportError != null) {
        _extError(
          '$_id · $method NETWORK FAILED ${sw.elapsedMilliseconds}ms '
          '← $transportError',
        );
        throw ExtensionTransportError(transportError);
      }
      _extError(
        '$_id · $method FAILED ${sw.elapsedMilliseconds}ms '
        '← JS CRASH (bug in extension): ${promised.stringResult}',
      );
      throw Exception(
        'Extension JS error in "$call": ${promised.stringResult}',
      );
    }

    final raw = promised.stringResult;
    if (raw.isEmpty) {
      _extError(
        '$_id · $method returned empty/null after ${sw.elapsedMilliseconds}ms '
        '← extension JS returned undefined or null',
      );
      throw Exception('Extension returned empty result for "$call"');
    }

    try {
      final decoded = jsonDecode(raw) as T;
      _extDebug(
        '$_id · $method OK ${sw.elapsedMilliseconds}ms  (${raw.length} bytes JSON)',
      );
      // Always log a raw JSON snippet at DEBUG level so silent empty-list
      // returns ("Aucun résultat retourné") are diagnosable without Extreme mode.
      _extDebug(
        '$_id · $method  raw[0..200]=${raw.length > 200 ? "${raw.substring(0, 200)}…" : raw}',
      );
      return decoded;
    } on FormatException catch (e) {
      _extError(
        '$_id · $method JSON parse FAILED ${sw.elapsedMilliseconds}ms '
        '← extension returned invalid JSON: $e  '
        'raw[0..120]=${raw.length > 120 ? raw.substring(0, 120) : raw}',
      );
      throw Exception(
        'Extension result is not valid JSON for "$call" '
        '(got: ${raw.length > 120 ? raw.substring(0, 120) : raw}): $e',
      );
    }
  }
}
