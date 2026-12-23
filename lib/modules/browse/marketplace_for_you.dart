import 'dart:async';

import 'package:flutter/material.dart';
import 'package:watchtower/modules/browse/catalog_widgets.dart';
import 'package:watchtower/modules/browse/marketplace_palette.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';
import 'package:watchtower/utils/cached_network.dart';

/// One page of the featured banner.
@immutable
class MarketplaceBannerSlide {
  /// Small eyebrow above the name ("Pour vous", "Nouveautés"…).
  final String label;
  final String name;
  final String description;

  /// Landscape artwork published by the index, when the source has one.
  final String? bannerUrl;

  /// Source icon, drawn on the artwork's corner.
  final Widget icon;

  /// Secondary action pill ("Installer", "Ouvrir").
  final String? actionLabel;

  const MarketplaceBannerSlide({
    required this.label,
    required this.name,
    required this.description,
    this.bannerUrl,
    required this.icon,
    this.actionLabel,
  });
}

/// The featured banners, one per page, swiping on their own.
///
/// The Marketplace used to draw a single static gradient card per tab, so a
/// catalogue with twenty featured sources advertised one of them. This shows
/// them all: the same card, paged horizontally, with page dots, and an advance
/// timer that stops as soon as the page is not visible (another tab, a pushed
/// route, the app in the background) so a hidden page never keeps a timer or a
/// ticker alive.
class MarketplaceBannerCarousel extends StatefulWidget {
  final List<MarketplaceBannerSlide> slides;
  final void Function(int index) onTap;

  /// How long a page stays before the next one slides in.
  final Duration interval;

  const MarketplaceBannerCarousel({
    super.key,
    required this.slides,
    required this.onTap,
    this.interval = const Duration(seconds: 6),
  });

  @override
  State<MarketplaceBannerCarousel> createState() =>
      _MarketplaceBannerCarouselState();
}

class _MarketplaceBannerCarouselState extends State<MarketplaceBannerCarousel>
    with WidgetsBindingObserver {
  static const double _phoneHeight = 186;
  static const double _wideHeight = 232;

  final PageController _controller = PageController();
  final FocusNode _focus = FocusNode(debugLabel: 'banner-carousel');
  Timer? _timer;
  int _page = 0;
  bool _dragging = false;
  bool _lifecyclePaused = false;

  /// A remote focuses a slide before pressing OK, and a banner that slides
  /// away from under the selection is a trap: the timer holds while anything
  /// inside the carousel has focus.
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!mounted || _focus.hasFocus == _focused) return;
    _focused = _focus.hasFocus;
    _syncTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // TickerMode is false behind a pushed route and on an offstage tab.
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant MarketplaceBannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slides.length != widget.slides.length ||
        oldWidget.interval != widget.interval) {
      _timer?.cancel();
      _timer = null;
      _syncTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecyclePaused = state != AppLifecycleState.resumed;
    _syncTimer();
  }

  void _syncTimer() {
    if (!mounted) return;
    final visible = TickerMode.valuesOf(context).enabled && !_lifecyclePaused;
    final wanted =
        visible && !_dragging && !_focused && widget.slides.length > 1;
    if (wanted && _timer == null) {
      _timer = Timer.periodic(widget.interval, (_) => _advance());
    } else if (!wanted) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _advance() {
    if (!mounted || !_controller.hasClients) return;
    _controller.animateToPage(
      (_page + 1) % widget.slides.length,
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = widget.slides;
    if (slides.isEmpty) return const SizedBox.shrink();
    final palette = MarketplacePalette.of(context);
    final scale = CatalogCardMetrics.scaleOf(context);
    final height = MediaQuery.sizeOf(context).width >= 720
        ? _wideHeight * scale
        : _phoneHeight;
    return Focus(
      focusNode: _focus,
      canRequestFocus: false,
      skipTraversal: true,
      child: Column(
      children: [
        SizedBox(
          height: height,
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollStartNotification) {
                _dragging = true;
                _syncTimer();
              } else if (notification is ScrollEndNotification) {
                _dragging = false;
                _syncTimer();
              }
              return false;
            },
            child: PageView.builder(
              controller: _controller,
              itemCount: slides.length,
              onPageChanged: (index) => setState(() => _page = index),
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: _BannerCard(
                  slide: slides[index],
                  height: height,
                  onTap: () => widget.onTap(index),
                ),
              ),
            ),
          ),
        ),
        if (slides.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var index = 0; index < slides.length; index++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: index == _page ? 18 : 6,
                    decoration: BoxDecoration(
                      color: index == _page ? palette.accent : palette.border,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
      ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  final MarketplaceBannerSlide slide;
  final double height;
  final VoidCallback onTap;

  const _BannerCard({
    required this.slide,
    required this.height,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = MarketplacePalette.of(context);
    final banner = slide.bannerUrl;
    final artworkWidth = MediaQuery.sizeOf(context).width - 32;
    return Semantics(
      button: true,
      label: slide.name,
      child: TvTapRow(
        onTap: onTap,
        borderRadius: 20,
        semanticLabel: slide.name,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [palette.heroStart, palette.heroEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (banner != null)
                  // Decoded at the size of the page, not of the source: six
                  // 1920 px banners kept alive by the pager are most of the
                  // memory the Marketplace used to take.
                  cachedSizedNetworkImage(
                    context: context,
                    imageUrl: banner,
                    width: artworkWidth,
                    height: height,
                    fit: BoxFit.cover,
                    // Artwork is decorative: a missing banner keeps the
                    // gradient instead of painting an error icon over it.
                    errorWidget: const SizedBox.shrink(),
                  ),
                // Scrim: white text over arbitrary artwork needs its own
                // contrast, and it doubles as the no-artwork look.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        palette.heroStart.withValues(
                          alpha: banner == null ? 0 : 0.45,
                        ),
                        palette.heroEnd.withValues(
                          alpha: banner == null ? 0.98 : 0.9,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              slide.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.heroLabel,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              slide.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.heroTitle,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              slide.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.heroSubtitle,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                            if (slide.actionLabel != null) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.accent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  slide.actionLabel!,
                                  style: TextStyle(
                                    color: palette.onAccent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      // Artwork already carries the icon; drawing it again
                      // beside the title would show it twice.
                      if (banner == null) ...[
                        const SizedBox(width: 12),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: slide.icon,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Title, description and actions of one "Pour vous" block.
///
/// Every section carries its own words: a bare title ("Watch") told a new user
/// nothing about what the row contained or why it was there. The three-dot menu
/// holds the bulk actions a section needs — refresh the catalogue, install
/// everything in this block, open the full list — instead of burying them in the
/// page-level settings sheet.
class MarketplaceSectionHeader extends StatelessWidget {
  final String title;
  final String? description;
  final int count;
  final VoidCallback? onSeeAll;
  final VoidCallback? onRefresh;
  final VoidCallback? onInstallAll;

  /// Localised menu labels. Defaults are English so the widget is usable from a
  /// test without the whole localisation stack.
  final String refreshLabel;
  final String installAllLabel;
  final String seeAllLabel;

  const MarketplaceSectionHeader({
    super.key,
    required this.title,
    this.description,
    this.count = 0,
    this.onSeeAll,
    this.onRefresh,
    this.onInstallAll,
    this.refreshLabel = 'Refresh catalogue',
    this.installAllLabel = 'Install all',
    this.seeAllLabel = 'See all',
  });

  @override
  Widget build(BuildContext context) {
    final palette = MarketplacePalette.of(context);
    final scale = CatalogCardMetrics.scaleOf(context);
    final hasMenu =
        onRefresh != null || onInstallAll != null || onSeeAll != null;
    final titleRow = Row(
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.text,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
        ),
        if (count > 0)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: palette.surfaceHigh,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: palette.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        if (onSeeAll != null)
          Icon(Icons.chevron_right_rounded, size: 20, color: palette.muted),
      ],
    );

    return withCatalogTextScale(
      context,
      Padding(
      padding: EdgeInsets.fromLTRB(16, 20 * scale, 6, 8 * scale),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (onSeeAll != null)
                  InkWell(
                    onTap: onSeeAll,
                    borderRadius: BorderRadius.circular(6),
                    child: Semantics(
                      button: true,
                      label: title,
                      child: titleRow,
                    ),
                  )
                else
                  titleRow,
                if (description != null && description!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: 10),
                    child: Text(
                      description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.muted,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (hasMenu)
            SizedBox(
              width: 40 * scale,
              height: 34 * scale,
              child: PopupMenuButton<_SectionAction>(
                tooltip: title,
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: palette.muted,
                ),
                color: palette.surfaceHigh,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: palette.border),
                ),
                onSelected: (action) {
                  switch (action) {
                    case _SectionAction.refresh:
                      onRefresh?.call();
                    case _SectionAction.installAll:
                      onInstallAll?.call();
                    case _SectionAction.seeAll:
                      onSeeAll?.call();
                  }
                },
                itemBuilder: (context) => [
                  if (onRefresh != null)
                    PopupMenuItem(
                      value: _SectionAction.refresh,
                      child: _menuRow(
                        context,
                        Icons.refresh_rounded,
                        refreshLabel,
                      ),
                    ),
                  if (onInstallAll != null)
                    PopupMenuItem(
                      value: _SectionAction.installAll,
                      child: _menuRow(
                        context,
                        Icons.download_for_offline_rounded,
                        installAllLabel,
                      ),
                    ),
                  if (onSeeAll != null)
                    PopupMenuItem(
                      value: _SectionAction.seeAll,
                      child: _menuRow(
                        context,
                        Icons.open_in_new_rounded,
                        seeAllLabel,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      ),
    );
  }

  Widget _menuRow(BuildContext context, IconData icon, String label) {
    final palette = MarketplacePalette.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: palette.muted),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: palette.text, fontSize: 13)),
      ],
    );
  }
}

enum _SectionAction { refresh, installAll, seeAll }

/// A compact recommendation card: icon, name, why it was picked, install state.
class MarketplaceTasteCard extends StatelessWidget {
  final String name;
  final String? iconUrl;
  final String? reason;
  final bool installed;
  final bool hasUpdate;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onInstall;
  final String installLabel;
  final String updateLabel;
  final String installedLabel;

  const MarketplaceTasteCard({
    super.key,
    required this.name,
    required this.iconUrl,
    required this.reason,
    required this.installed,
    required this.hasUpdate,
    required this.busy,
    required this.onTap,
    required this.onInstall,
    this.installLabel = 'Install',
    this.updateLabel = 'Update',
    this.installedLabel = 'Open',
  });

  @override
  Widget build(BuildContext context) {
    final palette = MarketplacePalette.of(context);
    final url = iconUrl;
    final scale = CatalogCardMetrics.scaleOf(context);
    return TvTapRow(
      onTap: onTap,
      borderRadius: 16,
      semanticLabel: name,
      child: withCatalogTextScale(
        context,
        Container(
        width: 236 * scale,
        padding: EdgeInsets.all(12 * scale),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 44 * scale,
                    height: 44 * scale,
                    child: url == null
                        ? _iconFallback(palette)
                        : cachedSizedNetworkImage(
                            context: context,
                            imageUrl: url,
                            width: 44 * scale,
                            height: 44 * scale,
                            fit: BoxFit.cover,
                            errorWidget: _iconFallback(palette),
                            loadingWidget: _iconFallback(palette),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (reason != null && reason!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            reason!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.muted,
                              fontSize: 10.5,
                              height: 1.25,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 30 * scale,
              child: installed && !hasUpdate
                  ? OutlinedButton(
                      onPressed: onTap,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.muted,
                        side: BorderSide(color: palette.border),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      child: Text(
                        installedLabel,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    )
                  : FilledButton(
                      onPressed: busy ? null : onInstall,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: palette.onAccent,
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      child: busy
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: palette.onAccent,
                              ),
                            )
                          : Text(
                              hasUpdate ? updateLabel : installLabel,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _iconFallback(MarketplacePalette palette) => ColoredBox(
    color: palette.surfaceHigh,
    child: Icon(Icons.extension_rounded, size: 20, color: palette.muted),
  );
}

/// Horizontal rail of [MarketplaceTasteCard]s.
class MarketplaceTasteRail extends StatelessWidget {
  final List<Widget> cards;
  final double height;

  const MarketplaceTasteRail({
    super.key,
    required this.cards,
    this.height = 116,
  });

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: height * CatalogCardMetrics.scaleOf(context),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: cards.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, index) => cards[index],
      ),
    );
  }
}
