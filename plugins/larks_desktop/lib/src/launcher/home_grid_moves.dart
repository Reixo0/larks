import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/applications.dart';

import 'home_grid_geometry.dart';
import 'launcher_profile.dart';

/// A part of home's picture and where it goes, in home's coordinates.
typedef HomeMove = ({Rect from, Rect to});

/// Where the items of [page] go when [slots], laid out for [metrics]'
/// profile, move to a grid of [columns] by [rows]. An item that would leave
/// the page has no move; one coming from another page cannot be drawn.
List<HomeMove> homeGridMoves({
  required List<HomeGridItem?> slots,
  required int page,
  required PhoneHomeMetrics metrics,
  required int columns,
  required int rows,
}) {
  final now = HomeGridGeometry.phone(metrics, metrics.size.width);
  final cell = Size(
    (metrics.size.width - metrics.side * 2) / columns,
    metrics.workspaceHeight / rows,
  );
  final next = HomeGridGeometry(
    columns: columns,
    rows: rows,
    tileSize: cell,
    inset: metrics.side,
    gap: 0,
    lawnchair: true,
  );
  // The layout rules read the column count of the grid home shows.
  final shown = HomeGridLayout.columns;
  final List<HomeGridItem?> moved;
  try {
    HomeGridLayout.columns = columns;
    moved = HomeGridLayout.regridSlots(
      slots,
      fromColumns: now.columns,
      fromRows: now.rows,
      toRows: rows,
    );
  } finally {
    HomeGridLayout.columns = shown;
  }
  final top = Offset(0, metrics.pages.top);
  final places = <String, Rect>{
    for (var index = 0; index < moved.length; index++)
      if (moved[index] case final item? when index ~/ next.pageSize == page)
        item.id: next.itemRect(index, item).shift(top),
  };
  return [
    for (var index = 0; index < slots.length; index++)
      if (slots[index] case final item? when index ~/ now.pageSize == page)
        if (places[item.id] case final to?)
          _move(item, now.itemRect(index, item).shift(top), to),
  ];
}

HomeMove _move(HomeGridItem item, Rect from, Rect to) {
  if (item.resizable) {
    // An app draws its widget for the size it has: shown whole, not
    // stretched.
    final scale = math.min(
      1.0,
      math.min(to.width / from.width, to.height / from.height),
    );
    return (
      from: from,
      to: Rect.fromCenter(
        center: to.center,
        width: from.width * scale,
        height: from.height * scale,
      ),
    );
  }
  // Icons keep their size, centred across their cell and placed down it as
  // a tile places them.
  final down =
      HomeTileMetrics.contentTop(to.height) -
      HomeTileMetrics.contentTop(from.height);
  return (
    from: from,
    to: Offset(to.center.dx - from.width / 2, to.top + down) & from.size,
  );
}
