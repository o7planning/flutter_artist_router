part of '../flutter_artist_router.dart';

/// The main router class managing the navigation stack and guards.
class FlutterArtistRouter extends ChangeNotifier {
  /// Immutable look-up table of static routes registered from the application
  /// bootstrap (typically `main.dart`). Runtime dynamic builders never mutate
  /// this map.
  final Map<String, FaRoute> _staticRoutes;

  /// The underlying list of Flutter [Page] objects currently feeding the
  /// [Navigator] entry tree.
  final List<Page> _pages = [];

  /// Active state history containing individual structural references to unique
  /// route instances.
  final List<RouteKey> _stack = [];

  /// Keeps track of reactive asynchronous response triggers corresponding to
  /// popped route result allocations.
  final Map<RouteKey, Completer<dynamic>> _resultCompleters = {};

  /// Global guards applied to every navigation attempt.
  final List<FaRouteGuard> globalGuards;

  /// The application bridge used to track outer lifecycle changes and trigger
  /// intermediate stack validation pruning.
  final RouterBridge bridge;

  /// Initial fallback screen path mounted at initial system initialization.
  final String? initialLocation;

  /// Default fallback structure activated whenever target routing pathways fail
  /// validation checks.
  final FaRoute? errorRoute;

  /// Directing policy strategy deployed when trying to push a route
  /// configuration already present in the active stack.
  final DuplicateRoutePolicy duplicatePolicy;

  /// Underlying system synchronization hook linking the router layout to the
  /// platform's browser address context.
  final RouteInformationProvider? routeInfoProvider;

  /// Thread-safe incrementing identifier tag attached to every new pushed
  /// navigation instance.
  int _counter = 0;

  /// Internal indicator guarding against multiple startup pipeline calls.
  bool _isStarted = false;

  FlutterArtistRouter({
    required List<FaRoute> routes,
    this.initialLocation,
    this.errorRoute,
    this.duplicatePolicy = DuplicateRoutePolicy.overwrite,
    required this.bridge,
    this.routeInfoProvider,
    this.globalGuards = const [],
  }) : _staticRoutes = Map.unmodifiable({for (final r in routes) r.path: r});

  /// Validates whether [path] matches a static route registered at startup.
  bool isRouteDefined(String path) =>
      _matchStaticRoute(Uri
          .parse(path)
          .path) != null;

  /// Exposes a read-only unmodifiable mirror of the underlying active rendering
  /// page sequence.
  List<Page> get pages => List.unmodifiable(_pages);

  /// Exposes a read-only unmodifiable view of the target structural route
  /// elements array stack.
  List<RouteKey> get stack => List.unmodifiable(_stack);

  /// Safely resolves the current top-most structural element active inside
  /// history.
  RouteKey? get currentRouteKey => _stack.isEmpty ? null : _stack.last;

  /// Internal startup logic triggered by the delegate.
  Future<void> _start() async {
    if (_isStarted) return;
    _isStarted = true;

    String? startPath;
    if (routeInfoProvider != null) {
      final browserPath = routeInfoProvider!.value.uri.path;
      if (browserPath.isNotEmpty && _matchStaticRoute(browserPath) != null) {
        startPath = browserPath;
      }
    }
    startPath ??= initialLocation;
    startPath ??= _staticRoutes.keys.first;

    await _internalGo(
      startPath,
      action: NavigationAction.replace,
      clearStack: true,
    );
  }

  /// Coordinates path changes back to the system route provider to update
  /// browser location bars smoothly.
  void _syncBrowser(NavigationAction action) {
    if (_stack.isEmpty || routeInfoProvider == null) return;
    final uri = Uri.parse(_stack.last.path);
    switch (action) {
      case NavigationAction.push:
        routeInfoProvider!.routerReportsNewRouteInformation(
          RouteInformation(uri: uri),
          type: RouteInformationReportingType.navigate,
        );
        break;
      case NavigationAction.replace:
        routeInfoProvider!.routerReportsNewRouteInformation(
          RouteInformation(uri: uri),
          type: RouteInformationReportingType.neglect,
        );
        break;
      case NavigationAction.pop:
        break;
    }
  }

  /// Navigates to a new path. Supports dynamic [builder] for on-the-fly route
  /// definition without mutating static routes registered at startup.
  Future<T?> to<T>(String path, {
    FaRouteBuilder? builder,
    Object? extra,
  }) async {
    final dynamicRoute = builder != null
        ? FaRoute(path: path, builder: builder)
        : null;
    final completer = Completer<T?>();
    await _internalGo(
      path,
      dynamicRoute: dynamicRoute,
      extra: extra,
      completer: completer,
      action: NavigationAction.push,
    );
    return completer.future;
  }

  /// Replaces the current top route. Supports dynamic [builder].
  Future<void> off(String path, {
    FaRouteBuilder? builder,
    Object? extra,
  }) async {
    final dynamicRoute = builder != null
        ? FaRoute(path: path, builder: builder)
        : null;
    return _internalGo(
      path,
      dynamicRoute: dynamicRoute,
      extra: extra,
      replaceTop: true,
      action: NavigationAction.replace,
    );
  }

  /// Clears stack and navigates to a new path. Supports dynamic [builder].
  Future<void> offAll(String path, {
    FaRouteBuilder? builder,
    Object? extra,
  }) async {
    final dynamicRoute = builder != null
        ? FaRoute(path: path, builder: builder)
        : null;
    return _internalGo(
      path,
      dynamicRoute: dynamicRoute,
      extra: extra,
      clearStack: true,
      action: NavigationAction.replace,
    );
  }

  /// Registers and overlays a managed declarative dialog instance onto the
  /// historical structural layer without mutating static route definitions.
  Future<T?> showDialog<T>(String path, {
    required FaRouteBuilder builder,
    List<FaRouteGuard> guards = const [],
    Object? extra,
    bool barrierDismissible = true,
  }) async {
    final dynamicRoute = FaRoute(path: path, builder: builder, guards: guards);
    final completer = Completer<T?>();
    await _internalGo(
      path,
      dynamicRoute: dynamicRoute,
      extra: extra,
      isDialog: true,
      barrierDismissible: barrierDismissible,
      completer: completer,
      action: NavigationAction.push,
    );
    return completer.future;
  }

  /// Explicitly removes the top-most structural route (Page or Dialog) from the
  /// history stack context.
  void popRoute<T>([T? result]) {
    if (_stack.length > 1) {
      final key = _stack.removeLast();
      _pages.removeLast();
      _completePending(key, result);
      bridge.onRouteRemoved(key);
      _refreshStack();
      notifyListeners();
      _syncBrowser(NavigationAction.pop);
    }
  }

  /// Standard imperative pop utility mirroring native Flutter framework
  /// behavior. Safely targets and dismisses active contextual layout overlays
  /// (Drawers, EndDrawers, native popups).
  void pop<T>([T? result]) {
    final currentContext = FlutterArtistCore.navigatorKey.currentContext;
    if (currentContext != null) {
      Navigator.of(currentContext).pop(result);
    }
  }

  /// Semantic alias alternative pointing directly to the structural framework
  /// pop sequence.
  void back<T>([T? result]) => pop<T>(result);

  /// Mass iteration routine targeting and cleaning out every active
  /// [FaDialogPage] layer across history.
  void closeAllDialogs() {
    bool changed = false;
    for (int i = _stack.length - 1; i >= 0; i--) {
      if (_stack[i].isDialog) {
        final key = _stack.removeAt(i);
        _pages.removeAt(i);
        _completePending(key, null);
        bridge.onRouteRemoved(key);
        changed = true;
      }
    }
    if (changed) {
      _refreshStack();
      notifyListeners();
      _syncBrowser(NavigationAction.pop);
    }
  }

  /// Explicitly requests the router to validate the current stack via the
  /// bridge.
  void requestStackValidation() => _refreshStack();

  /// Matches [cleanPath] against registered static routes, preferring an exact
  /// match before scanning parameterized patterns.
  ({String pattern, FaRoute route, Map<String, String> params})?
  _matchStaticRoute(String cleanPath) {
    final exactRoute = _staticRoutes[cleanPath];
    if (exactRoute != null) {
      return (
      pattern: cleanPath,
      route: exactRoute,
      params: const <String, String>{},
      );
    }

    for (final entry in _staticRoutes.entries) {
      final match = _extractPathParams(entry.key, cleanPath);
      if (match != null) {
        return (pattern: entry.key, route: entry.value, params: match);
      }
    }
    return null;
  }

  /// Locates an existing duplicate stack entry. Static routes match by [path];
  /// dynamic routes are scoped by their [originStaticPath] so identically named
  /// sub-routes under different static roots do not collide.
  int _findDuplicateIndex({
    required String path,
    required bool isStaticRoute,
    required String? originStaticPath,
    required bool excludeTop,
  }) {
    final int searchEnd = excludeTop ? _stack.length - 1 : _stack.length;
    for (int i = 0; i < searchEnd; i++) {
      final k = _stack[i];
      if (k.path != path || k.isStaticRoute != isStaticRoute) {
        continue;
      }
      if (isStaticRoute || k.originStaticPath == originStaticPath) {
        return i;
      }
    }
    return -1;
  }

  void _completePending(RouteKey key, dynamic value) {
    final pending = _resultCompleters.remove(key);
    if (pending != null && !pending.isCompleted) {
      pending.complete(value);
    }
  }

  /// Internal processing pipeline coordinating route resolution, origin
  /// tracking, guards, duplicates, structural allocations, and notifications.
  Future<void> _internalGo(String path, {
    FaRoute? dynamicRoute,
    Object? extra,
    bool clearStack = false,
    bool replaceTop = false,
    bool isDialog = false,
    bool barrierDismissible = true,
    NavigationAction action = NavigationAction.push,
    Completer<dynamic>? completer,
  }) async {
    final uri = Uri.parse(path);
    final cleanPath = uri.path;

    final staticMatch = _matchStaticRoute(cleanPath);
    if (staticMatch == null && dynamicRoute == null && errorRoute == null) {
      throw Exception("Route $path not found.");
    }

    final bool isStaticRoute = staticMatch != null;
    final bool isDynamic = dynamicRoute != null;

    final FaRoute effectiveRoute;
    if (staticMatch != null && dynamicRoute != null) {
      // Keep the static route's guards and sub-route policy authoritative
      // even when a runtime builder is supplied for the same path.
      effectiveRoute = FaRoute(
        path: staticMatch.pattern,
        builder: dynamicRoute.builder,
        guards: [...staticMatch.route.guards, ...dynamicRoute.guards],
        subRoutePolicy: staticMatch.route.subRoutePolicy,
      );
    } else {
      effectiveRoute = staticMatch?.route ?? dynamicRoute ?? errorRoute!;
    }

    final RouteKey? currentTop = _stack.isNotEmpty ? _stack.last : null;
    final String? originStaticPath = isStaticRoute
        ? staticMatch.pattern
        : (clearStack ? null : currentTop?.originStaticPath);

    final bool inheritParentAccess =
        !isStaticRoute &&
            isDynamic &&
            originStaticPath != null &&
            _staticRoutes[originStaticPath]?.subRoutePolicy ==
                FaSubRoutePolicy.inheritFromParent;

    final state = FaRouteState(
      path: cleanPath,
      matchedPath: staticMatch?.pattern,
      extra: extra,
      params: staticMatch?.params ?? const <String, String>{},
      queryParams: uri.queryParameters,
      fromPath: currentTop?.path,
      originStaticPath: originStaticPath,
      isStaticRoute: isStaticRoute,
      isDynamic: isDynamic,
      inheritParentAccess: inheritParentAccess,
    );

    final allGuards = [...globalGuards, ...effectiveRoute.guards];
    for (final guard in allGuards) {
      if (!await guard.canActivate(state)) {
        final redirectPath = await guard.redirect(state);
        if (redirectPath != null && redirectPath != path) {
          return _internalGo(
            redirectPath,
            extra: extra,
            action: NavigationAction.replace,
            clearStack: clearStack,
            replaceTop: replaceTop,
            completer: completer,
          );
        }
        // When a guard blocks navigation without redirecting, complete the
        // caller's completer so awaiting `to` / `showDialog` calls never hang.
        if (completer != null && !completer.isCompleted) {
          completer.complete(null);
        }
        return;
      }
    }

    if (!clearStack) {
      final int existingIndex = _findDuplicateIndex(
        path: path,
        isStaticRoute: isStaticRoute,
        originStaticPath: originStaticPath,
        excludeTop: replaceTop,
      );
      if (existingIndex != -1) {
        switch (duplicatePolicy) {
          case DuplicateRoutePolicy.skip:
            if (completer != null && !completer.isCompleted) {
              completer.complete(null);
            }
            return;
          case DuplicateRoutePolicy.throwError:
            throw DuplicateRouteError("Route $path already exists in stack.");
          case DuplicateRoutePolicy.overwrite:
            final removed = _stack.removeAt(existingIndex);
            _pages.removeAt(existingIndex);
            _completePending(removed, null);
            bridge.onRouteRemoved(removed);
            break;
          case DuplicateRoutePolicy.autoSuffix:
            break;
        }
      }
    }

    if (clearStack) {
      for (final key in _stack) {
        bridge.onRouteRemoved(key);
      }
      _stack.clear();
      _pages.clear();
      for (final c in _resultCompleters.values) {
        if (!c.isCompleted) {
          c.complete(null);
        }
      }
      _resultCompleters.clear();
    } else if (replaceTop && _stack.isNotEmpty) {
      final lastKey = _stack.removeLast();
      _pages.removeLast();
      _completePending(lastKey, null);
      bridge.onRouteRemoved(lastKey);
    }

    final routeKey = RouteKey(
      path,
      "${path}_${_counter++}",
      isDialog: isDialog,
      isStaticRoute: isStaticRoute,
      originStaticPath: originStaticPath,
    );
    if (completer != null) _resultCompleters[routeKey] = completer;
    _stack.add(routeKey);
    _pages.add(
      _createPage(
        effectiveRoute,
        state,
        routeKey,
        isDialog: isDialog,
        barrierDismissible: barrierDismissible,
      ),
    );
    notifyListeners();
    _syncBrowser(action);
  }

  /// Scans intermediate historical paths to drop segments no longer marked
  /// active by the outer bridge interface.
  void _refreshStack() {
    bool changed = false;
    if (_stack.length > 1) {
      for (int i = _stack.length - 2; i > 0; i--) {
        if (!bridge.isRouteValid(_stack[i])) {
          final removed = _stack.removeAt(i);
          _pages.removeAt(i);
          _completePending(removed, null);
          bridge.onRouteRemoved(removed);
          changed = true;
        }
      }
    }
    if (changed) notifyListeners();
  }

  /// Compares structure patterns to parse out inline parameters from target
  /// navigation tracks.
  Map<String, String>? _extractPathParams(String pattern, String path) {
    final patternParts = pattern.split('/');
    final pathParts = path.split('/');
    if (patternParts.length != pathParts.length) return null;
    final Map<String, String> params = {};
    for (int i = 0; i < patternParts.length; i++) {
      if (patternParts[i].startsWith(':')) {
        params[patternParts[i].substring(1)] = pathParts[i];
      } else if (patternParts[i] != pathParts[i]) {
        return null;
      }
    }
    return params;
  }

  /// Maps incoming data settings cleanly into concrete [MaterialPage] or custom
  /// [FaDialogPage] layout representations.
  Page _createPage(FaRoute route,
      FaRouteState state,
      RouteKey key, {
        bool isDialog = false,
        bool barrierDismissible = true,
      }) {
    final routeData = FaRouteData(key: key, route: route, state: state);
    if (isDialog) {
      return FaDialogPage(
        key: ValueKey(key.id),
        name: key.path,
        barrierDismissible: barrierDismissible,
        arguments: routeData,
        child: route.builder(FlutterArtistCore.context, state),
      );
    }
    return MaterialPage(
      key: ValueKey(key.id),
      name: key.path,
      arguments: routeData,
      child: Builder(builder: (c) => route.builder(c, state)),
    );
  }

  /// Synchronization sink intercepting native interface swiping movements or
  /// platform pop actions.
  void removePage(Page page) {
    final i = _pages.indexOf(page);
    if (i != -1) {
      final removed = _stack.removeAt(i);
      _pages.removeAt(i);
      _completePending(removed, null);
      bridge.onRouteRemoved(removed);
      _refreshStack();
      notifyListeners();
    }
  }
}
