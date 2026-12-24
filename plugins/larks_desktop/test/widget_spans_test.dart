import 'package:larks_desktop/src/launcher/widget_spans.dart';
import 'package:test/test.dart';

void main() {
  const wide = (minColumns: 2, maxColumns: 4, minRows: 1, maxRows: 1);
  const fixed = (minColumns: 2, maxColumns: 2, minRows: 2, maxRows: 2);
  const free = (minColumns: 1, maxColumns: 5, minRows: 1, maxRows: 6);
  WidgetSpans spans(WidgetSpans own, {bool any = false, bool force = false}) =>
      resizeSpans(own, columns: 5, rows: 6, anySize: any, force: force);

  test('a widget keeps its limits', () {
    expect(spans(wide), wide);
    expect(spans(fixed), fixed);
  });

  test('any size frees only a widget that can be resized', () {
    expect(spans(wide, any: true), free);
    expect(spans(fixed, any: true), fixed);
  });

  test('forcing adds the ways its app leaves out', () {
    expect(spans(fixed, force: true), free);
    expect(spans(wide, force: true), (
      minColumns: 2,
      maxColumns: 4,
      minRows: 1,
      maxRows: 6,
    ));
    expect(spans(fixed, any: true, force: true), free);
  });
}
