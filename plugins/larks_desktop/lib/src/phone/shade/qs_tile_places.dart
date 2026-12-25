/// Where a tile goes in a grid: its first column, its row and its columns.
typedef TilePlace = ({int column, int row, int span});

/// Each tile's place: a large tile takes two columns, and goes to the next
/// row when one column is left.
List<TilePlace> placeTiles(Iterable<bool> wide, {int columns = 4}) {
  final places = <TilePlace>[];
  var column = 0;
  var row = 0;
  for (final large in wide) {
    final span = large ? 2 : 1;
    if (column + span > columns) {
      column = 0;
      row++;
    }
    places.add((column: column, row: row, span: span));
    column += span;
    if (column >= columns) {
      column = 0;
      row++;
    }
  }
  return places;
}

/// The tile a controller goes to from [from]: the one before or after for
/// [dx], the nearest in the next row for [dy]; [from] where there is none.
int tileToward(List<TilePlace> places, int from, {int dx = 0, int dy = 0}) {
  if (dx != 0) return (from + dx).clamp(0, places.length - 1);
  final here = places[from];
  double middle(TilePlace place) => place.column + place.span / 2;
  var best = from;
  for (var i = 0; i < places.length; i++) {
    if (places[i].row != here.row + dy) continue;
    if (best == from ||
        (middle(places[i]) - middle(here)).abs() <
            (middle(places[best]) - middle(here)).abs()) {
      best = i;
    }
  }
  return best;
}
