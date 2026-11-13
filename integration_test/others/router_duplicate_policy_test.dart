part of '../__router_main_test.dart';

Future<void> runDuplicatePolicyTests() async {
  // Helper to mount a minimal router app for each duplicate policy case.
  Future<void> setupDuplicateTest(
    WidgetTester tester,
    DuplicateRoutePolicy policy, {
    void Function(Object? result)? onToAAgainResult,
    void Function(Object error)? onToAAgainError,
  }) async {
    final bridge = TestRouterBridge();
    Utils.router = FlutterArtistRouter(
      bridge: bridge,
      initialLocation: "/home",
      duplicatePolicy: policy,
      routes: [
        FaRoute(
          path: "/home",
          builder: (c, s) => ElevatedButton(
            key: const Key("btnToA"),
            onPressed: () => Utils.router!.to("/a"),
            child: const Text("Go to A"),
          ),
        ),
        FaRoute(
          path: "/a",
          builder: (c, s) => ElevatedButton(
            key: const Key("btnToA_Again"),
            onPressed: () async {
              try {
                final result = await Utils.router!.to("/a");
                onToAAgainResult?.call(result);
              } catch (error) {
                if (onToAAgainError != null) {
                  onToAAgainError(error);
                } else {
                  rethrow;
                }
              }
            },
            child: const Text("Go to A Again"),
          ),
        ),
        FaRoute(path: "/b", builder: (c, s) => const Text("Page B")),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        routerDelegate: FlutterArtistRouterDelegate(router: Utils.router!),
        routeInformationParser: FlutterArtistRouteParser(),
      ),
    );
    await tester.pumpAndSettle();
  }

  // --- 1. SKIP ---
  testWidgets('Duplicate Policy: SKIP', (WidgetTester tester) async {
    print("*** START: Duplicate SKIP");
    bool skipCompleted = false;
    Object? skipResult = 'UNSET';

    await setupDuplicateTest(
      tester,
      DuplicateRoutePolicy.skip,
      onToAAgainResult: (result) {
        skipCompleted = true;
        skipResult = result;
      },
    );

    await Utils.pressByKey(tester: tester, key: 'btnToA');
    expect(Utils.router!.stack.length, 2);

    await Utils.pressByKey(tester: tester, key: 'btnToA_Again');
    await tester.pumpAndSettle();

    expect(Utils.router!.stack.length, 2);
    expect(skipCompleted, isTrue);
    expect(skipResult, isNull);
    print("Scenario 1: Skip PASSED");
  });

  // --- 2. OVERWRITE ---
  testWidgets('Duplicate Policy: OVERWRITE', (WidgetTester tester) async {
    print("*** START: Duplicate OVERWRITE");
    await setupDuplicateTest(tester, DuplicateRoutePolicy.overwrite);

    await Utils.pressByKey(tester: tester, key: 'btnToA');
    final oldId = Utils.router!.stack.last.id;

    await Utils.pressByKey(tester: tester, key: 'btnToA_Again');
    await tester.pumpAndSettle();

    expect(Utils.router!.stack.length, 2);
    expect(Utils.router!.stack.last.id != oldId, isTrue);
    print("Scenario 2: Overwrite PASSED");
  });

  // --- 3. AUTO SUFFIX ---
  testWidgets('Duplicate Policy: AUTO SUFFIX', (WidgetTester tester) async {
    print("*** START: Duplicate AUTO SUFFIX");
    await setupDuplicateTest(tester, DuplicateRoutePolicy.autoSuffix);

    await Utils.pressByKey(tester: tester, key: 'btnToA');
    await Utils.pressByKey(tester: tester, key: 'btnToA_Again');
    await tester.pumpAndSettle();

    expect(Utils.router!.stack.length, 3);
    print("Scenario 3: AutoSuffix PASSED");
  });

  // --- 4. THROW ERROR ---
  testWidgets('Duplicate Policy: THROW ERROR', (WidgetTester tester) async {
    print("*** START: Duplicate THROW ERROR");
    Object? capturedError;

    await setupDuplicateTest(
      tester,
      DuplicateRoutePolicy.throwError,
      onToAAgainError: (error) {
        capturedError = error;
      },
    );

    await Utils.pressByKey(tester: tester, key: 'btnToA');
    expect(Utils.router!.stack.length, 2);

    // Capture the error inside the button callback instead of wrapping
    // tester.tap()/tester.pump() in runZonedGuarded, keeping TestAsyncUtils clean.
    await Utils.pressByKey(tester: tester, key: 'btnToA_Again');
    await tester.pumpAndSettle();

    expect(capturedError, isNotNull);
    print("********* capturedError: $capturedError");
    expect(capturedError, isA<DuplicateRouteError>());
    expect(Utils.router!.stack.length, 2);
    print("Scenario 4: ThrowError PASSED (Exception caught correctly)");
  });
}
