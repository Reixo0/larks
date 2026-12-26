import 'dart:convert';

import 'package:larks_desktop/src/core/state/game_pad_touches.dart';
import 'package:larks_desktop/src/core/state/game_profiles.dart';
import 'package:test/test.dart';

const _w = 919.0;
const _h = 416.0;

PadTouches _on(List<PadControl> controls) => PadTouches(controls, _w, _h);

void main() {
  test('a layout survives being saved, and what is no control is dropped', () {
    final pad = const GamePad()
        .copyWith(
          on: true,
          opacity: 0.8,
          labels: PadLabels.nintendo,
          gyro: true,
          landscape: const [
            PadControl.button(
              {PadButton.l1, PadButton.a},
              x: 0.2,
              y: 0.3,
              size: 1.4,
              latch: true,
            ),
            PadControl.stick(
              right: true,
              x: 0.5,
              y: 0.5,
              floating: true,
              follows: true,
              areaW: 300,
              areaH: 200,
            ),
            PadControl.touchpad(x: 0.4, y: 0.2, click: false),
            PadControl.areas(x: 0.6, y: 0.2, size: 1.2),
          ],
        )
        .withTrigger(PadButton.r2, right: true);
    final json = jsonDecode(jsonEncode(pad)) as Map<String, Object?>;
    expect(GamePad.fromJson(json), pad);
    (json['landscape']! as List).addAll([
      {
        'kind': 'button',
        'buttons': <Object?>['nothing'],
        'x': 0,
        'y': 0,
      },
      {'kind': 'wheel', 'x': 0, 'y': 0},
      3,
    ]);
    expect(GamePad.fromJson(json), pad);
  });

  test('each game has its own, from the starting one', () {
    var library = GameLibrary.parse('{}');
    expect(library.pad('one').on, isFalse);
    library = library.withStartingPad(
      const GamePad().copyWith(on: true, opacity: 0.9),
    );
    expect(library.pad('one').on, isFalse);
    expect(library.pad('one').opacity, 0.9);
    library = library.withPad('one', library.pad('one').copyWith(on: true));
    expect(library.pad('one').on, isTrue);
    expect(library.pad('two').on, isFalse);
  });

  test('fingers on several things at once', () {
    final pad = _on(padLandscape);
    final stick = pad.middleOf(0);
    pad.down(1, stick, 0);
    pad.move(1, (x: stick.x + 200, y: stick.y));
    pad.down(2, pad.middleOf(3), 5);
    expect(pad.line, '${PadButton.a.mask} 255 128 128 128 -1 -1 -1 -1');
    pad.up(1);
    pad.up(2);
    expect(pad.line, PadTouches.rest);
  });

  test('a finger rolls from one button to the next, but not off a stick', () {
    final pad = _on(padLandscape);
    pad.down(1, pad.middleOf(3), 0);
    pad.move(1, pad.middleOf(4));
    expect(pad.buttons, PadButton.b.mask);
    pad.move(1, (x: _w / 2, y: _h / 2));
    expect(pad.buttons, 0);
    pad.move(1, pad.middleOf(6));
    expect(pad.buttons, PadButton.y.mask);
    pad.up(1);
    pad.down(1, pad.middleOf(0), 0);
    pad.move(1, pad.middleOf(3));
    expect(pad.buttons, 0);
  });

  test('the D-pad has eight ways and a middle', () {
    final pad = _on(const [PadControl.dpad(x: 0.5, y: 0.5)]);
    final at = pad.middleOf(0);
    pad.down(1, at, 0);
    expect(pad.buttons, 0);
    pad.move(1, (x: at.x + 40, y: at.y - 38));
    expect(pad.buttons, PadButton.up.mask | PadButton.right.mask);
    pad.move(1, (x: at.x - 40, y: at.y + 5));
    expect(pad.buttons, PadButton.left.mask);
    expect(pad.look(0).ways, PadButton.left.mask);
  });

  test('a second tap presses a stick in', () {
    final pad = _on(const [PadControl.stick(right: true, x: 0.5, y: 0.5)]);
    final at = pad.middleOf(0);
    pad
      ..down(1, at, 1000)
      ..up(1)
      ..down(1, at, 1150);
    expect(pad.buttons, PadButton.r3.mask);
    pad
      ..up(1)
      ..down(1, at, 3000);
    expect(pad.buttons, 0);
  });

  test('takes only what is on a control', () {
    final pad = _on(padLandscape);
    expect(pad.takes(pad.middleOf(7)), isTrue);
    expect(pad.takes((x: _w / 2, y: _h / 2)), isFalse);
  });

  test('a floating stick starts from where the finger lands', () {
    final pad = _on(const [PadControl.stick(x: 0.5, y: 0.5, floating: true)]);
    final at = pad.middleOf(0);
    pad.down(1, (x: at.x + 60, y: at.y), 0);
    expect(pad.line, PadTouches.rest);
    pad.move(1, (x: at.x, y: at.y));
    expect(pad.stick(right: false).x, -1);
  });

  test('a button that stays down, and a combination', () {
    final pad = _on(const [
      PadControl.button(
        {PadButton.l2, PadButton.x},
        x: 0.5,
        y: 0.5,
        latch: true,
      ),
    ]);
    pad
      ..down(1, pad.middleOf(0), 0)
      ..up(1);
    expect(pad.buttons, PadButton.l2.mask | PadButton.x.mask);
    pad
      ..down(1, pad.middleOf(0), 0)
      ..up(1);
    expect(pad.buttons, 0);
    pad
      ..down(1, pad.middleOf(0), 0)
      ..clear();
    expect(pad.line, PadTouches.rest);
  });

  test('nothing overlaps in the layouts it starts with', () {
    for (final (controls, w, h) in [
      (padLandscape, _w, _h),
      (padPortrait, _h, _w),
    ]) {
      final at = [for (final each in controls) padMiddle(each, w, h)];
      for (var a = 0; a < controls.length; a++) {
        for (var b = a + 1; b < controls.length; b++) {
          final (one, two) = (controls[a], controls[b]);
          final acrossGap =
              (at[a].x - at[b].x).abs() - (one.extent.w + two.extent.w) / 2;
          final downGap =
              (at[a].y - at[b].y).abs() - (one.extent.h + two.extent.h) / 2;
          // Round ones may come near each other corner to corner.
          final far = (at[a].x - at[b].x).abs() + (at[a].y - at[b].y).abs();
          expect(
            acrossGap >= 0 ||
                downGap >= 0 ||
                far > (one.extent.w + two.extent.w) / 2 * 1.2,
            isTrue,
            reason: '$w: ${jsonEncode(one)} ${jsonEncode(two)}',
          );
        }
      }
    }
  });

  test('stays on the screen, and lines up with others', () {
    const corner = PadControl.dpad(x: 1, y: 0);
    expect(padMiddle(corner, _w, _h), (x: _w - 62, y: 62.0));
    expect(padSnapped((x: 100, y: 50), [(x: 103, y: 90)]), (x: 103.0, y: 50.0));
  });

  test('a stick takes a finger anywhere in its area, after the buttons', () {
    const stick = PadControl.stick(
      x: 0.25,
      y: 0.5,
      floating: true,
      areaW: 440,
      areaH: 400,
    );
    final pad = _on(const [
      stick,
      PadControl.button({PadButton.a}, x: 0.4, y: 0.3),
    ]);
    pad.down(1, (x: 30, y: 60), 0);
    expect(pad.stick(right: false), (x: 0.0, y: 0.0));
    expect(pad.look(0).base, (x: 30.0, y: 60.0));
    pad.move(1, (x: 200, y: 60));
    expect(pad.stick(right: false).x, 1);
    pad.down(2, pad.middleOf(1), 5);
    expect(pad.buttons, PadButton.a.mask);
    // The phone's swipes from the top and bottom go by it.
    expect(pad.takes((x: 30, y: 60)), isFalse);
    expect(pad.takes(pad.middleOf(0)), isFalse);
    pad.clear();
    pad.down(3, (x: 100, y: 10), 0);
    expect(pad.look(0).base, isNull);
  });

  test('the switch leaves the areas to the game, and gives them back', () {
    final pad = _on(const [
      PadControl.stick(x: 0.25, y: 0.5, floating: true, areaW: 440, areaH: 400),
      PadControl.areas(x: 0.5, y: 0.1),
    ]);
    const corner = (x: 30.0, y: 60.0);
    expect(pad.look(1).down, isTrue);
    // A finger that is on the stick stays on it.
    pad
      ..down(1, corner, 0)
      ..down(2, pad.middleOf(1), 5)
      ..up(2);
    expect(pad.look(1).down, isFalse);
    pad.move(1, (x: 200, y: 60));
    expect(pad.stick(right: false).x, 1);
    pad
      ..up(1)
      ..down(1, corner, 1000);
    expect(pad.look(0).base, isNull);
    pad
      ..up(1)
      ..down(1, pad.middleOf(0), 2000);
    pad.move(1, (x: 0, y: pad.middleOf(0).y));
    expect(pad.stick(right: false).x, -1);
    expect(pad.takes(pad.middleOf(0)), isTrue);
    pad
      ..up(1)
      ..down(2, pad.middleOf(1), 3000)
      ..up(2)
      ..down(1, corner, 4000);
    expect(pad.look(0).base, corner);
    expect(pad.buttons, 0);
  });

  test('a stick that follows never loses the finger', () {
    final pad = _on(const [PadControl.stick(x: 0.5, y: 0.5, follows: true)]);
    final m = pad.middleOf(0);
    pad.down(1, m, 0);
    pad.move(1, (x: m.x + 20, y: m.y));
    expect(pad.look(0).base, isNull);
    pad.move(1, (x: m.x + 200, y: m.y));
    expect(pad.stick(right: false).x, closeTo(1, 1e-9));
    // Turning back answers at once, not after the whole way back.
    pad.move(1, (x: m.x + 150, y: m.y));
    expect(pad.stick(right: false).x, lessThan(0));
    pad.up(1);
    expect(pad.look(0).base, isNull);
  });

  test('the touchpad knows two fingers, and a second tap presses it', () {
    final pad = _on(const [PadControl.touchpad(x: 0.5, y: 0.5)]);
    final m = pad.middleOf(0);
    expect(pad.line, PadTouches.rest);
    pad.down(1, m, 0);
    expect(pad.contacts, [960, 540, -1, -1]);
    pad.down(2, (x: m.x + 96, y: m.y + 54), 10);
    pad.down(3, m, 12);
    pad.up(1);
    expect(pad.buttons, 0);
    expect(pad.contacts, [-1, -1, 1919, 1079]);
    pad.up(2);
    pad.down(4, m, 1000);
    pad.up(4);
    expect(pad.buttons, 0);
    pad.down(4, m, 1100);
    expect(pad.buttons, PadButton.touchpad.mask);
    // Off its edge it is still there.
    pad.move(4, (x: 0, y: 0));
    expect(pad.contacts, [0, 0, -1, -1]);
  });
}
