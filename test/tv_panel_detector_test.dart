import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/modules/manga/reader/tv/tv_panel_detector.dart';

Uint8List _canvas(int width, int height) {
  final rgba = Uint8List(width * height * 4);
  for (var i = 0; i < width * height; i++) {
    rgba[i * 4] = 255;
    rgba[i * 4 + 1] = 255;
    rgba[i * 4 + 2] = 255;
    rgba[i * 4 + 3] = 255;
  }
  return rgba;
}

void _fill(
  Uint8List rgba,
  int width,
  int left,
  int top,
  int right,
  int bottom,
) {
  for (var y = top; y < bottom; y++) {
    for (var x = left; x < right; x++) {
      final offset = (y * width + x) * 4;
      rgba[offset] = 0;
      rgba[offset + 1] = 0;
      rgba[offset + 2] = 0;
      rgba[offset + 3] = 255;
    }
  }
}

void main() {
  test('splits two stacked panels at the white gutter', () {
    const width = 120;
    const height = 160;
    final rgba = _canvas(width, height);
    _fill(rgba, width, 10, 10, 110, 70);
    _fill(rgba, width, 10, 90, 110, 150);

    final panels = detectTvPanels(rgba, width, height);

    expect(panels, hasLength(2));
    expect(panels[0].top, lessThan(panels[1].top));
    expect(panels[0].bottom, lessThanOrEqualTo(90));
    expect(panels[1].top, greaterThanOrEqualTo(70));
  });

  test('splits side-by-side panels and honours right-to-left', () {
    const width = 200;
    const height = 100;
    final rgba = _canvas(width, height);
    _fill(rgba, width, 10, 10, 90, 90);
    _fill(rgba, width, 110, 10, 190, 90);

    final ltr = detectTvPanels(rgba, width, height);
    final rtl = detectTvPanels(rgba, width, height, rtl: true);

    expect(ltr, hasLength(2));
    expect(rtl, hasLength(2));
    expect(ltr[0].left, lessThan(ltr[1].left));
    expect(rtl[0].left, greaterThan(rtl[1].left));
  });

  test('does not segment a full-bleed illustration', () {
    const width = 120;
    const height = 160;
    final rgba = _canvas(width, height);
    _fill(rgba, width, 0, 0, width, height);

    expect(detectTvPanels(rgba, width, height), isEmpty);
  });

  test('refuses a page whose corners disagree', () {
    const width = 120;
    const height = 160;
    final rgba = _canvas(width, height);
    // Four different corner colours: no trustworthy paper colour.
    rgba[0] = 255;
    rgba[1] = 0;
    rgba[2] = 0;
    final bottomRight = ((height - 1) * width + width - 1) * 4;
    rgba[bottomRight] = 0;
    rgba[bottomRight + 1] = 0;
    rgba[bottomRight + 2] = 255;

    expect(detectTvPanels(rgba, width, height), isEmpty);
  });

  test('returns nothing for a tiny buffer', () {
    expect(detectTvPanels(Uint8List(0), 4, 4), isEmpty);
  });
}
