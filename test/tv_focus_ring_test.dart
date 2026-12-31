import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/tv/tv_focus_ring.dart';

/// The ring is the only focus affordance on a television, so these tests pin
/// the three things that were wrong about it: it must exist, it must hug the
/// painted shape rather than the hit area, and it must follow the tile when
/// the list scrolls it.
void main() {
  /// Every accent ring currently painted, outermost first.
  List<({Rect rect, double radius})> rings(WidgetTester tester) {
    final found = <({Rect rect, double radius})>[];
    final focusColor = Theme.of(
      tester.element(find.byType(TvFocusRing).first),
    ).colorScheme.primary;
    for (final element in find.byType(DecoratedBox).evaluate()) {
      final widget = element.widget as DecoratedBox;
      final decoration = widget.decoration;
      if (decoration is! BoxDecoration) continue;
      final border = decoration.border;
      if (border is! Border || border.top.color != focusColor) continue;
      final box = element.renderObject as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final topLeft = box.localToGlobal(Offset.zero);
      final radius = decoration.borderRadius?.resolve(TextDirection.ltr);
      found.add((
        rect: topLeft & box.size,
        radius: radius?.topLeft.x ?? 0,
      ));
    }
    return found;
  }

  Widget harness(Widget page) {
    return MaterialApp(
      home: Stack(
        fit: StackFit.expand,
        children: [
          page,
          const Positioned.fill(child: TvFocusRing()),
        ],
      ),
    );
  }

  testWidgets('paints nothing while no control owns the focus', (tester) async {
    await tester.pumpWidget(harness(const SizedBox.expand()));
    await tester.pump();
    expect(rings(tester), isEmpty);
  });

  testWidgets('hugs the painted circle, not the focus hit area',
      (tester) async {
    final node = FocusNode(debugLabel: 'icon');
    addTearDown(node.dispose);

    await tester.pumpWidget(
      harness(
        Center(
          child: SizedBox(
            width: 120,
            height: 120,
            child: Center(
              child: Focus(
                focusNode: node,
                child: Material(
                  type: MaterialType.circle,
                  color: Colors.white12,
                  child: const SizedBox(width: 48, height: 48),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pumpAndSettle();

    final ring = rings(tester).single;
    // 48 dp circle, inflated by the 3 dp stroke inset.
    expect(ring.rect.width, closeTo(54, 0.5));
    expect(ring.rect.height, closeTo(54, 0.5));
    expect(ring.rect.center.dx, closeTo(400, 0.5));
    expect(ring.rect.center.dy, closeTo(300, 0.5));
    // Half the 48 dp side, plus the inset: a circle, not a 13 dp box.
    expect(ring.radius, closeTo(27, 0.5));
  });

  testWidgets('traces the corner radius the control declares', (tester) async {
    final node = FocusNode(debugLabel: 'card');
    addTearDown(node.dispose);

    await tester.pumpWidget(
      harness(
        Center(
          child: Focus(
            focusNode: node,
            child: Material(
              borderRadius: BorderRadius.circular(18),
              color: Colors.white12,
              child: const SizedBox(width: 200, height: 120),
            ),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pumpAndSettle();

    final ring = rings(tester).single;
    expect(ring.rect.width, closeTo(208, 0.5));
    expect(ring.radius, closeTo(22, 0.5));
  });

  testWidgets('follows the tile when its list scrolls', (tester) async {
    final node = FocusNode(debugLabel: 'tile');
    final controller = ScrollController();
    addTearDown(() {
      node.dispose();
      controller.dispose();
    });

    await tester.pumpWidget(
      harness(
        ListView.builder(
          controller: controller,
          itemCount: 20,
          itemBuilder: (context, index) => SizedBox(
            height: 80,
            child: index == 0
                ? Focus(
                    focusNode: node,
                    child: const Material(
                      color: Colors.white12,
                      child: SizedBox(height: 60),
                    ),
                  )
                : Text('tile $index'),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pumpAndSettle();
    final before = rings(tester).single.rect;

    controller.jumpTo(40);
    await tester.pumpAndSettle();
    final after = rings(tester).single.rect;

    expect(after.top, lessThan(before.top));
    expect(before.top - after.top, closeTo(40, 0.5));
  });

  testWidgets('rests instead of holding a frame open', (tester) async {
    final node = FocusNode(debugLabel: 'rest');
    addTearDown(node.dispose);

    await tester.pumpWidget(
      harness(
        Center(
          child: Focus(
            focusNode: node,
            child: const Material(
              color: Colors.white12,
              child: SizedBox(width: 80, height: 80),
            ),
          ),
        ),
      ),
    );
    node.requestFocus();
    await tester.pumpAndSettle();

    expect(rings(tester), isNotEmpty);
    // The breathing pulse must be finished: a controller still repeating would
    // keep a frame scheduled for the rest of the session.
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
