import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/cached_network.dart';
import 'package:watchtower/utils/headers.dart';

/// Left-hand information and action panel used by the TV manga reader.
///
/// The top app bar is intentionally absent on TV: the cover, title, page
/// progress and every action live here. Buttons are icon-only so the panel
/// stays dense and the D-pad focus ring remains obvious.
class ReaderTvActionRail extends StatelessWidget {
  /// Width reserved for the panel.
  static double widthFor(double scale) => 164 * scale;

  static double buttonSizeFor(double scale) => 44 * scale;

  final bool visible;
  final double scale;

  /// Focus target used when the reader shows its UI.
  final FocusNode? settingsFocusNode;

  final String mangaName;
  final String chapterTitle;
  final Manga? manga;
  final String? coverUrl;
  final List<int>? customCover;
  final String pageLabel;
  final int totalPages;
  final String modeLabel;
  final bool isBookmarked;
  final bool isLocked;
  final bool hasPreviousChapter;
  final bool hasNextChapter;
  final bool hasWebView;

  final VoidCallback onBackPressed;
  final VoidCallback onChaptersPressed;
  final VoidCallback onBookmarkPressed;
  final VoidCallback onLockPressed;
  final VoidCallback onWebViewPressed;
  final VoidCallback onPreviousChapter;
  final VoidCallback onNextChapter;
  final VoidCallback onModePressed;
  final VoidCallback onSettingsPressed;
  final VoidCallback onHide;
  final VoidCallback? onInteraction;

  const ReaderTvActionRail({
    super.key,
    required this.visible,
    required this.scale,
    this.settingsFocusNode,
    required this.mangaName,
    required this.chapterTitle,
    this.manga,
    this.coverUrl,
    this.customCover,
    required this.pageLabel,
    required this.totalPages,
    required this.modeLabel,
    required this.isBookmarked,
    required this.isLocked,
    required this.hasPreviousChapter,
    required this.hasNextChapter,
    required this.hasWebView,
    required this.onBackPressed,
    required this.onChaptersPressed,
    required this.onBookmarkPressed,
    required this.onLockPressed,
    required this.onWebViewPressed,
    required this.onPreviousChapter,
    required this.onNextChapter,
    required this.onModePressed,
    required this.onSettingsPressed,
    required this.onHide,
    this.onInteraction,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final cs = Theme.of(context).colorScheme;
    final size = buttonSizeFor(scale);

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        child: ExcludeFocus(
        excluding: !visible,
        child: IgnorePointer(
          ignoring: !visible,
          child: Align(
            alignment: Alignment.topLeft,
            child: Container(
              width: widthFor(scale),
              decoration: BoxDecoration(
                color: cs.surface.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(18 * scale),
                border: Border.all(color: cs.outlineVariant),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                right: false,
                child: NotificationListener<ScrollNotification>(
                  // Focus scrolling inside the panel must not be mistaken for
                  // a page scroll and hide the chrome.
                  onNotification: (_) => true,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      10 * scale,
                      10 * scale,
                      10 * scale,
                      12 * scale,
                    ),
                    child: FocusTraversalGroup(
                      policy: ReadingOrderTraversalPolicy(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _RailIdentity(
                            scale: scale,
                            mangaName: mangaName,
                            chapterTitle: chapterTitle,
                            manga: manga,
                            coverUrl: coverUrl,
                            customCover: customCover,
                            pageLabel: pageLabel,
                            totalPages: totalPages,
                            modeLabel: modeLabel,
                          ),
                          SizedBox(height: 10 * scale),
                          Divider(
                            height: 1,
                            color: cs.outlineVariant.withValues(alpha: 0.7),
                          ),
                          SizedBox(height: 8 * scale),
                          Wrap(
                            spacing: 6 * scale,
                            runSpacing: 6 * scale,
                            children: [
                              _TvRailButton(
                                icon: Broken.arrow_left_2,
                                label: MaterialLocalizations.of(
                                  context,
                                ).backButtonTooltip,
                                size: size,
                                scale: scale,
                                onPressed: onBackPressed,
                                onInteraction: onInteraction,
                              ),
                              _TvRailButton(
                                icon: Broken.layer,
                                label: l10n.chapters,
                                size: size,
                                scale: scale,
                                onPressed: onChaptersPressed,
                                onInteraction: onInteraction,
                              ),
                              _TvRailButton(
                                icon: isBookmarked
                                    ? Broken.bookmark
                                    : Broken.bookmark_2,
                                label: l10n.bookmarked,
                                size: size,
                                scale: scale,
                                onPressed: onBookmarkPressed,
                                onInteraction: onInteraction,
                              ),
                              if (hasWebView)
                                _TvRailButton(
                                  icon: Broken.global,
                                  label: l10n.webview,
                                  size: size,
                                  scale: scale,
                                  onPressed: onWebViewPressed,
                                  onInteraction: onInteraction,
                                ),
                              _TvRailButton(
                                icon: isLocked
                                    ? Broken.lock_circle
                                    : Broken.lock,
                                label: isLocked
                                    ? l10n.reader_unlock_screen
                                    : l10n.reader_lock_screen,
                                size: size,
                                scale: scale,
                                onPressed: onLockPressed,
                                onInteraction: onInteraction,
                              ),
                              _TvRailButton(
                                icon: Broken.book,
                                label: modeLabel,
                                size: size,
                                scale: scale,
                                onPressed: onModePressed,
                                onInteraction: onInteraction,
                              ),
                              _TvRailButton(
                                icon: Broken.setting_2,
                                label: l10n.settings,
                                size: size,
                                scale: scale,
                                focusNode: settingsFocusNode,
                                onPressed: onSettingsPressed,
                                onInteraction: onInteraction,
                              ),
                            ],
                          ),
                          SizedBox(height: 8 * scale),
                          Divider(
                            height: 1,
                            color: cs.outlineVariant.withValues(alpha: 0.7),
                          ),
                          SizedBox(height: 8 * scale),
                          Row(
                            children: [
                              Expanded(
                                child: _TvRailButton(
                                  icon: Broken.previous,
                                  label: l10n.media_previous_chapter,
                                  size: size,
                                  scale: scale,
                                  onPressed: hasPreviousChapter
                                      ? onPreviousChapter
                                      : null,
                                  onInteraction: onInteraction,
                                ),
                              ),
                              SizedBox(width: 6 * scale),
                              Expanded(
                                child: _TvRailButton(
                                  icon: Broken.next,
                                  label: l10n.next_chapter,
                                  size: size,
                                  scale: scale,
                                  onPressed: hasNextChapter
                                      ? onNextChapter
                                      : null,
                                  onInteraction: onInteraction,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 8 * scale),
                          _TvRailButton(
                            icon: Broken.arrow_down_2,
                            label: MaterialLocalizations.of(
                              context,
                            ).closeButtonTooltip,
                            size: size,
                            scale: scale,
                            wide: true,
                            onPressed: onHide,
                            onInteraction: onInteraction,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _RailIdentity extends StatelessWidget {
  const _RailIdentity({
    required this.scale,
    required this.mangaName,
    required this.chapterTitle,
    this.manga,
    this.coverUrl,
    this.customCover,
    required this.pageLabel,
    required this.totalPages,
    required this.modeLabel,
  });

  final double scale;
  final String mangaName;
  final String chapterTitle;
  final Manga? manga;
  final String? coverUrl;
  final List<int>? customCover;
  final String pageLabel;
  final int totalPages;
  final String modeLabel;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10 * scale),
              child: SizedBox(
                width: 54 * scale,
                height: 76 * scale,
                child: _cover(cs),
              ),
            ),
            SizedBox(width: 9 * scale),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mangaName,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  SizedBox(height: 4 * scale),
                  Text(
                    chapterTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: 5 * scale),
                  Text(
                    modeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: cs.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: 9 * scale),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 9 * scale,
            vertical: 6 * scale,
          ),
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10 * scale),
          ),
          child: Row(
            children: [
              Icon(
                Broken.book,
                size: 15 * scale,
                color: cs.primary,
              ),
              SizedBox(width: 6 * scale),
              Expanded(
                child: Text(
                  '$pageLabel / $totalPages',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cover(ColorScheme cs) {
    final bytes = manga?.customCoverOrNull ?? customCover;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        Uint8List.fromList(bytes),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _coverFallback(cs),
      );
    }
    final url = manga?.customCoverFromTracker ?? coverUrl ?? manga?.imageUrl;
    if (url == null || url.isEmpty) return _coverFallback(cs);
    return cachedNetworkImage(
      imageUrl: url,
      headers: manga == null
          ? null
          : headersForSource(
              source: manga!.source ?? '',
              lang: manga!.lang ?? '',
              sourceId: manga!.sourceId,
            ),
      sourceId: manga?.sourceId,
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.cover,
      loadingWidget: _coverFallback(cs),
      errorWidget: _coverFallback(cs),
    );
  }

  Widget _coverFallback(ColorScheme cs) => ColoredBox(
    color: cs.surfaceContainerHighest,
    child: Icon(
      Broken.book,
      color: cs.onSurfaceVariant,
      size: 24 * scale,
    ),
  );
}

class _TvRailButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final double size;
  final double scale;
  final bool wide;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;
  final VoidCallback? onInteraction;

  const _TvRailButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.scale,
    this.wide = false,
    this.focusNode,
    this.onPressed,
    this.onInteraction,
  });

  @override
  State<_TvRailButton> createState() => _TvRailButtonState();
}

class _TvRailButtonState extends State<_TvRailButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;
    final background = _focused
        ? colors.primary
        : colors.surfaceContainerHighest.withValues(alpha: 0.55);
    final foreground = _focused
        ? colors.onPrimary
        : enabled
        ? colors.onSurface
        : colors.onSurface.withValues(alpha: 0.32);

    return FocusableActionDetector(
      focusNode: widget.focusNode,
      onFocusChange: (value) {
        if (value) {
          widget.onInteraction?.call();
          Scrollable.ensureVisible(
            context,
            alignment: 0.5,
            duration: const Duration(milliseconds: 140),
          );
        }
      },
      onShowFocusHighlight: (value) {
        if (mounted && value != _focused) setState(() => _focused = value);
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onInteraction?.call();
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: Tooltip(
        message: widget.label,
        child: Semantics(
          button: true,
          enabled: enabled,
          label: widget.label,
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(12 * widget.scale),
            child: InkWell(
              canRequestFocus: false,
              borderRadius: BorderRadius.circular(12 * widget.scale),
              onTap: widget.onPressed,
              child: SizedBox(
                width: widget.wide ? double.infinity : widget.size,
                height: widget.size,
                child: Icon(
                  widget.icon,
                  size: widget.size * 0.48,
                  color: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
