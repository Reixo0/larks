typedef CaptureWindow = ({
  double left,
  double top,
  double right,
  double bottom,
  int z,
});

/// The topmost window under a point; free of Flutter.
CaptureWindow? windowToCapture(
  double x,
  double y,
  Iterable<CaptureWindow> windows,
) {
  CaptureWindow? found;
  for (final window in windows) {
    if (x >= window.left &&
        x < window.right &&
        y >= window.top &&
        y < window.bottom &&
        (found == null || window.z > found.z)) {
      found = window;
    }
  }
  return found;
}
