import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:watchtower/modules/music/collections/music_navigator_registry.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/router/music_app_router.dart';
import 'package:watchtower/modules/music/services/kv_store/kv_store.dart';
import 'package:watchtower/modules/music/services/logger/logger.dart' as music_log;

class MusicDiscoveryScreen extends StatefulWidget {
  final String? initialRoute;
  const MusicDiscoveryScreen({super.key, this.initialRoute});

  @override
  State<MusicDiscoveryScreen> createState() => _MusicDiscoveryScreenState();
}

class _MusicDiscoveryScreenState extends State<MusicDiscoveryScreen> {
  final _navKey = GlobalKey<NavigatorState>(debugLabel: 'music');
  late final MusicAppRouter _router;
  late final RouterDelegate<Object?> _routerDelegate;
  BackButtonDispatcher? _backButtonDispatcher;

  bool _doneGettingStarted() {
    try {
      return KVStoreService.doneGettingStarted;
    } catch (_) {
      return false;
    }
  }

  List<PageRouteInfo> get _initialRoutes {
    switch (widget.initialRoute) {
      case 'search':
        return const [RootAppRoute(children: [SearchRoute()])];
      case 'library':
        return const [RootAppRoute(children: [LibraryRoute()])];
      case 'settings':
        // Home stays under Settings so the page's back chevron returns to the
        // hub home — the same stack the hub's own gear icon builds — instead of
        // popping the whole music module back to Watchtower's settings.
        return const [RootAppRoute(children: [HomeRoute(), SettingsRoute()])];
      default:
        if (_doneGettingStarted()) {
          return const [RootAppRoute(children: [HomeRoute()])];
        }
        return const [GettingStartedRoute()];
    }
  }

  @override
  void initState() {
    super.initState();
    try { music_log.AppLogger.initialize(false); } catch (_) {}
    MusicNavigatorRegistry.register(_navKey);
    _router = MusicAppRouter(navigatorKey: _navKey);
    _routerDelegate = _router.delegate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _router.replaceAll(_initialRoutes);
      } catch (e, st) {
        music_log.AppLogger.reportError(e, st, 'MusicDiscoveryScreen initial route resolution failed');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_backButtonDispatcher != null) return;

    final parent = Router.of(context).backButtonDispatcher;
    final dispatcher = parent != null
        ? parent.createChildBackButtonDispatcher()
        : RootBackButtonDispatcher();
    _backButtonDispatcher = dispatcher;

    // Give the hub's own navigator the first say on every back press: it pops
    // one music page when there is one, and returns false at the hub home so
    // the outer router closes the module as before.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      dispatcher.takePriority();
    });
  }

  @override
  void dispose() {
    final dispatcher = _backButtonDispatcher;
    if (dispatcher is ChildBackButtonDispatcher) {
      dispatcher.parent.forget(dispatcher);
    }
    MusicNavigatorRegistry.unregister(_navKey);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Use scaffold background to match the rest of the app, and expand to
    // fill all available space so child pages (e.g. the "no provider" fallback
    // with Center) can center vertically.
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SizedBox.expand(
        child: Router(
          routerDelegate: _routerDelegate,
          backButtonDispatcher: _backButtonDispatcher,
        ),
      ),
    );
  }
}
