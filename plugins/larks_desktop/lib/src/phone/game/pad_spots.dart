/// Where something to press is, and how large.
typedef PadSpot = ({double left, double top, double right, double bottom});

/// The spot a controller goes to from [from]: the nearest beside it for [dx],
/// the nearest above or below for [dy]; [from] where there is none. A button
/// inside a row is beside the row.
int spotToward(List<PadSpot> spots, int from, {int dx = 0, int dy = 0}) {
  final here = spots[from];
  double x(PadSpot spot) => (spot.left + spot.right) / 2;
  double y(PadSpot spot) => (spot.top + spot.bottom) / 2;
  var best = from;
  var least = double.infinity;
  for (var i = 0; i < spots.length; i++) {
    final spot = spots[i];
    final double cost;
    if (dx != 0) {
      if (spot.top >= here.bottom || spot.bottom <= here.top) continue;
      final along = (x(spot) - x(here)) * dx;
      if (along <= 4) continue;
      cost = along;
    } else {
      final along = (y(spot) - y(here)) * dy;
      if (along <= 4) continue;
      cost = along + (x(spot) - x(here)).abs() / 4;
    }
    if (cost < least) {
      least = cost;
      best = i;
    }
  }
  return best;
}
