/// Android's display cutout emulation, by the names `display.cutout` keeps in
/// Larks's settings: how tall the status bar is with each, in dp, and what
/// the shell paints black. The phone has no cutout of its own.
///
/// larksd's insets.rs and LarksDroid's screen.rs have the same heights.
enum DisplayCutout {
  /// The phone's own: nothing, and a bar of 27.7 dp.
  standard(plain, plain),

  /// Apps start under the cutout. With none, the same as [standard].
  below(plain, plain),
  corner(48, 28),
  double(48, 28, gap: 144),

  /// 136 px at the phone's 468 dpi.
  hole(46.5, 28),
  hide(28, 28),
  notchbarkiller(48, 28),
  notchbarkillerleft(48, 28),
  tall(48, 28, gap: 96),
  waterfall(28, 48),
  wide(48, 28, gap: 144);

  const DisplayCutout(this.portrait, this.landscape, {this.gap = 0});

  static const plain = 27.7;

  /// The status bar's height.
  final num portrait;
  final num landscape;

  /// How much of the bar's middle the cutout takes in portrait.
  final num gap;

  num height({required bool landscape}) =>
      landscape ? this.landscape : portrait;

  /// What the cutout takes of the bar's ends in portrait: physical left and
  /// right.
  (num, num) get ends => switch (this) {
    corner => (0, 48),
    hole => (46.5, 0),
    waterfall => (20, 20),
    _ => (0, 0),
  };

  static DisplayCutout fromJson(Object? value) =>
      values.asNameMap()[value] ?? standard;
}
