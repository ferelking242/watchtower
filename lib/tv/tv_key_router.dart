import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/modules/more/settings/advanced/providers/ui_scale_provider.dart';
import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/remote_bindings.dart';
import 'package:watchtower/tv/tv_dock_shortcuts.dart';
import 'package:watchtower/tv/tv_focus_guard.dart';
import 'package:watchtower/tv/tv_focus_ring.dart';

/// Routes a remote/gamepad action to whoever can act on it.
///
/// The router owns the keys, but only the visible screen knows what "next
/// episode" or "toggle layout" means there. Screens therefore register a
/// handler while they are mounted (see [TvActionRegion]) and the dispatcher
/// asks the most recently mounted one first, so a dialog or a full-screen
/// player always wins over the list underneath it.
class TvActionDispatcher {
  TvActionDispatcher._();

  static final TvActionDispatcher instance = TvActionDispatcher._();

  final List<bool Function(RemoteAction)> _handlers = [];

  /// Last action delivered, for the "test" panel in the settings screen.
  final ValueNotifier<RemoteAction?> lastAction = ValueNotifier(null);

  /// Last raw key seen by the router, same purpose.
  final ValueNotifier<LogicalKeyboardKey?> lastKey = ValueNotifier(null);

  void push(bool Function(RemoteAction) handler) => _handlers.add(handler);

  void remove(bool Function(RemoteAction) handler) =>
      _handlers.remove(handler);

  bool dispatch(RemoteAction action) {
    lastAction.value = action;
    for (final handler in _handlers.reversed) {
      if (handler(action)) return true;
    }
    return false;
  }

  @visibleForTesting
  void reset() {
    _handlers.clear();
    lastAction.value = null;
    lastKey.value = null;
  }
}

/// Registers [onAction] for as long as this widget is mounted.
///
/// Returns true from [onAction] to mark the action consumed; returning false
/// lets an outer screen (or the shell) handle it.
class TvActionRegion extends StatefulWidget {
  const TvActionRegion({
    super.key,
    required this.onAction,
    required this.child,
    this.activate,
  });

  final bool Function(RemoteAction action) onAction;
  final Widget child;

  /// Called when OK/select is pressed and nothing inside the region consumed
  /// it. Most screens leave this null: their tiles handle activation.
  final VoidCallback? activate;

  @override
  State<TvActionRegion> createState() => _TvActionRegionState();
}

class _TvActionRegionState extends State<TvActionRegion> {
  late bool Function(RemoteAction) _handler;

  @override
  void initState() {
    super.initState();
    _handler = _handle;
    TvActionDispatcher.instance.push(_handler);
  }

  @override
  void dispose() {
    TvActionDispatcher.instance.remove(_handler);
    super.dispose();
  }

  bool _handle(RemoteAction action) => widget.onAction(action);

  @override
  Widget build(BuildContext context) {
    final activate = widget.activate;
    if (activate == null) return widget.child;
    return Actions(
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            activate();
            return null;
          },
        ),
      },
      child: widget.child,
    );
  }
}

/// Turns physical keys into [RemoteAction]s and runs the global ones.
///
/// Sits in `MaterialApp.builder`, above the Navigator, so it sees every route
/// and every overlay. Keys already consumed by a focused widget never reach it
/// (that is how text fields and the default arrow traversal keep working), so
/// this only ever handles keys the app would otherwise ignore.
class TvRemoteRouter extends ConsumerStatefulWidget {
  const TvRemoteRouter({
    super.key,
    required this.router,
    required this.child,
    this.onGlobalAction,
  });

  final GoRouter router;
  final Widget child;

  /// Extra global handling, tried before the built-in one.
  final bool Function(RemoteAction action)? onGlobalAction;

  @override
  ConsumerState<TvRemoteRouter> createState() => _TvRemoteRouterState();
}

class _TvRemoteRouterState extends ConsumerState<TvRemoteRouter> {
  final FocusNode _node = FocusNode(
    debugLabel: 'TvRemoteRouter',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  static bool _inTextField() {
    final focus = FocusManager.instance.primaryFocus;
    final widget = focus?.context?.widget;
    return widget is EditableText;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    // A text field must keep its letters, digits and punctuation.
    final typesText = (event.character?.isNotEmpty ?? false);
    if (typesText && _inTextField()) return KeyEventResult.ignored;

    final slot = _dockSlotForKey(key);
    if (slot != null) {
      if (TvDockShortcuts.instance.textEntryActive) {
        return KeyEventResult.ignored;
      }
      final handled = TvDockShortcuts.instance.onSlot?.call(slot) ?? false;
      return handled ? KeyEventResult.handled : KeyEventResult.ignored;
    }

    TvActionDispatcher.instance.lastKey.value = key;
    final bindings = ref.read(remoteBindingsProvider);
    final action = bindings.actionFor(key);
    if (action == null) return KeyEventResult.ignored;
    if (_handle(action)) return KeyEventResult.handled;
    return KeyEventResult.ignored;
  }

  bool _handle(RemoteAction action) {
    if (widget.onGlobalAction?.call(action) ?? false) return true;
    if (TvActionDispatcher.instance.dispatch(action)) return true;
    return _runGlobal(action);
  }

  bool _runGlobal(RemoteAction action) {
    final router = widget.router;
    final location = router.state.uri.path;
    switch (action) {
      case RemoteAction.back:
        return _pop(router);
      case RemoteAction.activate:
        return _activateFocused();
      case RemoteAction.home:
        router.go('/Library');
        return true;
      case RemoteAction.search:
        router.go('/globalSearch');
        return true;
      case RemoteAction.settings:
        router.go('/settings');
        return true;
      case RemoteAction.menu:
        return TvDockShortcuts.instance.onMenu?.call() ?? false;
      case RemoteAction.sectionNext:
        return _cycleSection(router, location, 1);
      case RemoteAction.sectionPrevious:
        return _cycleSection(router, location, -1);
      case RemoteAction.zoomIn:
        ref.read(uiScaleProvider.notifier).step(1);
        return true;
      case RemoteAction.zoomOut:
        ref.read(uiScaleProvider.notifier).step(-1);
        return true;
      case RemoteAction.pageUp:
      case RemoteAction.pageDown:
        final focus = FocusManager.instance.primaryFocus;
        if (focus == null) return false;
        return TvFocusMover.page(
          focus,
          action == RemoteAction.pageUp
              ? TraversalDirection.up
              : TraversalDirection.down,
        );
      default:
        return false;
    }
  }

  /// Runs whatever the focused widget does on OK, so the action keeps working
  /// when the user binds it to a key Flutter does not map to [ActivateIntent].
  bool _activateFocused() {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (context == null) return false;
    const intent = ActivateIntent();
    final action = Actions.maybeFind<ActivateIntent>(context, intent: intent);
    if (action == null || !action.isEnabled(intent)) return false;
    Actions.maybeInvoke<ActivateIntent>(context, intent);
    return true;
  }

  bool _pop(GoRouter router) {
    final context = router.routerDelegate.navigatorKey.currentContext;
    if (context == null) return false;
    final navigator = Navigator.maybeOf(context);
    if (navigator == null || !navigator.canPop()) return false;
    navigator.maybePop();
    return true;
  }

  int? _dockSlotForKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.digit1 ||
        key == LogicalKeyboardKey.numpad1) {
      return 1;
    }
    if (key == LogicalKeyboardKey.digit2 ||
        key == LogicalKeyboardKey.numpad2) {
      return 2;
    }
    if (key == LogicalKeyboardKey.digit3 ||
        key == LogicalKeyboardKey.numpad3) {
      return 3;
    }
    if (key == LogicalKeyboardKey.digit4 ||
        key == LogicalKeyboardKey.numpad4) {
      return 4;
    }
    if (key == LogicalKeyboardKey.digit5 ||
        key == LogicalKeyboardKey.numpad5) {
      return 5;
    }
    if (key == LogicalKeyboardKey.digit6 ||
        key == LogicalKeyboardKey.numpad6) {
      return 6;
    }
    if (key == LogicalKeyboardKey.digit7 ||
        key == LogicalKeyboardKey.numpad7) {
      return 7;
    }
    if (key == LogicalKeyboardKey.digit8 ||
        key == LogicalKeyboardKey.numpad8) {
      return 8;
    }
    if (key == LogicalKeyboardKey.digit9 ||
        key == LogicalKeyboardKey.numpad9) {
      return 9;
    }
    return null;
  }

  /// Sections in the same order as the dock.
  static const List<String> _sections = [
    '/AnimeLibrary',
    '/MangaLibrary',
    '/NovelLibrary',
    '/MusicLibrary',
    '/GameLibrary',
    '/ShortLibrary',
    '/MoviesLibrary',
    '/SeriesLibrary',
    '/Library',
  ];

  bool _cycleSection(GoRouter router, String location, int step) {
    final index = _sections.indexWhere((route) => location.startsWith(route));
    final next = index < 0
        ? (step > 0 ? 0 : _sections.length - 1)
        : (index + step) % _sections.length;
    router.go(_sections[next < 0 ? _sections.length - 1 : next]);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _node,
      onKeyEvent: _onKey,
      child: TvFocusGuard(
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            const Positioned.fill(child: TvFocusRing()),
          ],
        ),
      ),
    );
  }
}
