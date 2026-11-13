part of '../../flutter_artist_router.dart';

/// Represents the state of a route, including its resolved path, matched
/// route pattern, path parameters, arguments, and origin context.
class FaRouteState {
  /// The requested route path string for this navigation attempt
  /// (e.g., `'/product/42'`).
  final String path;

  /// The registered static route pattern matched by the router
  /// (e.g., `'/product/:id'`), when available.
  final String? matchedPath;

  /// An optional payload object used to pass complex parameters directly
  /// between view contexts.
  final Object? extra;

  /// Tokenized dynamic route parameter keys and values parsed directly from the
  /// path matching layout (e.g., `{'id': '42'}`).
  final Map<String, String> params;

  /// Standard URI URL query string descriptors captured from the navigation
  /// path sequence (e.g., `{'type': 'extreme'}`).
  final Map<String, String> queryParams;

  /// The path of the route that was on top of the stack immediately before this
  /// navigation attempt (`null` for the initial route or when the stack is empty).
  final String? fromPath;

  /// The pattern path of the registered static [FaRoute] from which this
  /// navigation originated.
  ///
  /// - For static routes, this equals [matchedPath].
  /// - For dynamic sub-routes opened under an existing route, this is inherited
  ///   from the current top route's [RouteKey.originStaticPath].
  /// - `null` when navigated without a static origin (for example, after
  ///   clearing the stack with `offAll` to a non-static route).
  final String? originStaticPath;

  /// Whether the target matched a static route registered in
  /// [FlutterArtistRouter]'s constructor.
  final bool isStaticRoute;

  /// Whether this route was constructed on-the-fly with a runtime `builder`
  /// (via `to`, `off`, `offAll`, or `showDialog`).
  final bool isDynamic;

  /// Whether the originating static route's [FaSubRoutePolicy] permits this
  /// dynamic sub-route to inherit parent access in global route guards.
  ///
  /// Always `false` for static routes, non-dynamic routes, routes without an
  /// [originStaticPath], and routes whose originating static route uses
  /// [FaSubRoutePolicy.strict].
  final bool inheritParentAccess;

  const FaRouteState({
    this.path = '',
    this.matchedPath,
    this.extra,
    this.params = const {},
    this.queryParams = const {},
    this.fromPath,
    this.originStaticPath,
    this.isStaticRoute = false,
    this.isDynamic = false,
    this.inheritParentAccess = false,
  });
}
