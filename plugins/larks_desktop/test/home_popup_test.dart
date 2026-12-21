import 'package:larks_desktop/src/launcher/android_shortcuts.dart';
import 'package:larks_desktop/src/launcher/glance_cards.dart';
import 'package:larks_desktop/src/launcher/home_popup_layout.dart';
import 'package:test/test.dart';

const HomePopupBox _bounds = (left: 12, top: 40, right: 596, bottom: 1300);

/// An icon's 65 dp box.
HomePopupBox _icon(double x, double y) =>
    (left: x - 47.5, top: y - 47.5, right: x + 47.5, bottom: y + 47.5);

HomePopupPlace _place(
  HomePopupBox target, {
  double height = 304,
  HomePopupBox bounds = _bounds,
}) => placeHomePopup(
  target: target,
  width: 316,
  height: height,
  bounds: bounds,
  arrowInset: 38,
  arrow: 14.6,
  gap: 6.4,
);

void main() {
  group('popup place', () {
    test('opens above, its arrow 26 dp in from the left', () {
      final icon = _icon(120, 700);
      final place = _place(icon);
      expect(place.side, HomePopupSide.above);
      expect(place.box.left, 82);
      expect(place.box.bottom, closeTo(icon.top - 21, 1e-6));
      expect(place.arrowX, 38);
    });

    test('turns to the right edge when the left one does not fit', () {
      final place = _place(_icon(540, 700));
      expect(place.box.right, 578);
      expect(place.arrowX, 316 - 38);
    });

    test('opens below at the top of the screen', () {
      final icon = _icon(120, 200);
      final place = _place(icon);
      expect(place.side, HomePopupSide.below);
      expect(place.box.top, closeTo(icon.bottom + 21, 1e-6));
    });

    test('goes beside the icon with room for neither', () {
      const HomePopupBox sideways = (
        left: 12,
        top: 12,
        right: 1300,
        bottom: 500,
      );
      final icon = _icon(300, 250);
      final place = _place(icon, height: 400, bounds: sideways);
      expect(place.side, HomePopupSide.beside);
      expect(place.box.left, greaterThanOrEqualTo(icon.right));
      expect(place.box.top, greaterThanOrEqualTo(sideways.top));
      expect(place.box.bottom, lessThanOrEqualTo(sideways.bottom));
    });

    test('always stays inside the screen', () {
      for (var x = 0.0; x <= 608; x += 19) {
        for (var y = 0.0; y <= 1344; y += 64) {
          final place = _place(_icon(x, y));
          expect(place.box.left, greaterThanOrEqualTo(_bounds.left));
          expect(place.box.right, lessThanOrEqualTo(_bounds.right));
          expect(place.box.top, greaterThanOrEqualTo(_bounds.top));
          expect(place.box.bottom, lessThanOrEqualTo(_bounds.bottom));
        }
      }
    });
  });

  test('system rows collapse past six rows', () {
    expect(collapsesSystemRows(system: 2, shortcuts: 4), isFalse);
    expect(collapsesSystemRows(system: 3, shortcuts: 4), isTrue);
    expect(collapsesSystemRows(system: 3, shortcuts: 0), isFalse);
  });

  group('Android shortcuts', () {
    test('reads an answer and skips broken items', () {
      final menu = AndroidAppMenu.parse(
        '{"ok":true,"shortcuts":{"system":false,"items":['
        '{"id":"tab","label":"New tab","long_label":"Open a tab","icon":""},'
        '{"id":"bad","label":"Broken icon","long_label":"","icon":"%%"},'
        '{"id":"","label":"No id"},{"label":"None"},7]}}',
      )!;
      expect(menu.system, isFalse);
      expect(menu.shortcuts.map((item) => item.id), ['tab', 'bad']);
      expect(menu.shortcuts.first.longLabel, 'Open a tab');
      expect(menu.shortcuts.last.icon, isNull);
    });

    test('takes nothing from an error or an older LarksDroid', () {
      expect(AndroidAppMenu.parse('{"ok":false,"message":"no"}'), isNull);
      expect(AndroidAppMenu.parse('{"ok":true}'), isNull);
      expect(AndroidAppMenu.parse('nonsense'), isNull);
    });

    test('asks once for a burst and keeps what it knew on failure', () async {
      var asked = 0, changes = 0;
      final store = AndroidShortcutStore(
        onChanged: () => changes++,
        ask: (package) async {
          asked++;
          if (package == 'org.gone') throw StateError('stopped');
          return '{"ok":true,"shortcuts":{"system":true,"items":[]}}';
        },
      );
      await Future.wait([store.refresh('org.app'), store.refresh('org.app')]);
      await store.refresh('org.app');
      expect(asked, 1);
      expect(changes, 1);
      expect(store['org.app']!.system, isTrue);
      await store.refresh('org.gone');
      expect(store['org.gone'], isNull);
      store.dispose();
    });
  });

  group('At a Glance', () {
    List<GlanceCardKind> cards({
      int? level = 60,
      bool charging = false,
      bool torch = false,
      bool media = false,
      bool battery = true,
    }) => glanceCards(
      batteryLevel: level,
      charging: charging,
      full: false,
      torchOn: torch,
      mediaPlaying: media,
      showBattery: battery,
    );

    test('orders cards by Lawnchair\'s scores', () {
      expect(cards(), [GlanceCardKind.date]);
      expect(cards(charging: true, media: true, torch: true), [
        GlanceCardKind.torch,
        GlanceCardKind.media,
        GlanceCardKind.charging,
        GlanceCardKind.date,
      ]);
      expect(cards(level: 9, media: true), [
        GlanceCardKind.batteryLow,
        GlanceCardKind.media,
        GlanceCardKind.date,
      ]);
    });

    test('hides a full, unknown or switched off battery', () {
      expect(cards(level: 100, charging: true), [GlanceCardKind.date]);
      expect(cards(level: null, charging: true), [GlanceCardKind.date]);
      expect(cards(level: 5, battery: false), [GlanceCardKind.date]);
    });
  });
}
