import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:path_provider/path_provider.dart';

/// Durable copy of the raw marketplace index bodies.
///
/// The catalogue used to live in memory only, so every cold start of the
/// Marketplace waited on two HTTP round trips before the first card could be
/// painted. The raw bodies are kept here and re-parsed on launch: the parser is
/// the same one the network path uses, so a cached page is indistinguishable
/// from a fetched one, and the refresh still runs in the background.
class MarketplaceIndexCache {
  MarketplaceIndexCache._();

  static final MarketplaceIndexCache instance = MarketplaceIndexCache._();

  /// Older indexes are still shown, but the network refresh is what the user
  /// sees next; a day keeps a stale catalogue from hiding new extensions.
  static const Duration ttl = Duration(hours: 24);

  File? _file;

  Future<File> _cacheFile() async {
    final existing = _file;
    if (existing != null) return existing;
    final dir = await getApplicationSupportDirectory();
    final cacheDir = Directory('${dir.path}/cache');
    await cacheDir.create(recursive: true);
    return _file = File('${cacheDir.path}/marketplace_index.json');
  }

  /// Raw index bodies keyed by their URL, or null when nothing usable is on
  /// disk. Never throws: a cache miss must not break the Marketplace.
  Future<Map<String, String>?> read() async {
    try {
      final file = await _cacheFile();
      if (!await file.exists()) return null;
      final age = DateTime.now().difference(await file.lastModified());
      if (age > ttl) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      final savedAt = decoded['savedAt'];
      if (savedAt is! int) return null;
      final bodies = decoded['bodies'];
      if (bodies is! Map) return null;
      final result = <String, String>{
        for (final entry in bodies.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
      return result.isEmpty ? null : result;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(Map<String, String> bodies) async {
    if (bodies.isEmpty) return;
    try {
      final file = await _cacheFile();
      await file.writeAsString(
        jsonEncode({
          'savedAt': DateTime.now().millisecondsSinceEpoch,
          'bodies': bodies,
        }),
      );
    } catch (_) {
      // Caching is an optimisation; the network path stays authoritative.
    }
  }
}
