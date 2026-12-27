import 'dart:async';

import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, DragStartBehavior;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_desktop/src/core/gestures/hold_detector.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../../core/motion/android_motion.dart' show AndroidInterpolators;
import '../../core/state/game_limits.dart';
import '../../core/state/game_performance.dart' show gamePerformanceProvider;
import '../../core/state/game_session.dart';
import '../../core/state/reference_shell_controller.dart';
import '../shade/quick_settings_panel.dart' show PixelShadeViewport;
import 'game_menu.dart';
import 'game_pad_editor.dart' show gamePadEditorProvider;
import 'game_pad_link.dart';
import 'game_pad_overlay.dart';
import 'game_trigger_touches.dart';
import 'game_stats_overlay.dart';

/// What the phone does around the game in front: the handle that opens its
/// menu, what controllers ask for, the screen that stays on, and
/// notifications as text crossing the top.
class GameLayer extends ConsumerStatefulWidget {
  const GameLayer({super.key});

  @override
  ConsumerState<GameLayer> createState() => _GameLayerState();
}

class _GameLayerState extends ConsumerState<GameLayer> {
  late final StreamSubscription<LarksShellActionEvent> _shellActions;

  @override
  void initState() {
    super.initState();
    final bridge = ref.read(larksBridgeProvider);
    _shellActions = bridge.shellActions.listen((event) {
      final request = switch (event.action) {
        LarksShellAction.gameGuide => GamePadRequest.guide,
        LarksShellAction.gameMenu => GamePadRequest.guideB,
        _ => null,
      };
      if (request == null) return;
      final menu = ref.read(gameMenuProvider.notifier);
      switch (gameMenuStep(
        request,
        game: ref.read(gameInFrontProvider),
        open: ref.read(gameMenuProvider),
        locked: ref.read(referenceShellProvider).lockLayerVisible,
      )) {
        case GameMenuStep.open:
          menu.open();
        case GameMenuStep.close:
          menu.close();
        case GameMenuStep.nothing:
          break;
      }
    });
    // It holds the profile of the game in front, as long as it is listened to.
    ref.listenManual(gamePerformanceProvider, (_, _) {});
    ref.listenManual(gamePadLinkProvider, (_, _) {});
    ref.listenManual(
      gameWindowLimitsProvider,
      (_, limits) => bridge.setGameLimits(limits),
      fireImmediately: true,
    );
    // At once too: a shell that was killed may have left it held.
    ref.listenManual(
      gameProfileProvider.select((profile) => profile?.keepAwake ?? false),
      (_, awake) => bridge.holdDisplayOn(awake),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    unawaited(_shellActions.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = ref.watch(gameInFrontProvider);
    if (game == null) return const SizedBox.shrink();
    final covered =
        ref.watch(gameMenuProvider) ||
        ref.watch(gamePadEditorProvider) ||
        ref.watch(referenceShellProvider.select((s) => s.quickSettingsEngaged));
    final barHidden = ref.watch(
      referenceShellProvider.select((s) => s.statusBarHidden),
    );
    final look = ref.watch(gameStatsLookProvider);
    // One line along the top, which text would cross.
    final lined =
        look.line &&
        ref.watch(
          gameLibraryProvider.select((l) => (l.statsSpot?.y ?? 0) < 0.1),
        );
    final link = ref.watch(gamePadLinkProvider);
    final pad = ref.watch(gamePadNowProvider(game.id));
    final turned = ref.watch(
      displayLayoutProvider.select((l) => l?.mainOutput?.transform.index ?? 0),
    );
    // Clear of the status bar where the game leaves it up.
    final top = barHidden ? 8.0 : 40.0;
    final moving = ref.read(referenceShellProvider.notifier).deck.presenting;
    // The game's own stays with its picture, not with the screen.
    Widget resting(Widget child) => ValueListenableBuilder(
      valueListenable: moving,
      builder: (context, moving, child) =>
          Offstage(offstage: moving, child: child),
      child: child,
    );
    return PixelShadeViewport(
      child: Stack(
        children: [
          if (look.items.isNotEmpty)
            Positioned.fill(
              top: top,
              left: 12,
              right: 12,
              bottom: 28,
              child: resting(GameStatsOverlay(look: look)),
            ),
          Positioned(
            top: lined ? top + 26 : top,
            left: 0,
            right: 0,
            child: const _Danmaku(),
          ),
          if (!covered && link != null && pad.on)
            Positioned.fill(
              // While the deck moves the game, the controller is on its card.
              child: ValueListenableBuilder(
                valueListenable: moving,
                builder: (context, moving, _) => moving
                    ? const SizedBox.shrink()
                    : GamePadOverlay(pad: pad, link: link),
              ),
            ),
          if (!covered && link != null && pad.used)
            Positioned.fill(
              child: ValueListenableBuilder(
                valueListenable: moving,
                builder: (context, moving, _) => moving
                    ? const SizedBox.shrink()
                    : GameTriggerTouches(
                        pad: pad,
                        link: link,
                        transform: turned,
                      ),
              ),
            ),
          if (!covered)
            Positioned.fill(
              child: resting(_Handle(key: ValueKey(game.windowObjectId))),
            ),
        ],
      ),
    );
  }
}

/// The handle that opens the menu, as EvolutionX's: a dark tab on either
/// edge with an arrow inwards, all but clear while it is left alone. Held, it follows the finger to another place.
class _Handle extends ConsumerStatefulWidget {
  const _Handle({super.key});

  @override
  ConsumerState<_Handle> createState() => _HandleState();
}

class _HandleState extends ConsumerState<_Handle> {
  static const _shownFor = Duration(seconds: 3);

  /// Less than the 8 dp of the Back strip under it, which hears the same
  /// touch and would take the pull.
  static const _slop = DeviceGestureSettings(touchSlop: 6);
  static const double _pull = 16;

  /// What takes touches, and how near the top and bottom it goes: clear of
  /// the status bar and the gesture bar.
  static const _touch = Size(28, 80);
  static const double _top = 24;
  static const double _bottom = 40;

  final _area = GlobalKey();
  bool _shown = true;
  double _pulled = 0;
  Timer? _hide;

  /// Its middle, while it follows the finger.
  Offset? _held;

  @override
  void initState() {
    super.initState();
    _hideLater();
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _hideLater() {
    _hide?.cancel();
    _hide = Timer(_shownFor, () {
      if (mounted && _held == null) setState(() => _shown = false);
    });
  }

  void _touched() {
    _pulled = 0;
    if (!_shown) setState(() => _shown = true);
    _hideLater();
  }

  void _open() => ref.read(gameMenuProvider.notifier).open();

  Offset? _local(Offset global) {
    final area = _area.currentContext?.findRenderObject();
    return area is RenderBox ? area.globalToLocal(global) : null;
  }

  void _hold(Offset global) {
    final at = _local(global);
    if (at != null) setState(() => _held = at);
  }

  void _drop(Size area) {
    final held = _held;
    if (held == null) return;
    final way = area.height - _top - _bottom - _touch.height;
    ref
        .read(gameLibraryProvider.notifier)
        .setHandle(
          GameHandle.dropped(
            held.dx / area.width,
            way <= 0 ? 0 : (held.dy - _touch.height / 2 - _top) / way,
          ),
        );
    Haptic.click.play();
    setState(() => _held = null);
    _hideLater();
  }

  @override
  Widget build(BuildContext context) {
    final handle = ref.watch(gameLibraryProvider.select((l) => l.handle));
    return LayoutBuilder(
      key: _area,
      builder: (context, box) {
        final area = box.biggest;
        final held = _held;
        final way = area.height - _top - _bottom - _touch.height;
        final rest = Offset(
          handle.right ? area.width - _touch.width : 0,
          _top + (way <= 0 ? 0 : way * handle.y),
        );
        final at = held == null ? rest : held - _touch.center(Offset.zero);
        final inward = handle.right ? -1 : 1;
        return Stack(
          children: [
            AnimatedPositioned(
              duration: held == null
                  ? const Duration(milliseconds: 250)
                  : Duration.zero,
              curve: AndroidInterpolators.fastOutSlowIn,
              left: at.dx,
              top: at.dy,
              width: _touch.width,
              height: _touch.height,
              child: ShellInputRegion(
                debugLabel: 'Game menu handle',
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(gestureSettings: _slop),
                  child: HoldDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onTapDown: (_) => _touched(),
                    onTap: _open,
                    onHorizontalDragDown: (_) => _touched(),
                    onHorizontalDragUpdate: (drag) {
                      final before = _pulled;
                      _pulled += (drag.primaryDelta ?? 0) * inward;
                      if (before < _pull && _pulled >= _pull) _open();
                    },
                    // A tap that slid a little.
                    onHorizontalDragEnd: (_) {
                      if (_pulled.abs() < _pull) _open();
                    },
                    onLongPressStart: (press) {
                      Haptic.heavyClick.play();
                      _hold(press.globalPosition);
                    },
                    onLongPressMoveUpdate: (press) =>
                        _hold(press.globalPosition),
                    onLongPressEnd: (_) => _drop(area),
                    onLongPressCancel: () => _drop(area),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 150),
                      alignment: held != null
                          ? Alignment.center
                          : handle.right
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: AnimatedOpacity(
                        opacity: held != null
                            ? 1
                            : _shown
                            ? 0.95
                            : 0.2,
                        duration: const Duration(milliseconds: 300),
                        child: AnimatedScale(
                          scale: held == null ? 1 : 1.25,
                          duration: const Duration(milliseconds: 150),
                          child: _Tab(right: handle.right, free: held != null),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.right, required this.free});

  final bool right;

  /// Off the edge, in the finger: round all over.
  final bool free;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(10);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 14,
      height: 36,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.horizontal(
          left: right || free ? round : Radius.zero,
          right: !right || free ? round : Radius.zero,
        ),
        color: const Color(0xff16151d),
        border: Border.all(color: const Color(0xff68676c)),
      ),
      child: OverflowBox(
        maxWidth: 16,
        maxHeight: 16,
        child: Icon(
          right ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
          size: 16,
          color: const Color(0xffe1e2e5),
        ),
      ),
    );
  }
}

/// Game Space's danmaku: each notification crosses the top once, as text.
class _Danmaku extends ConsumerStatefulWidget {
  const _Danmaku();

  @override
  ConsumerState<_Danmaku> createState() => _DanmakuState();
}

class _DanmakuState extends ConsumerState<_Danmaku>
    with SingleTickerProviderStateMixin {
  static const _waiting = 5;

  late final AnimationController _crossing = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );
  final _queue = <String>[];

  /// The state and time of what was shown, so an unchanged one is not again.
  final _seen = <int, String>{};
  String? _text;

  @override
  void initState() {
    super.initState();
    for (final old
        in ref.read(desktopNotificationsProvider).bannerNotifications) {
      _seen[old.id] = _line(old);
    }
    ref.listenManual(
      desktopNotificationsProvider.select((s) => s.bannerNotifications),
      (_, banners) {
        _seen.removeWhere((id, _) => !banners.any((one) => one.id == id));
        final profile = ref.read(gameProfileProvider);
        final policy = ref.read(shellSettingsProvider).notifications;
        for (final one in banners) {
          final line = _line(one);
          if (_seen[one.id] == line) continue;
          _seen[one.id] = line;
          if (profile?.notifications == GameNotifications.danmaku &&
              policy.popsUp(one) &&
              !popsUpOverGames(one)) {
            _queue.add(line);
            if (_queue.length > _waiting) _queue.removeAt(0);
          }
        }
        if (_text == null) _next();
      },
    );
  }

  static String _line(DesktopNotification one) => [
    for (final part in [one.appName, one.summary, one.body])
      if (part.trim().isNotEmpty) part.trim().replaceAll(RegExp(r'\s+'), ' '),
  ].join(' · ');

  void _next() {
    if (!mounted) return;
    setState(() => _text = _queue.isEmpty ? null : _queue.removeAt(0));
    if (_text != null) _crossing.forward(from: 0).whenComplete(_next);
  }

  @override
  void dispose() {
    _crossing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    if (text == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) => ClipRect(
          child: SizedBox(
            height: 28,
            child: AnimatedBuilder(
              animation: _crossing,
              builder: (context, line) => FractionalTranslation(
                // From just off the right edge until its end is off the left.
                translation: Offset(-_crossing.value, 0),
                child: Transform.translate(
                  offset: Offset(box.maxWidth * (1 - _crossing.value), 0),
                  child: line,
                ),
              ),
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: 0,
                maxWidth: double.infinity,
                child: RepaintBoundary(
                  child: Text(
                    text,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      color: Color(0xffffffff),
                      shadows: [
                        Shadow(blurRadius: 3, color: Color(0xe6000000)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calls, alarms and critical notifications show over a game in any mode.
bool popsUpOverGames(DesktopNotification notification) =>
    notification.urgency == DesktopNotificationUrgency.critical ||
    notification.call ||
    notification.ringingAlarm;
