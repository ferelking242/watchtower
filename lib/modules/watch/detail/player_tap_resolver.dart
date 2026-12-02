import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// Resolves single tap, double tap and press-and-hold from raw pointer events.
///
/// The player overlays use this instead of a `GestureDetector`: a double-tap
/// recognizer kept losing the gesture arena to the overlays' drag/long-press
/// recognizers, so a double-tap landed "une fois sur six" in landscape. A
/// [Listener] never enters the arena and therefore cannot lose.
///
/// Every pointer is tracked on its own. That matters in landscape, where the
/// palm or the resting thumb touches the glass before the tapping finger: a
/// resolver that only watches the *first* pointer down ignored the real tap for
/// as long as the palm stayed on screen.
///
/// Swipes are resolved here too, and that is what fixes the landscape taps. The
/// overlays used to own the swipes with their own `GestureDetector`
/// recognizers, which won the arena at `kTouchSlop` (18 px) — well below the
/// [tapSlop] this resolver uses. In landscape a thumb resting on the glass
/// drifts past 18 px during a tap, so the drag recognizer won, the overlay
/// showed its brightness/volume HUD and called [suppressPendingTap], and the
/// tap (or the first half of a double-tap) was silently dropped: "un tap sur
/// six". One threshold now decides what a tap is, so a press can never be both
/// a tap and a swipe.
class PlayerTapResolver {
  PlayerTapResolver({
    required this.onTap,
    required this.onDoubleTap,
    this.onTapRevert,
    this.onHoldStart,
    this.onHoldMove,
    this.onHoldEnd,
    this.onSwipeStart,
    this.onSwipeUpdate,
    this.onSwipeEnd,
    this.swipeGesturesEnabled = true,
    this.doubleTapWindow = defaultDoubleTapWindow,
    this.holdDelay = defaultHoldDelay,
    this.tapSlop = defaultTapSlop,
    this.toLocal,
  });

  /// Converts a raw pointer position (global, screen space) into the player
  /// surface's own coordinates.
  ///
  /// Zones are fractions of the *surface*, so comparing them against a global
  /// x is wrong the moment the surface does not start at the screen edge — the
  /// landscape notch inset, a rotated fullscreen route, a letterboxed banner.
  /// With a 60 px inset a real one-third-width rewind zone ends up claiming
  /// the first 30 % of the *screen*, so a "far left" double-tap fell into the
  /// pause band and only the deeply-leftmost sixth of the surface still seeked
  /// back: the "marche une fois sur six" report.
  final Offset Function(Offset global)? toLocal;

  Offset _local(Offset global) => toLocal?.call(global) ?? global;

  final VoidCallback onTap;
  final void Function(double x) onDoubleTap;

  /// Called when the tap that already fired [onTap] turns out to be the first
  /// half of a double-tap, so the overlay can undo it.
  ///
  /// [onTap] fires immediately on release — waiting out the double-tap window
  /// made the controls feel laggy and, worse, the deferred timer could fire
  /// just before the second tap landed, clearing [_awaitSecond] and dropping
  /// the seek ("une fois sur six" in landscape). Firing at once and reverting
  /// keeps both behaviours: instant controls, and a double-tap that is never
  /// lost to a timer race.
  final VoidCallback? onTapRevert;

  /// Optional press-and-hold callbacks.
  ///
  /// [onHoldStart] returns `true` only when the press is *accepted* as a hold
  /// at position [x]; a `false` return leaves the press to be resolved as a
  /// normal tap on release. The fullscreen overlay accepts a hold on the right
  /// seek zone only (speed boost), so the left and centre zones stay pure taps.
  final bool Function(double x)? onHoldStart;
  final void Function(double dxFromOrigin)? onHoldMove;
  final VoidCallback? onHoldEnd;

  /// Optional swipe callbacks, owned here so no `GestureDetector` recognizer
  /// competes with the tap detection.
  ///
  /// [onSwipeStart] fires once the press has travelled past [tapSlop], with the
  /// press origin and the locked axis. It returns `true` only when the overlay
  /// accepts the swipe (a locked player, disabled gestures and the like reject
  /// it). [onSwipeUpdate] then fires for every move with the current position,
  /// the delta since the previous update, and the axis — the same information a
  /// drag recognizer would hand over. [onSwipeEnd] closes the gesture with
  /// `cancelled` true when the pointer was cancelled rather than lifted.
  final bool Function(Offset origin, bool horizontal)? onSwipeStart;
  final void Function(Offset position, Offset delta, bool horizontal)?
  onSwipeUpdate;
  final void Function(bool horizontal, bool cancelled)? onSwipeEnd;

  /// When false the press still resolves as a tap, but never as a swipe.
  final bool swipeGesturesEnabled;

  /// Window within which a second tap is treated as a double-tap, measured from
  /// the previous tap's *release* to the new tap's *press*.
  ///
  /// Deciding on the press (rather than on the second release) is what makes a
  /// normal-pace double-tap register: the press duration of the second tap no
  /// longer eats into the budget, which is why the seek used to land "une fois
  /// sur six" — a 150 ms second tap on top of a 300 ms gap already exceeded the
  /// window and the pair fell through as two single taps.
  final Duration doubleTapWindow;

  /// How long a press must last to become a hold.
  final Duration holdDelay;

  /// Movement tolerance for a press to still count as a tap.
  ///
  /// Deliberately far larger than [kTouchSlop] (18 px): in landscape the thumbs
  /// rest on the glass and a "tap" drifts well past 18 px. Exported so the
  /// overlays' swipe recognizers can use the same threshold — a press must
  /// never count as both a tap and a swipe.
  final double tapSlop;

  static const defaultDoubleTapWindow = Duration(milliseconds: 450);
  static const defaultHoldDelay = Duration(milliseconds: 500);
  static const defaultTapSlop = 48.0;

  final Map<int, _Press> _presses = {};
  int? _holdPointer;
  Timer? _holdTimer;
  Timer? _windowTimer;
  bool _awaitSecond = false;
  DateTime? _lastUpAt;

  /// Sequence number of the press whose release armed the double-tap window.
  ///
  /// Only a press created *after* it may cancel the window. In landscape the
  /// thumb rests on the glass (often on the seekbar) and drifts past the slop
  /// on its own: letting that drift — or the seekbar's claim on it — close the
  /// window is what made a double-tap land "une fois sur six" there while
  /// portrait, which has no resting finger, worked.
  int? _armedSeq;

  /// Monotonic press counter, so "started after the arming tap" is decided
  /// without wall-clock time (two presses can share a millisecond).
  int _pressSeq = 0;

  /// Pointers the overlay's chrome has taken for itself. Kept across the
  /// pointer's lifetime because the chrome is hit-tested *below* the tap layer:
  /// its claim always lands after the press was created.
  final Set<int> _claimedPointers = {};

  /// Pointer currently owning the swipe, and its locked axis.
  int? _swipePointer;
  bool _swipeHorizontal = false;
  Offset _swipeLast = Offset.zero;

  bool get isHolding => _holdPointer != null;

  /// Marks [pointer] as owned by the overlay's chrome (a bar button, the
  /// seekbar, an open panel).
  ///
  /// The tap layer covers the whole surface, so without this a press on a
  /// button would also seek or pause the video behind it. A claimed press never
  /// becomes a tap, a double-tap, a hold or a swipe, and the pending double-tap
  /// window is closed so a button tapped right after the video cannot seek.
  void claimPointer(int pointer) {
    _claimedPointers.add(pointer);
    if (_claimedPointers.length > 16) _claimedPointers.clear();
    final press = _presses[pointer];
    press?.claimed = true;
    _holdTimer?.cancel();
    // Only a control pressed *after* the tap that opened the window may close
    // it: the seekbar sits under a resting thumb in landscape and claims its
    // pointer on every touch.
    if (press == null || _beganAfterArm(press)) _closeWindow();
  }

  /// True when [press] started after the tap that armed the double-tap window,
  /// i.e. it is a new intent rather than a finger that was already resting on
  /// the glass when the tap happened.
  bool _beganAfterArm(_Press press) {
    final armedSeq = _armedSeq;
    return armedSeq == null || press.seq > armedSeq;
  }

  void _closeWindow() {
    _windowTimer?.cancel();
    _awaitSecond = false;
  }

  void releasePointer(int pointer) => _claimedPointers.remove(pointer);

  /// Drops the half-finished double-tap sequence.
  ///
  /// A swipe whose travel stayed below [tapSlop] (a short flick) is not a tap
  /// either: the overlay commits the seek on drag end, then calls this so the
  /// second tap of a would-be double-tap cannot be matched against it.
  void suppressPendingTap() {
    _windowTimer?.cancel();
    _awaitSecond = false;
  }

  void onPointerDown(PointerDownEvent e) {
    final now = DateTime.now();
    final lastUp = _lastUpAt;
    final isSecondTap =
        _awaitSecond &&
        lastUp != null &&
        now.difference(lastUp) <= doubleTapWindow;
    final press = _Press(
      _local(e.position),
      seq: ++_pressSeq,
      isSecondTap: isSecondTap,
    );
    press.claimed = _claimedPointers.contains(e.pointer);
    _presses[e.pointer] = press;
    if (press.claimed) return;

    if (isSecondTap) {
      // The first tap already toggled the controls. Undo it on the next
      // microtask, once the chrome below has had the chance to claim this
      // press: a second tap on a *button* must not hide the controls the first
      // tap revealed, and the seek lands on release for the same reason.
      _awaitSecond = false;
      _windowTimer?.cancel();
      _holdTimer?.cancel();
      scheduleMicrotask(() {
        if (press.claimed) return;
        onTapRevert?.call();
      });
      return;
    }

    if (onHoldStart == null) return;
    // A hold needs the glass to itself: two fingers is a pinch, and a press
    // that started while another finger was already down cannot become one.
    if (_holdPointer != null || _presses.length > 1) {
      _holdTimer?.cancel();
      return;
    }
    _holdTimer?.cancel();
    _holdTimer = Timer(holdDelay, () {
      final held = _presses[e.pointer];
      if (held == null || held.moved || held.isSecondTap) return;
      if (_presses.length != 1) return;
      // Only a press the overlay actually accepts becomes a hold. A `false`
      // return leaves this press on the tap path.
      if (!onHoldStart!(held.pos.dx)) return;
      _holdPointer = e.pointer;
      if (_beganAfterArm(held)) _closeWindow();
    });
  }

  void onPointerMove(PointerMoveEvent e) {
    final press = _presses[e.pointer];
    if (press == null || press.claimed) return;
    if (e.pointer == _holdPointer) {
      onHoldMove?.call(_local(e.position).dx - press.pos.dx);
      return;
    }

    final position = _local(e.position);
    if (e.pointer == _swipePointer) {
      final delta = position - _swipeLast;
      _swipeLast = position;
      if (delta != Offset.zero) {
        onSwipeUpdate?.call(position, delta, _swipeHorizontal);
      }
      return;
    }

    if ((position - press.pos).distance <= tapSlop) return;
    press.moved = true;
    _holdTimer?.cancel();
    if (!swipeGesturesEnabled || onSwipeStart == null) return;

    // Axis is locked on the first move past the slop: a mostly-vertical drag is
    // brightness/volume for the whole gesture, even if it later drifts sideways.
    final delta = position - press.pos;
    final horizontal = delta.dx.abs() > delta.dy.abs();
    if (!onSwipeStart!(press.pos, horizontal)) return;
    _swipePointer = e.pointer;
    _swipeHorizontal = horizontal;
    _swipeLast = position;
    // A finger already resting on the glass when the tap landed can drift past
    // the slop on its own; that drift is not a new intent, so it must not
    // cancel the double-tap window.
    if (_beganAfterArm(press)) _closeWindow();
    if (delta != Offset.zero) {
      onSwipeUpdate?.call(position, delta, horizontal);
    }
  }

  void onPointerUp(PointerUpEvent e) {
    final press = _presses.remove(e.pointer);
    final claimed = _claimedPointers.remove(e.pointer) || (press?.claimed ?? false);
    if (e.pointer == _holdPointer) {
      _holdPointer = null;
      _holdTimer?.cancel();
      onHoldEnd?.call();
      if (press == null || _beganAfterArm(press)) _closeWindow();
      return;
    }
    if (e.pointer == _swipePointer) {
      _swipePointer = null;
      onSwipeEnd?.call(_swipeHorizontal, false);
      if (press == null || _beganAfterArm(press)) _closeWindow();
      return;
    }
    if (press == null) return;
    // Already resolved as the second tap of a double-tap on press: fire the
    // seek now, unless the chrome owns this press.
    if (press.isSecondTap) {
      if (!claimed) onDoubleTap(press.pos.dx);
      return;
    }
    if (press.moved || claimed) return;

    // Fire the single tap now and keep the window open: a second tap landing
    // inside it calls [onTapRevert] then seeks, so the controls never wait.
    onTap();
    _lastUpAt = DateTime.now();
    _armedSeq = press.seq;
    _awaitSecond = true;
    _windowTimer?.cancel();
    _windowTimer = Timer(doubleTapWindow, () {
      _awaitSecond = false;
    });
  }

  void onPointerCancel(PointerCancelEvent e) {
    _presses.remove(e.pointer);
    if (e.pointer == _holdPointer) {
      _holdPointer = null;
      _holdTimer?.cancel();
    }
    if (e.pointer == _swipePointer) {
      _swipePointer = null;
      onSwipeEnd?.call(_swipeHorizontal, true);
    }
    // A cancelled finger may be the resting thumb, not the tap that armed the
    // window: let the window's own timer close it instead of clearing it here.
    if (_presses.isEmpty) _holdTimer?.cancel();
  }

  void dispose() {
    _windowTimer?.cancel();
    _holdTimer?.cancel();
    _presses.clear();
  }
}

class _Press {
  _Press(this.pos, {required this.seq, this.isSecondTap = false});

  final Offset pos;

  /// Creation order, used to tell a fresh intent from a finger that was already
  /// resting on the glass when the previous tap was released.
  final int seq;

  /// Resolved as the second tap of a double-tap when it went down.
  final bool isSecondTap;
  bool moved = false;

  /// The press landed on the overlay's chrome (a bar button, the seekbar, an
  /// open panel). The chrome owns it: it must never become a tap or a swipe.
  bool claimed = false;
}
