part of '../__router_main_test.dart';

/// Simulated global access guard mimicking AppCatalog permission evaluation
/// using only neutral [FaRouteState] metadata from `flutter_artist_router`.
class _SimulatedCatalogGuard extends FaRouteGuard {
  final Set<String> allowedStaticPaths;
  final Set<String> deniedPaths;
  final bool enforceCatalog;
  final List<FaRouteState> recordedStates = [];

  _SimulatedCatalogGuard({
    Set<String>? allowedStaticPaths,
    Set<String>? deniedPaths,
    this.enforceCatalog = true,
  })  : allowedStaticPaths = allowedStaticPaths ?? <String>{},
        deniedPaths = deniedPaths ?? <String>{};

  FaRouteState? get lastState =>
      recordedStates.isEmpty ? null : recordedStates.last;

  @override
  Future<bool> canActivate(FaRouteState state) async {
    recordedStates.add(state);
    if (!enforceCatalog) {
      return !deniedPaths.contains(state.path);
    }
    if (state.isStaticRoute) {
      return allowedStaticPaths.contains(state.matchedPath ?? state.path);
    }
    return state.inheritParentAccess &&
        state.originStaticPath != null &&
        allowedStaticPaths.contains(state.originStaticPath);
  }

  @override
  Future<String?> redirect(FaRouteState state) async => null;
}

class _CountingGuard extends FaRouteGuard {
  int callCount = 0;
  bool allow = true;

  @override
  Future<bool> canActivate(FaRouteState state) async {
    callCount++;
    return allow;
  }
}

Future<void> runSubRouteOriginTests() async {
  // --- 1. MULTI-LEVEL ORIGIN CHAIN & RESET ---
  testWidgets(
    'Sub-route: Multi-level originStaticPath chain and reset on static route',
        (WidgetTester tester) async {
      print("*** START: Sub-route origin chain");
      final bridge = TestRouterBridge();
      final guard = _SimulatedCatalogGuard(
        allowedStaticPaths: {'/product', '/supplier'},
      );

      Utils.router = FlutterArtistRouter(
        bridge: bridge,
        initialLocation: '/product',
        globalGuards: [guard],
        routes: [
          FaRoute(
            path: '/product',
            builder: (c, s) => Scaffold(
              body: ElevatedButton(
                key: const Key('btnToSub1'),
                onPressed: () {
                  Utils.router!.to(
                    '/sub-1',
                    builder: (c, s) => Scaffold(
                      body: Column(
                        children: [
                          const Text('Sub 1'),
                          ElevatedButton(
                            key: const Key('btnToSub2'),
                            onPressed: () {
                              Utils.router!.to(
                                '/sub-2',
                                builder: (c, s) => Scaffold(
                                  body: Column(
                                    children: [
                                      const Text('Sub 2'),
                                      ElevatedButton(
                                        key: const Key('btnToSupplier'),
                                        onPressed: () =>
                                            Utils.router!.to('/supplier'),
                                        child: const Text('Go Supplier'),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                            child: const Text('Go Sub 2'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                child: const Text('Go Sub 1'),
              ),
            ),
          ),
          FaRoute(
            path: '/supplier',
            builder: (c, s) => Scaffold(
              body: ElevatedButton(
                key: const Key('btnToSub3'),
                onPressed: () {
                  Utils.router!.to(
                    '/sub-3',
                    builder: (c, s) => const Text('Sub 3'),
                  );
                },
                child: const Text('Go Sub 3'),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
          routeInformationParser: FlutterArtistRouteParser(),
        ),
      );
      await tester.pumpAndSettle();
      bridge.activeIds.add(Utils.router!.stack.last.id);

      // /product -> /sub-1
      await Utils.pressByKey(tester: tester, key: 'btnToSub1');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(find.text('Sub 1'), findsOneWidget);
      expect(guard.lastState!.isStaticRoute, isFalse);
      expect(guard.lastState!.isDynamic, isTrue);
      expect(guard.lastState!.fromPath, '/product');
      expect(guard.lastState!.originStaticPath, '/product');
      expect(guard.lastState!.inheritParentAccess, isTrue);
      expect(Utils.router!.stack.last.isStaticRoute, isFalse);
      expect(Utils.router!.stack.last.originStaticPath, '/product');

      // /sub-1 -> /sub-2
      await Utils.pressByKey(tester: tester, key: 'btnToSub2');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(find.text('Sub 2'), findsOneWidget);
      expect(guard.lastState!.fromPath, '/sub-1');
      expect(guard.lastState!.originStaticPath, '/product');
      expect(guard.lastState!.inheritParentAccess, isTrue);
      expect(Utils.router!.stack.last.originStaticPath, '/product');

      // /sub-2 -> static /supplier (origin must reset to /supplier)
      await Utils.pressByKey(tester: tester, key: 'btnToSupplier');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(guard.lastState!.isStaticRoute, isTrue);
      expect(guard.lastState!.isDynamic, isFalse);
      expect(guard.lastState!.fromPath, '/sub-2');
      expect(guard.lastState!.originStaticPath, '/supplier');
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(Utils.router!.stack.last.isStaticRoute, isTrue);
      expect(Utils.router!.stack.last.originStaticPath, '/supplier');

      // /supplier -> /sub-3 (inherits /supplier, not /product)
      await Utils.pressByKey(tester: tester, key: 'btnToSub3');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(find.text('Sub 3'), findsOneWidget);
      expect(guard.lastState!.fromPath, '/supplier');
      expect(guard.lastState!.originStaticPath, '/supplier');
      expect(guard.lastState!.inheritParentAccess, isTrue);

      print("*** DONE: Sub-route origin chain");
    },
  );

  // --- 2. STRICT SUB-ROUTE POLICY ---
  testWidgets(
    'Sub-route: strict policy blocks dynamic sub-route inheritance',
        (WidgetTester tester) async {
      print("*** START: Strict sub-route policy");
      final bridge = TestRouterBridge();
      final guard = _SimulatedCatalogGuard(
        allowedStaticPaths: {'/strict-root'},
      );
      bool completed = false;
      Object? navResult = 'UNSET';

      Utils.router = FlutterArtistRouter(
        bridge: bridge,
        initialLocation: '/strict-root',
        globalGuards: [guard],
        routes: [
          FaRoute(
            path: '/strict-root',
            subRoutePolicy: FaSubRoutePolicy.strict,
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  const Text('Strict Root'),
                  ElevatedButton(
                    key: const Key('btnToStrictSub'),
                    onPressed: () async {
                      final res = await Utils.router!.to(
                        '/strict-sub',
                        builder: (c, s) =>
                        const Text('Strict Sub Should Not Open'),
                      );
                      completed = true;
                      navResult = res;
                    },
                    child: const Text('Open Strict Sub'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
          routeInformationParser: FlutterArtistRouteParser(),
        ),
      );
      await tester.pumpAndSettle();

      await Utils.pressByKey(tester: tester, key: 'btnToStrictSub');

      expect(guard.lastState!.isStaticRoute, isFalse);
      expect(guard.lastState!.isDynamic, isTrue);
      expect(guard.lastState!.originStaticPath, '/strict-root');
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(completed, isTrue);
      expect(navResult, isNull);
      expect(Utils.router!.stack.length, 1);
      expect(find.text('Strict Root'), findsOneWidget);
      expect(find.text('Strict Sub Should Not Open'), findsNothing);

      print("*** DONE: Strict sub-route policy");
    },
  );

  // --- 3. STATIC ROUTE SPOOFING PROTECTION ---
  testWidgets(
    'Sub-route: Dynamic builder cannot bypass static route guards or overwrite static routes',
        (WidgetTester tester) async {
      print("*** START: Static route spoofing protection");
      final bridge = TestRouterBridge();
      final guard = _SimulatedCatalogGuard(allowedStaticPaths: {'/product'});
      final localAdminGuard = _CountingGuard();
      bool spoofDeniedCompleted = false;
      Object? spoofDeniedResult = 'UNSET';

      Utils.router = FlutterArtistRouter(
        bridge: bridge,
        initialLocation: '/product',
        globalGuards: [guard],
        routes: [
          FaRoute(
            path: '/product',
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  const Text('Product Page'),
                  ElevatedButton(
                    key: const Key('btnSpoofAdmin'),
                    onPressed: () async {
                      final res = await Utils.router!.to(
                        '/admin',
                        builder: (c, s) => const Text('Spoofed Admin'),
                      );
                      spoofDeniedCompleted = true;
                      spoofDeniedResult = res;
                    },
                    child: const Text('Spoof Admin'),
                  ),
                  ElevatedButton(
                    key: const Key('btnToRealAdmin'),
                    onPressed: () => Utils.router!.to('/admin'),
                    child: const Text('Go Real Admin'),
                  ),
                ],
              ),
            ),
          ),
          FaRoute(
            path: '/admin',
            guards: [localAdminGuard],
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  const Text('Real Admin'),
                  ElevatedButton(
                    key: const Key('btnPopAdmin'),
                    onPressed: () => Utils.router!.popRoute(),
                    child: const Text('Back'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
          routeInformationParser: FlutterArtistRouteParser(),
        ),
      );
      await tester.pumpAndSettle();
      bridge.activeIds.add(Utils.router!.stack.last.id);

      // Attempt to open restricted static /admin with a dynamic builder.
      await Utils.pressByKey(tester: tester, key: 'btnSpoofAdmin');
      expect(guard.lastState!.isStaticRoute, isTrue);
      expect(guard.lastState!.isDynamic, isTrue);
      expect(guard.lastState!.originStaticPath, '/admin');
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(spoofDeniedCompleted, isTrue);
      expect(spoofDeniedResult, isNull);
      expect(find.text('Spoofed Admin'), findsNothing);
      expect(Utils.router!.stack.last.path, '/product');
      expect(localAdminGuard.callCount, 0);

      // Once permitted, navigating without a builder must still load Real Admin.
      guard.allowedStaticPaths.add('/admin');
      await Utils.pressByKey(tester: tester, key: 'btnToRealAdmin');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(find.text('Real Admin'), findsOneWidget);
      expect(find.text('Spoofed Admin'), findsNothing);
      expect(localAdminGuard.callCount, 1);

      // Even when permitted, dynamic builder must still execute static local guards.
      await Utils.pressByKey(tester: tester, key: 'btnPopAdmin');
      await Utils.pressByKey(tester: tester, key: 'btnSpoofAdmin');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(guard.lastState!.isStaticRoute, isTrue);
      expect(guard.lastState!.isDynamic, isTrue);
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(localAdminGuard.callCount, 2);

      print("*** DONE: Static route spoofing protection");
    },
  );

  // --- 4. SAME DYNAMIC PATH UNDER DIFFERENT ORIGINS (OVERWRITE) ---
  testWidgets(
    'Sub-route: Same dynamic path under different static origins does not collide on OVERWRITE',
        (WidgetTester tester) async {
      print("*** START: Sub-route duplicate collision across origins");
      final bridge = TestRouterBridge();
      final guard = _SimulatedCatalogGuard(
        allowedStaticPaths: {'/product', '/supplier-router'},
      );

      bool productSubCompleted = false;
      Object? productSubResult = 'UNSET';
      bool supplierV1Completed = false;
      Object? supplierV1Result = 'UNSET';
      bool supplierV2Completed = false;
      Object? supplierV2Result = 'UNSET';

      Utils.router = FlutterArtistRouter(
        bridge: bridge,
        initialLocation: '/product',
        duplicatePolicy: DuplicateRoutePolicy.overwrite,
        globalGuards: [guard],
        routes: [
          FaRoute(
            path: '/product',
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  const Text('Product Root'),
                  ElevatedButton(
                    key: const Key('btnProductToSomeRoute'),
                    onPressed: () async {
                      final res = await Utils.router!.to(
                        '/some-route',
                        builder: (c, s) => Scaffold(
                          body: Column(
                            children: [
                              const Text('SomeRoute from Product'),
                              ElevatedButton(
                                key: const Key('btnSomeRouteToSupplier'),
                                onPressed: () =>
                                    Utils.router!.to('/supplier-router'),
                                child: const Text('Go Supplier Router'),
                              ),
                              ElevatedButton(
                                key: const Key('btnPopProductSomeRoute'),
                                onPressed: () =>
                                    Utils.router!.popRoute('PRODUCT_DONE'),
                                child: const Text('Close Product SomeRoute'),
                              ),
                            ],
                          ),
                        ),
                      );
                      productSubCompleted = true;
                      productSubResult = res;
                    },
                    child: const Text('Open Product SomeRoute'),
                  ),
                ],
              ),
            ),
          ),
          FaRoute(
            path: '/supplier-router',
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  const Text('Supplier Router'),
                  ElevatedButton(
                    key: const Key('btnSupplierToSomeRoute'),
                    onPressed: () async {
                      final res = await Utils.router!.to(
                        '/some-route',
                        builder: (c, s) => Scaffold(
                          body: Column(
                            children: [
                              const Text('SomeRoute from Supplier v1'),
                              ElevatedButton(
                                key: const Key('btnSupplierOverwriteSame'),
                                onPressed: () async {
                                  final v2Res = await Utils.router!.to(
                                    '/some-route',
                                    builder: (c, s) => Scaffold(
                                      body: Column(
                                        children: [
                                          const Text(
                                            'SomeRoute from Supplier v2',
                                          ),
                                          ElevatedButton(
                                            key: const Key('btnPopSupplierV2'),
                                            onPressed: () => Utils.router!
                                                .popRoute('SUPPLIER_V2_DONE'),
                                            child: const Text('Close v2'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                  supplierV2Completed = true;
                                  supplierV2Result = v2Res;
                                },
                                child: const Text('Open Same Origin v2'),
                              ),
                            ],
                          ),
                        ),
                      );
                      supplierV1Completed = true;
                      supplierV1Result = res;
                    },
                    child: const Text('Open Supplier SomeRoute'),
                  ),
                  ElevatedButton(
                    key: const Key('btnPopSupplierRouter'),
                    onPressed: () => Utils.router!.popRoute(),
                    child: const Text('Back to Product SomeRoute'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
          routeInformationParser: FlutterArtistRouteParser(),
        ),
      );
      await tester.pumpAndSettle();
      bridge.activeIds.add(Utils.router!.stack.last.id);

      // /product -> /some-route (origin: /product)
      await Utils.pressByKey(tester: tester, key: 'btnProductToSomeRoute');
      final productSubId = Utils.router!.stack.last.id;
      bridge.activeIds.add(productSubId);

      // -> /supplier-router
      await Utils.pressByKey(tester: tester, key: 'btnSomeRouteToSupplier');
      bridge.activeIds.add(Utils.router!.stack.last.id);

      // -> /some-route (origin: /supplier-router) must coexist with product's /some-route
      await Utils.pressByKey(tester: tester, key: 'btnSupplierToSomeRoute');
      final supplierV1Id = Utils.router!.stack.last.id;
      bridge.activeIds.add(supplierV1Id);

      expect(Utils.router!.stack.length, 4);
      expect(Utils.router!.stack[1].originStaticPath, '/product');
      expect(Utils.router!.stack[3].originStaticPath, '/supplier-router');
      expect(productSubCompleted, isFalse);
      expect(find.text('SomeRoute from Supplier v1'), findsOneWidget);

      // Opening /some-route again from /supplier-router overwrites only v1, not product's entry.
      await Utils.pressByKey(tester: tester, key: 'btnSupplierOverwriteSame');
      final supplierV2Id = Utils.router!.stack.last.id;
      bridge.activeIds.add(supplierV2Id);

      expect(Utils.router!.stack.length, 4);
      expect(Utils.router!.stack[1].id, productSubId);
      expect(Utils.router!.stack[3].id != supplierV1Id, isTrue);
      expect(Utils.router!.stack[3].originStaticPath, '/supplier-router');
      expect(supplierV1Completed, isTrue);
      expect(supplierV1Result, isNull);
      expect(productSubCompleted, isFalse);
      expect(find.text('SomeRoute from Supplier v2'), findsOneWidget);
      expect(bridge.logs, contains('Removed: /some-route'));

      // Pop v2 -> /supplier-router
      await Utils.pressByKey(tester: tester, key: 'btnPopSupplierV2');
      expect(supplierV2Completed, isTrue);
      expect(supplierV2Result, 'SUPPLIER_V2_DONE');
      expect(Utils.router!.stack.length, 3);

      // Pop /supplier-router -> Product's /some-route must still be alive.
      await Utils.pressByKey(tester: tester, key: 'btnPopSupplierRouter');
      expect(Utils.router!.stack.length, 2);
      expect(Utils.router!.stack.last.id, productSubId);
      expect(find.text('SomeRoute from Product'), findsOneWidget);

      // Pop Product's /some-route -> returns result to /product.
      await Utils.pressByKey(tester: tester, key: 'btnPopProductSomeRoute');
      expect(productSubCompleted, isTrue);
      expect(productSubResult, 'PRODUCT_DONE');
      expect(Utils.router!.stack.length, 1);

      print("*** DONE: Sub-route duplicate collision across origins");
    },
  );

  // --- 5. off() GUARDS & ORIGIN PRESERVATION; offAll() ORIGIN RESET ---
  testWidgets(
    'Sub-route: off() runs guards before popping and preserves origin; offAll() resets origin',
        (WidgetTester tester) async {
      print("*** START: off() / offAll() origin behavior");
      final bridge = TestRouterBridge();
      final guard = _SimulatedCatalogGuard(
        enforceCatalog: false,
        deniedPaths: {'/admin'},
      );
      bool sub1Completed = false;
      Object? sub1Result = 'UNSET';

      Utils.router = FlutterArtistRouter(
        bridge: bridge,
        initialLocation: '/product',
        globalGuards: [guard],
        routes: [
          FaRoute(
            path: '/product',
            builder: (c, s) => Scaffold(
              body: ElevatedButton(
                key: const Key('btnToSub1'),
                onPressed: () async {
                  final res = await Utils.router!.to(
                    '/sub-1',
                    builder: (c, s) => Scaffold(
                      body: Column(
                        children: [
                          const Text('Sub 1 Page'),
                          ElevatedButton(
                            key: const Key('btnOffBlockedAdmin'),
                            onPressed: () => Utils.router!.off('/admin'),
                            child: const Text('Off to Admin'),
                          ),
                          ElevatedButton(
                            key: const Key('btnOffToSub2'),
                            onPressed: () => Utils.router!.off(
                              '/sub-2',
                              builder: (c, s) => Scaffold(
                                body: Column(
                                  children: [
                                    const Text('Sub 2 Page'),
                                    ElevatedButton(
                                      key: const Key('btnOffAllStandalone'),
                                      onPressed: () => Utils.router!.offAll(
                                        '/standalone-dynamic',
                                        builder: (c, s) =>
                                        const Text('Standalone Dynamic'),
                                      ),
                                      child: const Text('OffAll Standalone'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            child: const Text('Off to Sub 2'),
                          ),
                        ],
                      ),
                    ),
                  );
                  sub1Completed = true;
                  sub1Result = res;
                },
                child: const Text('To Sub 1'),
              ),
            ),
          ),
          FaRoute(
            path: '/admin',
            builder: (c, s) => const Text('Admin Page'),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
          routeInformationParser: FlutterArtistRouteParser(),
        ),
      );
      await tester.pumpAndSettle();
      bridge.activeIds.add(Utils.router!.stack.last.id);

      await Utils.pressByKey(tester: tester, key: 'btnToSub1');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(find.text('Sub 1 Page'), findsOneWidget);

      // Guard blocks off('/admin'); /sub-1 must remain intact.
      await Utils.pressByKey(tester: tester, key: 'btnOffBlockedAdmin');
      expect(Utils.router!.stack.length, 2);
      expect(Utils.router!.stack.last.path, '/sub-1');
      expect(find.text('Sub 1 Page'), findsOneWidget);
      expect(bridge.logs, isEmpty);

      // off('/sub-2') replaces /sub-1 and preserves originStaticPath == '/product'.
      await Utils.pressByKey(tester: tester, key: 'btnOffToSub2');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(Utils.router!.stack.length, 2);
      expect(Utils.router!.stack.last.path, '/sub-2');
      expect(Utils.router!.stack.last.originStaticPath, '/product');
      expect(guard.lastState!.originStaticPath, '/product');
      expect(guard.lastState!.inheritParentAccess, isTrue);
      expect(sub1Completed, isTrue);
      expect(sub1Result, isNull);
      expect(bridge.logs, contains('Removed: /sub-1'));

      // offAll('/standalone-dynamic') clears static origin.
      await Utils.pressByKey(tester: tester, key: 'btnOffAllStandalone');
      expect(Utils.router!.stack.length, 1);
      expect(Utils.router!.stack.last.path, '/standalone-dynamic');
      expect(Utils.router!.stack.last.isStaticRoute, isFalse);
      expect(Utils.router!.stack.last.originStaticPath, isNull);
      expect(guard.lastState!.originStaticPath, isNull);
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(find.text('Standalone Dynamic'), findsOneWidget);

      print("*** DONE: off() / offAll() origin behavior");
    },
  );

  // --- 6. showDialog() ORIGIN INHERITANCE & STATIC ROUTE PROTECTION ---
  testWidgets(
    'Sub-route: showDialog() inherits origin, respects strict policy, and preserves static routes',
        (WidgetTester tester) async {
      print("*** START: showDialog() origin behavior");
      final bridge = TestRouterBridge();
      final guard = _SimulatedCatalogGuard(
        allowedStaticPaths: {'/product', '/strict-root', '/other-static'},
      );
      final otherStaticGuard = _CountingGuard();

      String? pickedItem;
      bool strictDialogCompleted = false;
      Object? strictDialogResult = 'UNSET';

      Utils.router = FlutterArtistRouter(
        bridge: bridge,
        initialLocation: '/product',
        globalGuards: [guard],
        routes: [
          FaRoute(
            path: '/product',
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    key: const Key('btnOpenSubDialog'),
                    onPressed: () async {
                      pickedItem = await Utils.router!.showDialog<String>(
                        '/pick-item',
                        builder: (c, s) => Scaffold(
                          body: ElevatedButton(
                            key: const Key('btnSelectItem'),
                            onPressed: () =>
                                Utils.router!.popRoute('ITEM-99'),
                            child: const Text('Select ITEM-99'),
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Picker Dialog'),
                  ),
                  ElevatedButton(
                    key: const Key('btnOpenStaticDialog'),
                    onPressed: () {
                      Utils.router!.showDialog(
                        '/other-static',
                        builder: (c, s) => Scaffold(
                          body: Column(
                            children: [
                              const Text('Dialog Spoof'),
                              ElevatedButton(
                                key: const Key('btnCloseStaticDialog'),
                                onPressed: () => Utils.router!.popRoute(),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Static Path Dialog'),
                  ),
                  ElevatedButton(
                    key: const Key('btnToOtherStatic'),
                    onPressed: () => Utils.router!.to('/other-static'),
                    child: const Text('To Other Static'),
                  ),
                  ElevatedButton(
                    key: const Key('btnToStrictFromProduct'),
                    onPressed: () => Utils.router!.to('/strict-root'),
                    child: const Text('To Strict Root'),
                  ),
                ],
              ),
            ),
          ),
          FaRoute(
            path: '/other-static',
            guards: [otherStaticGuard],
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  const Text('Real Other Static'),
                  ElevatedButton(
                    key: const Key('btnPopOtherStatic'),
                    onPressed: () => Utils.router!.popRoute(),
                    child: const Text('Back'),
                  ),
                ],
              ),
            ),
          ),
          FaRoute(
            path: '/strict-root',
            subRoutePolicy: FaSubRoutePolicy.strict,
            builder: (c, s) => Scaffold(
              body: ElevatedButton(
                key: const Key('btnOpenStrictDialog'),
                onPressed: () async {
                  final res = await Utils.router!.showDialog(
                    '/strict-dialog',
                    builder: (c, s) =>
                    const Text('Strict Dialog Should Not Open'),
                  );
                  strictDialogCompleted = true;
                  strictDialogResult = res;
                },
                child: const Text('Open Strict Dialog'),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
          routeInformationParser: FlutterArtistRouteParser(),
        ),
      );
      await tester.pumpAndSettle();
      bridge.activeIds.add(Utils.router!.stack.last.id);

      // Dynamic dialog under /product inherits origin and returns result.
      await Utils.pressByKey(tester: tester, key: 'btnOpenSubDialog');
      expect(guard.lastState!.isStaticRoute, isFalse);
      expect(guard.lastState!.isDynamic, isTrue);
      expect(guard.lastState!.originStaticPath, '/product');
      expect(guard.lastState!.inheritParentAccess, isTrue);
      expect(Utils.router!.stack.last.isDialog, isTrue);
      expect(Utils.router!.stack.last.originStaticPath, '/product');

      await Utils.pressByKey(tester: tester, key: 'btnSelectItem');
      expect(pickedItem, 'ITEM-99');
      expect(Utils.router!.stack.length, 1);

      // Dialog matching static path /other-static still runs static local guard
      // and must not overwrite the original static route definition.
      await Utils.pressByKey(tester: tester, key: 'btnOpenStaticDialog');
      expect(guard.lastState!.isStaticRoute, isTrue);
      expect(guard.lastState!.isDynamic, isTrue);
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(otherStaticGuard.callCount, 1);
      await Utils.pressByKey(tester: tester, key: 'btnCloseStaticDialog');

      await Utils.pressByKey(tester: tester, key: 'btnToOtherStatic');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      expect(find.text('Real Other Static'), findsOneWidget);
      expect(find.text('Dialog Spoof'), findsNothing);
      expect(otherStaticGuard.callCount, 2);
      await Utils.pressByKey(tester: tester, key: 'btnPopOtherStatic');

      // Dynamic dialog under strict static root is blocked.
      await Utils.pressByKey(tester: tester, key: 'btnToStrictFromProduct');
      bridge.activeIds.add(Utils.router!.stack.last.id);
      await Utils.pressByKey(tester: tester, key: 'btnOpenStrictDialog');
      expect(guard.lastState!.originStaticPath, '/strict-root');
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(strictDialogCompleted, isTrue);
      expect(strictDialogResult, isNull);
      expect(find.text('Strict Dialog Should Not Open'), findsNothing);

      print("*** DONE: showDialog() origin behavior");
    },
  );

  // --- 7. offAll() TO DYNAMIC ROUTE BLOCKED WHEN CATALOG IS ENFORCED ---
  testWidgets(
    'Sub-route: offAll() to dynamic route without static origin is blocked by catalog guard',
        (WidgetTester tester) async {
      print("*** START: offAll() dynamic guard block");
      final bridge = TestRouterBridge();
      final guard = _SimulatedCatalogGuard(allowedStaticPaths: {'/product'});

      Utils.router = FlutterArtistRouter(
        bridge: bridge,
        initialLocation: '/product',
        globalGuards: [guard],
        routes: [
          FaRoute(
            path: '/product',
            builder: (c, s) => Scaffold(
              body: Column(
                children: [
                  const Text('Product Root'),
                  ElevatedButton(
                    key: const Key('btnOffAllOrphanDynamic'),
                    onPressed: () => Utils.router!.offAll(
                      '/orphan-dynamic',
                      builder: (c, s) => const Text('Orphan Dynamic'),
                    ),
                    child: const Text('OffAll Orphan'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
          routeInformationParser: FlutterArtistRouteParser(),
        ),
      );
      await tester.pumpAndSettle();

      await Utils.pressByKey(tester: tester, key: 'btnOffAllOrphanDynamic');
      expect(guard.lastState!.isStaticRoute, isFalse);
      expect(guard.lastState!.isDynamic, isTrue);
      expect(guard.lastState!.originStaticPath, isNull);
      expect(guard.lastState!.inheritParentAccess, isFalse);
      expect(Utils.router!.stack.length, 1);
      expect(Utils.router!.stack.last.path, '/product');
      expect(find.text('Orphan Dynamic'), findsNothing);
      expect(find.text('Product Root'), findsOneWidget);

      print("*** DONE: offAll() dynamic guard block");
    },
  );
}