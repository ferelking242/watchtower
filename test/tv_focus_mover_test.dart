import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/tv/tv_focus_guard.dart';

void main() {
  testWidgets('focusFirstWithin targets a subtree without trapping it',
      (tester) async {
    final root = FocusNode(
      debugLabel: 'root',
      canRequestFocus: false,
      skipTraversal: true,
    );
    final first = FocusNode(debugLabel: 'first');
    final second = FocusNode(debugLabel: 'second');
    addTearDown(() {
      root.dispose();
      first.dispose();
      second.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Focus(
          focusNode: root,
          canRequestFocus: false,
          skipTraversal: true,
          child: Column(
            children: [
              Focus(
                focusNode: first,
                child: const SizedBox(width: 100, height: 40),
              ),
              Focus(
                focusNode: second,
                child: const SizedBox(width: 100, height: 40),
              ),
            ],
          ),
        ),
      ),
    );

    expect(TvFocusMover.focusFirstWithin(root), isTrue);
    await tester.pump();
    expect(first.hasFocus, isTrue);
  });

  testWidgets('focusFirst accepts a scope itself', (tester) async {
    final scope = FocusScopeNode(debugLabel: 'scope');
    final first = FocusNode(debugLabel: 'first');
    addTearDown(() {
      scope.dispose();
      first.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: FocusScope(
          node: scope,
          child: Focus(
            focusNode: first,
            child: const SizedBox(width: 100, height: 40),
          ),
        ),
      ),
    );

    expect(TvFocusMover.focusFirst(scope), isTrue);
    await tester.pump();
    expect(first.hasFocus, isTrue);
  });

  testWidgets('move walks out of a nested FocusScope to reach the play FAB',
      (tester) async {
    final row = FocusNode(debugLabel: 'row');
    final fab = FocusNode(debugLabel: 'fab');
    final nested = FocusScopeNode(debugLabel: 'nested');
    addTearDown(() {
      row.dispose();
      fab.dispose();
      nested.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            focusNode: fab,
            onPressed: () {},
            icon: const Icon(Icons.play_arrow),
            label: const Text('Lire'),
          ),
          body: FocusScope(
            node: nested,
            child: ListView(
              children: [
                Focus(
                  focusNode: row,
                  child: const SizedBox(
                    height: 80,
                    child: Center(child: Text('Chapitre 1')),
                  ),
                ),
                const SizedBox(height: 800),
              ],
            ),
          ),
        ),
      ),
    );

    row.requestFocus();
    await tester.pump();
    expect(row.hasFocus, isTrue);

    expect(TvFocusMover.move(row, TraversalDirection.down), isTrue);
    await tester.pump();
    expect(fab.hasFocus, isTrue);
  });
}
