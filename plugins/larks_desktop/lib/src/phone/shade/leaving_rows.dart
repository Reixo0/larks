/// The rows a list shows: the ones there are, and the ones that have just gone
/// and still close their place (Android keeps a removed row as a transient
/// view until its animation ends). Pure logic, tested on the host.
class LeavingRows<R> {
  LeavingRows({required this.keyOf, required this.idsOf});

  final Object Function(R row) keyOf;

  /// The notifications a row stands for: one that turns from a card of its
  /// own into a group's (or back) has not left.
  final Iterable<Object> Function(R row) idsOf;

  List<R> _shown = const [];
  final Set<Object> _leaving = <Object>{};
  final Set<Object> _arriving = <Object>{};
  final Map<Object, Object> _turned = <Object, Object>{};

  bool isLeaving(R row) => _leaving.contains(keyOf(row));

  /// It came while the list was on screen: its place opens. True until
  /// [settleArrivals].
  bool isArriving(R row) => _arriving.contains(keyOf(row));

  /// The key of the row this one took over from while the list was on screen:
  /// a group's last notification becomes a card of its own, or a card a
  /// group. Null when it did not, and after [settleArrivals].
  Object? turnedFrom(R row) => _turned[keyOf(row)];

  void settleArrivals() {
    _arriving.clear();
    _turned.clear();
  }

  /// The row's place has closed. Whether it was still shown.
  bool drop(Object key) {
    if (!_leaving.remove(key)) return false;
    _shown = [
      for (final row in _shown)
        if (keyOf(row) != key) row,
    ];
    return true;
  }

  /// [rows] with the leaving ones in their places. [animate]: the list is on
  /// screen. [canLeave]: the row is laid out, so that it can close its place.
  /// [allKeys] and [allIds]: what the other sections show counts as there.
  List<R> update(
    List<R> rows, {
    required bool animate,
    bool Function(Object key)? canLeave,
    Set<Object>? allKeys,
    Set<Object>? allIds,
    Set<Object>? knownIds,
  }) {
    final keys = <Object>{for (final row in rows) keyOf(row)};
    final present = allKeys ?? keys;
    final ids = allIds ?? <Object>{for (final row in rows) ...idsOf(row)};
    final before =
        knownIds ?? <Object>{for (final row in _shown) ...idsOf(row)};
    final beforeKeys = <Object>{for (final row in _shown) keyOf(row)};
    _arriving.removeWhere((key) => !keys.contains(key));
    _turned.removeWhere((key, _) => !keys.contains(key));
    if (animate) {
      for (final row in rows) {
        if (beforeKeys.contains(keyOf(row))) continue;
        if (!idsOf(row).any(before.contains)) {
          _arriving.add(keyOf(row));
          continue;
        }
        final own = idsOf(row).toSet();
        for (final old in _shown) {
          if (present.contains(keyOf(old)) || !idsOf(old).any(own.contains)) {
            continue;
          }
          _turned[keyOf(row)] = keyOf(old);
          break;
        }
      }
    }
    final stays = <Object>{
      if (animate)
        for (final row in _shown)
          if (!present.contains(keyOf(row)) &&
              !idsOf(row).any(ids.contains) &&
              (_leaving.contains(keyOf(row)) ||
                  (canLeave?.call(keyOf(row)) ?? true)))
            keyOf(row),
    };
    _leaving
      ..clear()
      ..addAll(stays);
    if (stays.isEmpty) return _shown = List<R>.of(rows);

    final result = List<R>.of(rows);
    int at(Object key) => result.indexWhere((row) => keyOf(row) == key);
    for (final (index, row) in _shown.indexed) {
      if (!stays.contains(keyOf(row))) continue;
      // After the row that was above it, else over the one that was below.
      var place = -1;
      for (var i = index - 1; i >= 0 && place < 0; i--) {
        final above = at(keyOf(_shown[i]));
        if (above >= 0) place = above + 1;
      }
      for (var i = index + 1; i < _shown.length && place < 0; i++) {
        place = at(keyOf(_shown[i]));
      }
      result.insert(place < 0 ? result.length : place, row);
    }
    return _shown = result;
  }

  /// The notifications of the last [update], leaving ones included.
  Iterable<Object> get shownIds => _shown.expand(idsOf);
}
