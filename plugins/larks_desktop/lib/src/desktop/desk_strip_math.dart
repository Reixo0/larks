import 'dart:math' as math;

/// As the settings' maximumWorkspaceCount.
const int maximumDesks = 9;

/// The arithmetic of the desks at the top of the overview, free of Flutter.
const double deskStripHeight = 84;
const double deskStripGap = 12;

/// Left edge and width of each of [count] desks on a monitor and, last, of
/// the button that adds one, when there can be another.
List<({double left, double width})> deskStripPlaces({
  required double monitorLeft,
  required double monitorWidth,
  required double monitorHeight,
  required int count,
}) {
  final add = count < maximumDesks ? deskStripHeight / 2 : 0.0;
  final gaps = deskStripGap * (add > 0 ? count : count - 1);
  // Clear of "Clear all" on both sides, so that the row stays centred.
  final room = monitorWidth - 2 * 232 - gaps - add;
  final widest = (deskStripHeight * monitorWidth / monitorHeight)
      .clamp(64.0, 200.0)
      .toDouble();
  final width = math.max(24.0, math.min(room / count, widest));
  var left = monitorLeft + (monitorWidth - (width * count + gaps + add)) / 2;
  return [
    for (var i = 0; i < count; i++)
      (left: (left += i == 0 ? 0 : width + deskStripGap), width: width),
    if (add > 0) (left: left + width + deskStripGap, width: add),
  ];
}

/// The desk at [x], counted from 1.
int? deskStripAt(double x, List<({double left, double width})> desks) {
  for (final (index, desk) in desks.indexed) {
    if (x >= desk.left - deskStripGap / 2 &&
        x < desk.left + desk.width + deskStripGap / 2) {
      return index + 1;
    }
  }
  return null;
}

/// How large a dragged window is, [below] the desks: whole well under them,
/// and small enough on them not to hide them.
double deskStripShrink(double below, {required double windowHeight}) {
  final small = math.min(1.0, 56 / windowHeight);
  return small + (1 - small) * (below / 140).clamp(0.0, 1.0);
}

/// Where the windows of [desk] go when another is removed: the desks after
/// it close up, and its own windows join the desk before it.
int deskAfterRemoval(int desk, {required int removed}) =>
    desk >= removed && desk > 1 ? desk - 1 : desk;
