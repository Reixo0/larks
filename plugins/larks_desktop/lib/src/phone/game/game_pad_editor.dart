import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../core/state/game_pad_touches.dart';
import '../../core/state/game_session.dart';
import '../shade/quick_settings_dialogs.dart' show QsDialogButton;
import '../shade/quick_settings_panel.dart' show PixelShadeViewport;
import '../shade/torch_strength_dialog.dart' show M3LevelSlider;
import '../theme/phone_scheme.dart';
import 'game_choices.dart';
import 'game_pad_face.dart';

/// Whether the controller's layout is being changed.
final gamePadEditorProvider = NotifierProvider<GamePadEditorController, bool>(
  GamePadEditorController.new,
);

class GamePadEditorController extends Notifier<bool> {
  @override
  bool build() => false;

  void open(String game) {
    if (state) return;
    state = true;
    ref
        .read(shellPopupControllerProvider.notifier)
        .show(
          keyName: 'game-pad-editor',
          debugLabel: 'Controller layout',
          dismissPolicy: ShellDismissPolicy.none,
          transitionDuration: const Duration(milliseconds: 150),
          barrierColor: const Color(0x66000000),
          builder: (_, handle) =>
              GamePadEditor(game: game, onClosed: handle.close),
        );
  }

  void closed() => state = false;
}

/// The controls over the game, to drag where they are wanted, and a card for
/// the one chosen.
class GamePadEditor extends ConsumerStatefulWidget {
  const GamePadEditor({super.key, required this.game, required this.onClosed});

  final String game;
  final VoidCallback onClosed;

  @override
  ConsumerState<GamePadEditor> createState() => _GamePadEditorState();
}

class _GamePadEditorState extends ConsumerState<GamePadEditor> {
  static const double _cardWidth = 300;
  static const double _smallWidth = 176;

  /// For [dispose], which may not read providers.
  late final _editor = ref.read(gamePadEditorProvider.notifier);
  late GamePad _pad = ref.read(gameLibraryProvider).pad(widget.game);

  int? _chosen;
  bool _adding = false;

  /// A control follows a finger: the card is not in its way.
  bool _dragging = false;
  final _area = GlobalKey();

  /// From the middle of the control that is dragged to the finger.
  Offset _grip = Offset.zero;

  /// The card's top left corner, once it was moved.
  Offset? _card;

  /// From that corner to the finger that drags it.
  Offset _cardGrip = Offset.zero;

  /// Only the card's head shows.
  bool _small = false;

  @override
  void initState() {
    super.initState();
    _editor;
    // It ended, or another app came to the front.
    ref.listenManual(gameInFrontProvider, (_, game) {
      if (game?.id != widget.game) widget.onClosed();
    });
  }

  @override
  void dispose() {
    scheduleMicrotask(_editor.closed);
    super.dispose();
  }

  Offset _local(Offset global) =>
      (_area.currentContext!.findRenderObject()! as RenderBox).globalToLocal(
        global,
      );

  void _set(List<PadControl> controls, bool wide) =>
      setState(() => _pad = _pad.withControls(controls, wide: wide));

  void _change(int at, PadControl control, bool wide) => _set([
    for (final (each, old) in _pad.controls(wide: wide).indexed)
      each == at ? control : old,
  ], wide);

  /// Without the controller itself, only the triggers' places are there.
  bool _shows(PadControl control) => _pad.on || control.kind == PadKind.touch;

  void _add(PadControl control, bool wide) {
    final controls = _pad.controls(wide: wide);
    if (controls.length >= GamePad.most) return;
    Haptic.click.play();
    _set([...controls, control], wide);
    setState(() {
      _chosen = controls.length;
      _adding = false;
    });
  }

  void _drag(int at, Offset global, Size area, bool wide) {
    final controls = _pad.controls(wide: wide);
    if (at >= controls.length) return;
    final to = _local(global) - _grip;
    final snapped = padSnapped(
      (x: to.dx, y: to.dy),
      [
        for (final (each, other) in controls.indexed)
          if (each != at && _shows(other))
            padMiddle(other, area.width, area.height),
      ],
    );
    final before = padMiddle(controls[at], area.width, area.height);
    final moved = controls[at].copyWith(
      x: snapped.x / area.width,
      y: snapped.y / area.height,
    );
    // It says when it comes in line with another.
    final now = padMiddle(moved, area.width, area.height);
    if (snapped.x != to.dx && now.x != before.x ||
        snapped.y != to.dy && now.y != before.y) {
      Haptic.tick.play();
    }
    _change(at, moved, wide);
  }

  void _save() {
    Haptic.click.play();
    // What the panel holds stays: only the layouts are this one's.
    final store = ref.read(gameLibraryProvider.notifier);
    final now = ref.read(gameLibraryProvider).pad(widget.game);
    store.setPad(
      widget.game,
      now.copyWith(landscape: _pad.landscape, portrait: _pad.portrait),
    );
    widget.onClosed();
  }

  @override
  Widget build(BuildContext context) => PixelShadeViewport(
    child: LayoutBuilder(
      key: _area,
      builder: (context, box) {
        final area = box.biggest;
        final wide = area.width > area.height;
        final controls = _pad.controls(wide: wide);
        // The phone was turned: the other layout may have fewer.
        final chosen = (_chosen ?? controls.length) < controls.length
            ? _chosen
            : null;
        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() {
                _chosen = null;
                _adding = false;
              }),
            ),
            for (final (at, control) in controls.indexed)
              if (control.floating && _shows(control))
                _areaOf(control, area, chosen == at),
            for (final (at, control) in controls.indexed)
              if (_shows(control))
                _handle(at, control, area, wide, chosen == at),
            if (chosen != null && controls[chosen].floating)
              _areaCorner(chosen, controls[chosen], area, wide),
            _placedCard(area, wide, controls, chosen),
          ],
        );
      },
    ),
  );

  Widget _handle(int at, PadControl control, Size area, bool wide, bool on) {
    final middle = padMiddle(control, area.width, area.height);
    final (:w, :h) = control.extent;
    final scheme = phoneSchemeOf(context);
    return Positioned(
      left: middle.x - w / 2 - 4,
      top: middle.y - h / 2 - 4,
      width: w + 8,
      height: h + 8,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptic.tick.play();
          setState(() {
            _chosen = at;
            _adding = false;
          });
        },
        onPanDown: (drag) =>
            _grip = _local(drag.globalPosition) - Offset(middle.x, middle.y),
        onPanStart: (_) => setState(() {
          _dragging = true;
          _chosen = at;
          _adding = false;
        }),
        onPanUpdate: (drag) => _drag(at, drag.globalPosition, area, wide),
        onPanEnd: (_) => setState(() => _dragging = false),
        onPanCancel: () {
          if (_dragging) setState(() => _dragging = false);
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: on ? scheme.primary.withValues(alpha: 0.25) : null,
            border: Border.all(
              width: on ? 2 : 1,
              color: on ? scheme.primary : const Color(0x59ffffff),
            ),
          ),
          child: Center(
            child: PadFace(
              control: control,
              labels: _pad.labels,
              // Never too faint to be found here.
              opacity: math.max(0.7, _pad.opacity),
            ),
          ),
        ),
      ),
    );
  }

  Rect _areaRect(PadControl control, Size area) {
    final middle = padMiddle(control, area.width, area.height);
    final (:w, :h) = control.reach;
    return Rect.fromCenter(
      center: Offset(middle.x, middle.y),
      width: w,
      height: h,
    ).intersect(
      Rect.fromLTRB(
        0,
        PadTouches.edge,
        area.width,
        area.height - PadTouches.edge,
      ),
    );
  }

  /// Where a floating stick takes the finger.
  Widget _areaOf(PadControl control, Size area, bool on) {
    final scheme = phoneSchemeOf(context);
    return Positioned.fromRect(
      rect: _areaRect(control, area),
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: (on ? scheme.primary : const Color(0xffffffff)).withValues(
              alpha: 0.08,
            ),
            border: Border.all(
              color: on ? scheme.primary : const Color(0x59ffffff),
            ),
          ),
        ),
      ),
    );
  }

  /// The corner that makes the area larger: the one towards the middle of
  /// the screen, which is never off it.
  Widget _areaCorner(int at, PadControl control, Size area, bool wide) {
    final middle = padMiddle(control, area.width, area.height);
    final rect = _areaRect(control, area);
    final corner = Offset(
      middle.x < area.width / 2 ? rect.right : rect.left,
      middle.y < area.height / 2 ? rect.bottom : rect.top,
    );
    return Positioned(
      left: corner.dx - 24,
      top: corner.dy - 24,
      width: 48,
      height: 48,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: (drag) => _grip = _local(drag.globalPosition) - corner,
        onPanStart: (_) => setState(() => _dragging = true),
        onPanUpdate: (drag) {
          final to = _local(drag.globalPosition) - _grip;
          _change(
            at,
            control.copyWith(
              areaW: math.max(1, (to.dx - middle.x).abs() * 2),
              areaH: math.max(1, (to.dy - middle.y).abs() * 2),
            ),
            wide,
          );
        },
        onPanEnd: (_) => setState(() => _dragging = false),
        onPanCancel: () {
          if (_dragging) setState(() => _dragging = false);
        },
        child: Center(
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: phoneSchemeOf(context).primary,
            ),
            child: Icon(
              Icons.open_in_full_rounded,
              size: 14,
              color: phoneSchemeOf(context).onPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _placedCard(
    Size area,
    bool wide,
    List<PadControl> controls,
    int? chosen,
  ) {
    final full = math.min<double>(_cardWidth, area.width - 16);
    final width = _small ? math.min<double>(_smallWidth, full) : full;
    final at = _card ?? Offset((area.width - full) / 2, wide ? 72 : 56);
    // Held on the screen by its head, with room under it for the rest.
    final double left = at.dx.clamp(8.0, math.max(8.0, area.width - width - 8));
    final double top = at.dy.clamp(
      8.0,
      math.max(8.0, area.height - (_small ? 56 : 140)),
    );
    final scheme = phoneSchemeOf(context);
    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        ignoring: _dragging,
        child: AnimatedOpacity(
          opacity: _dragging ? 0.15 : 1,
          duration: const Duration(milliseconds: 150),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: area.height - top - 8),
            child: GestureDetector(
              // Between its buttons it is no way to the controls behind.
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: width,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: scheme.surfaceContainer,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Haptic.click.play();
                        setState(() => _small = !_small);
                      },
                      // By where the finger is: more than one step may come
                      // before the card is drawn again.
                      onPanDown: (drag) => _cardGrip =
                          _local(drag.globalPosition) - Offset(left, top),
                      onPanUpdate: (drag) => setState(
                        () => _card = _local(drag.globalPosition) - _cardGrip,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.drag_indicator_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _title(controls, chosen),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  height: 1.3,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                            Icon(
                              _small
                                  ? Icons.expand_more_rounded
                                  : Icons.expand_less_rounded,
                              size: 20,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!_small)
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          child: DefaultTextStyle.merge(
                            style: TextStyle(color: scheme.onSurface),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _adding
                                  ? _toAdd(wide)
                                  : chosen != null
                                  ? _forOne(chosen, controls[chosen], wide)
                                  : _forAll(wide),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _title(List<PadControl> controls, int? chosen) {
    final l10n = context.l10n;
    if (_adding) return l10n.gamePadAdd;
    if (chosen == null) return l10n.gamePadLayout;
    final control = controls[chosen];
    return switch (control.kind) {
      PadKind.dpad => l10n.gamePadDpad,
      PadKind.touchpad => l10n.gamePadTouchpad,
      PadKind.areas => l10n.gamePadAreas,
      PadKind.touch => _touchName(control.right),
      PadKind.stick =>
        control.right ? l10n.gamePadRightStick : l10n.gamePadLeftStick,
      PadKind.button => [
        for (final each in control.buttons) padButtonName(each, _pad.labels),
      ].join(' + '),
    };
  }

  String _touchName(bool right) =>
      right ? context.l10n.gamePadTouchRight : context.l10n.gamePadTouchLeft;

  Widget _buttons(
    List<({String label, bool filled, VoidCallback onTap})> all,
  ) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final each in all)
          // It is as wide as it may be otherwise.
          IntrinsicWidth(
            child: QsDialogButton(
              label: each.label,
              onTap: each.onTap,
              filled: each.filled,
            ),
          ),
      ],
    ),
  );

  List<Widget> _forAll(bool wide) {
    final l10n = context.l10n;
    return [
      GameNote(_pad.on ? l10n.gamePadLayoutHint : l10n.gamePadTouchHint),
      _buttons([
        (
          label: l10n.gamePadAdd,
          filled: false,
          onTap: () => setState(() => _adding = true),
        ),
        if (_pad.on)
          (
            label: l10n.gamePadReset,
            filled: false,
            onTap: () {
              Haptic.click.play();
              _set([
                ...wide ? padLandscape : padPortrait,
                for (final each in _pad.controls(wide: wide))
                  if (each.kind == PadKind.touch) each,
              ], wide);
            },
          ),
        (label: l10n.gamePadCancel, filled: false, onTap: widget.onClosed),
        (label: l10n.gamePadSave, filled: true, onTap: _save),
      ]),
    ];
  }

  List<Widget> _toAdd(bool wide) {
    final l10n = context.l10n;
    return [
      GamePills(
        title: l10n.gamePadAddHint,
        pills: [
          for (final right in const [false, true])
            (
              label: _touchName(right),
              on: false,
              onTap: () => _add(
                PadControl.touch(right: right, x: right ? 0.6 : 0.4, y: 0.5),
                wide,
              ),
            ),
          if (_pad.on) ...[
            (
              label: l10n.gamePadDpad,
              on: false,
              onTap: () => _add(const PadControl.dpad(x: 0.5, y: 0.5), wide),
            ),
            (
              label: l10n.gamePadLeftStick,
              on: false,
              onTap: () => _add(const PadControl.stick(x: 0.5, y: 0.5), wide),
            ),
            (
              label: l10n.gamePadRightStick,
              on: false,
              onTap: () => _add(
                const PadControl.stick(right: true, x: 0.5, y: 0.5),
                wide,
              ),
            ),
            (
              label: l10n.gamePadTouchpad,
              on: false,
              onTap: () =>
                  _add(const PadControl.touchpad(x: 0.5, y: 0.5), wide),
            ),
            (
              label: l10n.gamePadAreas,
              on: false,
              onTap: () => _add(const PadControl.areas(x: 0.5, y: 0.5), wide),
            ),
            for (final button in PadButton.values)
              (
                label: _addName(button),
                on: false,
                onTap: () =>
                    _add(PadControl.button({button}, x: 0.5, y: 0.5), wide),
              ),
          ],
        ],
      ),
      _buttons([
        (
          label: l10n.gamePadCancel,
          filled: false,
          onTap: () => setState(() => _adding = false),
        ),
      ]),
    ];
  }

  /// What a button is called among the things to add, where the short names
  /// of the ones that click a stick or the touchpad say too little.
  String _addName(PadButton button) {
    final name = padButtonName(button, _pad.labels);
    return switch (button) {
      PadButton.l3 || PadButton.r3 => context.l10n.gamePadStickClick(name),
      PadButton.touchpad => context.l10n.gamePadTouchpadClick,
      _ => name,
    };
  }

  List<Widget> _forOne(int at, PadControl control, bool wide) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    return [
      if (control.kind != PadKind.touch)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Row(
            children: [
              Text(l10n.gamePadSize, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 16),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: M3LevelSlider(
                    value: (control.size * 100).round(),
                    min: (PadControl.minSize * 100).round(),
                    max: (PadControl.maxSize * 100).round(),
                    scheme: scheme,
                    label: (value) => '$value%',
                    onChanged: (value) =>
                        _change(at, control.copyWith(size: value / 100), wide),
                    onEnd: () {},
                  ),
                ),
              ),
            ],
          ),
        ),
      _buttons([
        (
          label: l10n.gamePadRemove,
          filled: false,
          onTap: () {
            Haptic.click.play();
            _set([
              for (final (each, one) in _pad.controls(wide: wide).indexed)
                if (each != at) one,
            ], wide);
            setState(() => _chosen = null);
          },
        ),
        (
          label: l10n.gamePadCopy,
          filled: false,
          onTap: () => _add(
            control.copyWith(x: control.x + 0.04, y: control.y - 0.06),
            wide,
          ),
        ),
        (
          label: l10n.quickSettingsDone,
          filled: true,
          onTap: () => setState(() => _chosen = null),
        ),
      ]),
      if (control.kind == PadKind.stick)
        GamePills(
          title: l10n.gamePadStickIs,
          pills: [
            for (final right in const [false, true])
              (
                label: right ? l10n.gamePadRightStick : l10n.gamePadLeftStick,
                on: control.right == right,
                onTap: () => _change(at, control.copyWith(right: right), wide),
              ),
            (
              label: l10n.gamePadFloating,
              on: control.floating,
              onTap: () => _change(
                at,
                control.copyWith(floating: !control.floating),
                wide,
              ),
            ),
            (
              label: l10n.gamePadFollows,
              on: control.follows,
              onTap: () => _change(
                at,
                control.copyWith(follows: !control.follows),
                wide,
              ),
            ),
            (
              label: l10n.gamePadClick,
              on: control.click,
              onTap: () =>
                  _change(at, control.copyWith(click: !control.click), wide),
            ),
          ],
        ),
      if (control.floating) GameNote(l10n.gamePadAreaHint),
      if (control.kind == PadKind.areas) GameNote(l10n.gamePadAreasHint),
      if (control.kind == PadKind.touch) GameNote(l10n.gamePadTouchHint),
      if (control.kind == PadKind.touchpad)
        GamePills(
          title: l10n.gamePadBehaviour,
          pills: [
            (
              label: l10n.gamePadClick,
              on: control.click,
              onTap: () =>
                  _change(at, control.copyWith(click: !control.click), wide),
            ),
          ],
        ),
      if (control.kind == PadKind.button) ...[
        GamePills(
          title: l10n.gamePadPresses,
          pills: [
            for (final button in PadButton.values)
              (
                label: padButtonName(button, _pad.labels),
                on: control.buttons.contains(button),
                onTap: () {
                  final next = {...control.buttons};
                  // The last one stays: a button presses something.
                  if (!next.remove(button)) {
                    next.add(button);
                  } else if (next.isEmpty) {
                    return;
                  }
                  _change(at, control.copyWith(buttons: next), wide);
                },
              ),
          ],
        ),
        GamePills(
          title: l10n.gamePadBehaviour,
          pills: [
            (
              label: l10n.gamePadLatch,
              on: control.latch,
              onTap: () =>
                  _change(at, control.copyWith(latch: !control.latch), wide),
            ),
          ],
        ),
      ],
    ];
  }
}
