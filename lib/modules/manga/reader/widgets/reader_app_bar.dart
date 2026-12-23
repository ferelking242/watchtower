import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/modules/manga/reader/widgets/chapter_sheet.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/utils/utils.dart';

/// The app bar for the manga reader.
///
/// Displays:
/// - Back button
/// - Manga name and chapter title
/// - Chapter sheet button
/// - Bookmark button
/// - Web view button (for non-local sources)
///
/// This widget is designed to be used directly in reader_view.dart
/// as a drop-in replacement for the _appBar() method.
class ReaderAppBar extends ConsumerWidget {
  /// Height of the TV app bar for a given chrome scale.
  static double tvHeight(double scale) => 46 * scale;

  /// The chapter being read
  final Chapter chapter;

  /// The manga name to display
  final String mangaName;

  /// The chapter title to display
  final String chapterTitle;

  /// Whether the app bar is visible
  final bool isVisible;

  /// Whether the chapter is bookmarked
  final bool isBookmarked;

  /// Callback when back button is pressed
  final VoidCallback onBackPressed;

  /// Callback when bookmark button is pressed
  final VoidCallback onBookmarkPressed;

  /// Callback when web view button is pressed
  final VoidCallback? onWebViewPressed;

  /// Whether the reader screen is locked against accidental taps.
  final bool isLocked;

  /// Callback when the padlock is pressed.
  final VoidCallback onLockPressed;

  /// Background color getter
  final Color Function(BuildContext) backgroundColor;

  const ReaderAppBar({
    super.key,
    required this.chapter,
    required this.mangaName,
    required this.chapterTitle,
    required this.isVisible,
    required this.isBookmarked,
    required this.onBackPressed,
    required this.onBookmarkPressed,
    this.onWebViewPressed,
    this.isLocked = false,
    required this.onLockPressed,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fullScreenReader = ref.watch(fullScreenReaderStateProvider);
    final isDesktop =
        !kIsWeb && (Platform.isMacOS || Platform.isLinux || Platform.isWindows);
    final isLocalArchive = chapter.manga.value?.isLocalArchive ?? false;
    final isTv = isTvUi(context);

    // Scale the bar with the reader's text scaler (TV chrome / accessibility)
    // so the title and actions never clip when the text grows.
    final chromeScale = MediaQuery.textScalerOf(context).scale(1.0);
    double height = isVisible
        ? (isTv
              ? tvHeight(chromeScale)
              : ((!kIsWeb && Platform.isIOS)
                        ? 120.0
                        : !fullScreenReader && !isDesktop
                        ? 55.0
                        : 80.0) *
                    chromeScale)
        : 0.0;

    return Positioned(
      top: 0,
      child: AnimatedContainer(
        width: context.width(1),
        height: height,
        curve: Curves.ease,
        duration: const Duration(milliseconds: 300),
        child: PreferredSize(
          preferredSize: Size.fromHeight(height),
          child: AppBar(
            centerTitle: false,
            automaticallyImplyLeading: false,
            titleSpacing: 0,
            toolbarHeight: isTv ? height : null,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              onPressed: onBackPressed,
              iconSize: isTv ? 20 : null,
              icon: Icon(
                isTv ? Icons.arrow_back_rounded : Broken.arrow_left_2,
              ),
            ),
            title: _buildTitle(context, isTv: isTv),
            actions: _buildActions(
              context,
              isLocalArchive,
              isTv: isTv,
            ),
            backgroundColor: isTv
                ? Colors.black.withValues(alpha: 0.55)
                : backgroundColor(context),
          ),
        ),
      ),
    );
  }

  Widget _buildTitle(BuildContext context, {required bool isTv}) {
    if (!isTv) {
      return ListTile(
        dense: true,
        title: SizedBox(
          width: context.width(0.8),
          child: Text(
            '$mangaName ',
            style: const TextStyle(fontWeight: FontWeight.bold),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        subtitle: SizedBox(
          width: context.width(0.8),
          child: Text(
            chapterTitle,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            mangaName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.15,
            ),
          ),
          Text(
            chapterTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w400,
              height: 1.15,
              color: Colors.white.withValues(alpha: 0.62),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions(
    BuildContext context,
    bool isLocalArchive, {
    required bool isTv,
  }) {
    return [
      btnToShowChapterListDialog(
        context,
        context.l10n.chapters,
        chapter,
        icon: isTv ? Icons.format_list_bulleted_rounded : null,
        iconSize: isTv ? 20 : null,
      ),

      // Bookmark button
      IconButton(
        onPressed: onBookmarkPressed,
        iconSize: isTv ? 20 : null,
        icon: Icon(
          isTv
              ? (isBookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded)
              : (isBookmarked ? Broken.bookmark : Broken.bookmark_2),
        ),
      ),

      // Web view button (only for non-local sources)
      if (!isLocalArchive && onWebViewPressed != null)
        IconButton(
          onPressed: onWebViewPressed,
          iconSize: isTv ? 20 : null,
          icon: Icon(
            isTv ? Icons.public_rounded : Broken.global,
          ),
        ),

      // Padlock: locks every tap zone so a stray touch cannot turn the page.
      IconButton(
        onPressed: onLockPressed,
        iconSize: isTv ? 20 : null,
        tooltip: isLocked
            ? context.l10n.reader_unlock_screen
            : context.l10n.reader_lock_screen,
        icon: Icon(
          isTv
              ? (isLocked ? Icons.lock_open_rounded : Icons.lock_rounded)
              : (isLocked ? Broken.lock : Broken.lock_circle),
        ),
      ),
    ];
  }

}

/// Builds the web view navigation data.
Map<String, dynamic>? buildWebViewData(Chapter chapter) {
  final manga = chapter.manga.value;
  if (manga == null) return null;

  final source = getSource(manga.lang!, manga.source!, manga.sourceId);
  if (source == null) return null;

  // A chapter `url` may be an opaque token instead of a path (MKissa stores
  // JSON there), so only concatenate when it really is a path; otherwise open
  // the source itself rather than navigating the WebView to a broken URL.
  final path = chapter.url?.getUrlWithoutDomain;
  final isPath = path != null &&
      path.isNotEmpty &&
      (path.startsWith('/') || (Uri.tryParse(path)?.hasAuthority ?? false));
  final url = isPath ? '${source.baseUrl}$path' : source.baseUrl;

  return {'url': url, 'sourceId': source.id.toString(), 'title': chapter.name!};
}
