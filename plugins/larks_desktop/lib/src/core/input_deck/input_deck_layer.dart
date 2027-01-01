import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../phone/game/game_tile_face.dart';
import '../../phone/shade/quick_settings_editor.dart';
import '../../phone/theme/phone_scheme.dart';
import '../motion/android_motion.dart';
import '../output/phone_desk.dart';
import '../shell_plugin_services.dart';
import '../state/input_deck.dart';
import 'input_deck_keyboard.dart';
import 'input_deck_surface.dart';
import 'input_deck_touchpad.dart';
import 'touchpad_bar.dart';
import 'touchpad_buttons.dart';
import 'touchpad_bar_layout.dart';
import 'touchpad_pointer_card.dart';
import 'touchpad_screen_off.dart';

class InputDeckLayer extends ConsumerWidget {
  const InputDeckLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(inputDeckProvider);
    // Beside a monitor the phone is a part of its own, and not among the
    // desks' outputs.
    final layout = ref.watch(sceneDisplayLayoutProvider(ShellPart.of(context)));
    DisplayOutput? source;
    for (final output in layout?.outputs ?? const <DisplayOutput>[]) {
      if (output.name == state.activeOutput) source = output;
    }
    if (source == null) return const SizedBox.shrink();

    return Stack(
      children: [
        Positioned.fromRect(
          rect: source.logicalRect,
          child: _InputDeckPanel(key: ValueKey(state.activeOutput)),
        ),
      ],
    );
  }
}

/// The phone as a touchpad: a bar with stats and options, the touchpad, and
/// the monitor's Back, Home and Recents with the keyboard's button. A PC
/// keyboard comes up under them, or beside the touchpad in landscape, and can
/// take the touchpad's place.
class _InputDeckPanel extends ConsumerStatefulWidget {
  const _InputDeckPanel({super.key});
  @override
  ConsumerState<_InputDeckPanel> createState() => _InputDeckPanelState();
}

class _InputDeckPanelState extends ConsumerState<_InputDeckPanel>
    with TickerProviderStateMixin {
  static const _margin = 16.0;
  static const _gap = 12.0;
  static const _navigation = 56.0;

  late final LarksBridge _bridge = ref.read(larksBridgeProvider);
  late final _keyboard = AnimationController(vsync: this);

  /// How far the keyboard has taken the touchpad's place.
  late final _alone = AnimationController(vsync: this);
  bool _typing = false;
  bool _padHidden = false;
  bool _pointer = false;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    // Read here: a dispose may not.
    _bridge;
  }

  @override
  void dispose() {
    _keyboard.dispose();
    _alone.dispose();
    _bridge.releaseInputDeck();
    super.dispose();
  }

  void _slide(AnimationController part, bool shown) {
    part.animateTo(
      shown ? 1 : 0,
      duration: androidDuration(shown ? 240 : 165),
      curve: shown
          ? AndroidInterpolators.emphasizedDecelerate
          : AndroidInterpolators.emphasizedAccelerate,
    );
  }

  void _type(bool typing) {
    if (_typing == typing) return;
    if (!typing) _hidePad(false);
    setState(() => _typing = typing);
    _slide(_keyboard, typing);
  }

  void _hidePad(bool hidden) {
    if (_padHidden == hidden) return;
    setState(() {
      _padHidden = hidden;
      if (hidden) _pointer = false;
    });
    _slide(_alone, hidden);
  }

  void _edit(bool editing) {
    if (editing) _type(false);
    setState(() {
      _editing = editing;
      _pointer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final items = touchpadBarItems(
      context,
      ref,
      pointerOpen: _pointer,
      onPointer: () {
        // Its card lies over the touchpad.
        _hidePad(false);
        setState(() => _pointer = !_pointer);
      },
    );
    return TextFieldTapRegion(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerCancel: (event) {
          if (event.kind == PointerDeviceKind.touch) {
            _bridge.acknowledgeInputDeckContactCancelled(event.device);
          }
        },
        child: ColoredBox(
          color: scheme.surface,
          child: AnimatedSwitcher(
            duration: androidDuration(250),
            switchInCurve: const Interval(0.35, 1),
            switchOutCurve: const Interval(0.65, 1),
            // Dark: nothing left to touch, and no stats to read.
            child: ref.watch(touchpadScreenOffProvider)
                ? const SizedBox.expand(key: ValueKey('dark'))
                : _editing
                ? QsTileEditor(
                    key: const ValueKey('edit'),
                    layout: touchpadBarLayoutProvider,
                    onStop: () => _edit(false),
                    tileHeight: GameTileFace.height,
                    face: (spec) =>
                        GameTileFace(icon: spec.icon, title: spec.label),
                    catalog: [
                      for (final item in items)
                        QsTileSpec(
                          id: item.id,
                          category: item.category,
                          icon: item.icon,
                          label: item.label,
                          build: (_) => const SizedBox.shrink(),
                        ),
                    ],
                  )
                : LayoutBuilder(
                    key: const ValueKey('pad'),
                    builder: (context, box) => _pad(box.biggest, items),
                  ),
          ),
        ),
      ),
    );
  }

  /// Where the touchpad, the row under it and the keyboard are, with the
  /// keyboard [typing] of the way up and [alone] of the way over the touchpad.
  (Rect, Rect, Rect) _places(Size size, double typing, double alone) {
    const top = _gap * 2 + TouchpadBar.height;
    final width = size.width - 2 * _margin;
    if (size.width > size.height) {
      final row = size.height - _margin - _navigation;
      final height = row - _gap - top;
      final keys = lerpDouble(width * 0.62, width, alone)!;
      final left = (keys + _gap) * typing;
      return (
        Rect.fromLTWH(_margin + left, top, math.max(0, width - left), height),
        Rect.fromLTWH(_margin, row, width, _navigation),
        Rect.fromLTWH(
          _margin - (keys + _margin) * (1 - typing),
          top,
          keys,
          height,
        ),
      );
    }
    // Close to the screen's edges: every key is wider for it.
    const edge = 6.0;
    final wide = size.width - 2 * edge;
    final room = size.height - top - _navigation - _gap - 2 * _margin;
    final keys = lerpDouble(
      InputDeckKeyboard.heightFor(wide, room * 0.6),
      math.min(room, wide * 0.9),
      alone,
    )!;
    final row =
        size.height - _margin - _navigation - (keys + _gap - edge) * typing;
    return (
      Rect.fromLTRB(
        _margin,
        top,
        size.width - _margin,
        math.max(top, row - _gap),
      ),
      Rect.fromLTWH(_margin, row, width, _navigation),
      Rect.fromLTWH(
        edge,
        size.height - (keys + _gap - edge) * typing - edge * (2 * typing - 1),
        wide,
        keys,
      ),
    );
  }

  Widget _pad(Size size, List<TouchpadBarItem> items) {
    final settings = ref.watch(
      shellSettingsProvider.select((s) => s.inputDeck),
    );
    final surface = RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          InputDeckTouchpad(bridge: _bridge, settings: settings),
          Align(
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: androidDuration(200),
              child: _pointer
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: TouchpadPointerCard(
                          settings: settings,
                          onChanged: ref
                              .read(shellSettingsProvider.notifier)
                              .setInputDeck,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
    // Too low for both beside an upright keyboard, the touchpad stays whole.
    final touchpad = LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          Expanded(child: surface),
          if (box.maxHeight >= 180) ...[
            const SizedBox(height: _gap),
            TouchpadButtons(bridge: _bridge),
          ],
        ],
      ),
    );
    final navigation = _NavigationRow(
      typing: _typing,
      padHidden: _padHidden,
      onKeyboard: () => _type(!_typing),
      onPad: () => _hidePad(!_padHidden),
    );
    final keyboard = RepaintBoundary(child: InputDeckKeyboard(bridge: _bridge));
    return AnimatedBuilder(
      animation: Listenable.merge([_keyboard, _alone]),
      builder: (context, _) {
        final (pad, row, keys) = _places(size, _keyboard.value, _alone.value);
        final padShown = _alone.value < 1;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: _margin,
              right: _margin,
              top: _gap,
              child: TouchpadBar(items: items, onEdit: () => _edit(true)),
            ),
            // Gone, not just unseen: a finger on it then lets go.
            if (padShown)
              Positioned.fromRect(
                rect: pad,
                child: IgnorePointer(
                  ignoring: _padHidden,
                  child: Opacity(opacity: 1 - _alone.value, child: touchpad),
                ),
              ),
            Positioned.fromRect(rect: row, child: navigation),
            // Leaving, it lets go of every key still held.
            if (_keyboard.value > 0)
              Positioned.fromRect(rect: keys, child: keyboard),
          ],
        );
      },
    );
  }
}

class _NavigationRow extends ConsumerWidget {
  const _NavigationRow({
    required this.typing,
    required this.padHidden,
    required this.onKeyboard,
    required this.onPad,
  });

  final bool typing;
  final bool padHidden;
  final VoidCallback onKeyboard;
  final VoidCallback onPad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final desk = ref.read(deskServicesProvider);
    void recents() {
      final monitor = ref
          .read(sceneDisplayLayoutProvider(ShellPart.desk))
          ?.mainOutput
          ?.monitorId;
      if (monitor != null) desk.current?.toggleOverview(monitor);
    }

    return SizedBox(
      height: 56,
      child: Row(
        children: [
          for (final (icon, label, onTap) in [
            (
              Icons.arrow_back_ios_new_rounded,
              l10n.touchpadBack,
              () => desk.current?.navigateBack(),
            ),
            (
              Icons.circle_outlined,
              l10n.touchpadHome,
              () => desk.current?.toggleDesktop(),
            ),
            (Icons.crop_square_rounded, l10n.touchpadRecents, recents),
          ]) ...[
            Expanded(
              child: DeckButton(
                label: label,
                height: 56,
                onTap: onTap,
                child: Center(child: Icon(icon, size: 20)),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (typing) ...[
            DeckButton(
              label: padHidden ? l10n.touchpadShow : l10n.touchpadHide,
              width: 72,
              height: 56,
              active: !padHidden,
              onTap: onPad,
              child: Icon(
                padHidden
                    ? Icons.touch_app_outlined
                    : Icons.do_not_touch_rounded,
              ),
            ),
            const SizedBox(width: 8),
          ],
          DeckButton(
            label: l10n.touchpadKeyboard,
            width: 72,
            height: 56,
            active: typing,
            onTap: onKeyboard,
            child: Icon(
              typing ? Icons.keyboard_hide_rounded : Icons.keyboard_rounded,
            ),
          ),
        ],
      ),
    );
  }
}
