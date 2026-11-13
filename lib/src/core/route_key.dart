part of '../../flutter_artist_router.dart';

/// Uniquely identifies a route instance in the navigation stack.
class RouteKey {
  /// The operational destination URL string location path configuration
  /// (e.g., '/product').
  final String path;

  /// The absolute distinct identity tag separating multiple historical instances
  /// of identical paths.
  final String id;

  /// Indicates whether this specific instance configuration represents an
  /// overlay [FaDialogPage] instead of a standard screen layout line.
  final bool isDialog;

  /// Indicates whether this entry matched a static route registered in
  /// [FlutterArtistRouter]'s constructor.
  final bool isStaticRoute;

  /// The pattern path of the registered static [FaRoute] from which this route
  /// instance originated (`null` when no static origin exists).
  final String? originStaticPath;

  const RouteKey(
    this.path,
    this.id, {
    this.isDialog = false,
    this.isStaticRoute = false,
    this.originStaticPath,
  });

  @override
  bool operator ==(Object other) => other is RouteKey && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      "RouteKey(#$id, $path, static: $isStaticRoute, origin: $originStaticPath)";
}
