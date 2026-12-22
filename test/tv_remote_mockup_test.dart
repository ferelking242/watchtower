import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/modules/more/settings/tv/remote_mockup.dart';
import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/remote_bindings.dart';

String _keyLabel(LogicalKeyboardKey key) => key.keyLabel;

Future<List<RemoteAction>> _pump(
  WidgetTester tester, {
  required RemoteProfile profile,
  required Size size,
  RemoteBindings? bindings,
  String language = 'fr',
}) async {
  final taps = <RemoteAction>[];
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: RemoteMockup(
              profile: profile,
              bindings: bindings ?? RemoteBindings.initial(profile),
              language: language,
              keyLabel: _keyLabel,
              onButton: taps.add,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return taps;
}

void main() {
  const tv = Size(1280, 800);

  testWidgets('every controller renders without an error on a TV', (
    tester,
  ) async {
    for (final profile in RemoteProfile.values) {
      await _pump(tester, profile: profile, size: tv);
      expect(
        tester.takeException(),
        isNull,
        reason: '${profile.name} failed to lay out',
      );
      expect(find.byType(RemoteMockup), findsOneWidget);
    }
  });

  testWidgets('every controller renders on a phone width', (tester) async {
    for (final profile in RemoteProfile.values) {
      await _pump(tester, profile: profile, size: const Size(400, 800));
      expect(tester.takeException(), isNull, reason: profile.name);
    }
  });

  testWidgets('a callout is drawn for every physical button of the remote', (
    tester,
  ) async {
    await _pump(tester, profile: RemoteProfile.tvRemote, size: tv);

    // The twenty-one keys of the handset, each with its action spelled out.
    for (final action in [
      RemoteAction.focusUp,
      RemoteAction.focusDown,
      RemoteAction.focusLeft,
      RemoteAction.focusRight,
      RemoteAction.activate,
      RemoteAction.back,
      RemoteAction.home,
      RemoteAction.menu,
      RemoteAction.previousItem,
      RemoteAction.playPause,
      RemoteAction.nextItem,
      RemoteAction.volumeUp,
      RemoteAction.volumeDown,
      RemoteAction.mute,
      RemoteAction.pageUp,
      RemoteAction.pageDown,
      RemoteAction.stats,
      RemoteAction.subtitles,
      RemoteAction.audioTrack,
      RemoteAction.search,
      RemoteAction.settings,
    ]) {
      expect(
        find.text(remoteActionLabel(action, 'fr')),
        findsWidgets,
        reason: 'no callout for ${action.name}',
      );
    }
  });

  testWidgets('a callout shows the key currently bound to its action', (
    tester,
  ) async {
    final bindings = RemoteBindings.initial(
      RemoteProfile.tvRemote,
    ).bind(RemoteAction.playPause, LogicalKeyboardKey.keyP);
    await _pump(
      tester,
      profile: RemoteProfile.tvRemote,
      size: tv,
      bindings: bindings,
    );

    expect(find.text(_keyLabel(LogicalKeyboardKey.keyP)), findsWidgets);
    expect(
      find.text(_keyLabel(LogicalKeyboardKey.mediaPlayPause)),
      findsNothing,
      reason: 'the old key must disappear from the callout',
    );
  });

  testWidgets('tapping a callout starts the rebind of its action', (
    tester,
  ) async {
    final taps = await _pump(
      tester,
      profile: RemoteProfile.tvRemote,
      size: tv,
    );

    await tester.tap(find.text(remoteActionLabel(RemoteAction.mute, 'fr')));
    await tester.pumpAndSettle();

    expect(taps, [RemoteAction.mute]);
  });

  testWidgets('the gamepad shows the console face buttons', (tester) async {
    await _pump(tester, profile: RemoteProfile.ps4, size: tv);

    expect(find.text('△'), findsOneWidget);
    expect(find.text('○'), findsOneWidget);
    expect(find.text('□'), findsOneWidget);
    expect(find.text('✕'), findsOneWidget);
    expect(find.text('L1'), findsOneWidget);
    expect(find.text('R2'), findsOneWidget);
  });

  testWidgets('the keyboard only draws callouts for mapped keys', (
    tester,
  ) async {
    await _pump(tester, profile: RemoteProfile.keyboard, size: tv);

    // Mapped by default: escape, F1, F2, R, S, M, enter, space and the arrows.
    expect(find.text(remoteActionLabel(RemoteAction.back, 'fr')), findsWidgets);
    expect(find.text(remoteActionLabel(RemoteAction.fullscreen, 'fr')),
        findsWidgets);
    // Q is not bound, so it is a plain keycap with no callout.
    expect(find.text(remoteActionLabel(RemoteAction.download, 'fr')), findsNothing);
  });
}
