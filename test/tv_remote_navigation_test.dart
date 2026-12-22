import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/tv_key_router.dart';

GoRouter _router(Widget body) => GoRouter(
  initialLocation: '/Library',
  routes: [
    for (final path in ['/Library', '/AnimeLibrary', '/globalSearch', '/settings'])
      GoRoute(path: path, builder: (_, _) => Scaffold(body: body)),
  ],
);

Future<void> _pump(WidgetTester tester, Widget body) async {
  final router = _router(body);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) =>
            TvRemoteRouter(router: router, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => TvActionDispatcher.instance.reset());

  testWidgets('a direction press with no focus lands on an item', (
    tester,
  ) async {
    final first = FocusNode(debugLabel: 'first');
    final second = FocusNode(debugLabel: 'second');
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    await _pump(
      tester,
      Column(
        children: [
          Focus(focusNode: first, child: const SizedBox(width: 80, height: 40)),
          Focus(focusNode: second, child: const SizedBox(width: 80, height: 40)),
        ],
      ),
    );

    expect(first.hasFocus, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(
      first.hasFocus || second.hasFocus,
      isTrue,
      reason: 'a TV app that ignores the D-pad when nothing is focused is dead',
    );
  });

  testWidgets('the D-pad moves focus between neighbours', (tester) async {
    final left = FocusNode(debugLabel: 'left');
    final right = FocusNode(debugLabel: 'right');
    addTearDown(left.dispose);
    addTearDown(right.dispose);

    await _pump(
      tester,
      Row(
        children: [
          Focus(focusNode: left, child: const SizedBox(width: 80, height: 40)),
          Focus(focusNode: right, child: const SizedBox(width: 80, height: 40)),
        ],
      ),
    );

    left.requestFocus();
    await tester.pumpAndSettle();
    expect(left.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(right.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(left.hasFocus, isTrue);
  });

  testWidgets('pressing into an empty direction keeps the focus', (
    tester,
  ) async {
    final only = FocusNode(debugLabel: 'only');
    addTearDown(only.dispose);

    await _pump(
      tester,
      Column(
        children: [
          Focus(focusNode: only, child: const SizedBox(width: 80, height: 40)),
        ],
      ),
    );

    only.requestFocus();
    await tester.pumpAndSettle();

    for (final key in [
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(only.hasFocus, isTrue, reason: '$key lost the focus');
    }
  });

  testWidgets('the D-pad walks down a long list and scrolls it', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await _pump(
      tester,
      ListView.builder(
        controller: controller,
        itemCount: 60,
        itemBuilder: (context, index) => SizedBox(
          height: 60,
          child: Focus(child: Text('row $index')),
        ),
      ),
    );

    Focus.of(tester.element(find.text('row 0'))).requestFocus();
    await tester.pumpAndSettle();

    for (var i = 0; i < 20; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }

    expect(controller.position.pixels, greaterThan(0));
  });

  testWidgets('a bound media key reaches the screen that listens for it', (
    tester,
  ) async {
    final received = <RemoteAction>[];
    await _pump(
      tester,
      TvActionRegion(
        onAction: (action) {
          received.add(action);
          return true;
        },
        child: const SizedBox.expand(),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.pumpAndSettle();

    expect(received, [RemoteAction.playPause]);
    expect(TvActionDispatcher.instance.lastAction.value, RemoteAction.playPause);
  });

  testWidgets('an unbound key is left alone', (tester) async {
    final received = <RemoteAction>[];
    await _pump(
      tester,
      TvActionRegion(
        onAction: (action) {
          received.add(action);
          return true;
        },
        child: const SizedBox.expand(),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pumpAndSettle();

    expect(received, isEmpty);
  });

  testWidgets('the innermost region wins', (tester) async {
    final outer = <RemoteAction>[];
    final inner = <RemoteAction>[];
    await _pump(
      tester,
      TvActionRegion(
        onAction: (action) {
          outer.add(action);
          return true;
        },
        child: TvActionRegion(
          onAction: (action) {
            inner.add(action);
            return true;
          },
          child: const SizedBox.expand(),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
    await tester.pumpAndSettle();

    expect(inner, [RemoteAction.nextItem]);
    expect(outer, isEmpty);
  });

  testWidgets('media keys still work while a text field has focus', (
    tester,
  ) async {
    final received = <RemoteAction>[];
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await _pump(
      tester,
      TvActionRegion(
        onAction: (action) {
          received.add(action);
          return true;
        },
        child: TextField(autofocus: true, controller: controller),
      ),
    );

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pumpAndSettle();
    expect(controller.text, 'abc');

    await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    await tester.pumpAndSettle();
    expect(received, [RemoteAction.playPause]);
  });
}
