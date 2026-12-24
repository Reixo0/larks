import 'package:meta/meta.dart';

/// Immutable snapshot of the device battery.
@immutable
class BatteryStatus {
  const BatteryStatus({
    required this.capacity,
    required this.charging,
    this.full = false,
  });

  static const BatteryStatus unknown = BatteryStatus(
    capacity: null,
    charging: false,
  );

  /// Percentage in `[0, 100]`, or null when unavailable.
  final int? capacity;
  final bool charging;

  /// Full and still on the charger, which [charging] is not.
  final bool full;

  String get label {
    final percent = capacity == null ? '--' : '$capacity%';
    return charging ? '$percent in carica' : percent;
  }

  @override
  bool operator ==(Object other) =>
      other is BatteryStatus &&
      other.capacity == capacity &&
      other.charging == charging &&
      other.full == full;

  @override
  int get hashCode => Object.hash(capacity, charging, full);
}
