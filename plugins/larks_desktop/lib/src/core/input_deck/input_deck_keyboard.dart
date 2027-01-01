import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../phone/theme/phone_scheme.dart';
import '../motion/android_motion.dart';
import '../state/input_deck.dart';

/// A PC keyboard for the monitor, laid out like a compact laptop's. Its keys
/// go to the compositor as a real keyboard's do, with the same layout,
/// shortcuts and repeat, and stay down for as long as a finger holds them.
class InputDeckKeyboard extends ConsumerStatefulWidget {
  const InputDeckKeyboard({required this.bridge, super.key});

  final LarksBridge bridge;

  static const _gap = 4.0;

  /// The function row is lower than the others.
  static const _functionFlex = 7;
  static const _rowFlex = 10;

  /// The height at which keys are at most a little taller than wide.
  static double heightFor(double width, double available) =>
      math.min(available, width * 0.62);

  @override
  ConsumerState<InputDeckKeyboard> createState() => _InputDeckKeyboardState();
}

class _InputDeckKeyboardState extends ConsumerState<InputDeckKeyboard> {
  /// Shift, Ctrl, Alt and AltGr: tapped alone they stay down for the next key.
  static const _sticky = {29, 42, 54, 56, 97, 100};
  static const _tap = Duration(milliseconds: 300);

  final _down = <int>{};
  final _latched = <int>{};

  /// Modifiers held now that no other key used yet, and since when.
  final _alone = <int, DateTime>{};

  void _press(int code) {
    Haptic.keyTap.play();
    if (_sticky.contains(code)) {
      if (_latched.contains(code)) return;
      _alone[code] = DateTime.now();
    } else {
      _alone.clear();
    }
    _down.add(code);
    widget.bridge.inputDeckKey(code, true);
  }

  void _release(int code, {bool cancelled = false}) {
    if (_sticky.contains(code)) {
      final since = _alone.remove(code);
      if (_latched.contains(code)) {
        setState(() => _latched.remove(code));
      } else if (!cancelled &&
          since != null &&
          DateTime.now().difference(since) < _tap) {
        setState(() => _latched.add(code));
        return;
      }
    }
    _up(code, cancelled: cancelled);
    if (!_sticky.contains(code) && _latched.isNotEmpty) {
      final latched = _latched.toList();
      setState(_latched.clear);
      latched.forEach(_up);
    }
  }

  void _up(int code, {bool cancelled = false}) {
    if (_down.remove(code)) {
      widget.bridge.inputDeckKey(code, false, cancelled: cancelled);
    }
  }

  @override
  void dispose() {
    for (final code in _down) {
      widget.bridge.inputDeckKey(code, false, cancelled: true);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = ref.watch(
      inputDeckProvider.select((state) => state.keyLabels),
    );
    return Column(
      children: [
        for (final (index, row) in _rows.indexed)
          Expanded(
            flex: index == 0
                ? InputDeckKeyboard._functionFlex
                : InputDeckKeyboard._rowFlex,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final spec in row)
                  Expanded(
                    flex: spec.units,
                    child: _KeyButton(
                      key: ValueKey(spec.code),
                      spec: spec,
                      legend: spec.printable
                          ? labels[spec.code] ?? spec.name
                          : spec.name,
                      latched: _latched.contains(spec.code),
                      onPress: () => _press(spec.code),
                      onRelease: ({required cancelled}) =>
                          _release(spec.code, cancelled: cancelled),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _KeyButton extends StatefulWidget {
  const _KeyButton({
    required this.spec,
    required this.legend,
    required this.latched,
    required this.onPress,
    required this.onRelease,
    super.key,
  });

  final _Key spec;
  final String legend;
  final bool latched;
  final VoidCallback onPress;
  final void Function({required bool cancelled}) onRelease;

  @override
  State<_KeyButton> createState() => _KeyButtonState();
}

class _KeyButtonState extends State<_KeyButton> {
  final _fingers = <int>{};

  void _add(int pointer) {
    if (_fingers.isEmpty) {
      widget.onPress();
      setState(() => _fingers.add(pointer));
    } else {
      _fingers.add(pointer);
    }
  }

  void _remove(int pointer, {bool cancelled = false}) {
    if (!_fingers.remove(pointer) || _fingers.isNotEmpty) return;
    setState(() {});
    widget.onRelease(cancelled: cancelled);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final spec = widget.spec;
    final pressed = _fingers.isNotEmpty;
    final lit = pressed || widget.latched;
    final well = lit
        ? scheme.primary
        : spec.printable || spec.code == _space
        ? scheme.surfaceContainerHighest
        : scheme.surfaceContainer;
    final content = lit
        ? scheme.onPrimary
        : spec.printable
        ? scheme.onSurface
        : scheme.onSurfaceVariant;
    final icon = spec.icon;
    return Semantics(
      button: true,
      label: widget.legend,
      excludeSemantics: true,
      onTap: () {
        widget.onPress();
        widget.onRelease(cancelled: false);
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _add(event.pointer),
        onPointerUp: (event) => _remove(event.pointer),
        onPointerCancel: (event) => _remove(event.pointer, cancelled: true),
        child: Padding(
          padding: const EdgeInsets.all(InputDeckKeyboard._gap / 2),
          child: AnimatedContainer(
            // Lit at once, fading out.
            duration: pressed ? Duration.zero : androidDuration(200),
            curve: AndroidInterpolators.emphasizedDecelerate,
            decoration: BoxDecoration(
              color: well,
              borderRadius: BorderRadius.circular(pressed ? 14 : 8),
            ),
            padding: const EdgeInsets.all(3),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: icon != null
                  ? Icon(icon, size: 20, color: content)
                  : Text(
                      spec.code == _space ? '' : widget.legend,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: spec.printable ? 20 : 13,
                        height: 1.2,
                        fontWeight: spec.printable
                            ? FontWeight.w400
                            : FontWeight.w500,
                        color: content,
                        decoration: TextDecoration.none,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

const _space = 57;

/// A key by its evdev code.
class _Key {
  /// Its legend follows the active layout and modifiers.
  const _Key.char(this.code, this.name, [this.units = 10])
    : printable = true,
      icon = null;

  const _Key(this.code, this.name, {this.icon, this.units = 10})
    : printable = false;

  final int code;
  final String name;
  final bool printable;
  final IconData? icon;
  final int units;
}

/// Every row is 160 units wide, ten to a plain key.
const _rows = <List<_Key>>[
  [
    _Key(1, 'Esc'),
    _Key(59, 'F1'),
    _Key(60, 'F2'),
    _Key(61, 'F3'),
    _Key(62, 'F4'),
    _Key(63, 'F5'),
    _Key(64, 'F6'),
    _Key(65, 'F7'),
    _Key(66, 'F8'),
    _Key(67, 'F9'),
    _Key(68, 'F10'),
    _Key(87, 'F11'),
    _Key(88, 'F12'),
    _Key(99, 'PrtSc'),
    _Key(110, 'Ins'),
    _Key(111, 'Del'),
  ],
  [
    _Key.char(41, '`'),
    _Key.char(2, '1'),
    _Key.char(3, '2'),
    _Key.char(4, '3'),
    _Key.char(5, '4'),
    _Key.char(6, '5'),
    _Key.char(7, '6'),
    _Key.char(8, '7'),
    _Key.char(9, '8'),
    _Key.char(10, '9'),
    _Key.char(11, '0'),
    _Key.char(12, '-'),
    _Key.char(13, '='),
    _Key(14, 'Backspace', icon: Icons.backspace_outlined, units: 20),
    _Key(102, 'Home'),
  ],
  [
    _Key(15, 'Tab', icon: Icons.keyboard_tab_rounded, units: 15),
    _Key.char(16, 'q'),
    _Key.char(17, 'w'),
    _Key.char(18, 'e'),
    _Key.char(19, 'r'),
    _Key.char(20, 't'),
    _Key.char(21, 'y'),
    _Key.char(22, 'u'),
    _Key.char(23, 'i'),
    _Key.char(24, 'o'),
    _Key.char(25, 'p'),
    _Key.char(26, '['),
    _Key.char(27, ']'),
    _Key.char(43, r'\', 15),
    _Key(104, 'PgUp'),
  ],
  [
    _Key(58, 'Caps Lock', icon: Icons.keyboard_capslock_rounded, units: 18),
    _Key.char(30, 'a'),
    _Key.char(31, 's'),
    _Key.char(32, 'd'),
    _Key.char(33, 'f'),
    _Key.char(34, 'g'),
    _Key.char(35, 'h'),
    _Key.char(36, 'j'),
    _Key.char(37, 'k'),
    _Key.char(38, 'l'),
    _Key.char(39, ';'),
    _Key.char(40, "'"),
    _Key(28, 'Enter', icon: Icons.keyboard_return_rounded, units: 22),
    _Key(109, 'PgDn'),
  ],
  [
    _Key(42, 'Shift', units: 13),
    _Key.char(86, '<'),
    _Key.char(44, 'z'),
    _Key.char(45, 'x'),
    _Key.char(46, 'c'),
    _Key.char(47, 'v'),
    _Key.char(48, 'b'),
    _Key.char(49, 'n'),
    _Key.char(50, 'm'),
    _Key.char(51, ','),
    _Key.char(52, '.'),
    _Key.char(53, '/'),
    _Key(54, 'Shift', units: 17),
    _Key(103, 'Up', icon: Icons.keyboard_arrow_up_rounded),
    _Key(107, 'End'),
  ],
  [
    _Key(29, 'Ctrl', units: 13),
    _Key(125, 'Super', icon: Icons.apps_rounded, units: 12),
    _Key(56, 'Alt', units: 12),
    _Key(_space, 'Space', units: 63),
    _Key(100, 'AltGr'),
    _Key(127, 'Menu', icon: Icons.menu_rounded),
    _Key(97, 'Ctrl'),
    _Key(105, 'Left', icon: Icons.keyboard_arrow_left_rounded),
    _Key(108, 'Down', icon: Icons.keyboard_arrow_down_rounded),
    _Key(106, 'Right', icon: Icons.keyboard_arrow_right_rounded),
  ],
];
