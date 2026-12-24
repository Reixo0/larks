import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/startup_environment.dart';

import 'package:larks_sdk/system.dart';

import '../models/shell_clock_info.dart';
import '../models/shell_power_status.dart';
import '../models/system_telemetry.dart';
import '../services/battery_service.dart';
import '../services/cpu_usage_service.dart';
import '../services/gpu_usage_service.dart';
import '../services/power_status_service.dart';
import 'system_telemetry_model.dart';

export '../models/system_telemetry.dart';

final batteryServiceProvider = Provider<BatteryService>((ref) {
  return const BatteryService();
});

/// Fires when a charger is plugged in or out: UPower's `OnBattery` changes
/// within a few tens of milliseconds of the kernel's power supply event.
/// Without UPower it never fires and the battery falls back to its poll.
final powerSourceChangesProvider = Provider<Stream<void>>((ref) {
  final bus = DBusClient.system();
  ref.onDispose(() => unawaited(bus.close()));
  final upower = DBusRemoteObject(
    bus,
    name: 'org.freedesktop.UPower',
    path: DBusObjectPath('/org/freedesktop/UPower'),
  );
  return upower.propertiesChanged
      .where(
        (signal) =>
            signal.propertiesInterface == 'org.freedesktop.UPower' &&
            signal.changedProperties.containsKey('OnBattery'),
      )
      .map<void>((_) {})
      .handleError((Object _) {});
});

final clockLocaleProvider = Provider<String>((ref) {
  return ShellClockInfo.localeFromEnvironment(
    ref.watch(startupEnvironmentProvider).values,
  );
});

/// Emits immediately and then exactly at minute boundaries. Every clock in the
/// shell renders only `HH:mm`, so a per-second rebuild would be invisible work.
///
/// A new time zone shows at once rather than at the next minute.
final clockProvider = StreamProvider<DateTime>((ref) {
  final clock = MinuteClock(ref.watch(timeZoneChangesProvider));
  ref.onDispose(clock.close);
  return clock.stream;
});

/// Fires when timedated sets another time zone.
final timeZoneChangesProvider = Provider<Stream<void>>((ref) {
  final bus = DBusClient.system();
  ref.onDispose(() => unawaited(bus.close()));
  // Not `DBusRemoteObject.propertiesChanged`: timedated leaves the bus when
  // idle, and the match must hold for whoever owns the name next.
  return DBusSignalStream(
        bus,
        path: DBusObjectPath('/org/freedesktop/timedate1'),
        interface: 'org.freedesktop.DBus.Properties',
        name: 'PropertiesChanged',
        signature: DBusSignature('sa{sv}as'),
      )
      .where((signal) => signal.values[1].asStringVariantDict().containsKey('Timezone'))
      .map<void>((_) {})
      .handleError((Object _) {});
});

/// The time now, again at every minute and whenever [changes] fires.
class MinuteClock {
  MinuteClock(Stream<void> changes) {
    _changes = changes.listen((_) => _tick());
    _tick();
  }

  final _times = StreamController<DateTime>();
  late final StreamSubscription<void> _changes;
  Timer? _next;

  Stream<DateTime> get stream => _times.stream;

  void _tick() {
    _next?.cancel();
    final now = DateTime.now();
    _times.add(now);
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    final delay = nextMinute.difference(DateTime.now());
    _next = Timer(
      delay.isNegative ? const Duration(milliseconds: 20) : delay,
      _tick,
    );
  }

  void close() {
    _next?.cancel();
    unawaited(_changes.cancel());
    unawaited(_times.close());
  }
}

final batteryProvider = NotifierProvider<BatteryController, BatteryStatus>(
  BatteryController.new,
  isAutoDispose: true,
);

final _systemTelemetryProvider =
    NotifierProvider<SystemTelemetryController, SystemTelemetrySnapshot>(
      SystemTelemetryController.new,
      isAutoDispose: true,
    );

final powerStatusProvider = Provider<ShellPowerStatus>(
  (ref) => ref.watch(
    _systemTelemetryProvider.select((telemetry) => telemetry.power),
  ),
  isAutoDispose: true,
);

/// Shell power state with battery capacity/state sourced exclusively from the
/// standard Linux power-supply interface. Protocol and thermal metadata remain
/// available from the optional extended status source.
final effectivePowerStatusProvider = Provider<ShellPowerStatus>((ref) {
  return ref
      .watch(powerStatusProvider)
      .withStandardBattery(ref.watch(batteryProvider));
}, isAutoDispose: true);

/// Aggregate CPU load plus a short history window for the bar sparkline.
final cpuUsageProvider = Provider<LoadSeries>(
  (ref) =>
      ref.watch(_systemTelemetryProvider.select((telemetry) => telemetry.cpu)),
  isAutoDispose: true,
);

/// Per-GPU load series for every autodetected GPU, in stable order.
final gpuUsageProvider = Provider<List<GpuLoad>>(
  (ref) =>
      ref.watch(_systemTelemetryProvider.select((telemetry) => telemetry.gpus)),
  isAutoDispose: true,
);

/// False while every output is powered off: larksd then reports Flutter's
/// `hidden` lifecycle. Nobody can see a sample taken in that state.
final _outputsVisibleProvider = NotifierProvider<_OutputsVisible, bool>(
  _OutputsVisible.new,
);

class _OutputsVisible extends Notifier<bool> {
  @override
  bool build() {
    final listener = AppLifecycleListener(
      onStateChange: (lifecycle) => state = _visible(lifecycle),
    );
    ref.onDispose(listener.dispose);
    return _visible(WidgetsBinding.instance.lifecycleState);
  }

  static bool _visible(AppLifecycleState? lifecycle) =>
      lifecycle == null ||
      lifecycle == AppLifecycleState.resumed ||
      lifecycle == AppLifecycleState.inactive;
}

mixin _PeriodicRefresh<StateT> on Notifier<StateT> {
  int _refreshGeneration = 0;
  bool _refreshing = false;
  void Function()? _runNow;

  /// Refreshes now instead of waiting for the next tick, under the same
  /// rules as the timer: nothing while hidden or already refreshing.
  void refreshNow() => _runNow?.call();

  void startPeriodicRefresh(
    Duration interval,
    Future<void> Function(int generation) refresh,
  ) {
    final generation = ++_refreshGeneration;
    _refreshing = false;

    var listened = true;
    var visible = ref.read(_outputsVisibleProvider);

    Future<void> run() async {
      if (!isRefreshActive(generation) ||
          _refreshing ||
          !listened ||
          !visible) {
        return;
      }
      _refreshing = true;
      try {
        await refresh(generation);
      } finally {
        if (generation == _refreshGeneration) {
          _refreshing = false;
        }
      }
    }

    _runNow = () => unawaited(run());

    Timer? timer;
    // Sample only while someone can see the result: a provider whose every
    // listener is hidden (TickerMode off) is paused, and powered-off outputs
    // hide everything. Catch up at once when either ends.
    void update() {
      if (!isRefreshActive(generation) || !listened || !visible) {
        timer?.cancel();
        timer = null;
      } else if (timer == null) {
        timer = Timer.periodic(interval, (_) => unawaited(run()));
        unawaited(run());
      }
    }

    scheduleMicrotask(update);
    ref.listen<bool>(_outputsVisibleProvider, (_, next) {
      visible = next;
      update();
    });
    ref.onCancel(() {
      listened = false;
      update();
    });
    ref.onResume(() {
      listened = true;
      update();
    });
    ref.onDispose(() {
      timer?.cancel();
      if (generation == _refreshGeneration) {
        _refreshGeneration++;
        _refreshing = false;
      }
    });
  }

  bool isRefreshActive(int generation) =>
      ref.mounted && generation == _refreshGeneration;
}

/// Polls the battery on a fixed interval, and re-reads it at once when a
/// charger is plugged in or out.
class BatteryController extends Notifier<BatteryStatus>
    with _PeriodicRefresh<BatteryStatus> {
  @override
  BatteryStatus build() {
    _service = ref.watch(batteryServiceProvider);
    startPeriodicRefresh(_interval, _refresh);
    final followUps = <Timer>[];
    final changes = ref.watch(powerSourceChangesProvider).listen((_) {
      for (final timer in followUps) {
        timer.cancel();
      }
      followUps
        ..clear()
        ..addAll(
          _powerSourceFollowUps.map((delay) => Timer(delay, refreshNow)),
        );
      refreshNow();
    });
    ref.onDispose(() {
      unawaited(changes.cancel());
      for (final timer in followUps) {
        timer.cancel();
      }
    });
    return BatteryStatus.unknown;
  }

  static const Duration _interval = Duration(seconds: 15);

  /// The charger's online state changes first; the battery's own status
  /// follows up to about a second later on some chargers (measured 1.1 s on
  /// the NX809J), so read again after it has settled.
  static const List<Duration> _powerSourceFollowUps = [
    Duration(milliseconds: 1500),
    Duration(seconds: 4),
  ];

  late BatteryService _service;

  Future<void> _refresh(int generation) async {
    final status = await _service.read();
    if (isRefreshActive(generation) && status != state) {
      state = status;
    }
  }
}

/// Samples CPU, GPU, and extended power status on one shared cadence.
///
/// All reads start together and the immutable snapshot is published once, so
/// consumers retain fine-grained selectors without three independent timers
/// or three scheduler bursts landing around the same frame.
class SystemTelemetryController extends Notifier<SystemTelemetrySnapshot>
    with _PeriodicRefresh<SystemTelemetrySnapshot> {
  @override
  SystemTelemetrySnapshot build() {
    _cpuService = ref.watch(cpuUsageServiceProvider);
    _gpuService = ref.watch(gpuUsageServiceProvider);
    _powerService = ref.watch(powerStatusServiceProvider);
    _model = SystemTelemetryModel();
    startPeriodicRefresh(_interval, _refresh);
    return const SystemTelemetrySnapshot();
  }

  static const Duration _interval = Duration(seconds: 2);

  late CpuUsageService _cpuService;
  late GpuUsageService _gpuService;
  late PowerStatusService _powerService;
  late SystemTelemetryModel _model;

  Future<void> _refresh(int generation) async {
    final (cpuSample, gpuSamples, powerStatus) = await (
      _cpuService.read().onError((_, _) => null),
      _gpuService.read().onError((_, _) => const <GpuSample>[]),
      _powerService.read().onError((_, _) => ShellPowerStatus.unknown),
    ).wait;
    if (!isRefreshActive(generation)) {
      return;
    }

    final next = _model.update(
      state,
      cpuSample: cpuSample,
      gpuSamples: gpuSamples,
      powerStatus: powerStatus,
    );
    if (!identical(next, state)) state = next;
  }
}
