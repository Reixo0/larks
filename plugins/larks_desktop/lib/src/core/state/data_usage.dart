import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart';
import 'package:larks_flutter_sdk/system_services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

/// EvolutionX's Quick settings footer data usage (qs_show_data_usage):
/// "791 MB used this week (network)" left of the page dots. Android reads
/// NetworkStats; Linux keeps no history, so Larks counts it itself: the
/// byte counters of Wi-Fi (`wlan*`) and mobile data (`rmnet_data*`,
/// `wwan*`) are sampled and each day's bytes kept per Wi-Fi network and for
/// mobile data in `$XDG_STATE_HOME/larks/data-usage.json`, with the last
/// counters and the boot id, so nothing is lost across restarts and reboots
/// (bytes moved while Larks is down go to the network current when it
/// comes back). Android's own bridges and the VPN run over these links and
/// are not counted twice.
///
/// As DataUsageQuery: on a connected Wi-Fi network it shows that network's
/// use, otherwise mobile data's when a SIM is in; since midnight (daily) or
/// the start of the locale's week (weekly).
class DataUsageState {
  const DataUsageState({
    this.show = false,
    this.weekly = true,
    this.bytes,
    this.wifi = false,
    this.network = '',
  });

  /// qs_show_data_usage.
  final bool show;

  /// qs_show_data_usage_window: 1 weekly, 0 daily.
  final bool weekly;

  /// Null: nothing to show (no Wi-Fi network and no SIM).
  final int? bytes;

  /// [bytes] are the Wi-Fi network's (else mobile data's).
  final bool wifi;

  /// The Wi-Fi network's name or the carrier; empty for the default label.
  final String network;

  @override
  bool operator ==(Object other) =>
      other is DataUsageState &&
      other.show == show &&
      other.weekly == weekly &&
      other.bytes == bytes &&
      other.wifi == wifi &&
      other.network == network;

  @override
  int get hashCode => Object.hash(show, weekly, bytes, wifi, network);
}

final dataUsageProvider = NotifierProvider<DataUsageController, DataUsageState>(
  DataUsageController.new,
);

class DataUsageController extends Notifier<DataUsageState> {
  static const Duration _period = Duration(seconds: 30);

  /// Writes the file at most this often (and on exit); the counters saved
  /// with the totals make an unsaved stretch count again next time.
  static const Duration _saveEvery = Duration(minutes: 2);
  static const int _keepDays = 40;

  /// Bytes per day ("yyyy-MM-dd") per key ("mobile", or "wifi:" and the network identity).
  final Map<String, Map<String, int>> _days = <String, Map<String, int>>{};

  /// Last rx+tx per interface, of boot [_boot].
  final Map<String, int> _counters = <String, int>{};
  String? _boot;
  DateTime _saved = DateTime.fromMillisecondsSinceEpoch(0);
  bool _dirty = false;
  Timer? _timer;

  /// The Wi-Fi network the last sample's bytes belong to.
  String? _wifiKey;

  @override
  DataUsageState build() {
    _load();
    final network = ref.read(networkConnectivityProvider).snapshot;
    _wifiKey = _keyOf(network.connectedNetwork);
    // A change of network: what moved until now was the old one's.
    ref.listen(networkConnectivityProvider, (previous, next) {
      final key = _keyOf(next.snapshot.connectedNetwork);
      if (key == _wifiKey) return;
      _sample();
      _wifiKey = key;
      _publish();
    });
    ref.listen(mobileNetworkProvider, (_, _) => _publish());
    ref.listen(
      shellSettingsProvider.select((s) => s.quickSettings),
      (_, _) => _publish(),
    );
    _timer = Timer.periodic(_period, (_) => refresh());
    ref.onDispose(() {
      _timer?.cancel();
      _sample();
      _save(force: true);
    });
    _sample();
    return _compute();
  }

  /// Samples now; the panel calls it when it opens.
  void refresh() {
    _sample();
    _save();
    _publish();
  }

  void _publish() {
    final next = _compute();
    if (next != state) state = next;
  }

  static String? _keyOf(WifiNetwork? network) =>
      network == null ? null : 'wifi:${network.identity}';

  void _sample() {
    final boot = _bootId();
    if (boot != _boot) {
      // A new boot: the counters started from zero.
      _counters.clear();
      _boot = boot;
      _dirty = true;
    }
    final now = <String, int>{};
    var wifi = 0;
    var mobile = 0;
    for (final (name, kind) in _interfaces()) {
      final total = _read(name);
      if (total == null) continue;
      now[name] = total;
      final last = _counters[name] ?? 0;
      // A smaller count: the interface was made again.
      final delta = total >= last ? total - last : total;
      if (kind == _Link.wifi) {
        wifi += delta;
      } else {
        mobile += delta;
      }
    }
    _counters
      ..clear()
      ..addAll(now);
    final day = _dayKey(DateTime.now());
    final bucket = _days.putIfAbsent(day, () => <String, int>{});
    // Wi-Fi bytes with no network joined are the hotspot's clients, which
    // Android counts on the upstream (mobile data).
    final wifiKey = _wifiKey;
    if (wifi > 0 && wifiKey != null) {
      bucket[wifiKey] = (bucket[wifiKey] ?? 0) + wifi;
      _dirty = true;
    }
    if (mobile > 0) {
      bucket['mobile'] = (bucket['mobile'] ?? 0) + mobile;
      _dirty = true;
    }
  }

  DataUsageState _compute() {
    final options = ref.read(shellSettingsProvider).quickSettings;
    final network = ref.read(networkConnectivityProvider).snapshot;
    final mobile = ref.read(mobileNetworkProvider).value;
    final connected = network.connectedNetwork;
    final from = options.dataUsageWeekly
        ? _weekStart(DateTime.now())
        : DateTime.now();
    if (connected != null) {
      return DataUsageState(
        show: options.dataUsage,
        weekly: options.dataUsageWeekly,
        bytes: _sum(_keyOf(connected)!, from),
        wifi: true,
        network: connected.ssid,
      );
    }
    final sim =
        mobile != null && mobile.simPresence == MobileSimPresence.present;
    return DataUsageState(
      show: options.dataUsage,
      weekly: options.dataUsageWeekly,
      bytes: sim ? _sum('mobile', from) : null,
      network: mobile?.operatorName.trim() ?? '',
    );
  }

  int _sum(String key, DateTime from) {
    final first = _dayKey(from);
    var total = 0;
    _days.forEach((day, bucket) {
      if (day.compareTo(first) >= 0) total += bucket[key] ?? 0;
    });
    return total;
  }

  /// The locale's first day of the week, at midnight (WeekFields).
  static DateTime _weekStart(DateTime now) {
    // intl: 0 is Monday.
    final first = DateFormat().dateSymbols.FIRSTDAYOFWEEK + 1;
    final back = (now.weekday - first) % 7;
    return DateTime(now.year, now.month, now.day - back);
  }

  static String _dayKey(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-'
      '${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  static Iterable<(String, _Link)> _interfaces() sync* {
    final List<FileSystemEntity> entries;
    try {
      entries = Directory('/sys/class/net').listSync();
    } on FileSystemException {
      return;
    }
    for (final entry in entries) {
      final name = entry.path.split('/').last;
      // The hotspot's own radio: its clients count on the upstream.
      if (name == 'ap0') continue;
      if (Directory('${entry.path}/wireless').existsSync() ||
          name.startsWith('wlan')) {
        yield (name, _Link.wifi);
      } else if (name.startsWith('rmnet_data') || name.startsWith('wwan')) {
        yield (name, _Link.mobile);
      }
    }
  }

  static int? _read(String name) {
    try {
      final base = '/sys/class/net/$name/statistics';
      return int.parse(File('$base/rx_bytes').readAsStringSync().trim()) +
          int.parse(File('$base/tx_bytes').readAsStringSync().trim());
    } on Object {
      return null;
    }
  }

  static String? _bootId() {
    try {
      return File('/proc/sys/kernel/random/boot_id').readAsStringSync().trim();
    } on FileSystemException {
      return null;
    }
  }

  static String? _home() => Platform.environment['HOME'];

  static File? _stateFile() {
    final env = Platform.environment;
    final base =
        env['XDG_STATE_HOME'] ??
        (_home() == null ? null : '${_home()}/.local/state');
    return base == null ? null : File('$base/larks/data-usage.json');
  }

  void _load() {
    try {
      final data = jsonDecode(_stateFile()!.readAsStringSync());
      if (data is! Map) return;
      final boot = data['boot'];
      if (boot is String) _boot = boot;
      final counters = data['counters'];
      if (counters is Map) {
        for (final MapEntry(:key, :value) in counters.entries) {
          if (key is String && value is int) _counters[key] = value;
        }
      }
      final days = data['days'];
      if (days is Map) {
        for (final MapEntry(key: day, value: bucket) in days.entries) {
          if (day is! String || bucket is! Map) continue;
          _days[day] = <String, int>{
            for (final MapEntry(:key, :value) in bucket.entries)
              if (key is String && value is int) key: value,
          };
        }
      }
    } on Object {
      // First run: counting starts now.
    }
  }

  void _save({bool force = false}) {
    if (!_dirty) return;
    final now = DateTime.now();
    if (!force && now.difference(_saved) < _saveEvery) return;
    final file = _stateFile();
    if (file == null) return;
    final oldest = _dayKey(now.subtract(const Duration(days: _keepDays)));
    _days.removeWhere((day, _) => day.compareTo(oldest) < 0);
    try {
      file.parent.createSync(recursive: true);
      final temp = File('${file.path}.tmp')
        ..writeAsStringSync(
          jsonEncode(<String, Object?>{
            'boot': _boot,
            'counters': _counters,
            'days': _days,
          }),
          flush: true,
        );
      temp.renameSync(file.path);
      _saved = now;
      _dirty = false;
    } on FileSystemException {
      // Kept in memory; tried again at the next sample.
    }
  }
}

enum _Link { wifi, mobile }

/// Android's Formatter.formatFileSize with FLAG_IEC_UNITS (1024 steps,
/// "kB"/"MB" labels): a unit up past 900, two decimals under 100, none
/// from 100.
String formatDataSize(int bytes) {
  const units = <String>['B', 'kB', 'MB', 'GB', 'TB', 'PB'];
  var result = bytes.toDouble();
  var unit = 0;
  while (result > 900 && unit < units.length - 1) {
    result /= 1024;
    unit++;
  }
  final decimals = unit == 0 || result >= 100 ? 0 : 2;
  return '${result.toStringAsFixed(decimals)} ${units[unit]}';
}

/// DataUsageQuery's label: a long Wi-Fi name is cut to 7 characters.
String dataUsageNetworkLabel(
  DataUsageState usage, {
  required String wifiDefault,
  required String dataDefault,
}) {
  final name = usage.network;
  if (!usage.wifi) return name.isEmpty ? dataDefault : name;
  if (name.isEmpty) return wifiDefault;
  return name.length > 10 ? '${name.substring(0, 7)}...' : name;
}
