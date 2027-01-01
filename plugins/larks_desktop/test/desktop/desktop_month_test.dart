import 'package:larks_desktop/src/desktop/desktop_month.dart';
import 'package:test/test.dart';

void main() {
  test('December 2026 starts on a Tuesday', () {
    final sunday = monthCells(DateTime(2026, 12), firstWeekday: 0);
    expect(sunday.take(3), [null, null, 1]);
    expect(sunday[32], 31);
    expect(sunday.skip(33), everyElement(isNull));
    expect(monthCells(DateTime(2026, 12), firstWeekday: 1).take(2), [null, 1]);
  });

  test('a month that starts on the week\'s first day leaves no gap', () {
    // 1 February 2026 is a Sunday; 2026 is no leap year.
    final cells = monthCells(DateTime(2026, 2), firstWeekday: 0);
    expect(cells.first, 1);
    expect(cells.whereType<int>().last, 28);
  });

  test('the longest month in the latest place still fits', () {
    // 1 August 2026 is a Saturday.
    final cells = monthCells(DateTime(2026, 8), firstWeekday: 0);
    expect(cells.whereType<int>().length, 31);
    expect(cells[6], 1);
  });
}
