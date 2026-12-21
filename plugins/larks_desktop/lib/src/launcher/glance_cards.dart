/// The cards of Lawnchair's At a Glance, highest first
/// (SmartspaceScores: flashlight 11, low battery 10, media 2, battery 1,
/// date 0).
enum GlanceCardKind { torch, batteryLow, media, charging, date }

/// Which cards show, in their order.
List<GlanceCardKind> glanceCards({
  required int? batteryLevel,
  required bool charging,
  required bool full,
  required bool torchOn,
  required bool mediaPlaying,
  bool showBattery = true,
  bool showTorch = true,
  bool showMedia = true,
}) {
  final level = batteryLevel;
  final battery = showBattery && level != null && !full && level < 100;
  return [
    if (showTorch && torchOn) GlanceCardKind.torch,
    if (battery && !charging && level <= 15) GlanceCardKind.batteryLow,
    if (showMedia && mediaPlaying) GlanceCardKind.media,
    if (battery && charging) GlanceCardKind.charging,
    GlanceCardKind.date,
  ];
}
