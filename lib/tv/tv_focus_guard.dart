import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

import 'package:watchtower/tv/tv_dock_shortcuts.dart';

/// Makes D-pad navigation impossible to "get stuck" on.
///
/// Flutter's built-in directional traversal (`DirectionalFocusAction`) asks the
/// focused node for a neighbour in the pressed direction and does nothing at
/// all when there is none. On a phone that is invisible; on a TV it is the
/// classic "the remote does nothing any more" bug, because there is no touch
/// fallback to rescue the user.
///
/// [RobustDirectionalFocusAction] keeps the default behaviour first, then adds
/// three safety nets:
///  1. geometric search — the nearest focusable in that direction, even when it
///     lives in another list or another sliver of the same screen;
///  2. nothing focused at all — the first focusable of the current scope gets
///     the focus (a TV app that opens with no focus is unusable);
///  3. nothing anywhere — the enclosing scrollable is paged instead, so the
///     button always does something visible.
class TvFocusMover {
  const TvFocusMover._();

  /// Moves the focus from [from] in [direction] using geometry.
  ///
  /// Returns true when a new node took the focus. Candidates already on the
  /// wrong side of the current node are skipped, and the closest one along the
  /// direction wins; the cross-axis offset only breaks ties, so a dense grid
  /// keeps going straight instead of drifting sideways.
  static bool move(FocusNode from, TraversalDirection direction) {
    // Nothing is focused: the primary focus is the scope itself, which has no
    // meaningful position. Land on the first item instead of doing nothing.
    if (from is FocusScopeNode) return focusFirst(from);
    final origin = _rectOf(from);
    if (origin == null) return focusFirst(from);
    // A page can nest FocusScopes (tabs, TabBarView, a sheet body). The
    // floating play button lives in the route scope, outside those, so a
    // chapter row at the bottom of the nested list could never reach it.
    // Try the nearest scope first, then walk out until a candidate exists.
    FocusScopeNode? scope = from.nearestScope;
    while (scope != null) {
      final best = _nearestInScope(scope, from, origin, direction);
      if (best != null) {
        best.requestFocus();
        _reveal(best);
        return true;
      }
      final parent = _parentScope(scope);
      if (parent == null || identical(parent, scope)) break;
      scope = parent;
    }
    return false;
  }

  /// Nearest candidate in [scope] that sits on the [direction] side of
  /// [origin]. Kept separate so [move] can retry in the enclosing scope.
  static FocusNode? _nearestInScope(
    FocusScopeNode scope,
    FocusNode from,
    Rect origin,
    TraversalDirection direction,
  ) {
    FocusNode? best;
    var bestScore = double.infinity;
    for (final candidate in scope.traversalDescendants) {
      if (candidate == from || !candidate.canRequestFocus) continue;
      if (candidate is FocusScopeNode) continue;
      final rect = _rectOf(candidate);
      if (rect == null || rect.isEmpty) continue;
      final delta = _delta(origin, rect, direction);
      if (delta == null) continue;
      final score = delta.distance + delta.cross * 2;
      if (score < bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
    return best;
  }

  /// The FocusScope that contains [scope], or null at the root.
  static FocusScopeNode? _parentScope(FocusScopeNode scope) {
    FocusNode? parent = scope.parent;
    while (parent != null && parent is! FocusScopeNode) {
      parent = parent.parent;
    }
    return parent as FocusScopeNode?;
  }

  /// Focuses the first traversable node of the current scope.
  ///
  /// Passing a [FocusScopeNode] targets that scope itself; without this case
  /// `nearestScope` would resolve to the parent scope and the first tab would
  /// take the focus instead of the body below it.
  static bool focusFirst([FocusNode? from]) {
    final FocusScopeNode scope;
    if (from is FocusScopeNode) {
      scope = from;
    } else {
      scope =
          from?.nearestScope ??
          FocusManager.instance.primaryFocus?.nearestScope ??
          FocusManager.instance.rootScope;
    }
    return focusFirstWithin(scope);
  }

  /// Focuses the first actionable descendant of [root].
  ///
  /// Unlike [focusFirst] this does not treat [root] as a focus scope, so it can
  /// target a subtree without trapping directional traversal inside it.
  static bool focusFirstWithin(FocusNode root) {
    for (final candidate in root.traversalDescendants) {
      if (candidate is FocusScopeNode) continue;
      if (!candidate.canRequestFocus) continue;
      final rect = _rectOf(candidate);
      if (rect == null || rect.isEmpty) continue;
      candidate.requestFocus();
      _reveal(candidate);
      return true;
    }
    return false;
  }

  /// Pages the closest scrollable around [from], used when no focusable exists
  /// in the requested direction.
  static bool page(FocusNode from, TraversalDirection direction) {
    final context = from.context;
    if (context == null) return false;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return false;
    final axis = scrollable.axisDirection;
    final horizontalAxis =
        axis == AxisDirection.left || axis == AxisDirection.right;
    final horizontalIntent =
        direction == TraversalDirection.left ||
        direction == TraversalDirection.right;
    // A left press at the edge of the tab strip used to scroll the vertical
    // list underneath it; only page along the scrollable's own axis.
    if (horizontalAxis != horizontalIntent) return false;
    final position = scrollable.position;
    if (!position.hasContentDimensions) return false;
    final delta = switch (direction) {
      TraversalDirection.up => -position.viewportDimension * 0.9,
      TraversalDirection.down => position.viewportDimension * 0.9,
      TraversalDirection.left => -position.viewportDimension * 0.9,
      TraversalDirection.right => position.viewportDimension * 0.9,
    };
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 1) return false;
    position.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    return true;
  }

  static void _reveal(FocusNode node) {
    final context = node.context;
    if (context == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  static Rect? _rectOf(FocusNode node) {
    final rect = node.rect;
    return rect.isEmpty ? null : rect;
  }

  /// Distance from [origin] to [rect] along [direction], or null when [rect] is
  /// not on that side.
  static _Delta? _delta(Rect origin, Rect rect, TraversalDirection direction) {
    const epsilon = 1.0;
    switch (direction) {
      case TraversalDirection.up:
        final distance = origin.top - rect.bottom;
        if (distance < -epsilon) return null;
        return _Delta(distance.clamp(0, double.infinity),
            (rect.center.dx - origin.center.dx).abs());
      case TraversalDirection.down:
        final distance = rect.top - origin.bottom;
        if (distance < -epsilon) return null;
        return _Delta(distance.clamp(0, double.infinity),
            (rect.center.dx - origin.center.dx).abs());
      case TraversalDirection.left:
        final distance = origin.left - rect.right;
        if (distance < -epsilon) return null;
        return _Delta(distance.clamp(0, double.infinity),
            (rect.center.dy - origin.center.dy).abs());
      case TraversalDirection.right:
        final distance = rect.left - origin.right;
        if (distance < -epsilon) return null;
        return _Delta(distance.clamp(0, double.infinity),
            (rect.center.dy - origin.center.dy).abs());
    }
  }
}

class _Delta {
  const _Delta(this.distance, this.cross);
  final double distance;
  final double cross;
}

/// [DirectionalFocusAction] with the safety nets above.
class RobustDirectionalFocusAction extends DirectionalFocusAction {
  RobustDirectionalFocusAction();

  @override
  void invoke(DirectionalFocusIntent intent) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null || from is FocusScopeNode) {
      TvFocusMover.focusFirst(from);
      return;
    }
    if (from.focusInDirection(intent.direction)) return;
    if (TvFocusMover.move(from, intent.direction)) return;
    if (intent.direction == TraversalDirection.down &&
        (TvDockShortcuts.instance.focusDock?.call() ?? false)) {
      return;
    }
    TvFocusMover.page(from, intent.direction);
  }
}

/// Installs [RobustDirectionalFocusAction] for the whole app.
///
/// Sits above the [Navigator], so every route and every dialog inherits it.
class TvFocusGuard extends StatefulWidget {
  const TvFocusGuard({super.key, required this.child});

  final Widget child;

  @override
  State<TvFocusGuard> createState() => _TvFocusGuardState();
}

class _TvFocusGuardState extends State<TvFocusGuard> {
  final RobustDirectionalFocusAction _action = RobustDirectionalFocusAction();

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: <Type, Action<Intent>>{
        DirectionalFocusIntent: _action,
        NextFocusIntent: _NextFocusWithWrapAction(),
        PreviousFocusIntent: _PreviousFocusWithWrapAction(),
      },
      child: widget.child,
    );
  }
}

/// `tab` / section keys: wrap around at the end instead of doing nothing.
class _NextFocusWithWrapAction extends NextFocusAction {
  @override
  bool invoke(NextFocusIntent intent) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null) return TvFocusMover.focusFirst();
    if (from.nextFocus()) return true;
    return TvFocusMover.focusFirst(from);
  }
}

class _PreviousFocusWithWrapAction extends PreviousFocusAction {
  @override
  bool invoke(PreviousFocusIntent intent) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null) return TvFocusMover.focusFirst();
    if (from.previousFocus()) return true;
    return TvFocusMover.focusFirst(from);
  }
}
