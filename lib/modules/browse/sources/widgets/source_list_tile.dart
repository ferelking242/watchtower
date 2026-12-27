import 'dart:async';
import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/services/anti_bot/browser_capture.dart';
import 'package:watchtower/services/icon_cache_service.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';
import 'package:watchtower/modules/browse/widgets/custom_sections_sheet.dart';
import 'package:watchtower/utils/language.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/tv.dart';

class SourceListTile extends StatelessWidget {
  final ItemType itemType;
  final Source source;

  bool get isLocal => source.name == "local" && source.lang == "";

  const SourceListTile({
    super.key,
    required this.source,
    required this.itemType,
  });

  @override
  Widget build(BuildContext context) {
    final lang = source.sourceCodeLanguage;
    final isJs = lang == SourceCodeLanguage.javascript;
    final isDart = lang == SourceCodeLanguage.dart;

    return Consumer(
      builder: (context, ref, child) => ListTile(
        focusColor: tvFocusWash(
          context,
          Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
        ),
        onTap: () {
          if (!isLocal) {
            // The Browse → Short surface is authoritative: a short source
            // persisted with a stale type must open the short home and be
            // repaired here, otherwise the tap routes to the manga home.
            if (itemType == ItemType.short &&
                source.itemType != ItemType.short) {
              isar.writeTxnSync(() {
                isar.sources.putSync(
                  source
                    ..itemType = ItemType.short
                    ..updatedAt = DateTime.now().millisecondsSinceEpoch,
                );
              });
            }
            final sources = isar.sources
                .filter()
                .itemTypeEqualTo(itemType)
                .findAllSync();
            isar.writeTxnSync(() {
              for (var src in sources) {
                isar.sources.putSync(
                  src
                    ..lastUsed = src.id == source.id ? true : false
                    ..updatedAt = DateTime.now().millisecondsSinceEpoch,
                );
              }
            });
          }
          AppLogger.log(
            'Open source: "${source.name}" [${source.lang}] '
            '· type=${source.itemType.name} · id=${source.id}',
            tag: LogTag.extension_,
          );
          // Boot the hidden browser session now: the managed challenge can take
          // a while on a phone, so it solves while the extension loads instead
          // of stalling the first shelf. Only for sources that declare
          // Cloudflare, so no WebView is created for the rest of the catalogue.
          final base = source.baseUrl?.trim() ?? '';
          if ((source.hasCloudflare ?? false) && base.isNotEmpty) {
            unawaited(
              BrowserCapture.prewarm(url: base, sourceId: source.id)
                  .catchError((_) {}),
            );
          }
          if (isLocal) {
            context.push('/localSources', extra: itemType);
          } else if (source.additionalParams?.contains('type=reel') ?? false) {
            context.pushNamed(
              'reel',
              extra: {
                'source': source,
                'listId': 'for_you',
                'startGifId': null,
              },
            );
          } else if (source.itemType == ItemType.anime) {
            context.push('/watchExtensionHome', extra: source);
          } else if (source.itemType == ItemType.short) {
            context.push('/shortHome', extra: source);
          } else if (source.itemType == ItemType.novel) {
            context.push('/novelHome', extra: (source, false));
          } else {
            context.push('/mangaHome', extra: (source, false));
          }
        },
        onLongPress: isLocal
            ? null
            : () => showAddToSectionSheet(context, source),
        leading: isLocal
            ? Container(
                height: 37,
                width: 37,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFCA28), Color(0xFFEF6C00)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEF6C00).withValues(alpha: 0.38),
                      blurRadius: 7,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.folder_special_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              )
            : Container(
                height: 37,
                width: 37,
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).secondaryHeaderColor.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: (source.iconUrl?.isEmpty ?? true)
                    ? const Icon(Icons.extension_rounded)
                    : ExtensionIconWidget(
                        sourceId: source.id,
                        iconUrl: source.iconUrl,
                        version: source.version,
                        size: 37,
                      ),
              ),
        subtitle: isLocal
            // The local source is not an extension: it has no language and no
            // source-code language, so the language line and the DART/JS chips
            // are meaningless there. Show nothing instead of "DART".
            ? null
            : Row(
                children: [
                  Text(
                    '${langFlagEmoji((source.lang ?? '').toLowerCase())} '
                    '${completeLanguageName((source.lang ?? '').toLowerCase())}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w300,
                      fontSize: 12,
                    ),
                  ),
                  if (source.isNsfw ?? false)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          "NSFW",
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  if (isDart)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.teal.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          "DART",
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  if (isJs)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade800.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          "JS",
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
        title: Text(
          !isLocal
              ? (source.name ?? '')
              // The local source is the same entry whatever the content type;
              // suffixing it with "Regarder"/"Manga"/… was noise, so it is now
              // labelled plainly "Source locale".
              : context.l10n.local_source,
        ),
        trailing: !isLocal
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (source.sourceCode?.isNotEmpty ?? false)
                    IconButton(
                      tooltip: context.l10n.browse_extension_settings,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      onPressed: () => context.push(
                        '/extension_detail',
                        extra: source,
                      ),
                      icon: const Icon(Broken.setting_2, size: 20),
                    ),
                  IconButton(
                    tooltip: (source.isPinned ?? false)
                        ? context.l10n.browse_unpin
                        : context.l10n.browse_pin,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    onPressed: () {
                      isar.writeTxnSync(
                        () => isar.sources.putSync(
                          source
                            ..isPinned = !(source.isPinned ?? false)
                            ..updatedAt = DateTime.now().millisecondsSinceEpoch,
                        ),
                      );
                    },
                    icon: Icon(
                      (source.isPinned ?? false)
                          ? Broken.bookmark
                          : Broken.bookmark_2,
                      color: (source.isPinned ?? false)
                          ? context.primaryColor
                          : null,
                    ),
                  ),
                ],
              )
            : null,
      ),
    );
  }
}
