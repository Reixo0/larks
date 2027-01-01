/// Where a spot of the upright panel, in fractions from its top left, is on
/// the screen turned as `phoneQuarterTurns` counts: at one turn the panel's
/// top is on the left.
(double, double) turnedPanelSpot(double x, double y, int quarterTurns) =>
    switch (quarterTurns % 4) {
      1 => (y, 1 - x),
      2 => (1 - x, 1 - y),
      3 => (1 - y, x),
      _ => (x, y),
    };
