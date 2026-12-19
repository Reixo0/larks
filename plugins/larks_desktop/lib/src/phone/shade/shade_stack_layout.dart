import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/effects.dart' show logicalFromOutputPixels;

import 'notification_shade_list.dart'
    show AndroidStackExpansion, LockShadeHandover;
import 'notification_shelf.dart' show NotificationShelfGeometry;
import 'shade_card_blur.dart';
import 'shade_expansion_motion.dart' show AospShadeInterpolation;

/// The parts of the shade, each moved on its own.
enum ShadePart {
  /// The shade header's clock (ShadeHeaderController's MotionLayout).
  clock,

  /// The header's date.
  date,

  /// The header's status icons and battery.
  icons,

  /// The header's network operator, shown in the full quick settings.
  carrier,

  /// The brightness slider.
  slider,

  /// The tile grid's first page at its full height.
  grid,

  /// The row under the grid (page dots, edit).
  gridFooter,

  /// The media player.
  media,

  /// The footer actions (settings, power), at the bottom of the screen.
  footer,

  /// The notification stack.
  list,
}

/// Places one part of the shade ([ShadePart]).
class ShadeStackSlot extends ParentDataWidget<_ShadeStackParentData> {
  const ShadeStackSlot({required this.part, required super.child, super.key});

  final ShadePart part;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as _ShadeStackParentData;
    if (data.part != part) {
      data.part = part;
      renderObject.parent?.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => ShadeStackLayout;
}

/// The shade as EvolutionX draws it: AOSP's Compose quick settings
/// (QSFragmentCompose) over the notification stack, with the classic shade
/// header.
///
/// Every part is laid out once at its own size; the panel fraction (how far
/// the shade is pulled) and the quick-settings fraction only move, scale,
/// clip and fade them, so nothing is built or laid out during the motion.
///
/// Quick settings (`FromQuickQuickSettingsToQuickSettings`): the grid's
/// anchor moves linearly from the quick tiles' place to the full quick
/// settings'; the tiles both show are shared elements and stay opaque; the
/// rest of the content keeps its place relative to the anchor
/// (anchoredTranslate) and fades in from 0.43; the footer actions fade in
/// from 0.9 at the bottom of the screen. Everything of the quick settings
/// is clipped at the notification stack's top, which follows the finger to
/// the bottom of the screen (measured on EvolutionX: 235 dp + 701.5 dp × the
/// fraction).
///
/// Header (`combined_qs_header_scene.xml`, progress = the fraction): the
/// clock moves down into the carrier row and scales by 2.57; the date and
/// icons fade out by 0.14, jump while hidden and fade in from 0.58; the
/// operator fades in from 0.58.
///
/// First pull (EvolutionX's slow-pull recording): the stack's top comes
/// down from the screen's top with the panel (AOSP's stackY) and cuts the
/// quick tiles and an active media player, which stay in place and opaque,
/// only the wells of the wide tiles squashed by AOSP's QS squishiness
/// (QsTileMotion). The notifications come
/// down with that top, squashed, and fade in (getContentAlpha); the header
/// fades in as the top passes the first row ([ShadeReveal]).
///
/// Units are the shade's dp, from the top of the screen.
/// How far the notifications have scrolled up.
class ShadeListScroll extends ChangeNotifier {
  ScrollController? _controller;

  void attach(ScrollController controller) {
    _controller?.removeListener(notifyListeners);
    _controller = controller..addListener(notifyListeners);
  }

  void detach(ScrollController controller) {
    if (!identical(_controller, controller)) return;
    controller.removeListener(notifyListeners);
    _controller = null;
  }

  double get offset {
    final controller = _controller;
    if (controller == null || !controller.hasClients) return 0;
    final position = controller.positions.first;
    return position.hasPixels ? math.max(0, position.pixels) : 0;
  }

  /// Whether there is more than fits, which the shelf shows.
  bool get overflows {
    final controller = _controller;
    if (controller == null || !controller.hasClients) return false;
    final position = controller.positions.first;
    return position.hasContentDimensions && position.maxScrollExtent > 0;
  }
}

class ShadeStackLayout extends MultiChildRenderObjectWidget {
  const ShadeStackLayout({
    super.key,
    required this.panel,
    required this.qs,
    this.splitShade = false,
    required this.overshoot,
    required this.overscroll,
    required this.brightnessMirror,
    required this.blur,
    required this.cardBlur,
    required this.shadeColor,
    required this.pushback,
    required this.cardBlurEnabled,
    required this.pullsBoth,
    required this.listScroll,
    required this.panelColor,
    required this.sideMargin,
    required this.quickTilesHeight,
    required this.mediaActive,
    this.sliderAlways = false,
    this.sliderAtBottom = false,
    required this.headerFade,
    required this.contentFade,
    required this.onTravel,
    super.children,
  });

  final Animation<double> panel;
  final Animation<double> qs;
  final bool splitShade;

  /// How far past its place a fling open has carried the notification
  /// stack (ShadeExpansion.overshoot).
  final Animation<double> overshoot;

  /// How far the list is pushed up past its end (ShadeExpansion.overscroll).
  final Animation<double> overscroll;

  /// Brightness mirror progress (0 normal, 1 only brightness slider visible).
  final Animation<double> brightnessMirror;

  /// Effective shade blur progress (0..1).
  final Animation<double> blur;

  /// How the notification cards blur what is behind the shade (live, from
  /// the shade's backdrop sample); null for no card blur.
  final ShadeCardBlur? cardBlur;
  final Color shadeColor;
  final double pushback;
  final bool cardBlurEnabled;

  /// A two-finger pull: the panel uncovers the full quick settings, without
  /// the notifications.
  final ValueListenable<bool> pullsBoth;

  final ShadeListScroll listScroll;

  /// The tint of the panel behind the notifications (AOSP's notifications
  /// scrim), which reaches over [sideMargin] to the screen's sides.
  final Color panelColor;
  final double sideMargin;

  /// The quick tiles' grid height (two rows), unsquished.
  final double quickTilesHeight;

  /// The media player shows in the quick tiles too (AOSP
  /// showsOnlyActiveMedia): it moves between the two places, opaque.
  final bool mediaActive;

  /// Slider shown in quick QS too (`qs_show_brightness_slider == always`).
  final bool sliderAlways;

  /// Slider placed under the tile grid (`qs_brightness_slider_position == bottom`).
  final bool sliderAtBottom;

  /// How much of the header and of everything else shows: they leave for
  /// the tile editor.
  final Animation<double> headerFade;
  final Animation<double> contentFade;

  /// The finger's travel from the quick tiles to the full quick settings:
  /// the notification stack's, which follows it.
  final ValueChanged<double> onTravel;

  @override
  RenderShadeStack createRenderObject(BuildContext context) => RenderShadeStack(
    panel: panel,
    qs: qs,
    splitShade: splitShade,
    overshoot: overshoot,
    overscroll: overscroll,
    brightnessMirror: brightnessMirror,
    blur: blur,
    cardBlur: cardBlur,
    shadeColor: shadeColor,
    pushback: pushback,
    cardBlurEnabled: cardBlurEnabled,
    pullsBoth: pullsBoth,
    listScroll: listScroll,
    panelColor: panelColor,
    sideMargin: sideMargin,
    quickTilesHeight: quickTilesHeight,
    mediaActive: mediaActive,
    sliderAlways: sliderAlways,
    sliderAtBottom: sliderAtBottom,
    headerFade: headerFade,
    contentFade: contentFade,
    onTravel: onTravel,
  );

  @override
  void updateRenderObject(BuildContext context, RenderShadeStack renderObject) {
    renderObject
      ..panel = panel
      ..qs = qs
      ..splitShade = splitShade
      ..overshoot = overshoot
      ..overscroll = overscroll
      ..brightnessMirror = brightnessMirror
      ..blur = blur
      ..cardBlur = cardBlur
      ..shadeColor = shadeColor
      ..pushback = pushback
      ..cardBlurEnabled = cardBlurEnabled
      ..pullsBoth = pullsBoth
      ..listScroll = listScroll
      ..panelColor = panelColor
      ..sideMargin = sideMargin
      ..quickTilesHeight = quickTilesHeight
      ..mediaActive = mediaActive
      ..sliderAlways = sliderAlways
      ..sliderAtBottom = sliderAtBottom
      ..headerFade = headerFade
      ..contentFade = contentFade
      ..onTravel = onTravel;
  }
}

/// Which side of the notification panel's edge a part shows on.
enum _ShadeClip { none, abovePanel, inPanel }

class _ShadeStackParentData extends ContainerBoxParentData<RenderBox> {
  ShadePart? part;

  /// How the part is drawn for the current fractions.
  Offset place = Offset.zero;
  double scale = 1;
  _ShadeClip clip = _ShadeClip.none;
  double alpha = 1;
  bool hittable = false;

  final clipLayer = LayerHandle<ClipRRectLayer>();
  final outsideLayer = LayerHandle<ClipPathLayer>();
  final aboveLayer = LayerHandle<ClipRectLayer>();
  final opacityLayer = LayerHandle<OpacityLayer>();
  final transformLayer = LayerHandle<TransformLayer>();
}

/// EvolutionX's places, in dp from uiautomator dumps of both states.
/// The first pull, as EvolutionX's slow-pull recording shows it.
abstract final class ShadeReveal {
  /// AOSP's QS squishiness: constrainSquishiness (0.1 + 0.9 ×) of the
  /// stack's squishiness fraction (getExpansionFractionWithoutShelf), in
  /// which the stack's resting height, [stackHeight], counts without the
  /// panel's padding and the [shelf].
  static double tileSquish(
    double panel, {
    required double stackHeight,
    required bool shelf,
  }) {
    final apart =
        _Places.panelPadding + (shelf ? NotificationShelfGeometry.height : 0);
    final counted = math.max(1.0, stackHeight - apart);
    final missing = stackHeight * (1 - AndroidStackExpansion.squish(panel));
    return (0.1 + 0.9 * (1 - missing / counted)).clamp(0.1, 1.0);
  }

  /// The stack's resting height, from the top of its panel, of the way the
  /// full quick settings push it down ([ShadeStackLayout.onTravel]).
  static double stackHeight(double travel) =>
      travel -
      _Places.stackPastBottom +
      _Places.panelPadding -
      NotificationShelfGeometry.bottomMargin;

  /// Where the full quick settings start under a panel that opens both, from
  /// the screen's bottom: the notifications' top and the shelf.
  static double tilesPastBottom(double travel) =>
      _Places.stackPastBottom + NotificationShelfGeometry.height - travel;

  /// The header fades in quickly as the stack's top passes the first tile
  /// row (about 90 ms on the recording, as the notifications appear).
  static double headerAlpha(double panel) =>
      ((panel - 0.45) / 0.08).clamp(0.0, 1.0);
}

abstract final class _Places {
  /// The quick tiles' grid top, under the 48 dp header row.
  static const double quickGridTop = 48;

  /// The full quick settings' grid top.
  static const double fullGridTop = 216;

  /// The slider's top over the full grid: 150 dp.
  static const double sliderAboveGrid = 66;

  /// Between the grid's last element and the media player.
  static const double mediaGap = 8;

  /// From the quick tiles' bottom to the notification stack.
  static const double stackGap = 40;

  /// The panel behind the notifications starts this far above them and has
  /// these corners (notification_scrim_corner_radius).
  static const double panelPadding = 16;
  static const double panelRadius = 32;

  /// The stack's top in the full quick settings, past the screen's bottom.
  static const double stackPastBottom = 18;

  /// The footer actions end above the navigation bar: 895 of 919 dp.
  static const double footerBottom = 24;

  /// The header's rows: 0-48 (first pull), 48-96 operator, 96-120 date.
  static const double quickRowCentre = 24;
  static const double clockCentre = 65;
  static const double carrierCentre = 72;
  static const double dateCentre = 108;
  static const double clockScale = 2.57;
  static const double dateAfterClock = 8;
}

/// MotionLayout's keyframes for the date and the icons: they leave
/// (0.1066 of the way down by frame 14), cross while hidden (half-way by
/// frame 50) and arrive.
double _keyframed(double t, List<(double, double)> frames) {
  for (var i = 1; i < frames.length; i++) {
    final (t1, v1) = frames[i];
    if (t <= t1) {
      final (t0, v0) = frames[i - 1];
      final f = t1 == t0 ? 1.0 : (t - t0) / (t1 - t0);
      return v0 + (v1 - v0) * f;
    }
  }
  return frames.last.$2;
}

const _hiddenX = <(double, double)>[(0, 0), (0.14, 0), (0.5, 1), (1, 1)];
const _hiddenY = <(double, double)>[(0, 0), (0.14, 0.1066), (0.5, 0.5), (1, 1)];
const _hiddenAlpha = <(double, double)>[(0, 1), (0.14, 0), (0.58, 0), (1, 1)];
const _carrierAlpha = <(double, double)>[(0, 0), (0.58, 0), (1, 1)];

class RenderShadeStack extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ShadeStackParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ShadeStackParentData>
    implements ShadeCardHost {
  RenderShadeStack({
    required this._panel,
    required this._qs,
    required this._splitShade,
    required this._overshoot,
    required this._overscroll,
    required this._brightnessMirror,
    required this._blur,
    required this._cardBlur,
    required this._shadeColor,
    required this._pushback,
    required this._cardBlurEnabled,
    required this._pullsBoth,
    required this._listScroll,
    required this._panelColor,
    required this._sideMargin,
    required this._quickTilesHeight,
    required this._mediaActive,
    required this._sliderAlways,
    required this._sliderAtBottom,
    required this._headerFade,
    required this._contentFade,
    required this.onTravel,
  });

  ValueChanged<double> onTravel;

  Animation<double> _panel;
  Animation<double> get panel => _panel;
  set panel(Animation<double> value) {
    if (identical(value, _panel)) return;
    if (attached) {
      _panel
        ..removeListener(markNeedsPaint)
        ..removeListener(_followHandover);
    }
    _panel = value;
    if (attached) {
      _panel
        ..addListener(_followHandover)
        ..addListener(markNeedsPaint);
    }
    markNeedsPaint();
  }

  void _followHandover() => LockShadeHandover.follow(_panel.value);

  Animation<double> _qs;
  Animation<double> get qs => _qs;
  set qs(Animation<double> value) {
    if (identical(value, _qs)) return;
    if (attached) _qs.removeListener(markNeedsPaint);
    _qs = value;
    if (attached) _qs.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  bool _splitShade;
  bool get splitShade => _splitShade;
  set splitShade(bool value) {
    if (value == _splitShade) return;
    _splitShade = value;
    markNeedsLayout();
  }

  // EvolutionX's landscape split shade (uiautomator, 2026-12-19): two
  // halves, each with 16 dp margins, so 32 dp between the columns' content;
  // a 48 dp header; the brightness slider at 78 dp, the first notification
  // at 64 dp, both columns ending about 28 dp above the bottom.
  static const double _splitGutter = 32;
  static const double _splitHeaderCentre = 24;
  static const double _splitColTop = 78;
  static const double _splitStackTop = 64;
  static const double _splitBottomMargin = 28;
  // The stack (and its shelf) ends 32 dp above the bottom.
  static const double _splitStackBottom = 32;
  static const double _splitListTopPad = 12;
  double _splitListTop = _splitStackTop;

  Animation<double> _overshoot;
  Animation<double> get overshoot => _overshoot;
  set overshoot(Animation<double> value) {
    if (identical(value, _overshoot)) return;
    if (attached) _overshoot.removeListener(markNeedsPaint);
    _overshoot = value;
    if (attached) _overshoot.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Animation<double> _overscroll;
  Animation<double> get overscroll => _overscroll;
  set overscroll(Animation<double> value) {
    if (identical(value, _overscroll)) return;
    if (attached) _overscroll.removeListener(markNeedsPaint);
    _overscroll = value;
    if (attached) _overscroll.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Animation<double> _brightnessMirror;
  Animation<double> get brightnessMirror => _brightnessMirror;
  set brightnessMirror(Animation<double> value) {
    if (identical(value, _brightnessMirror)) return;
    if (attached) _brightnessMirror.removeListener(markNeedsPaint);
    _brightnessMirror = value;
    if (attached) _brightnessMirror.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Animation<double> _blur;
  set blur(Animation<double> value) {
    if (identical(value, _blur)) return;
    if (attached) _blur.removeListener(markNeedsPaint);
    _blur = value;
    if (attached) _blur.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  ShadeCardBlur? _cardBlur;
  set cardBlur(ShadeCardBlur? value) {
    if (value == _cardBlur) return;
    _cardBlur = value;
    markNeedsPaint();
  }

  Color _shadeColor;
  set shadeColor(Color value) {
    if (value == _shadeColor) return;
    _shadeColor = value;
    markNeedsPaint();
  }

  double _pushback;
  set pushback(double value) {
    if (value == _pushback) return;
    _pushback = value;
    markNeedsPaint();
  }

  bool _cardBlurEnabled;
  set cardBlurEnabled(bool value) {
    if (value == _cardBlurEnabled) return;
    _cardBlurEnabled = value;
    markNeedsPaint();
  }

  final _cards = <RenderShadeCard>{};

  @override
  void addCard(RenderShadeCard card) {
    _cards.add(card);
    markNeedsPaint();
  }

  @override
  void removeCard(RenderShadeCard card) {
    _cards.remove(card);
    if (attached) markNeedsPaint();
  }

  ValueListenable<bool> _pullsBoth;
  ValueListenable<bool> get pullsBoth => _pullsBoth;
  set pullsBoth(ValueListenable<bool> value) {
    if (identical(value, _pullsBoth)) return;
    if (attached) _pullsBoth.removeListener(markNeedsPaint);
    _pullsBoth = value;
    if (attached) _pullsBoth.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  ShadeListScroll _listScroll;
  ShadeListScroll get listScroll => _listScroll;
  set listScroll(ShadeListScroll value) {
    if (identical(value, _listScroll)) return;
    if (attached) _listScroll.removeListener(markNeedsPaint);
    _listScroll = value;
    if (attached) _listScroll.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Color _panelColor;
  Color get panelColor => _panelColor;
  set panelColor(Color value) {
    if (value == _panelColor) return;
    _panelColor = value;
    markNeedsPaint();
  }

  double _sideMargin;
  double get sideMargin => _sideMargin;
  set sideMargin(double value) {
    if (value == _sideMargin) return;
    _sideMargin = value;
    markNeedsPaint();
  }

  double _quickTilesHeight;
  double get quickTilesHeight => _quickTilesHeight;
  set quickTilesHeight(double value) {
    if (value == _quickTilesHeight) return;
    _quickTilesHeight = value;
    markNeedsLayout();
  }

  bool _mediaActive;
  bool get mediaActive => _mediaActive;
  set mediaActive(bool value) {
    if (value == _mediaActive) return;
    _mediaActive = value;
    markNeedsLayout();
  }

  Animation<double> _headerFade;
  set headerFade(Animation<double> value) {
    if (identical(value, _headerFade)) return;
    if (attached) _headerFade.removeListener(markNeedsPaint);
    _headerFade = value;
    if (attached) _headerFade.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Animation<double> _contentFade;
  set contentFade(Animation<double> value) {
    if (identical(value, _contentFade)) return;
    if (attached) _contentFade.removeListener(markNeedsPaint);
    _contentFade = value;
    if (attached) _contentFade.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  /// The quick tiles' bottom (with an active media player) and the stack's
  /// top under them, from the last layout.
  double _quickBottom = 0;
  double _stackTop = 0;

  /// The panel behind the notifications, for the current fractions.
  bool _sliderAlways;
  bool get sliderAlways => _sliderAlways;
  set sliderAlways(bool value) {
    if (value == _sliderAlways) return;
    _sliderAlways = value;
    markNeedsLayout();
  }

  bool _sliderAtBottom;
  bool get sliderAtBottom => _sliderAtBottom;
  set sliderAtBottom(bool value) {
    if (value == _sliderAtBottom) return;
    _sliderAtBottom = value;
    markNeedsLayout();
  }

  RRect _edge = RRect.zero;
  double _panelAlpha = 0;
  bool _quickTilesClear = false;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ShadeStackParentData) {
      child.parentData = _ShadeStackParentData();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _panel
      ..addListener(_followHandover)
      ..addListener(markNeedsPaint);
    _qs.addListener(markNeedsPaint);
    _overshoot.addListener(markNeedsPaint);
    _overscroll.addListener(markNeedsPaint);
    _brightnessMirror.addListener(markNeedsPaint);
    _blur.addListener(markNeedsPaint);
    _pullsBoth.addListener(markNeedsPaint);
    _listScroll.addListener(markNeedsPaint);
    _headerFade.addListener(markNeedsPaint);
    _contentFade.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _panel
      ..removeListener(_followHandover)
      ..removeListener(markNeedsPaint);
    _qs.removeListener(markNeedsPaint);
    _overshoot.removeListener(markNeedsPaint);
    _overscroll.removeListener(markNeedsPaint);
    _brightnessMirror.removeListener(markNeedsPaint);
    _blur.removeListener(markNeedsPaint);
    _pullsBoth.removeListener(markNeedsPaint);
    _listScroll.removeListener(markNeedsPaint);
    _headerFade.removeListener(markNeedsPaint);
    _contentFade.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _ShadeStackParentData;
      data.clipLayer.layer = null;
      data.opacityLayer.layer = null;
      data.transformLayer.layer = null;
    }
    _dropCardLayers();
    super.dispose();
  }

  RenderBox? _child(ShadePart part) {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if ((child.parentData! as _ShadeStackParentData).part == part) {
        return child;
      }
    }
    return null;
  }

  double _height(ShadePart part) => _child(part)?.size.height ?? 0;
  double _width(ShadePart part) => _child(part)?.size.width ?? 0;

  @override
  bool get isRepaintBoundary => true;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;
    if (_splitShade) {
      _performSplitLayout();
      return;
    }
    final width = size.width;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final part = (child.parentData! as _ShadeStackParentData).part;
      switch (part) {
        // The header's parts take their own width.
        case ShadePart.clock ||
            ShadePart.date ||
            ShadePart.icons ||
            ShadePart.carrier:
          child.layout(
            BoxConstraints.loose(Size(width, 120)),
            parentUsesSize: true,
          );
        case ShadePart.list:
          break;
        default:
          child.layout(
            BoxConstraints.tightFor(width: width),
            parentUsesSize: true,
          );
      }
    }
    final sliderHeight = _height(ShadePart.slider);
    final quickSliderExtra = _sliderAlways && sliderHeight > 0
        ? sliderHeight + 8
        : 0.0;
    _quickBottom =
        _Places.quickGridTop +
        quickSliderExtra +
        quickTilesHeight +
        (mediaActive ? _height(ShadePart.media) : 0);
    _stackTop = _quickBottom + _Places.stackGap;
    _child(ShadePart.list)?.layout(
      // The list starts at the screen's top and its rows at the stack's: it
      // is told where by the smallest height it may have.
      BoxConstraints(
        minWidth: width,
        maxWidth: width,
        minHeight: math.max(0, size.height - _stackTop),
        maxHeight: size.height,
      ),
      parentUsesSize: true,
    );
    onTravel(size.height + _Places.stackPastBottom - _stackTop);
  }

  void _performSplitLayout() {
    final width = size.width;
    final colWidth = math.max(0.0, (width - _splitGutter) / 2);
    RenderBox? gridChild;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final part = (child.parentData! as _ShadeStackParentData).part;
      switch (part) {
        case ShadePart.clock ||
            ShadePart.date ||
            ShadePart.icons ||
            ShadePart.carrier:
          child.layout(
            BoxConstraints.loose(Size(width, 64)),
            parentUsesSize: true,
          );
        case ShadePart.grid:
          gridChild = child;
        case ShadePart.list:
          break;
        default:
          child.layout(
            BoxConstraints.tightFor(width: colWidth),
            parentUsesSize: true,
          );
      }
    }
    final footerH = _height(ShadePart.footer);
    final leftMaxH = math.max(
      0.0,
      size.height - _splitColTop - _splitBottomMargin - footerH - 4,
    );
    gridChild?.layout(
      BoxConstraints(
        minWidth: colWidth,
        maxWidth: colWidth,
        maxHeight: leftMaxH,
      ),
      parentUsesSize: true,
    );
    _splitListTop = _splitStackTop;
    // The list reaches the screen's bottom: its shelf keeps
    // NotificationShelfGeometry.bottomMargin (32 dp) below it, as Android's.
    final listAvail = math.max(0.0, size.height - _splitListTop);
    _child(ShadePart.list)?.layout(
      BoxConstraints(
        minWidth: colWidth,
        maxWidth: colWidth,
        minHeight: math.max(0.0, listAvail - _splitListTopPad),
        maxHeight: listAvail,
      ),
      parentUsesSize: true,
    );
    onTravel(size.height);
  }

  /// Where each part is, how big and how visible at the current fractions.
  void _place() {
    if (_splitShade) {
      _placeSplit();
      return;
    }
    final e = qs.value.clamp(0.0, 1.0);
    final p = panel.value.clamp(0.0, 1.0);
    final width = size.width;
    final sliderHeight = _height(ShadePart.slider);
    final hasSlider = sliderHeight > 0;
    final topSliderSpan = hasSlider
        ? math.max(_Places.sliderAboveGrid, sliderHeight + 12)
        : 0.0;
    final quickGridTop =
        _Places.quickGridTop +
        (_sliderAlways && !_sliderAtBottom && hasSlider ? sliderHeight + 8 : 0);
    final fullGridTop = !_sliderAtBottom && hasSlider
        ? _Places.fullGridTop + (topSliderSpan - _Places.sliderAboveGrid)
        : _Places.fullGridTop - _Places.sliderAboveGrid;
    final anchor = lerpDouble(quickGridTop, fullGridTop, e)!;
    final contentAlpha = ((e - 0.43) / 0.57).clamp(0.0, 1.0);
    final footerAlpha = ((e - 0.9) / 0.1).clamp(0.0, 1.0);
    // The stack rests at restTop; on the first pull its top comes down
    // from the screen's top with the panel (AOSP's stackY), uncovering the
    // quick settings, which are cut there and neither move nor fade.
    final restTop = lerpDouble(
      _stackTop,
      size.height + _Places.stackPastBottom,
      e,
    )!;
    final both = _pullsBoth.value;
    // They move the whole stack (AOSP's stackY), nothing else.
    final past = (overshoot.value - overscroll.value) * p;
    final stackTop =
        past +
        (both
            ? (restTop - _Places.panelPadding) * p
            : e > 0
            ? restTop - _Places.panelPadding
            : (_stackTop - _Places.panelPadding) * p);
    // AOSP's getEdgePosition: the panel of the notifications scrolls up over
    // the quick tiles, to the header.
    final edge = math.max(
      _Places.quickGridTop * p,
      stackTop - _listScroll.offset,
    );
    final radius =
        _Places.panelRadius * math.min(edge / _Places.panelRadius, 1);
    _edge = RRect.fromRectAndCorners(
      Rect.fromLTRB(
        -_sideMargin,
        edge,
        width + _sideMargin,
        math.max(edge, size.height + _Places.panelRadius),
      ),
      topLeft: Radius.circular(math.max(0, radius)),
      topRight: Radius.circular(math.max(0, radius)),
    );
    final mirrorFade = 1 - _brightnessMirror.value.clamp(0.0, 1.0);
    _panelAlpha = p * mirrorFade;
    _quickTilesClear = e <= 0 && edge >= _quickBottom;
    final headerAlpha = ShadeReveal.headerAlpha(p);
    final gridHeight = _height(ShadePart.grid);
    final bottomSliderFullExtra = _sliderAtBottom && hasSlider
        ? sliderHeight + 8
        : 0.0;
    final bottomSliderQuickExtra = _sliderAtBottom && _sliderAlways && hasSlider
        ? sliderHeight + 8
        : 0.0;
    final fullMediaTop =
        fullGridTop +
        gridHeight +
        _height(ShadePart.gridFooter) +
        bottomSliderFullExtra +
        _Places.mediaGap;
    final quickMediaTop =
        quickGridTop +
        quickTilesHeight +
        bottomSliderQuickExtra +
        _Places.mediaGap;

    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _ShadeStackParentData;
      final h = child.size.height;
      final w = child.size.width;
      var x = 0.0;
      var y = 0.0;
      var scale = 1.0;
      var alpha = 1.0;
      _ShadeClip clip = _ShadeClip.abovePanel;
      var hittable = true;
      switch (data.part) {
        case ShadePart.clock:
          // Scaled about its left edge and vertical centre.
          final centre = lerpDouble(
            _Places.quickRowCentre,
            _Places.clockCentre,
            e,
          )!;
          scale = lerpDouble(1, _Places.clockScale, e)!;
          y = centre - h * scale / 2;
          clip = _ShadeClip.none;
          hittable = false;
        case ShadePart.date:
          final fromX = _width(ShadePart.clock) + _Places.dateAfterClock;
          x = lerpDouble(fromX, 0, _keyframed(e, _hiddenX))!;
          final centre = lerpDouble(
            _Places.quickRowCentre,
            _Places.dateCentre,
            _keyframed(e, _hiddenY),
          )!;
          y = centre - h / 2;
          alpha = _keyframed(e, _hiddenAlpha);
          clip = _ShadeClip.none;
          hittable = false;
        case ShadePart.icons:
          x = width - w;
          final centre = lerpDouble(
            _Places.quickRowCentre,
            _Places.dateCentre,
            _keyframed(e, _hiddenY),
          )!;
          y = centre - h / 2;
          alpha = _keyframed(e, _hiddenAlpha);
          clip = _ShadeClip.none;
          // Only the privacy chip in it takes touches (its dialog).
          hittable = alpha > 0.5;
        case ShadePart.carrier:
          x = width - w;
          final centre = lerpDouble(
            _Places.quickRowCentre,
            _Places.carrierCentre,
            e,
          )!;
          y = centre - h / 2;
          alpha = _keyframed(e, _carrierAlpha);
          clip = _ShadeClip.none;
          hittable = false;
        case ShadePart.slider:
          if (!hasSlider) {
            alpha = 0;
            hittable = false;
          } else if (_sliderAtBottom) {
            final fullY =
                fullGridTop + gridHeight + _height(ShadePart.gridFooter) + 8;
            final quickY = quickGridTop + quickTilesHeight + 8;
            y = _sliderAlways
                ? lerpDouble(quickY, fullY, e)!
                : anchor + gridHeight + _height(ShadePart.gridFooter) + 8;
            alpha = _sliderAlways ? 1.0 : contentAlpha;
            hittable = alpha > 0.5;
          } else {
            final fullY = fullGridTop - topSliderSpan;
            y = _sliderAlways
                ? lerpDouble(_Places.quickGridTop, fullY, e)!
                : anchor - topSliderSpan;
            alpha = _sliderAlways ? 1.0 : contentAlpha;
            hittable = alpha > 0.5;
          }
        case ShadePart.grid:
          // Its shared rows stay opaque; the others fade with the content
          // inside the grid (QsTileMotion).
          y = anchor;
        case ShadePart.gridFooter:
          y = anchor + gridHeight;
          alpha = contentAlpha;
          hittable = alpha > 0.5;
        case ShadePart.media:
          // The child carries the gap above it.
          if (mediaActive) {
            y = lerpDouble(quickMediaTop, fullMediaTop, e)! - _Places.mediaGap;
          } else {
            y = fullMediaTop - fullGridTop + anchor - _Places.mediaGap;
            alpha = contentAlpha;
            hittable = alpha > 0.5;
          }
        case ShadePart.footer:
          y = size.height - _Places.footerBottom - h;
          alpha = footerAlpha;
          clip = _ShadeClip.none;
          hittable = e >= 0.99;
        case ShadePart.list:
          // The list rises to its place by itself (NotificationShadeList).
          y = restTop - _stackTop + past;
          // AOSP hides the stack until a two-finger pull is fully open.
          // Over the lock screen its cards stay whole; the list fades the
          // others itself.
          alpha = both
              ? 0
              : LockShadeHandover.active
              ? 1
              : AndroidStackExpansion.alpha(p);
          clip = _ShadeClip.inPanel;
          hittable = e <= 0.01;
        case null:
          alpha = 0;
      }
      if (data.part
          case ShadePart.clock ||
              ShadePart.date ||
              ShadePart.icons ||
              ShadePart.carrier) {
        alpha *= headerAlpha * _headerFade.value;
      } else {
        alpha *= _contentFade.value;
      }
      if (data.part != ShadePart.slider) {
        alpha *= mirrorFade;
      }
      data
        ..place = Offset(x, y)
        ..scale = scale
        ..clip = clip
        ..alpha = alpha
        ..hittable =
            hittable &&
            alpha > 0 &&
            (data.part == ShadePart.slider || mirrorFade >= 0.5);
    }
  }

  static bool _splitLeft(ShadePart? part) =>
      part == ShadePart.slider ||
      part == ShadePart.grid ||
      part == ShadePart.gridFooter ||
      part == ShadePart.media ||
      part == ShadePart.footer;

  void _placeSplit() {
    final p = panel.value.clamp(0.0, 1.0);
    final width = size.width;
    final colWidth = math.max(0.0, (width - _splitGutter) / 2);
    final rightX = colWidth + _splitGutter;
    final past = (overshoot.value - overscroll.value) * p;
    final slideY = -36 * (1 - p) + past;
    final mirrorFade = 1 - _brightnessMirror.value.clamp(0.0, 1.0);
    final headerAlpha = ShadeReveal.headerAlpha(p);
    final sliderHeight = _height(ShadePart.slider);
    final hasSlider = sliderHeight > 0;
    final gridHeight = _height(ShadePart.grid);
    final gridFooterHeight = _height(ShadePart.gridFooter);
    // AOSP split shade: "QS don't translate, just (un)squish and overshoot"
    // (QuickSettingsControllerImpl.getHeaderTranslation), and fade in with
    // SplitShadeInterpolator.getQsAlpha: 39 % to 66 % of the pull.
    final leftTop = _splitColTop + past;
    final qsAlpha = ((p - 0.39) / 0.27).clamp(0.0, 1.0);
    final topSliderOffset = !_sliderAtBottom && hasSlider
        ? sliderHeight + 4
        : 0.0;
    final gridTop = leftTop + topSliderOffset;
    final panelTop = _splitListTop + slideY;
    final panelBottom = math.max(
      panelTop,
      size.height - _splitStackBottom + past,
    );
    _edge = RRect.fromRectAndRadius(
      Rect.fromLTRB(rightX, panelTop, width, panelBottom),
      const Radius.circular(_Places.panelRadius),
    );
    _panelAlpha = p * mirrorFade * _contentFade.value;
    _quickTilesClear = true;

    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _ShadeStackParentData;
      final h = child.size.height;
      final w = child.size.width;
      var x = 0.0;
      var y = 0.0;
      var alpha = _splitLeft(data.part) ? qsAlpha : p;
      _ShadeClip clip = _ShadeClip.none;
      var hittable = p >= 0.5;
      switch (data.part) {
        case ShadePart.clock:
          x = 0;
          y = _splitHeaderCentre - h / 2;
          alpha = 1;
          hittable = false;
        case ShadePart.date:
          x = _width(ShadePart.clock) + _Places.dateAfterClock;
          y = _splitHeaderCentre - h / 2;
          alpha = 1;
          hittable = false;
        case ShadePart.icons:
          x = width - w;
          y = _splitHeaderCentre - h / 2;
          alpha = 1;
          // Only the privacy chip in it takes touches (its dialog).
          hittable = p >= 0.5;
        case ShadePart.carrier:
          x = width - _width(ShadePart.icons) - w - 10;
          y = _splitHeaderCentre - h / 2;
          alpha = x > _width(ShadePart.clock) + _width(ShadePart.date) + 24
              ? 1
              : 0;
          hittable = false;
        case ShadePart.slider:
          if (!hasSlider) {
            alpha = 0;
            hittable = false;
          } else if (_sliderAtBottom) {
            x = 0;
            y = gridTop + gridHeight + gridFooterHeight + 4;
          } else {
            x = 0;
            y = leftTop;
          }
        case ShadePart.grid:
          x = 0;
          y = leftTop;
        case ShadePart.gridFooter:
          x = 0;
          y = gridTop + gridHeight;
        case ShadePart.media:
          x = 0;
          y = gridTop + gridHeight + gridFooterHeight;
        case ShadePart.footer:
          x = 0;
          y = size.height - _splitBottomMargin - h + past;
          hittable = p >= 0.9;
        case ShadePart.list:
          x = rightX;
          y = panelTop;
          alpha = LockShadeHandover.active ? 1 : AndroidStackExpansion.alpha(p);
          clip = _ShadeClip.inPanel;
        case null:
          alpha = 0;
          hittable = false;
      }
      if (data.part
          case ShadePart.clock ||
              ShadePart.date ||
              ShadePart.icons ||
              ShadePart.carrier) {
        alpha *= headerAlpha * _headerFade.value;
      } else {
        alpha *= _contentFade.value;
      }
      // In split shade the slider lives inside ShadePart.grid, which fades its
      // own non-slider children during brightnessMirror.
      if (data.part != ShadePart.slider && data.part != ShadePart.grid) {
        alpha *= mirrorFade;
      }
      data
        ..place = Offset(x, y)
        ..scale = 1.0
        ..clip = clip
        ..alpha = alpha
        ..hittable =
            hittable &&
            alpha > 0 &&
            (data.part == ShadePart.slider ||
                data.part == ShadePart.grid ||
                mirrorFade >= 0.5);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _place();
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _ShadeStackParentData;
      final alpha = (data.alpha * 255).round();
      final bounds = data.place & (child.size * data.scale);
      // Wholly on the wrong side of the edge, or on the right one.
      final hidden =
          data.clip == _ShadeClip.abovePanel && _edge.top <= bounds.top;
      final whole =
          data.clip == _ShadeClip.none ||
          (data.clip == _ShadeClip.abovePanel && bounds.bottom <= _edge.top);
      if (data.part == ShadePart.list) {
        _paintCards(context, offset, visible: alpha > 0);
        _paintPanel(context, offset);
      }
      if (alpha <= 0 || hidden) {
        data.clipLayer.layer = null;
        data.outsideLayer.layer = null;
        data.aboveLayer.layer = null;
        data.opacityLayer.layer = null;
        data.transformLayer.layer = null;
        continue;
      }
      void faded(PaintingContext context, Offset offset) {
        if (alpha >= 255) {
          data.opacityLayer.layer = null;
          context.paintChild(child!, offset);
          return;
        }
        data.opacityLayer.layer = context.pushOpacity(
          offset,
          alpha,
          (context, offset) => context.paintChild(child!, offset),
          oldLayer: data.opacityLayer.layer,
        );
      }

      void placed(PaintingContext context, Offset offset) {
        final at = offset + data.place;
        if (data.scale == 1) {
          data.transformLayer.layer = null;
          faded(context, at);
          return;
        }
        final transform = Matrix4.translationValues(at.dx, at.dy, 0)
          ..scaleByDouble(data.scale, data.scale, 1, 1);
        data.transformLayer.layer = context.pushTransform(
          needsCompositing,
          Offset.zero,
          transform,
          faded,
          oldLayer: data.transformLayer.layer,
        );
      }

      if (whole) {
        data.clipLayer.layer = null;
        data.outsideLayer.layer = null;
        data.aboveLayer.layer = null;
        placed(context, offset);
      } else if (data.clip == _ShadeClip.inPanel) {
        data.outsideLayer.layer = null;
        data.clipLayer.layer = context.pushClipRRect(
          needsCompositing,
          offset,
          _edge.outerRect,
          _edge,
          placed,
          oldLayer: data.clipLayer.layer,
        );
      } else if (_quickTilesClear) {
        // The edge's corners are below everything that shows.
        data.outsideLayer.layer = null;
        data.aboveLayer.layer = context.pushClipRect(
          needsCompositing,
          offset,
          Rect.fromLTRB(-size.width, -size.height, size.width * 2, _edge.top),
          placed,
          oldLayer: data.aboveLayer.layer,
        );
      } else {
        data.aboveLayer.layer = null;
        final far = Rect.fromLTRB(
          -size.width,
          -size.height,
          size.width * 2,
          _edge.bottom,
        );
        data.outsideLayer.layer = context.pushClipPath(
          needsCompositing,
          offset,
          far,
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(far)
            ..addRRect(_edge),
          placed,
          oldLayer: data.outsideLayer.layer,
        );
      }
    }
  }

  /// One set of cards' layers: every card, or while the shade opens over
  /// the lock screen, the lock screen's cards and the rest apart.
  final _cardPasses = <_CardLayers>[_CardLayers(), _CardLayers()];

  void _dropCardLayers([int from = 0]) {
    for (final pass in _cardPasses.skip(from)) {
      pass.drop();
    }
  }

  /// Android's notification card and shelf blur: each card shows what is
  /// behind the shade blurred at 25 dp (the shade itself blurs at 34),
  /// drawn live every frame from the shade's own backdrop sample (one
  /// backdrop group), as SurfaceFlinger draws a window's blur regions.
  void _paintCards(
    PaintingContext context,
    Offset offset, {
    required bool visible,
  }) {
    final blur = _cardBlur;
    if (blur == null ||
        !_cardBlurEnabled ||
        !visible ||
        _edge.top >= size.height ||
        _panelAlpha <= 0) {
      _dropCardLayers();
      return;
    }
    final p = panel.value.clamp(0.0, 1.0);
    final blurFrac = _blur.value.clamp(0.0, 1.0);
    final mirrorFade = 1 - _brightnessMirror.value.clamp(0.0, 1.0);
    final fading =
        (AospShadeInterpolation.contentAlpha(p) * mirrorFade * blurFrac).clamp(
          0.0,
          1.0,
        );
    // Opening over the lock screen, its cards are whole from the start;
    // the rest wait in the shelf.
    final passes = <(bool Function(RenderShadeCard), double)>[
      (
        (_) => true,
        LockShadeHandover.active
            ? (mirrorFade * blurFrac).clamp(0.0, 1.0)
            : fading,
      ),
    ];
    // From the output's pixels, where the filter is defined, to here.
    final toHere = Matrix4.tryInvert(getTransformTo(null));
    if (toHere == null) {
      _dropCardLayers();
      return;
    }
    final here = toHere..multiply(logicalFromOutputPixels(blur.output));
    final blurred = blur.filterAt(blurFrac, 1 - _pushback * blurFrac);
    for (final (index, (takes, cardAlpha)) in passes.indexed) {
      final layers = _cardPasses[index];
      final shapes = Path();
      for (final card in _cards) {
        if (takes(card)) card.addTo(shapes, this);
      }
      final bounds = shapes.getBounds();
      if (bounds.isEmpty || cardAlpha <= 0) {
        layers.drop();
        continue;
      }
      // The fade is part of the filter, not an opacity layer around it: a
      // backdrop filter inside a saveLayer can read that empty layer instead
      // of the screen (the phone drew the cards black while they faded in).
      final faded = cardAlpha >= 1;
      final filter = (layers.filter.layer ??= BackdropFilterLayer())
        ..filter = faded
            ? blurred
            : ui.ImageFilter.compose(
                outer: ui.ColorFilter.matrix(<double>[
                  1, 0, 0, 0, 0, //
                  0, 1, 0, 0, 0, //
                  0, 0, 1, 0, 0, //
                  0, 0, 0, cardAlpha, 0, //
                ]),
                inner: blurred,
              )
        ..blendMode = faded ? BlendMode.src : BlendMode.srcOver
        ..backdropKey = blur.backdropKey;

      layers.edgeClip.layer = context.pushClipRRect(
        true,
        offset,
        Offset.zero & size,
        _edge,
        (context, offset) {
          layers.shapeClip.layer = context.pushClipPath(
            true,
            offset,
            bounds,
            shapes,
            (context, offset) {
              // The opacity layer used to carry the offset; now the matrix
              // does (pushTransform would wrap it around the matrix instead).
              layers.transform.layer = context.pushTransform(
                true,
                Offset.zero,
                Matrix4.translationValues(offset.dx, offset.dy, 0)
                  ..multiply(here),
                (context, _) =>
                    context.pushLayer(filter, (_, _) {}, Offset.zero),
                oldLayer: layers.transform.layer,
              );
              // The shade's tint over its blur, as over the cards' blur.
              context.canvas.drawRect(
                bounds.shift(offset),
                Paint()
                  ..color = _shadeColor.withValues(
                    alpha:
                        _shadeColor.a *
                        AospShadeInterpolation.scrimAlpha(p) *
                        mirrorFade *
                        cardAlpha,
                  ),
              );
            },
            oldLayer: layers.shapeClip.layer,
          );
        },
        oldLayer: layers.edgeClip.layer,
      );
    }
    _dropCardLayers(passes.length);
  }

  void _paintPanel(PaintingContext context, Offset offset) {
    if (_panelAlpha <= 0 || _edge.top >= size.height) return;
    context.canvas.drawRRect(
      _edge.shift(offset),
      Paint()
        ..color = _panelColor.withValues(alpha: _panelColor.a * _panelAlpha),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    _place();
    for (var child = lastChild; child != null; child = childBefore(child)) {
      final data = child.parentData! as _ShadeStackParentData;
      if (!data.hittable) continue;
      if (data.clip == _ShadeClip.abovePanel && position.dy >= _edge.top) {
        continue;
      }
      if (data.clip == _ShadeClip.inPanel &&
          (_splitShade
              ? !_edge.outerRect.contains(position)
              : position.dy < _edge.top)) {
        continue;
      }
      final hit = result.addWithPaintOffset(
        offset: data.place,
        position: position,
        hitTest: (result, transformed) =>
            child!.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final data = child.parentData! as _ShadeStackParentData;
    transform
      ..translateByDouble(data.place.dx, data.place.dy, 0, 1)
      ..scaleByDouble(data.scale, data.scale, 1, 1);
  }
}

class _CardLayers {
  final edgeClip = LayerHandle<ClipRRectLayer>();
  final shapeClip = LayerHandle<ClipPathLayer>();
  final transform = LayerHandle<TransformLayer>();
  final filter = LayerHandle<BackdropFilterLayer>();

  void drop() {
    edgeClip.layer = null;
    shapeClip.layer = null;
    transform.layer = null;
    filter.layer = null;
  }
}
