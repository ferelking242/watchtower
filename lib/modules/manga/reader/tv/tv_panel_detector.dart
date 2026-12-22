import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// A panel found on a page, in the coordinates of the analysed image.
@immutable
class TvPanelRect {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const TvPanelRect(this.left, this.top, this.right, this.bottom);

  double get width => right - left;
  double get height => bottom - top;
  double get area => width * height;

  @override
  String toString() =>
      'TvPanelRect(${left.toStringAsFixed(1)}, ${top.toStringAsFixed(1)}, '
      '${right.toStringAsFixed(1)}, ${bottom.toStringAsFixed(1)})';
}

/// Splits a page into panels with a recursive XY-cut.
///
/// The page is expected as raw RGBA. It is normally a downscaled copy (about
/// 240 px wide), so the scan stays cheap on a TV box. The algorithm estimates
/// the paper colour from the corners, marks every pixel far enough from it as
/// ink, then cuts along rows and columns that contain almost no ink. That is
/// exactly the white gutter between two webtoon panels or between two rows of
/// manga panels.
///
/// Returns an empty list when the page cannot be segmented confidently (a
/// full-bleed illustration, a coloured background, a single panel). Callers
/// must fall back to showing the whole page.
List<TvPanelRect> detectTvPanels(
  Uint8List rgba,
  int width,
  int height, {
  double inkThreshold = 40,
  double gutterRatio = 0.006,
  int minGutter = 3,
  int minPanel = 16,
  int maxDepth = 8,
  int maxPanels = 30,
  bool rtl = false,
}) {
  if (width < 32 || height < 32) return const [];
  if (rgba.length < width * height * 4) return const [];

  final background = _estimateBackground(rgba, width, height);
  if (background == null) return const [];

  final stride = width + 1;
  final prefix = Uint32List(stride * (height + 1));
  for (var y = 0; y < height; y++) {
    var rowInk = 0;
    for (var x = 0; x < width; x++) {
      final offset = (y * width + x) * 4;
      final alpha = rgba[offset + 3];
      var ink = 0;
      if (alpha >= 16) {
        final dr = (rgba[offset] - background.$1).abs();
        final dg = (rgba[offset + 1] - background.$2).abs();
        final db = (rgba[offset + 2] - background.$3).abs();
        if (dr + dg + db > inkThreshold) ink = 1;
      }
      rowInk += ink;
      prefix[(y + 1) * stride + x + 1] = prefix[y * stride + x + 1] + rowInk;
    }
  }

  int inkIn(int x0, int y0, int x1, int y1) {
    if (x1 <= x0 || y1 <= y0) return 0;
    return prefix[y1 * stride + x1] -
        prefix[y0 * stride + x1] -
        prefix[y1 * stride + x0] +
        prefix[y0 * stride + x0];
  }

  final pageArea = width * height;
  final panels = <TvPanelRect>[];

  void split(int x0, int y0, int x1, int y1, int depth) {
    final w = x1 - x0;
    final h = y1 - y0;
    if (w < minPanel || h < minPanel) return;

    if (depth < maxDepth) {
      final horizontal = _gutterRuns(
        start: y0,
        end: y1,
        minLength: minGutter,
        isGutter: (y) => inkIn(x0, y, x1, y + 1) <= w * gutterRatio,
      );
      if (horizontal.isNotEmpty) {
        var cursor = y0;
        for (final run in horizontal) {
          if (run.$1 - cursor >= minPanel) {
            split(x0, cursor, x1, run.$1, depth + 1);
          }
          cursor = run.$2;
        }
        if (y1 - cursor >= minPanel) split(x0, cursor, x1, y1, depth + 1);
        return;
      }

      final vertical = _gutterRuns(
        start: x0,
        end: x1,
        minLength: minGutter,
        isGutter: (x) => inkIn(x, y0, x + 1, y1) <= h * gutterRatio,
      );
      if (vertical.isNotEmpty) {
        var columns = <(int, int)>[];
        var cursor = x0;
        for (final run in vertical) {
          if (run.$1 - cursor >= minPanel) columns.add((cursor, run.$1));
          cursor = run.$2;
        }
        if (x1 - cursor >= minPanel) columns.add((cursor, x1));
        if (rtl) columns = columns.reversed.toList();
        for (final column in columns) {
          split(column.$1, y0, column.$2, y1, depth + 1);
        }
        return;
      }
    }

    panels.add(
      TvPanelRect(x0.toDouble(), y0.toDouble(), x1.toDouble(), y1.toDouble()),
    );
  }

  split(0, 0, width, height, 0);

  final minArea = pageArea * 0.004;
  final kept = panels
      .where((panel) => panel.width >= minPanel && panel.height >= minPanel)
      .where((panel) => panel.area >= minArea)
      .toList();

  if (kept.length <= 1 || kept.length > maxPanels) return const [];
  return kept;
}

/// The paper colour, or null when the corners disagree too much to trust a
/// single background (full-bleed art, a gradient, a photo).
(int, int, int)? _estimateBackground(Uint8List rgba, int width, int height) {
  final points = <(int, int)>[
    (0, 0),
    (width - 1, 0),
    (0, height - 1),
    (width - 1, height - 1),
  ];
  var r = 0, g = 0, b = 0, opaque = 0;
  var minR = 255, maxR = 0, minG = 255, maxG = 0, minB = 255, maxB = 0;
  for (final point in points) {
    final offset = (point.$2 * width + point.$1) * 4;
    final alpha = rgba[offset + 3];
    if (alpha < 16) continue;
    final pr = rgba[offset], pg = rgba[offset + 1], pb = rgba[offset + 2];
    r += pr;
    g += pg;
    b += pb;
    opaque++;
    if (pr < minR) minR = pr;
    if (pr > maxR) maxR = pr;
    if (pg < minG) minG = pg;
    if (pg > maxG) maxG = pg;
    if (pb < minB) minB = pb;
    if (pb > maxB) maxB = pb;
  }
  if (opaque == 0) return null;
  if (maxR - minR > 90 || maxG - minG > 90 || maxB - minB > 90) {
    return null;
  }
  return (r ~/ opaque, g ~/ opaque, b ~/ opaque);
}

List<(int, int)> _gutterRuns({
  required int start,
  required int end,
  required int minLength,
  required bool Function(int index) isGutter,
}) {
  final runs = <(int, int)>[];
  int? runStart;
  for (var i = start; i < end; i++) {
    if (isGutter(i)) {
      runStart ??= i;
    } else if (runStart != null) {
      if (i - runStart >= minLength) runs.add((runStart, i));
      runStart = null;
    }
  }
  if (runStart != null && end - runStart >= minLength) {
    runs.add((runStart, end));
  }
  // A gutter touching the edge is a page margin, not a split: keep it out of
  // the cut list so the outer panel keeps its paper border.
  return runs
      .where((run) => run.$1 > start && run.$2 < end)
      .toList();
}
