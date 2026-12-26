import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' show ColorScheme, IconData, Icons;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart' show appLauncherProvider;
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:larks_flutter_sdk/rendering.dart' show AppIconImage;

import '../../core/motion/android_motion.dart';
import '../../core/output/phone_desk.dart';
import '../../core/state/adaptive_brightness.dart';
import '../../core/state/cooling.dart';
import '../../core/state/game_limits.dart';
import '../../core/state/game_session.dart';
import '../../core/state/steam_runs.dart';
import '../../core/state/game_stats.dart';
import '../../core/state/quick_settings.dart';
import '../../core/state/reference_shell_controller.dart';
import '../shade/edge_stretch.dart';
import '../shade/qs_tile_icons.dart';
import '../shade/qs_tile_layout.dart';
import '../shade/qs_tile_places.dart';
import '../shade/quick_settings_dialogs.dart';
import '../shade/quick_settings_editor.dart';
import '../shade/quick_settings_panel.dart';
import '../shade/quick_settings_tiles.dart';
import '../shade/shade_launch.dart' show openPhoneSettingsFromShade;
import '../theme/phone_scheme.dart';
import 'game_menu_link.dart';
import 'game_panel.dart';
import 'game_pad_editor.dart' show gamePadEditorProvider;
import 'game_pad_panel.dart';
import 'game_graphics_panel.dart';
import 'game_performance_panel.dart';
import 'game_stats_panel.dart';
import 'game_tile_face.dart';
import 'game_tile_layout.dart';
import 'glide_box.dart';

/// Whether the game menu is up, and how to end it.
final gameMenuProvider = NotifierProvider<GameMenuController, bool>(
  GameMenuController.new,
);

class GameMenuController extends Notifier<bool> {
  @override
  bool build() => false;

  void open() {
    if (state || ref.read(gameInFrontProvider) == null) return;
    state = true;
    Haptic.click.play();
    ref
        .read(shellPopupControllerProvider.notifier)
        .show(
          keyName: 'game-menu',
          debugLabel: 'Game menu',
          // It slides and dims by itself.
          dismissPolicy: ShellDismissPolicy.none,
          transitionDuration: Duration.zero,
          barrierColor: const Color(0x00000000),
          builder: (_, handle) => GameMenu(onClosed: handle.close),
        );
  }

  /// Slides it away; the menu listens.
  void close() => state = false;
}

/// The menu over a game, sliding in from the handle's side: quick settings'
/// sliders, and tiles the owner arranges as there. Quit, Return to Steam,
/// pictures and this game's settings (EvolutionX's Game Space ones), for
/// touch, a controller and a keyboard alike.
class GameMenu extends ConsumerStatefulWidget {
  const GameMenu({super.key, required this.onClosed});

  final VoidCallback onClosed;

  @override
  ConsumerState<GameMenu> createState() => _GameMenuState();
}

/// One of the menu's tiles as it is now.
class _GameTile {
  const _GameTile(
    this.id,
    this.icon,
    this.title,
    this.run, {
    this.category = QsTileCategory.game,
    this.subtitle,
    this.svg,
    this.active = false,
    this.enabled = true,
    this.shown = true,
    this.hold,
  });

  final String id;
  final IconData icon;
  final String title;
  final VoidCallback run;
  final QsTileCategory category;
  final String? subtitle;
  final String? svg;
  final bool active;
  final bool enabled;

  /// Not now, though it keeps its place: Steam's, while Steam is not open.
  final bool shown;

  /// Switches it, where [run] opens a panel.
  final VoidCallback? hold;

  Widget build() => GameTileFace(
    icon: icon,
    svg: svg,
    title: title,
    state: subtitle,
    active: active,
    enabled: enabled,
    onTap: run,
    onHold: hold,
  );
}

class _GameMenuState extends ConsumerState<GameMenu>
    with TickerProviderStateMixin {
  static const double _width = 360;
  static const double _margin = 8;

  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _shown = CurvedAnimation(
    parent: _slide,
    curve: AndroidInterpolators.fastOutSlowIn,
    reverseCurve: AndroidInterpolators.fastOutSlowIn.flipped,
  );
  late final GameMenuLink _link = GameMenuLink(_key, _slideBy);
  final _keys = <String, GlobalKey>{};

  /// Quick settings' panel over the menu, when one is open.
  final _panel = GlobalKey<GamePanelState>();

  /// For [dispose], which may not read providers.
  late final GameMenuController _menu = ref.read(gameMenuProvider.notifier);

  /// Kept while the menu slides away after its game went.
  late Game _game;

  /// The side it comes from, and how far down the handle is.
  late final GameHandle _handle = ref.read(gameLibraryProvider).handle;

  /// What the grid shows, and where.
  List<_GameTile> _tiles = const <_GameTile>[];
  List<TilePlace> _places = const <TilePlace>[];
  bool _editing = false;

  /// What a controller or keyboard is on, a tile or a slider; nothing until
  /// one is used.
  String? _selected;
  static const _sliders = ['slider:brightness', 'slider:volume'];

  /// The tile to go back to from the sliders.
  String? _tileBefore;
  final _ring = GlideControl();

  /// How far out the right stick is, and the slider it moves meanwhile.
  double _push = 0;
  QsSlide? _held;
  double _heldAt = 0;
  Duration _heldLast = Duration.zero;
  late final Ticker _holding = createTicker(_moveHeld);
  bool _quitAsked = false;

  /// A controller or keyboard is pressing the tile, not a finger.
  bool _padded = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _game = ref.read(gameInFrontProvider)!;
    _menu;
    _handle;
    unawaited(_link.open());
    unawaited(_slide.forward());
    ref.listenManual(gameMenuProvider, (_, open) {
      if (!open) _leave();
    });
    // Another app came to the front, or the game ended.
    ref.listenManual(gameInFrontProvider, (_, game) {
      if (game?.id != _game.id) _leave();
    });
  }

  @override
  void dispose() {
    _link.close();
    _holding.dispose();
    if (_held case final held?) {
      final at = _heldAt;
      scheduleMicrotask(() => held.end(at));
    }
    _ring.dispose();
    _slide.dispose();
    // Taken away with every other popup as the phone locks.
    if (!_leaving) scheduleMicrotask(_menu.close);
    super.dispose();
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    _letSliderGo();
    // The controllers go back to the game now, not after the animation.
    _link.close();
    _panel.currentState?.close();
    scheduleMicrotask(() {
      _menu.close();
    });
    _slide.reverse().whenComplete(() {
      if (mounted) widget.onClosed();
    });
  }

  QsSlide? _slideOf(String? id) => switch (id) {
    'slider:brightness' => qsBrightnessSlide(context, ref),
    'slider:volume' => qsVolumeSlide(ref),
    _ => null,
  };

  void _slideBy(double push) {
    if (!mounted) return;
    _push = push;
    if (push == 0 || _leaving || _editing || _panel.currentState != null) {
      _letSliderGo();
      return;
    }
    if (_held != null) return;
    final slide = _slideOf(_selected);
    if (slide == null) return;
    slide.begin();
    _held = slide;
    _heldAt = slide.value;
    _heldLast = Duration.zero;
    unawaited(_holding.start());
  }

  /// Slowly near the middle, for the last few steps; from end to end in a
  /// little over a second.
  void _moveHeld(Duration elapsed) {
    final seconds = (elapsed - _heldLast).inMicroseconds / 1e6;
    _heldLast = elapsed;
    final by = _push * math.sqrt(_push.abs()) * 0.8 * seconds;
    final next = (_heldAt + by).clamp(0.0, 1.0);
    if (next == _heldAt) return;
    if (next == 0 || next == 1) Haptic.tick.play();
    _heldAt = next;
    _held?.change(next);
  }

  void _letSliderGo() {
    final held = _held;
    if (held == null) return;
    _held = null;
    _holding.stop();
    held.end(_heldAt);
  }

  /// A step with the D-pad or a key.
  void _stepSlider(double by) {
    if (_held != null) return;
    final slide = _slideOf(_selected);
    if (slide == null) return;
    final next = (slide.value + by).clamp(0.0, 1.0);
    if (next == slide.value) return;
    Haptic.tick.play();
    slide.begin();
    slide.change(next);
    slide.end(next);
  }

  void _sliderKey(GameMenuKey key) {
    final at = _sliders.indexOf(_selected!);
    switch (key) {
      case GameMenuKey.up:
        if (at > 0) _select(_sliders[at - 1]);
      case GameMenuKey.down:
        if (at < _sliders.length - 1) {
          _select(_sliders[at + 1]);
        } else if (_tiles.isNotEmpty) {
          _select(
            _tiles.any((tile) => tile.id == _tileBefore)
                ? _tileBefore!
                : _tiles.first.id,
          );
        }
      case GameMenuKey.left:
        _stepSlider(-0.05);
      case GameMenuKey.right:
        _stepSlider(0.05);
      case GameMenuKey.accept:
        // The button beside it.
        final qs = ref.read(shellSettingsProvider).quickSettings;
        if (at == 1 && qs.showRingerMode) {
          Haptic.switchToggle.play();
          nextRingerMode(ref);
        } else if (at == 0 &&
            qs.autoBrightnessButton &&
            ref.read(adaptiveBrightnessProvider).available) {
          Haptic.switchToggle.play();
          ref.read(adaptiveBrightnessProvider.notifier).toggle();
        }
      case GameMenuKey.back:
        break;
    }
  }

  void _back() => _editing ? setState(() => _editing = false) : _leave();

  void _key(GameMenuKey key) {
    if (!mounted || _leaving) return;
    if (_panel.currentState case final panel?) {
      panel.key(key);
      return;
    }
    if (key == GameMenuKey.back) {
      _back();
      return;
    }
    if (_editing) return;
    if (_sliders.contains(_selected)) {
      _sliderKey(key);
      return;
    }
    if (_tiles.isEmpty) return;
    final at = _tiles.indexWhere((tile) => tile.id == _selected);
    if (at < 0) {
      _select(_tiles.first.id);
      return;
    }
    void go({int dx = 0, int dy = 0}) {
      final next = tileToward(_places, at, dx: dx, dy: dy);
      if (next == at && dy < 0) {
        _tileBefore = _tiles[at].id;
        _select(_sliders.last);
      } else {
        _select(_tiles[next].id);
      }
    }

    switch (key) {
      case GameMenuKey.up:
        go(dy: -1);
      case GameMenuKey.down:
        go(dy: 1);
      case GameMenuKey.left:
        go(dx: -1);
      case GameMenuKey.right:
        go(dx: 1);
      case GameMenuKey.accept:
        if (!_tiles[at].enabled) return;
        Haptic.switchToggle.play();
        _padded = true;
        _tiles[at].run();
        _padded = false;
      case GameMenuKey.back:
        break;
    }
  }

  /// Quick settings' own panel, grown out of tile [id].
  void _open(
    String id,
    void Function(
      WidgetRef ref, {
      required Rect origin,
      required ValueChanged<String> openPage,
      QsPanelWrap? wrap,
    })
    show,
  ) {
    final box = _keys[id]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final ringed = _padded;
    show(
      ref,
      origin: MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset((box.size.width - GameTileFace.circle) / 2, 0) &
            const Size.square(GameTileFace.circle),
      ),
      openPage: (page) {
        unawaited(openPhoneSettingsFromShade(ref, page));
        _leave();
      },
      wrap: (close, panel) => GamePanel(
        key: _panel,
        onClose: close.call,
        ringed: ringed,
        child: panel,
      ),
    );
  }

  void _select(String id) {
    if (_selected == id) return;
    Haptic.tick.play();
    _letSliderGo();
    setState(() {
      _selected = id;
      if (id != 'quit') _quitAsked = false;
    });
    _ring.go();
    // The stick is out already.
    if (_push != 0) _slideBy(_push);
    final shown = _keys[id]?.currentContext;
    if (shown != null) {
      unawaited(
        Scrollable.ensureVisible(
          shown,
          alignment: 0.5,
          duration: const Duration(milliseconds: 150),
        ),
      );
    }
  }

  void _quit() {
    if (!_quitAsked) {
      setState(() => _quitAsked = true);
      return;
    }
    Haptic.heavyClick.play();
    final window = _window();
    if (_game.kind == GameKind.android) unawaited(_stopAndroid(_game.id));
    if (window != null) {
      ref.read(referenceShellProvider.notifier).closeWindow(window);
    }
    _leave();
  }

  /// Closes the game and opens it again: it draws at the resolution it starts
  /// with.
  void _restart() {
    final game = _game;
    Haptic.heavyClick.play();
    if (game.kind == GameKind.steam) {
      final shell = ref.read(referenceShellProvider.notifier);
      final window = _window();
      final runs = ref.container.listen(steamRunsProvider, (_, _) {});
      _leave();
      if (window != null) shell.closeWindow(window);
      unawaited(_reopenSteamGame(game.id, runs));
      return;
    }
    final appId = _window()?.appId;
    final app = appId == null ? null : ref.read(appOfWindowProvider(appId));
    final launcher = ref.read(appLauncherProvider);
    _leave();
    unawaited(() async {
      await _stopAndroid(game.id);
      // As home opens it: Android wants to know which of its screens.
      if (app != null) await launcher.launch(app);
    }());
  }

  /// Steam starts a game only once it has seen it end. One that asks to save
  /// first is left alone.
  static Future<void> _reopenSteamGame(
    String id,
    ProviderSubscription<SteamRuns> runs,
  ) async {
    try {
      // Long enough for a window to go, where the log says nothing.
      await Future<void>.delayed(const Duration(seconds: 3));
      for (var waited = 3; runs.read().games.containsKey(id); waited++) {
        if (waited > 30) return;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      await Process.start('steam', [
        'steam://rungameid/${id.substring('steam_app_'.length)}',
      ], mode: ProcessStartMode.detached);
    } on ProcessException {
      // It is closed, and opens from Steam as ever.
    } finally {
      runs.close();
    }
  }

  LarksWindow? _window() => ref
      .read(referenceShellProvider)
      .windows
      .where((window) => window.objectId == _game.windowObjectId)
      .firstOrNull;

  /// Closing its window leaves an Android app running.
  static Future<void> _stopAndroid(String package) async {
    try {
      final socket = await Socket.connect(
        InternetAddress(
          '/run/larksdroid/control.sock',
          type: InternetAddressType.unix,
        ),
        0,
        timeout: const Duration(seconds: 1),
      );
      socket.write(
        jsonEncode({
          'command': 'application_action',
          'package': package,
          'user': 0,
          'action': 'stop',
        }),
      );
      await socket.flush();
      await socket.close();
      // It answers once the app is stopped.
      await socket.drain<void>().timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
      socket.destroy();
    } on Object {
      // Its window closes all the same.
    }
  }

  void _set(GameProfile profile) =>
      ref.read(gameLibraryProvider.notifier).setProfile(_game.id, profile);

  /// Every tile there is, for the grid and the editor.
  List<_GameTile> _catalog() {
    final l10n = context.l10n;
    final profile = ref.watch(
      gameLibraryProvider.select((library) => library.profile(_game.id)),
    );
    final pad = ref.watch(
      gameLibraryProvider.select((library) => library.pad(_game.id)),
    );
    // Nowhere to return to from Steam itself.
    final steam = isSteamItself(_game.id)
        ? null
        : ref.watch(
            referenceShellProvider.select(
              (s) => s.windows
                  .where((w) => w.isUserApp && isSteamItself(w.appId))
                  .firstOrNull,
            ),
          );
    final recording = ref.watch(screenRecordingProvider);
    final recorder = ref.read(screenRecordingProvider.notifier);
    final quiet = ref.watch(
      desktopNotificationsProvider.select((state) => state.doNotDisturb),
    );
    final ready =
        ref.watch(shellSettingsSyncStatusProvider).phase ==
        ShellSettingsSyncPhase.ready;
    final (nightLight, extraDim) = ref.watch(
      shellSettingsProvider.select(
        (s) => (s.display.nightLight, s.display.extraDim),
      ),
    );
    final settings = ref.read(shellSettingsProvider.notifier);
    final rotation = ref.watch(rotationLockProvider);
    final cooling = ref.watch(coolingProvider);
    final network = ref.watch(networkConnectivityProvider);
    final wifi = network.snapshot;
    final bluetooth = ref.watch(bluetoothProvider);
    final busyRecording = recording.recording || recording.countingDown;
    const modes = GameNotifications.values;

    return <_GameTile>[
      _GameTile(
        'quit',
        Icons.close_rounded,
        l10n.gameMenuQuit,
        _quit,
        subtitle: _quitAsked ? l10n.gameMenuQuitConfirm : null,
        active: _quitAsked,
      ),
      _GameTile('steam', Icons.sports_esports_rounded, l10n.gameMenuSteam, () {
        if (steam == null) return;
        ref.read(referenceShellProvider.notifier).focusWindow(steam);
        _leave();
      }, shown: steam != null),
      _GameTile(
        'picture',
        Icons.screenshot_rounded,
        l10n.gameMenuScreenshot,
        () {
          _leave();
          // Out of the picture first.
          unawaited(ref.read(quickSettingsProvider.notifier).takeScreenshot());
        },
      ),
      if (recording.available)
        _GameTile(
          'record',
          busyRecording ? Icons.stop_circle_rounded : Icons.videocam_rounded,
          busyRecording ? l10n.gameMenuRecordStop : l10n.gameMenuRecord,
          () {
            busyRecording
                ? recorder.stop()
                : recorder.startWithOptions(recording.options);
            _leave();
          },
          active: busyRecording,
        ),
      _GameTile(
        'notifications',
        switch (profile.notifications) {
          GameNotifications.headsUp => Icons.notifications_rounded,
          GameNotifications.danmaku => Icons.short_text_rounded,
          GameNotifications.silent => Icons.notifications_off_rounded,
        },
        l10n.gameMenuNotifications,
        () => _set(
          profile.copyWith(
            notifications:
                modes[(profile.notifications.index + 1) % modes.length],
          ),
        ),
        subtitle: switch (profile.notifications) {
          GameNotifications.headsUp => l10n.gameMenuNotificationsPopUp,
          GameNotifications.danmaku => l10n.gameMenuNotificationsText,
          GameNotifications.silent => l10n.gameMenuNotificationsNone,
        },
        active: profile.notifications != GameNotifications.headsUp,
      ),
      _GameTile(
        'brightness',
        Icons.brightness_auto_rounded,
        l10n.gameMenuBrightness,
        () =>
            _set(profile.copyWith(steadyBrightness: !profile.steadyBrightness)),
        subtitle: profile.steadyBrightness
            ? l10n.gameMenuBrightnessSteady
            : l10n.gameMenuBrightnessAdaptive,
        active: profile.steadyBrightness,
      ),
      _GameTile(
        'awake',
        Icons.coffee_rounded,
        l10n.gameMenuAwake,
        () => _set(profile.copyWith(keepAwake: !profile.keepAwake)),
        active: profile.keepAwake,
      ),
      _GameTile(
        'performance',
        gamePerformanceIcon(profile.performance),
        l10n.gameMenuPerformance,
        () => _open(
          'performance',
          (ref, {required origin, required openPage, wrap}) =>
              showGamePerformancePanel(
                ref,
                game: _game.id,
                origin: origin,
                wrap: wrap!,
              ),
        ),
        subtitle: gamePerformanceName(l10n, profile.performance),
        active: profile.performance != GamePerformance.balanced,
      ),
      _GameTile(
        'graphics',
        Icons.photo_size_select_large_rounded,
        l10n.gameMenuGraphics,
        () => _open(
          'graphics',
          (ref, {required origin, required openPage, wrap}) =>
              showGameGraphicsPanel(
                ref,
                game: _game,
                origin: origin,
                onRestart: _restart,
                wrap: wrap!,
              ),
        ),
        subtitle: isSteamItself(_game.id)
            ? l10n.gameGraphicsNotSteam
            : gameGraphicsName(l10n, profile.graphics),
        active: !isSteamItself(_game.id) && profile.graphics.limited,
        enabled: !isSteamItself(_game.id),
      ),
      _GameTile(
        'overlay',
        Icons.monitor_heart_rounded,
        l10n.gameMenuOverlay,
        () => _open(
          'overlay',
          (ref, {required origin, required openPage, wrap}) =>
              showGameStatsPanel(
                ref,
                game: _game.id,
                origin: origin,
                wrap: wrap!,
              ),
        ),
        subtitle: gameStatsName(l10n, profile.stats),
        active: profile.stats != GameStatsLevel.off,
      ),
      _GameTile(
        'pad',
        Icons.sports_esports_rounded,
        l10n.gameMenuPad,
        () => _open(
          'pad',
          (ref, {required origin, required openPage, wrap}) => showGamePadPanel(
            ref,
            game: _game.id,
            origin: origin,
            onEdit: () {
              ref.read(gamePadEditorProvider.notifier).open(_game.id);
              _leave();
            },
            wrap: wrap!,
          ),
        ),
        hold: () => ref
            .read(gameLibraryProvider.notifier)
            .setPad(_game.id, pad.copyWith(on: !pad.on)),
        subtitle: pad.on
            ? l10n.gamePadOn
            : pad.used
            ? l10n.gamePadTriggersOnly
            : l10n.gamePadOff,
        active: pad.used,
      ),
      _GameTile(
        'silent',
        Icons.do_not_disturb_on_rounded,
        l10n.quickSettingsDoNotDisturb,
        ref.read(desktopNotificationsProvider.notifier).toggleDoNotDisturb,
        category: QsTileCategory.utilities,
        svg: quiet ? QsTileIcons.dndOn : QsTileIcons.dndOff,
        active: quiet,
        enabled: ready,
      ),
      for (final part in CoolingPart.values)
        if (cooling.auto(part) case final auto?)
          _GameTile(
            part == CoolingPart.fan ? 'fan' : 'cooling',
            part == CoolingPart.fan
                ? Icons.toys_rounded
                : Icons.water_drop_rounded,
            part == CoolingPart.fan
                ? l10n.quickSettingsCoolingFan
                : l10n.quickSettingsLiquidCooling,
            () => unawaited(ref.read(coolingProvider.notifier).toggle(part)),
            category: QsTileCategory.utilities,
            svg: part == CoolingPart.fan
                ? QsTileIcons.fan
                : QsTileIcons.liquidCooling,
            active: auto && !cooling.gameMode,
            enabled: !cooling.gameMode,
          ),
      if (rotation.supported)
        _GameTile(
          'rotation',
          Icons.screen_rotation_rounded,
          l10n.quickSettingsAutoRotate,
          () => unawaited(ref.read(rotationLockProvider.notifier).toggle()),
          category: QsTileCategory.display,
          svg: QsTileIcons.autoRotate,
          active: !rotation.locked,
          enabled: !rotation.busy,
        ),
      _GameTile(
        'night_light',
        Icons.nightlight_round,
        l10n.quickSettingsNightLight,
        () => settings.setNightLight(!nightLight),
        category: QsTileCategory.display,
        active: nightLight,
        enabled: ready,
      ),
      _GameTile(
        'extra_dim',
        Icons.brightness_low_rounded,
        l10n.quickSettingsExtraDim,
        () => settings.setExtraDim(!extraDim),
        category: QsTileCategory.display,
        active: extraDim,
        enabled: ready,
      ),
      _GameTile(
        'wifi',
        Icons.wifi_rounded,
        l10n.commonWifi,
        () => _open('wifi', showInternetPanel),
        hold: ref.read(networkConnectivityProvider.notifier).toggleWireless,
        category: QsTileCategory.connectivity,
        svg: wifi.wirelessEnabled ? QsTileIcons.wifiOn : QsTileIcons.wifiOff,
        active: wifi.wirelessEnabled && wifi.wifiDeviceAvailable,
        enabled:
            !network.initializing &&
            wifi.serviceAvailable &&
            wifi.wifiDeviceAvailable &&
            wifi.wirelessHardwareEnabled &&
            wifi.radioPermission != NetworkPermission.denied &&
            !network.radioChanging,
      ),
      _GameTile(
        'bluetooth',
        Icons.bluetooth_rounded,
        l10n.commonBluetooth,
        () => _open('bluetooth', showBluetoothPanel),
        hold: ref.read(bluetoothProvider.notifier).togglePower,
        category: QsTileCategory.connectivity,
        svg: bluetooth.powered
            ? QsTileIcons.bluetoothOn
            : QsTileIcons.bluetoothOff,
        active: bluetooth.powered && bluetooth.available,
        enabled:
            !bluetooth.initializing &&
            bluetooth.serviceAvailable &&
            bluetooth.available &&
            !bluetooth.powerChanging,
      ),
    ];
  }

  /// Around the selected tile's icon, or the slider.
  RRect? _outline(RenderBox within) {
    final id = _selected;
    final box = _keys[id]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    const circle = GameTileFace.circle;
    final slider = _sliders.contains(id);
    final place = MatrixUtils.transformRect(
      box.getTransformTo(within),
      slider
          ? Offset.zero & box.size
          : Offset((box.size.width - circle) / 2, 0) &
                const Size.square(circle),
    ).inflate(4);
    return RRect.fromRectAndRadius(
      place,
      Radius.circular(place.shortestSide / 2),
    );
  }

  Widget _grid(List<QsTileSlot> slots, double width) {
    final rects = tileRects(slots, width, height: GameTileFace.height);
    return SizedBox(
      height: rects.isEmpty ? 0 : rects.last.bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (at, rect) in rects.indexed)
            Positioned.fromRect(
              key: _keys.putIfAbsent(_tiles[at].id, GlobalKey.new),
              rect: rect,
              child: _tiles[at].build(),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final catalog = _catalog();
    final byId = {for (final tile in catalog) tile.id: tile};
    final slots = [
      for (final slot in ref.watch(gameTileLayoutProvider))
        if (byId[slot.id]?.shown ?? false) QsTileSlot(slot.id),
    ];
    _tiles = [for (final slot in slots) byId[slot.id]!];
    _places = placeTiles(slots.map((slot) => slot.wide));
    final app = ref.watch(gameAppProvider);
    final canvas = Offset.zero & MediaQuery.sizeOf(context);
    final output = ref
        .watch(sceneDisplayLayoutProvider(ShellPart.of(context)))
        ?.mainOutput
        ?.logicalRect
        .intersect(canvas);
    final screen = output == null || output.isEmpty ? canvas : output;
    final side = _handle.right ? 1.0 : -1.0;

    Widget panel(BoxConstraints box) {
      final width = math.min(_width, box.maxWidth - 2 * _margin);
      return Container(
        width: width,
        height: _editing ? box.maxHeight - 2 * _margin : null,
        margin: const EdgeInsets.all(_margin),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          color: scheme.surfaceContainer,
        ),
        child: _editing
            // Clear of nothing here: the panel is off the screen's edges.
            ? MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeBottom: true,
                child: QsTileEditor(
                  layout: gameTileLayoutProvider,
                  onStop: _back,
                  tileHeight: GameTileFace.height,
                  face: (spec) => GameTileFace(
                    icon: spec.icon,
                    svg: spec.iconSvg,
                    title: spec.label,
                  ),
                  catalog: [
                    for (final tile in catalog)
                      QsTileSpec(
                        id: tile.id,
                        category: tile.category,
                        icon: tile.icon,
                        iconSvg: tile.svg,
                        label: tile.title,
                        build: (_) => tile.build(),
                      ),
                  ],
                ),
              )
            : GlideBox(
                control: _ring,
                target: _outline,
                color: scheme.onSurface,
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (_) {
                    _ring.follow();
                    return false;
                  },
                  child: EdgeStretch(
                    child: SingleChildScrollView(
                      physics: stretchingScroll,
                      padding: const EdgeInsets.all(PixelQs.margin),
                      child: RedrawnWhole(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _Header(
                              scheme: scheme,
                              icon: app?.iconPath,
                              name: app?.name ?? _window()?.title ?? '',
                              onEdit: () => setState(() {
                                _editing = true;
                                _selected = null;
                                _quitAsked = false;
                              }),
                            ),
                            QsBrightness(
                              key: _keys.putIfAbsent(
                                _sliders[0],
                                GlobalKey.new,
                              ),
                              dense: true,
                            ),
                            const SizedBox(height: 4),
                            QsVolume(
                              key: _keys.putIfAbsent(
                                _sliders[1],
                                GlobalKey.new,
                              ),
                              dense: true,
                            ),
                            const SizedBox(height: 16),
                            _grid(slots, width - 2 * PixelQs.margin),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      );
    }

    return CallbackShortcuts(
      bindings: gameMenuShortcuts(_key),
      child: Focus(
        autofocus: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _leave,
              child: FadeTransition(
                opacity: _shown,
                // The game stays in sight.
                child: const ColoredBox(color: Color(0x1f000000)),
              ),
            ),
            Positioned.fromRect(
              rect: screen,
              child: PixelShadeViewport(
                child: LayoutBuilder(
                  builder: (context, box) => Align(
                    alignment: Alignment(side, _handle.y * 2 - 1),
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(side * 1.1, 0),
                        end: Offset.zero,
                      ).animate(_shown),
                      child: GestureDetector(
                        onHorizontalDragEnd: _editing
                            ? null
                            : (drag) {
                                if ((drag.primaryVelocity ?? 0) * side > 300) {
                                  _leave();
                                }
                              },
                        child: panel(box),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({
    required this.scheme,
    required this.icon,
    required this.name,
    required this.onEdit,
  });

  final ColorScheme scheme;
  final String? icon;
  final String name;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final stats = ref.watch(gameStatsProvider);
    final battery = ref.watch(
      effectivePowerStatusProvider.select((power) => power.capacity),
    );
    final time = localizedClockIs24Hour(context)
        ? '${now.hour}:${now.minute.toString().padLeft(2, '0')}'
        : '${(now.hour + 11) % 12 + 1}:${now.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 0, 12),
      child: Row(
        children: [
          SizedBox.square(dimension: 40, child: AppIconImage(iconPath: icon)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    height: 24 / 18,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface,
                  ),
                ),
                // As EvolutionX's: how warm it is and what it takes.
                Text(
                  [
                    if (stats.skinCelsius case final skin?) '$skin °C',
                    if (stats.watts case final watts?)
                      '${watts.toStringAsFixed(1)} W',
                    if (stats.fps case final fps?) '$fps FPS',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            battery == null ? time : '$time · $battery%',
            style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
          ),
          Semantics(
            button: true,
            label: context.l10n.qsEditTiles,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Haptic.click.play();
                onEdit();
              },
              child: SizedBox.square(
                dimension: 48,
                child: Icon(
                  Icons.edit_rounded,
                  size: 20,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
