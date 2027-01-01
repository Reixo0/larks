/// The 42 cells of a month's six weeks: the day, or null outside the month.
/// [firstWeekday] is the week's first day, 0 for Sunday.
List<int?> monthCells(DateTime month, {required int firstWeekday}) {
  final lead = (DateTime(month.year, month.month).weekday - firstWeekday) % 7;
  final days = DateTime(month.year, month.month + 1, 0).day;
  return List.generate(42, (i) {
    final day = i - lead + 1;
    return day < 1 || day > days ? null : day;
  });
}
