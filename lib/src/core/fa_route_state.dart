part of '../../flutter_artist_router.dart';

/// Represents the state of a route, including its resolved path, matched
/// route pattern, path parameters, and arguments.
class FaRouteState {
  /// The requested route path string for this navigation attempt (e.g., `'/product/42'`).
  final String path;

  /// The registered route pattern matched by the router (e.g., `'/product/:id'`),
  /// when available.
  final String? matchedPath;

  /// An optional payload object used to pass complex parameters directly between view contexts.
  final Object? extra;

  /// Tokenized dynamic route parameter keys and values parsed directly from the path matching layout (e.g., {'id': '42'}).
  final Map<String, String> params;

  /// Standard URI URL query string descriptors captured from the navigation path sequence (e.g., {'type': 'extreme'}).
  final Map<String, String> queryParams;

  const FaRouteState({
    this.path = '',
    this.matchedPath,
    this.extra,
    this.params = const {},
    this.queryParams = const {},
  });
}
