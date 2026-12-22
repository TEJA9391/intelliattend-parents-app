/// Pure client-side payload authorization helper.
///
/// Defense in depth only: the backend must still enforce parent-child
/// authorization and tenant isolation on every request.
class ParentAuthorizationGuard {
  ParentAuthorizationGuard._();

  /// Returns false for blank IDs or IDs outside the parent's authorized
  /// children. When the authorized list is empty (children not yet loaded),
  /// allows the ID and defers to the server as the source of truth.
  static bool isAuthorizedChild(
    String childId,
    Iterable<String> authorizedIds,
  ) {
    final id = childId.trim();
    if (id.isEmpty) return false;
    final known = authorizedIds.toList(growable: false);
    if (known.isEmpty) return true;
    return known.contains(id);
  }
}
