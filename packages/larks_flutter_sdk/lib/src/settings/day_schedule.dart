import 'dart:math' as math;

import 'package:meta/meta.dart';

/// Android's schedules for Night Light and the dark theme, and EvolutionX's
/// two more for the always-on display: from sunset till [DaySchedule.end],
/// and from [DaySchedule.start] till sunrise.
enum DayScheduleMode { none, custom, sun, sunset, sunrise }

/// When something turns itself on and off each day.
@immutable
class DaySchedule {
  const DaySchedule({
    this.mode = DayScheduleMode.none,
    this.start = defaultStart,
    this.end = defaultEnd,
  });

  /// config_defaultNightDisplayCustom{Start,End}Time: 22:00 and 6:00.
  static const int defaultStart = 22 * 60;
  static const int defaultEnd = 6 * 60;

  final DayScheduleMode mode;

  /// Minutes from midnight.
  final int start;
  final int end;

  /// The time it is on at [now], or off since; null without a schedule.
  /// [place] is where the sun sets; unknown, the default times stand in.
  DayWindow? at(DateTime now, {GeoPlace? place}) => switch (mode) {
    DayScheduleMode.none => null,
    DayScheduleMode.custom => DayWindow.between(now, start, end),
    DayScheduleMode.sun =>
      place == null
          ? DayWindow.between(now, defaultStart, defaultEnd)
          : DayWindow.night(now, place),
    DayScheduleMode.sunset =>
      place == null
          ? DayWindow.between(now, defaultStart, end)
          : DayWindow.night(now, place, end: end),
    DayScheduleMode.sunrise =>
      place == null
          ? DayWindow.between(now, start, defaultEnd)
          : DayWindow.night(now, place, start: start),
  };

  /// Whether it goes by the sun, and so needs a place.
  bool get sun =>
      mode != DayScheduleMode.none && mode != DayScheduleMode.custom;

  Map<String, Object> toJson(String name) => <String, Object>{
    '${name}Schedule': mode.name,
    '${name}Start': start,
    '${name}End': end,
  };

  factory DaySchedule.fromJson(Map<Object?, Object?> json, String name) {
    int minutes(String key, int fallback) {
      final value = json['$name$key'];
      return value is num ? value.round().clamp(0, 24 * 60 - 1) : fallback;
    }

    return DaySchedule(
      mode: DayScheduleMode.values.firstWhere(
        (mode) => mode.name == json['${name}Schedule'],
        orElse: () => DayScheduleMode.none,
      ),
      start: minutes('Start', defaultStart),
      end: minutes('End', defaultEnd),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DaySchedule &&
      other.mode == mode &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(mode, start, end);
}

/// Where a schedule stands: on or off, since when and until when.
@immutable
class DayWindow {
  const DayWindow({required this.on, required this.since, this.until});

  /// On from [start] to [end], minutes from midnight; never when they are
  /// the same.
  factory DayWindow.between(DateTime now, int start, int end) {
    DateTime at(int day, int minutes) =>
        DateTime(now.year, now.month, now.day + day, 0, minutes);
    return DayWindow._of(now, <(DateTime, bool)>[
      for (var day = -1; day <= 1; day++) ...[
        if (start != end) (at(day, start), true),
        (at(day, end), false),
      ],
    ]);
  }

  /// On from sunset to sunrise at [place]; [start] or [end], minutes from
  /// midnight, take the place of either.
  factory DayWindow.night(
    DateTime now,
    GeoPlace place, {
    int? start,
    int? end,
  }) {
    final turns = <(DateTime, bool)>[];
    var dark = false;
    for (var day = -2; day <= 2; day++) {
      final sun = place._sun(DateTime.utc(now.year, now.month, now.day + day));
      if (day == 0) dark = sun.dark;
      DateTime at(int minutes) =>
          DateTime(now.year, now.month, now.day + day, 0, minutes);
      if (end != null) {
        turns.add((at(end), false));
      } else if (sun.rise case final rise?) {
        turns.add((rise.toLocal(), false));
      }
      if (start != null) {
        turns.add((at(start), true));
      } else if (sun.set case final set?) {
        turns.add((set.toLocal(), true));
      }
    }
    // The midnight sun, or a night that lasts for weeks.
    if (!turns.any((turn) => !turn.$1.isAfter(now))) {
      return DayWindow(on: dark, since: DateTime.fromMillisecondsSinceEpoch(0));
    }
    return DayWindow._of(now, turns);
  }

  factory DayWindow._of(DateTime now, List<(DateTime, bool)> turns) {
    turns.sort((a, b) => a.$1.compareTo(b.$1));
    final last = turns.lastWhere((turn) => !turn.$1.isAfter(now));
    final next = turns.where((turn) => turn.$1.isAfter(now)).firstOrNull;
    return DayWindow(on: last.$2, since: last.$1, until: next?.$1);
  }

  final bool on;
  final DateTime since;
  final DateTime? until;

  /// What it should be, being [current] since [changed]: what the user
  /// chose holds until the schedule's next turn, as on Android.
  bool wanted({required bool current, DateTime? changed}) =>
      changed == null || changed.isBefore(since) ? on : current;
}

/// A place on the map, in degrees.
@immutable
class GeoPlace {
  const GeoPlace(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  /// The city [zone] is named after, from the time zone database's
  /// `zone1970.tab`: close enough for a sunset, and it needs no location.
  static GeoPlace? ofZone(String zone, String table) {
    for (final line in table.split('\n')) {
      final columns = line.split('\t');
      if (line.startsWith('#') || columns.length < 3 || columns[2] != zone) {
        continue;
      }
      final match = RegExp(r'^([+-]\d+)([+-]\d+)$').firstMatch(columns[1]);
      if (match == null) return null;
      return GeoPlace(_degrees(match[1]!, 2), _degrees(match[2]!, 3));
    }
    return null;
  }

  /// "+4024" and "-0034133": whole degrees, then minutes and seconds.
  static double _degrees(String text, int whole) {
    final digits = text.substring(1);
    int part(int from, int to) =>
        digits.length >= to ? int.parse(digits.substring(from, to)) : 0;
    final value =
        part(0, whole) +
        part(whole, whole + 2) / 60 +
        part(whole + 2, whole + 4) / 3600;
    return text.startsWith('-') ? -value : value;
  }

  /// The sunrise equation: when the sun rises and sets on the UTC [day],
  /// to about a minute; neither when it stays up or down.
  ({DateTime? rise, DateTime? set, bool dark}) _sun(DateTime day) {
    double sin(double degrees) => math.sin(degrees * math.pi / 180);
    double cos(double degrees) => math.cos(degrees * math.pi / 180);
    final days = day.difference(DateTime.utc(2000)).inDays;
    final noon = days - longitude / 360;
    final anomaly = (357.5291 + 0.98560028 * noon) % 360;
    final center =
        1.9148 * sin(anomaly) +
        0.02 * sin(2 * anomaly) +
        0.0003 * sin(3 * anomaly);
    final along = (anomaly + center + 180 + 102.9372) % 360;
    final transit = noon + 0.0053 * sin(anomaly) - 0.0069 * sin(2 * along);
    final declination = math.asin(sin(along) * sin(23.4397)) * 180 / math.pi;
    final hour =
        (sin(-0.833) - sin(latitude) * sin(declination)) /
        (cos(latitude) * cos(declination));
    if (hour < -1 || hour > 1) return (rise: null, set: null, dark: hour > 1);
    final half = math.acos(hour) / (2 * math.pi);
    // Noon of 1 January 2000, UTC.
    DateTime at(double since) => DateTime.utc(
      2000,
      1,
      1,
      12,
    ).add(Duration(seconds: (since * 86400).round()));
    return (rise: at(transit - half), set: at(transit + half), dark: false);
  }
}
