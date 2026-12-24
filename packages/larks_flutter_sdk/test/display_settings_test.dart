import 'package:larks_flutter_sdk/src/settings/day_schedule.dart';
import 'package:larks_flutter_sdk/src/settings/display_cutout.dart';
import 'package:larks_flutter_sdk/src/settings/display_settings.dart';
import 'package:test/test.dart';

void main() {
  const evening = 22 * 60, morning = 6 * 60;

  test('custom times over midnight', () {
    final late = DayWindow.between(
      DateTime(2026, 12, 22, 23),
      evening,
      morning,
    );
    expect(late.on, isTrue);
    expect(late.since, DateTime(2026, 12, 22, 22));
    expect(late.until, DateTime(2026, 12, 23, 6));
    final early = DayWindow.between(
      DateTime(2026, 12, 22, 5),
      evening,
      morning,
    );
    expect(early.on, isTrue);
    expect(early.since, DateTime(2026, 12, 21, 22));
    final day = DayWindow.between(DateTime(2026, 12, 22, 6), evening, morning);
    expect(day.on, isFalse);
    expect(day.until, DateTime(2026, 12, 22, 22));
  });

  test('custom times within a day, and the same time twice', () {
    expect(DayWindow.between(DateTime(2026, 5, 1, 14), 780, 900).on, isTrue);
    expect(DayWindow.between(DateTime(2026, 5, 1, 16), 780, 900).on, isFalse);
    expect(DayWindow.between(DateTime(2026, 5, 1, 16), 780, 780).on, isFalse);
  });

  test('from sunset till a time, and from a time till sunrise', () {
    const madrid = GeoPlace(40.4, -3.68);
    final now = DateTime(2026, 12, 22, 12);
    final night = DayWindow.night(now, madrid);
    DayWindow at(DayScheduleMode mode, int hour, {GeoPlace? place = madrid}) =>
        DaySchedule(
          mode: mode,
          start: 23 * 60,
          end: 60,
        ).at(DateTime(2026, 12, 22, hour), place: place)!;
    // Noon: off, until the sun sets or the time comes.
    final sunset = at(DayScheduleMode.sunset, 12);
    expect(sunset.on, isFalse);
    expect(sunset.since, DateTime(2026, 12, 22, 1));
    if (!night.on) expect(sunset.until, night.until);
    final sunrise = at(DayScheduleMode.sunrise, 12);
    if (!night.on) expect(sunrise.on, isFalse);
    expect(at(DayScheduleMode.sunrise, 23).on, isTrue);
    expect(at(DayScheduleMode.sunrise, 23).since, DateTime(2026, 12, 22, 23));
    // No place known: Android's own evening and morning.
    expect(at(DayScheduleMode.sunset, 23, place: null).on, isTrue);
    expect(at(DayScheduleMode.sunset, 2, place: null).on, isFalse);
    expect(at(DayScheduleMode.sunrise, 2, place: null).on, isTrue);
    expect(at(DayScheduleMode.sunrise, 7, place: null).on, isFalse);
  });

  test('what the user chose holds until the next turn', () {
    final window = DayWindow.between(
      DateTime(2026, 12, 22, 23),
      evening,
      morning,
    );
    // Turned off by hand after it came on, or before.
    expect(
      window.wanted(current: false, changed: DateTime(2026, 12, 22, 22, 30)),
      isFalse,
    );
    expect(
      window.wanted(current: false, changed: DateTime(2026, 12, 22, 20)),
      isTrue,
    );
    expect(window.wanted(current: false), isTrue);
  });

  test('sunset and sunrise', () {
    const table =
        '#codes\tcoordinates\tTZ\n'
        'ES\t+4024-00341\tEurope/Madrid\tSpain (mainland)\n'
        'NO\t+7800+01600\tArctic/Longyearbyen\n'
        'US\t+404251-0740023\tAmerica/New_York\tEastern\n';
    final madrid = GeoPlace.ofZone('Europe/Madrid', table)!;
    expect(madrid.latitude, closeTo(40.4, 0.01));
    expect(madrid.longitude, closeTo(-3.683, 0.01));
    expect(
      GeoPlace.ofZone('America/New_York', table)!.longitude,
      closeTo(-74.006, 0.001),
    );
    expect(GeoPlace.ofZone('UTC', table), isNull);
    // 22 December 2026 in Madrid: up at 07:34 UTC, down at 16:52 UTC.
    final noon = DayWindow.night(
      DateTime.utc(2026, 12, 22, 12).toLocal(),
      madrid,
    );
    expect(noon.on, isFalse);
    void near(DateTime? time, DateTime expected) => expect(
      time!.difference(expected).inMinutes.abs(),
      lessThanOrEqualTo(3),
      reason: '$time',
    );
    near(noon.since, DateTime.utc(2026, 12, 22, 7, 34));
    near(noon.until, DateTime.utc(2026, 12, 22, 16, 52));
    final night = DayWindow.night(
      DateTime.utc(2026, 12, 23, 2).toLocal(),
      madrid,
    );
    expect(night.on, isTrue);
    final arctic = GeoPlace.ofZone('Arctic/Longyearbyen', table)!;
    expect(DayWindow.night(DateTime(2026, 12, 22, 12), arctic).on, isTrue);
    expect(DayWindow.night(DateTime(2026, 6, 22, 0), arctic).on, isFalse);
  });

  test('a place east of the date line has a night each day', () {
    const auckland = GeoPlace(-36.87, 174.77);
    for (var hour = 0; hour < 48; hour++) {
      final now = DateTime.utc(2026, 12, 22, hour);
      final window = DayWindow.night(now.toLocal(), auckland);
      expect(window.until, isNotNull);
      expect(
        window.until!.difference(window.since).inHours,
        inInclusiveRange(8, 15),
      );
    }
  });

  test('settings survive a round trip', () {
    final read = ShellDisplaySettings.fromJson(const {
      'nightLight': true,
      'nightLightSchedule': 'sun',
      'nightLightIntensity': 1,
      'darkSchedule': 'custom',
      'darkStart': 1200,
      'darkEnd': 99999,
    });
    expect(read.nightLightSchedule.mode, DayScheduleMode.sun);
    expect(read.darkSchedule.start, 1200);
    expect(read.darkSchedule.end, 1439);
    expect(read.adaptiveBrightness, isNull);
    expect(read.toJson().containsKey('adaptiveBrightness'), isFalse);
    expect(ShellDisplaySettings.fromJson(read.toJson()), read);
  });

  test("Night Light's colors are Android's", () {
    final gains = const ShellDisplaySettings().nightLightGains;
    expect(gains[0], 1);
    expect(gains[1], closeTo(0.749, 0.002));
    expect(gains[2], closeTo(0.510, 0.002));
  });

  test('extra dim shares the tint with Night Light and is kept', () {
    const plain = ShellDisplaySettings();
    expect(plain.tint, [1, 1, 1]);
    final dim = ShellDisplaySettings.fromJson(const {
      'extraDim': true,
      'extraDimStrength': 90,
      'fontSize': 130,
      'boldText': true,
      'tapToWake': false,
      'preventAccidentalWake': true,
      'faceDownDetection': false,
      'wakeOnPlug': true,
    });
    // Android's strongest leaves 40 % of a colour's value.
    expect(dim.tint.first, closeTo(0.403, 0.001));
    final both = ShellDisplaySettings.fromJson({
      ...dim.toJson(),
      'nightLight': true,
    });
    expect(both.tint.last, lessThan(dim.tint.last));
    expect(ShellDisplaySettings.fromJson(both.toJson()), both);
    expect(dim.copyWith(extraDim: false).fontSize, 130);
    expect(
      ShellDisplaySettings.fromJson(const {'extraDimStrength': 5})
          .extraDimStrength,
      ShellDisplaySettings.weakest,
    );
  });

  test('LiveDisplay calibrates each color and is kept', () {
    const plain = ShellDisplaySettings();
    expect(plain.readingMode, isFalse);
    expect(plain.colorCalibration, [100, 100, 100]);
    final live = ShellDisplaySettings.fromJson(const {
      'readingMode': true,
      'colorCalibration': [100, 50, 3],
    });
    // Never black: a color keeps a tenth of its strength.
    expect(live.colorCalibration, [100, 50, 10]);
    expect(live.tint, [1, 0.5, 0.1]);
    expect(ShellDisplaySettings.fromJson(live.toJson()), live);
    expect(live == plain, isFalse);
    expect(live.copyWith(nightLight: true).readingMode, isTrue);
    expect(
      ShellDisplaySettings.fromJson(const {'colorCalibration': 'red'}),
      plain,
    );
  });

  test('the cutout decides the status bar and is kept', () {
    final plain = ShellDisplaySettings.fromJson(const {});
    expect(plain.cutout, DisplayCutout.standard);
    expect(plain.cutout.height(landscape: true), 27.7);
    expect(plain.fullScreenApps, isEmpty);
    final tall = ShellDisplaySettings.fromJson(const {
      'cutout': 'tall',
      'fullScreenApps': ['a.b', 3],
    });
    expect(tall.cutout.height(landscape: false), 48);
    expect(tall.cutout.height(landscape: true), 28);
    expect(tall.fullScreenApps, ['a.b']);
    expect(ShellDisplaySettings.fromJson(tall.toJson()), tall);
    expect(tall == plain, isFalse);
    expect(DisplayCutout.fromJson('round'), DisplayCutout.standard);
  });

  test('the screen saver starts off, with the clock, and is kept', () {
    final plain = ShellDisplaySettings.fromJson(const {});
    expect(plain.screenSaver, isFalse);
    expect(plain.screenSaverKind, ScreenSaverKind.clock);
    final colors = ShellDisplaySettings.fromJson(const {
      'screenSaver': true,
      'screenSaverKind': 'colors',
    });
    expect(colors.screenSaverKind, ScreenSaverKind.colors);
    expect(ShellDisplaySettings.fromJson(colors.toJson()), colors);
    expect(
      ShellDisplaySettings.fromJson(const {'screenSaverKind': 'later'})
          .screenSaverKind,
      ScreenSaverKind.clock,
    );
  });
}
