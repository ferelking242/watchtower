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

  const TvSpreadView({
    super.key,
    required this.pages,
    required this.pairs,
    required this.currentPage,
    required this.reverse,
    required this.backgroundColor,
    required this.onPageChanged,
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

    return PageView.builder(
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
        );
      },
    );
  }
}

class TvSpreadPage extends ConsumerWidget {
  final List<UChapDataPreload> pages;
  final List<int> indices;
  final BackgroundColor backgroundColor;

  const TvSpreadPage({
    super.key,
    required this.pages,
    required this.indices,
    required this.backgroundColor,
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
                  child: Image(
                    image: pages[index].getImageProvider(ref, true),
                    fit: BoxFit.contain,
                    height: 1200,
                    filterQuality: FilterQuality.high,
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stackTrace) => const SizedBox(
                      width: 800,
                      height: 1200,
                      child: Icon(Icons.broken_image_outlined, size: 64),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
