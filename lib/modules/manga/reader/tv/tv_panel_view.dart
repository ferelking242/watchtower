import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/models/settings.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_ambient_background.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_panel_detector.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';
import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';
import 'package:watchtower/modules/manga/reader/widgets/transition_view_paged.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:watchtower/utils/extensions/others.dart';

/// Panel Focus: one detected panel at a time, scaled to the whole screen.
///
/// The page is analysed once when it loads (on a 240 px copy), then each
/// panel is painted from the full-resolution bitmap. When the page cannot be
/// segmented the view falls back to the whole page, so it is never worse than
/// the spread mode.
class TvPanelView extends ConsumerStatefulWidget {
  final List<UChapDataPreload> pages;
  final int pageIndex;
  final bool rtl;
  final BackgroundColor backgroundColor;
  final ValueChanged<int> onPageChanged;
  final double zoom;
  final int totalPages;

  const TvPanelView({
    super.key,
    required this.pages,
    required this.pageIndex,
    required this.rtl,
    required this.backgroundColor,
    required this.onPageChanged,
    this.zoom = 1.0,
    this.totalPages = 0,
  });

  @override
  ConsumerState<TvPanelView> createState() => TvPanelViewState();
}

class TvPanelViewState extends ConsumerState<TvPanelView> {
  ui.Image? _image;
  List<Rect> _panels = const [];
  int _panelIndex = 0;
  bool _loading = true;
  bool _fullPage = false;
  bool _startAtLastPanel = false;

  ImageStream? _stream;
  ImageStreamListener? _listener;
  int? _resolvedIndex;
  int _generation = 0;

  UChapDataPreload? get _page {
    if (widget.pages.isEmpty) return null;
    final index = widget.pageIndex.clamp(0, widget.pages.length - 1).toInt();
    return widget.pages[index];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_resolvedIndex != widget.pageIndex) {
      _resolvedIndex = widget.pageIndex;
      _resolve();
    }
  }

  @override
  void didUpdateWidget(covariant TvPanelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pageIndex != oldWidget.pageIndex ||
        widget.rtl != oldWidget.rtl) {
      _resolvedIndex = widget.pageIndex;
      _fullPage = false;
      _resolve();
    }
  }

  void _removeListener() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _listener = null;
    _stream = null;
  }

  void _resolve() {
    _generation++;
    _removeListener();
    final page = _page;
    if (page == null) {
      setState(() => _loading = false);
      return;
    }

    setState(() {
      _image = null;
      _panels = const [];
      _panelIndex = 0;
      _loading = true;
    });

    if (page.isTransitionPage) {
      setState(() => _loading = false);
      return;
    }

    final provider = page.getImageProvider(ref, true);
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (info, _) {
        if (!mounted) return;
        setState(() {
          _image = info.image;
          page.intrinsicWidth ??= info.image.width.toDouble();
          page.intrinsicHeight ??= info.image.height.toDouble();
          _panels = const [];
          _loading = true;
        });
        _computePanels(info.image);
      },
      onError: (error, stackTrace) {
        if (!mounted) return;
        setState(() => _loading = false);
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  Future<void> _computePanels(ui.Image image) async {
    final generation = _generation;
    final width = image.width;
    final height = image.height;
    if (width <= 0 || height <= 0) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    const targetWidth = 240;
    final targetHeight = math.max(1, (height * targetWidth / width).round());

    List<TvPanelRect> detected = const [];
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Rect.fromLTWH(
          0,
          0,
          targetWidth.toDouble(),
          targetHeight.toDouble(),
        ),
        Paint()..filterQuality = FilterQuality.medium,
      );
      final small = await recorder.endRecording().toImage(
        targetWidth,
        targetHeight,
      );
      final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      small.dispose();
      if (data != null) {
        detected = detectTvPanels(
          data.buffer.asUint8List(),
          targetWidth,
          targetHeight,
          rtl: widget.rtl,
          gutterRatio: TvReaderPrefs.instance.panelSensitivity,
        );
      }
    } catch (_) {
      detected = const [];
    }

    if (!mounted || generation != _generation) return;

    final scaleX = width / targetWidth;
    final scaleY = height / targetHeight;
    final full = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final panels = detected.isEmpty
        ? [full]
        : detected
              .map(
                (panel) => Rect.fromLTRB(
                  panel.left * scaleX,
                  panel.top * scaleY,
                  panel.right * scaleX,
                  panel.bottom * scaleY,
                ),
              )
              .toList();

    setState(() {
      _panels = panels;
      _panelIndex = _startAtLastPanel ? panels.length - 1 : 0;
      _startAtLastPanel = false;
      _loading = false;
    });
  }

  void next() {
    final page = _page;
    if (page == null) return;
    if (page.isTransitionPage || _fullPage) {
      _goToPage(widget.pageIndex + 1);
      return;
    }
    if (_panelIndex + 1 < _panels.length) {
      setState(() => _panelIndex++);
      return;
    }
    _goToPage(widget.pageIndex + 1);
  }

  void previous() {
    final page = _page;
    if (page == null) return;
    if (!page.isTransitionPage && !_fullPage && _panelIndex > 0) {
      setState(() => _panelIndex--);
      return;
    }
    _startAtLastPanel = true;
    _goToPage(widget.pageIndex - 1);
  }

  void nextPage() => _goToPage(widget.pageIndex + 1);

  void previousPage() => _goToPage(widget.pageIndex - 1);

  void jumpToPage(int index) => _goToPage(index);

  void toggleFullPage() {
    if (_panels.length <= 1) return;
    setState(() => _fullPage = !_fullPage);
  }

  void _goToPage(int index) {
    if (index < 0 || index >= widget.pages.length) return;
    widget.onPageChanged(index);
  }

  @override
  void dispose() {
    _removeListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) return const SizedBox.shrink();
    if (page.isTransitionPage) return TransitionViewPaged(data: page);

    final image = _image;
    final panels = _panels;
    final source = _fullPage || panels.isEmpty
        ? (image == null
              ? Rect.zero
              : Rect.fromLTWH(
                  0,
                  0,
                  image.width.toDouble(),
                  image.height.toDouble(),
                ))
        : panels[_panelIndex.clamp(0, panels.length - 1).toInt()];

    final content = Stack(
      fit: StackFit.expand,
      children: [
        if (TvReaderPrefs.instance.ambient)
          TvAmbientBackground(page: page, backgroundColor: widget.backgroundColor)
        else
          ColoredBox(
            color: resolvedReaderBackground(widget.backgroundColor, context),
          ),
        if (image != null)
          Positioned.fill(
            child: CustomPaint(
              painter: _PanelPainter(image: image, source: source),
            ),
          ),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (image == null)
          const Center(
            child: Icon(Icons.broken_image_outlined, size: 64),
          ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 18,
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.bottomRight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color.fromRGBO(0, 0, 0, 0.62),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    _statusLabel(panels.length),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (widget.zoom == 1.0) return content;
    return ClipRect(
      child: Transform.scale(
        scale: widget.zoom,
        alignment: Alignment.center,
        child: content,
      ),
    );
  }

  String _statusLabel(int panelCount) {
    final total = widget.totalPages > 0
        ? widget.totalPages
        : widget.pages.length;
    final pageLabel = '${widget.pageIndex + 1}/$total';
    if (_fullPage || panelCount <= 1) return 'Page $pageLabel';
    return 'Case ${_panelIndex + 1}/$panelCount · Page $pageLabel';
  }
}

class _PanelPainter extends CustomPainter {
  final ui.Image image;
  final Rect source;

  const _PanelPainter({required this.image, required this.source});

  @override
  void paint(Canvas canvas, Size size) {
    if (source.isEmpty || size.isEmpty) return;
    final fitted = applyBoxFit(BoxFit.contain, source.size, size);
    final destination = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    canvas.drawImageRect(
      image,
      source,
      destination,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(covariant _PanelPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.source != source;
}
