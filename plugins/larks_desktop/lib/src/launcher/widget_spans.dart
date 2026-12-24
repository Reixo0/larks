/// The cells a widget may take.
typedef WidgetSpans = ({
  int minColumns,
  int maxColumns,
  int minRows,
  int maxRows,
});

/// Launcher3 AppWidgetResizeFrame.setupForWidget with Lawnchair's two
/// switches: [anySize] frees a widget that can be resized at all from its
/// limits, [force] lets one be resized the ways its app does not offer.
WidgetSpans resizeSpans(
  WidgetSpans own, {
  required int columns,
  required int rows,
  required bool anySize,
  required bool force,
}) {
  final across = own.minColumns < own.maxColumns;
  final down = own.minRows < own.maxRows;
  final all = anySize && (across || down || force);
  final wide = all || (force && !across);
  final tall = all || (force && !down);
  return (
    minColumns: wide ? 1 : own.minColumns,
    maxColumns: wide ? columns : own.maxColumns,
    minRows: tall ? 1 : own.minRows,
    maxRows: tall ? rows : own.maxRows,
  );
}
