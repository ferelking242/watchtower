import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/utils/tv.dart';

void main() {
  Future<bool> detect(WidgetTester tester, MediaQueryData data) async {
    late bool tv;
    await tester.pumpWidget(
      MediaQuery(
        data: data,
        child: Builder(
          builder: (context) {
            tv = isTvUi(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return tv;
  }

  testWidgets('a D-pad device is a television', (tester) async {
    expect(
      await detect(
        tester,
        const MediaQueryData(
          size: Size(960, 540),
          navigationMode: NavigationMode.directional,
        ),
      ),
      isTrue,
    );
  });

  test('a 1080p panel that reports touch is still a television', () {
    expect(
      looksLikeTelevisionPanel(const Size(960, 540), android: true),
      isTrue,
    );
    expect(
      looksLikeTelevisionPanel(const Size(960, 540), android: false),
      isFalse,
    );
  });

  testWidgets('a phone stays on the phone layout', (tester) async {
    expect(
      await detect(tester, const MediaQueryData(size: Size(390, 844))),
      isFalse,
    );
    expect(
      await detect(tester, const MediaQueryData(size: Size(844, 390))),
      isFalse,
    );
  });

  test('a tablet in landscape keeps the phone layout', () {
    expect(
      looksLikeTelevisionPanel(const Size(1024, 768), android: true),
      isFalse,
    );
    expect(
      looksLikeTelevisionPanel(const Size(844, 390), android: true),
      isFalse,
    );
  });
}
