/// The arithmetic of Lawnchair's infinite scrolling: home's pages may slide
/// one page past either end, where the page from the other end is drawn, and
/// then continue there.
library;

/// How far past an end [pixels] is, in pages: below zero before the first
/// page, above zero after the last, whose place is [end].
double pagesPastEnd(double pixels, double end, double width) => width <= 0
    ? 0
    : pixels < 0
    ? pixels / width
    : pixels > end
    ? (pixels - end) / width
    : 0;

/// Where a finger that let go at [velocity] leaves the pages: as a page view
/// settles, but up to one page past either end.
double wrappingTarget({
  required double pixels,
  required double velocity,
  required double end,
  required double width,
  required double flingAt,
}) {
  var page = pixels / width;
  if (velocity > flingAt) page += 0.5;
  if (velocity < -flingAt) page -= 0.5;
  return (page.round() * width).clamp(-width, end + width);
}

/// What a move to [value] may not do: go further than one page past an end.
double wrappingExcess(double pixels, double value, double end, double width) {
  final low = -width;
  final high = end + width;
  if (value < low && value < pixels) {
    return value - (pixels < low ? pixels : low);
  }
  if (value > high && value > pixels) {
    return value - (pixels > high ? pixels : high);
  }
  return 0;
}

/// Where the pages at rest at [pixels] really are; null when they are there.
double? wrappedPlace(double pixels, double end, double width) {
  final past = pagesPastEnd(pixels, end, width);
  if (past > 0.5) return pixels - end - width;
  if (past < -0.5) return pixels + end + width;
  return null;
}
