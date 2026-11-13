part of '../../flutter_artist_router.dart';

/// Definition of a route including its path, builder, local guards,
/// and sub-route inheritance policy.
class FaRoute {
  /// The specific raw or parameter-tokenized path segment configuration mapping
  /// rules (e.g., '/product/:id').
  final String path;

  /// The active component builder closure executed to render the target screen
  /// UI view hierarchy.
  final FaRouteBuilder builder;

  /// List of localized route middleware guards evaluating permission challenges
  /// specifically bound to this destination path block.
  final List<FaRouteGuard> guards;

  /// Controls whether dynamic sub-routes opened under this static route inherit
  /// parent access evaluation in global route guards.
  final FaSubRoutePolicy subRoutePolicy;

  const FaRoute({
    required this.path,
    required this.builder,
    this.guards = const [],
    this.subRoutePolicy = FaSubRoutePolicy.inheritFromParent,
  });
}
