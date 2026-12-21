import 'dart:math' as math;

/// Where a home popup opens beside what it is for.
enum HomePopupSide { above, below, beside }

/// A box in logical pixels. Plain numbers, so `dart test` can run this file.
typedef HomePopupBox = ({double left, double top, double right, double bottom});

/// A popup's place: its rows' box, the side it took and where its arrow
/// points, from the box's left.
typedef HomePopupPlace = ({
  HomePopupBox box,
  HomePopupSide side,
  double arrowX,
});

/// Launcher3's ArrowPopup.orientAboutObject: above [target] with the arrow
/// [arrowInset] in from the left edge, else from the right one; below when
/// there is no room above; with room for neither, beside it and without an
/// arrow. [gap] is between the target and the arrow's tip, [arrow] the
/// arrow's height.
HomePopupPlace placeHomePopup({
  required HomePopupBox target,
  required double width,
  required double height,
  required HomePopupBox bounds,
  required double arrowInset,
  required double arrow,
  required double gap,
}) {
  double within(double value, double low, double high) =>
      value.clamp(low, math.max(low, high)).toDouble();

  HomePopupBox at(double left, double top) =>
      (left: left, top: top, right: left + width, bottom: top + height);

  final x = (target.left + target.right) / 2;
  final fromLeft = x - arrowInset;
  final left = within(
    fromLeft + width <= bounds.right ? fromLeft : x + arrowInset - width,
    bounds.left,
    bounds.right - width,
  );
  final above = target.top - gap - arrow - height;
  final below = target.bottom + gap + arrow;
  if (above >= bounds.top) {
    return (box: at(left, above), side: HomePopupSide.above, arrowX: x - left);
  }
  if (below + height <= bounds.bottom) {
    return (box: at(left, below), side: HomePopupSide.below, arrowX: x - left);
  }
  final right = target.right + gap;
  final beside = right + width <= bounds.right
      ? right
      : within(target.left - gap - width, bounds.left, bounds.right - width);
  final top = within(
    (target.top + target.bottom - height) / 2,
    bounds.top,
    bounds.bottom - height,
  );
  return (
    box: at(beside, top),
    side: HomePopupSide.beside,
    arrowX: beside < x ? width : 0,
  );
}

/// Launcher3's SHORTCUT_COLLAPSE_THRESHOLD: with more rows than this, the
/// system options shrink to one row of icons.
const int homePopupCollapseThreshold = 6;

/// PopupPopulator.MAX_SHORTCUTS.
const int homePopupMaxShortcuts = 4;

bool collapsesSystemRows({required int system, required int shortcuts}) =>
    system > 1 && system + shortcuts > homePopupCollapseThreshold;
