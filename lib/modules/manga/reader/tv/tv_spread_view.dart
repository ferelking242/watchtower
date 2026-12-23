import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/models/settings.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_ambient_background.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_spread_layout.dart';
import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';
import 'package:watchtower/modules/manga/reader/widgets/transition_view_paged.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:watchtower/utils/extensions/others.dart';

/// A TV spread: one or two pages side by side, scaled to the height of the
/// screen so the pair fills the panel like an open book.
class TvSpreadView extends StatefulWidget {
  final List<UChapDataPreload> pages;
  final List<List<int>> pairs;
  final int currentPage;
  final bool reverse;
  final BackgroundColor backgroundColor;
  final ValueChanged<int> onPageChanged;
  final VoidCallback? onPageSized;
  final double zoom;

  const TvSpreadView({
    super.key,
    required this.pages,
    required this.pairs,
    required this.currentPage,
    required this.reverse,
    required this.backgroundColor,
    required this.onPageChanged,
    this.onPageSized,
    this.zoom = 1.0,
  });

  @override
  State<TvSpreadView> createState() => TvSpreadViewState();
}

class TvSpreadViewState extends State<TvSpreadView> {
  late final PageController _controller;

  int get _spreadIndex => tvSpreadIndexForPage(widget.pairs, widget.currentPage);

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: _spreadIndex);
  }

  @override
  void didUpdateWidget(covariant TvSpreadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentPage == oldWidget.currentPage &&
        widget.pairs.length == oldWidget.pairs.length &&
        widget.reverse == oldWidget.reverse) {
      return;
    }
    final target = _spreadIndex;
    if (_controller.hasClients && _controller.page?.round() != target) {
      _controller.jumpToPage(target);
    }
  }

  void next() {
    if (!_controller.hasClients) return;
    _controller.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void previous() {
    if (!_controller.hasClients) return;
    _controller.previousPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void jumpToPage(int actualPage) {
    if (!_controller.hasClients) return;
    final target = tvSpreadIndexForPage(widget.pairs, actualPage);
    _controller.jumpToPage(target);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pairs.isEmpty) {
      return ColoredBox(
        color: resolvedReaderBackground(widget.backgroundColor, context),
      );
    }

    final pages = PageView.builder(
      controller: _controller,
      reverse: widget.reverse,
      physics: const ClampingScrollPhysics(),
      allowImplicitScrolling: true,
      itemCount: widget.pairs.length,
      onPageChanged: (index) {
        final pair = widget.pairs[index];
        if (pair.isNotEmpty) widget.onPageChanged(pair.first);
      },
      itemBuilder: (context, index) {
        final pair = widget.pairs[index];
        return TvSpreadPage(
          pages: widget.pages,
          indices: widget.reverse ? pair.reversed.toList() : pair,
          backgroundColor: widget.backgroundColor,
          onPageSized: widget.onPageSized,
        );
      },
    );
    if (widget.zoom == 1.0) return pages;
    return ClipRect(
      child: Transform.scale(
        scale: widget.zoom,
        alignment: Alignment.center,
        child: pages,
      ),
    );
  }
}

class TvSpreadPage extends ConsumerWidget {
  final List<UChapDataPreload> pages;
  final List<int> indices;
  final BackgroundColor backgroundColor;
  final VoidCallback? onPageSized;

  const TvSpreadPage({
    super.key,
    required this.pages,
    required this.indices,
    required this.backgroundColor,
    this.onPageSized,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordered = indices
        .where((index) => index >= 0 && index < pages.length)
        .toList();
    if (ordered.isEmpty) return const SizedBox.shrink();

    UChapDataPreload? transition;
    for (final index in ordered) {
      if (pages[index].isTransitionPage) {
        transition = pages[index];
        break;
      }
    }
    if (transition != null) {
      return TransitionViewPaged(data: transition);
    }

    final ambientPage = pages[ordered.first];
    final showAmbient = TvReaderPrefs.instance.ambient;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (showAmbient)
          TvAmbientBackground(
            page: ambientPage,
            backgroundColor: backgroundColor,
          )
        else
          ColoredBox(
            color: resolvedReaderBackground(backgroundColor, context),
          ),
        FittedBox(
          fit: BoxFit.contain,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final index in ordered)
                SizedBox(
                  height: 1200,
                  child: _TvPageImage(
                    page: pages[index],
                    onSized: onPageSized,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}


/// Draws one page and reports its intrinsic size the first time it decodes.
/// The spread pairing and the TV auto layout need those dimensions to know
/// which pages are wide and whether the chapter is a webtoon strip.
class _TvPageImage extends ConsumerStatefulWidget {
  final UChapDataPreload page;
  final VoidCallback? onSized;

  const _TvPageImage({required this.page, this.onSized});

  @override
  ConsumerState<_TvPageImage> createState() => _TvPageImageState();
}

class _TvPageImageState extends ConsumerState<_TvPageImage> {
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _TvPageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.page, oldWidget.page)) _resolve();
  }

  void _removeListener() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _resolve() {
    if (widget.page.loadedWidth != null) return;
    _removeListener();
    final provider = widget.page.getImageProvider(ref, true);
    final stream = provider.resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, synchronousCall) {
        if (widget.page.loadedWidth == null) {
          // Match ImageViewVertical's contract: these are rendered sizes, not
          // intrinsic pixels, so a later cinema switch keeps its placeholders
          // one screen wide instead of thousands of pixels tall.
          final width = MediaQuery.sizeOf(context).width;
          final aspect = info.image.width / info.image.height;
          widget.page.intrinsicWidth ??= info.image.width.toDouble();
          widget.page.intrinsicHeight ??= info.image.height.toDouble();
          widget.page.loadedWidth = width;
          widget.page.loadedHeight = width / aspect;
          final onSized = widget.onSized;
          if (onSized != null) {
            // A cached image resolves synchronously, and this listener runs
            // from didChangeDependencies: rebuilding the parent now would be
            // a build-phase setState.
            WidgetsBinding.instance.addPostFrameCallback((_) => onSized());
          }
        }
        stream.removeListener(listener);
        if (identical(_stream, stream)) {
          _stream = null;
          _listener = null;
        }
      },
      onError: (error, stackTrace) {
        stream.removeListener(listener);
        if (identical(_stream, stream)) {
          _stream = null;
          _listener = null;
        }
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  @override
  void dispose() {
    _removeListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Image(
      image: widget.page.getImageProvider(ref, true),
      fit: BoxFit.contain,
      height: 1200,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => const SizedBox(
        width: 800,
        height: 1200,
        child: Icon(Icons.broken_image_outlined, size: 64),
      ),
    );
  }
}
