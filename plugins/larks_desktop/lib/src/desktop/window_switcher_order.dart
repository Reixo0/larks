/// Immutable candidate order with indexed lookup for larger switchers.
/// Selection and animation phases can share this object until candidates change.
final class WindowSwitcherOrder {
  factory WindowSwitcherOrder(Iterable<int> ids) {
    final objectIds = List<int>.unmodifiable(ids);
    // Short contiguous scans beat hashing for typical small switchers and
    // avoid allocating a map. Keep large-session lookups constant-time.
    if (objectIds.length <= _linearLookupLimit) {
      return WindowSwitcherOrder._(objectIds, null);
    }
    final indices = <int, int>{};
    for (final (index, id) in objectIds.indexed) {
      indices.putIfAbsent(id, () => index);
    }
    return WindowSwitcherOrder._(objectIds, indices);
  }

  const WindowSwitcherOrder._(this.objectIds, this._indices);

  static const _linearLookupLimit = 16;

  final List<int> objectIds;
  final Map<int, int>? _indices;

  bool contains(int objectId) => _indices == null
      ? objectIds.contains(objectId)
      : _indices.containsKey(objectId);

  int indexOf(int objectId) =>
      _indices == null ? objectIds.indexOf(objectId) : _indices[objectId] ?? -1;
}
