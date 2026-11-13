part of '../../flutter_artist_router.dart';

/// Policy controlling how dynamic sub-routes opened under a static parent
/// [FaRoute] interact with global route guards.
enum FaSubRoutePolicy {
  /// Dynamic sub-routes opened under this static route inherit parent access
  /// by default unless explicitly restricted by a guard.
  inheritFromParent,

  /// Dynamic sub-routes opened under this static route are always evaluated
  /// strictly on their own by global route guards.
  strict,
}
