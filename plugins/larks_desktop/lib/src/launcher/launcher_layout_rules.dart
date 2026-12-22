import 'dart:math' as math;

/// The columns and rows an open folder of [count] apps has on each page, and
/// its pages: three columns while they hold it, then as many as it may have;
/// further pages once a full one is not enough.
({int columns, int rows, int pages}) folderGrid(
  int count, {
  required int maxColumns,
  required int maxRows,
}) {
  final apps = math.max(1, count);
  int rowsIn(int columns) => (apps / columns).ceil();
  var columns = apps <= 9 ? math.min(3, maxColumns) : maxColumns;
  if (rowsIn(columns) > maxRows) columns = maxColumns;
  final rows = math.min(maxRows, rowsIn(columns));
  return (
    columns: columns,
    rows: rows,
    pages: (apps / (columns * rows)).ceil(),
  );
}

/// The drawer's rows in logical pixels, from Lawnchair 16 measured at factor
/// 1: rows of 175.5 with their icon 24.25 down, the row of suggestions 161
/// with its icon 16.25 down; a second line of label adds 25.
class DrawerRows {
  const DrawerRows({
    required this.heightFactor,
    required this.icon,
    required this.labelFactor,
    required this.twoLines,
  });

  final double heightFactor;

  /// The icon's side.
  final double icon;

  /// The label's size, or 0 without labels.
  final double labelFactor;
  final bool twoLines;

  static const double labelGap = 19;

  double get _second => twoLines ? 25 * labelFactor : 0;

  /// Icon and one line of label, with a little room between rows.
  double get _content =>
      icon + (labelFactor > 0 ? labelGap + 20.5 * labelFactor : 0);

  double get height => math.max(175.5 * heightFactor, _content + 8) + _second;
  double get iconTop => (height - _second - _content) / 2;

  double get suggestedHeight =>
      math.max(161 * heightFactor, _content + 8) + _second;
  double get suggestedIconTop => (suggestedHeight - _second - _content) / 2;
}

/// How solid the drawer's sheet is over the blurred home: Lawnchair's
/// opacity, whose default of a half was sampled as 0.69.
double drawerSheetAlpha(double opacity) =>
    1 - math.pow(1 - opacity.clamp(0.0, 1.0), 1.69).toDouble();

/// [name] with the places it may go on to a second line, or null when it
/// has none: Launcher3 (StringMatcherUtility) breaks at spaces; in a single
/// word before a capital, and around digits and signs. A long plain word is
/// cut short.
String? twoLineLabel(String name) {
  final label = name.trim();
  if (RegExp(r'\s').hasMatch(label)) return label;
  final broken = label.replaceAllMapped(_breaks, (_) => '\u200b');
  return broken == label ? null : broken;
}

final _breaks = RegExp(
  r'(?<=\p{Ll})(?=\p{Lu})|(?<=\p{L})(?=\p{N})|(?<=\p{N})(?=\p{L})|'
  r'(?<=[\p{L}\p{N}][\p{P}\p{S}])(?=[\p{L}\p{N}])',
  unicode: true,
);
