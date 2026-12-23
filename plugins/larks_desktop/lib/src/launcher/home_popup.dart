import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/state/reference_shell_metrics.dart';
import '../core/motion/android_motion.dart';
import 'home_grid_geometry.dart';
import 'home_popup_layout.dart';
import 'launcher_tones.dart';

/// One row of a home popup: an [icon] in the popup's colour, or an app
/// shortcut's own [image].
@immutable
class HomePopupEntry {
  const HomePopupEntry({
    required this.label,
    required this.onSelected,
    this.longLabel = '',
    this.icon,
    this.image,
  });

  final String label;

  /// Shown instead where it fits (DeepShortcutView.applyShortcutInfo).
  final String longLabel;
  final VoidCallback onSelected;
  final IconData? icon;
  final ImageProvider<Object>? image;
}

/// Launcher3's popup at 1.4625 logical px per dp, measured against Lawnchair
/// 16 on the emulator: rows 216 x 52 dp (bg_popup_item_width/height), groups
/// 2 dp apart (popup_margin) with 21 dp corners, its 12 x 10 dp arrow 26 dp
/// in from the edge nearest the icon with a 2 dp round tip.
abstract final class HomePopupMetrics {
  static const double dp = 1.4625;
  static const double width = 316;
  static const double rowHeight = 76;
  static const double margin = 12;
  static const double gap = 2 * dp;
  static const double arrowInset = 38;
  static const double arrowWidth = 17.5;
  static const double arrowHeight = 14.6;

  /// popup_arrow_vertical_offset: the arrow overlaps its group.
  static const double arrowOverlap = dp;
  static const double iconGap = 6.4;
  static const Radius outer = Radius.circular(30.7);
  static const Radius inner = Radius.circular(4 * dp);

  /// What a press on home's background leaves between it and its options,
  /// as measured.
  static const double optionsAbove = 51.5;

  /// The wallpapers' popup: half the screen (WallpaperCarouselView) and
  /// 16 dp on either side.
  static const double carouselHeight = 120 * dp;
  static const double carouselMargin = 16 * dp;
}

/// Shows [builder]'s popup while [request] holds a value, and plays
/// ArrowPopup's opening and closing: the last value stays drawn, deaf to
/// touches, until it has shrunk away.
class HomePopupHost<T extends Object> extends StatefulWidget {
  const HomePopupHost({
    super.key,
    required this.request,
    required this.builder,
  });

  final ValueListenable<T?> request;
  final Widget Function(BuildContext context, T value, HomePopupMotion motion)
  builder;

  @override
  State<HomePopupHost<T>> createState() => _HomePopupHostState<T>();
}

/// The popup's scale and opacity as it opens and closes.
class HomePopupMotion {
  const HomePopupMotion({required this.scale, required this.opacity});

  final Animation<double> scale;
  final Animation<double> opacity;
}

class _HomePopupHostState<T extends Object> extends State<HomePopupHost<T>>
    with TickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: androidDuration(400),
  );
  late final _close = AnimationController(
    vsync: this,
    duration: androidDuration(233),
  )..addStatusListener(_closed);

  /// 0.5 to 1.02 in 200 ms, then back to 1 in 200 ms.
  late final Animation<double> _scaleIn = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.5,
        end: 1.02,
      ).chain(CurveTween(curve: AndroidInterpolators.emphasizedDecelerate)),
      weight: 200,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.02,
        end: 1.0,
      ).chain(CurveTween(curve: AndroidPathCurve.cubic(0.3, 0, 0.33, 1))),
      weight: 200,
    ),
  ]).animate(_open);
  late final Animation<double> _fadeIn = CurvedAnimation(
    parent: _open,
    curve: const Interval(0, 83 / 400),
  );
  late final Animation<double> _shrink = Tween(begin: 1.0, end: 0.5).animate(
    CurvedAnimation(
      parent: _close,
      curve: AndroidInterpolators.emphasizedAccelerate,
    ),
  );
  late final Animation<double> _fadeOut = Tween(begin: 1.0, end: 0.0).animate(
    CurvedAnimation(parent: _close, curve: const Interval(150 / 233, 1)),
  );
  late final _motion = HomePopupMotion(
    scale: _Product(_scaleIn, _shrink),
    opacity: _Product(_fadeIn, _fadeOut),
  );
  T? _shown;

  @override
  void initState() {
    super.initState();
    widget.request.addListener(_changed);
    _shown = widget.request.value;
    if (_shown != null) _open.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Home went offstage: nothing is left to animate when it returns.
    if (!TickerMode.valuesOf(context).enabled && widget.request.value == null) {
      _shown = null;
    }
  }

  @override
  void didUpdateWidget(covariant HomePopupHost<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.request, widget.request)) {
      oldWidget.request.removeListener(_changed);
      widget.request.addListener(_changed);
      _shown = widget.request.value;
    }
  }

  @override
  void dispose() {
    widget.request.removeListener(_changed);
    _open.dispose();
    _close.dispose();
    super.dispose();
  }

  void _changed() {
    final next = widget.request.value;
    if (next == null) {
      if (_shown == null || _close.isAnimating) return;
      _close.forward(from: 0);
    } else {
      _close.value = 0;
      if (next != _shown) _open.forward(from: 0);
    }
    setState(() => _shown = next ?? _shown);
  }

  void _closed(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (widget.request.value == null) setState(() => _shown = null);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: widget.request.value == null,
      child: widget.builder(context, shown, _motion),
    );
  }
}

class _Product extends CompoundAnimation<double> {
  _Product(Animation<double> first, Animation<double> next)
    : super(first: first, next: next);

  @override
  double get value => first.value * next.value;
}

/// The menu of a held icon (PopupContainerWithArrow): the system options,
/// then the app's shortcuts, beside [anchor].
class HomeItemPopup extends StatelessWidget {
  const HomeItemPopup({
    super.key,
    required this.anchor,
    required this.system,
    required this.shortcuts,
    required this.motion,
    required this.popupKey,
    this.gap = HomePopupMetrics.iconGap,
  });

  /// What it opens for, in the popup's own coordinates.
  final Rect anchor;
  final List<HomePopupEntry> system;
  final List<HomePopupEntry> shortcuts;
  final HomePopupMotion motion;

  /// Marks the rows, so a touch outside them closes the popup.
  final GlobalKey popupKey;
  final double gap;

  @override
  Widget build(BuildContext context) {
    const row = HomePopupMetrics.rowHeight;
    final collapsed = collapsesSystemRows(
      system: system.length,
      shortcuts: shortcuts.length,
    );
    final groups = <({double height, Widget child})>[
      if (system.isNotEmpty)
        collapsed
            ? (height: row, child: _IconRow(entries: system))
            : (height: system.length * row, child: _Group(entries: system)),
      if (shortcuts.isNotEmpty)
        (height: shortcuts.length * row, child: _Group(entries: shortcuts)),
    ];
    if (groups.isEmpty) return const SizedBox.shrink();
    final height =
        groups.fold(0.0, (sum, group) => sum + group.height) +
        (groups.length - 1) * HomePopupMetrics.gap;
    final top = _topOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final place = placeHomePopup(
          target: (
            left: anchor.left,
            top: anchor.top,
            right: anchor.right,
            bottom: anchor.bottom,
          ),
          width: HomePopupMetrics.width,
          height: height,
          bounds: (
            left: HomePopupMetrics.margin,
            top: top,
            right: constraints.maxWidth - HomePopupMetrics.margin,
            bottom: constraints.maxHeight - HomePopupMetrics.margin,
          ),
          arrowInset: HomePopupMetrics.arrowInset,
          arrow: HomePopupMetrics.arrowHeight,
          gap: gap,
        );
        return _PopupFrame(
          place: place,
          motion: motion,
          child: Column(
            key: popupKey,
            children: [
              for (var index = 0; index < groups.length; index++) ...[
                if (index > 0) const SizedBox(height: HomePopupMetrics.gap),
                groups[index].child,
              ],
            ],
          ),
        );
      },
    );
  }

  /// The box Launcher3 places an icon's popup around.
  static Rect iconAnchor(Rect iconRect) => Rect.fromCenter(
    center: iconRect.center,
    width: HomeTileMetrics.iconBox,
    height: HomeTileMetrics.iconBox,
  );
}

/// How high a popup may reach: the status bar stays free.
double _topOf(BuildContext context) => math.max(
  HomePopupMetrics.margin,
  MediaQuery.viewPaddingOf(context).top +
      ReferenceShellMetrics.appStatusInset(MediaQuery.sizeOf(context)),
);

/// Lawnchair's menu for a long press on home's background
/// (OptionsPopupView): separate rows, under the wallpapers when [header]
/// has them.
class HomeOptionsPopup extends StatelessWidget {
  const HomeOptionsPopup({
    super.key,
    required this.at,
    required this.options,
    required this.motion,
    required this.popupKey,
    this.header,
  });

  final Offset at;
  final List<HomePopupEntry> options;
  final HomePopupMotion motion;
  final GlobalKey popupKey;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final header = this.header;
    final highest = _topOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final carousel = constraints.maxWidth * 0.5;
        final width = header == null
            ? HomePopupMetrics.width
            : math.max(
                HomePopupMetrics.width,
                carousel + 2 * HomePopupMetrics.carouselMargin,
              );
        const headerHeight =
            HomePopupMetrics.carouselHeight +
            2 * HomePopupMetrics.carouselMargin;
        final rows = options.length + (header == null ? 0 : 1);
        final height =
            options.length * HomePopupMetrics.rowHeight +
            (header == null ? 0 : headerHeight) +
            math.max(0, rows - 1) * HomePopupMetrics.gap;
        const margin = HomePopupMetrics.margin;
        final top = (at.dy - HomePopupMetrics.optionsAbove - height).clamp(
          highest,
          math.max(highest, constraints.maxHeight - height - margin),
        );
        final left = (at.dx - HomePopupMetrics.arrowInset).clamp(
          margin,
          math.max(margin, constraints.maxWidth - width - margin),
        );
        BorderRadius corners(int index) => rows == 1
            ? BorderRadius.circular(HomePopupMetrics.rowHeight / 2)
            : BorderRadius.vertical(
                top: index == 0
                    ? HomePopupMetrics.outer
                    : HomePopupMetrics.inner,
                bottom: index == rows - 1
                    ? HomePopupMetrics.outer
                    : HomePopupMetrics.inner,
              );
        final first = header == null ? 0 : 1;
        return _PopupFrame(
          place: (
            box: (
              left: left.toDouble(),
              top: top.toDouble(),
              right: left + width,
              bottom: top + height,
            ),
            side: HomePopupSide.beside,
            arrowX: (at.dx - left).clamp(0.0, width).toDouble(),
          ),
          pivotY: 1,
          motion: motion,
          child: Column(
            key: popupKey,
            children: [
              if (header != null)
                _Card(
                  corners: corners(0),
                  child: Padding(
                    padding: const EdgeInsets.all(
                      HomePopupMetrics.carouselMargin,
                    ),
                    child: SizedBox(
                      height: HomePopupMetrics.carouselHeight,
                      width: width - 2 * HomePopupMetrics.carouselMargin,
                      child: header,
                    ),
                  ),
                ),
              for (var index = 0; index < options.length; index++) ...[
                if (index + first > 0)
                  const SizedBox(height: HomePopupMetrics.gap),
                _Card(
                  corners: corners(index + first),
                  child: _Row(entry: options[index]),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Puts the rows at their place with the arrow, growing out of its tip.
class _PopupFrame extends StatelessWidget {
  const _PopupFrame({
    required this.place,
    required this.motion,
    required this.child,
    this.pivotY,
  });

  final HomePopupPlace place;
  final HomePopupMotion motion;
  final Widget child;

  /// Where it grows from without an arrow, -1 top to 1 bottom.
  final double? pivotY;

  @override
  Widget build(BuildContext context) {
    final (:left, :top, :right, :bottom) = place.box;
    final box = Rect.fromLTRB(left, top, right, bottom);
    final arrow = switch (place.side) {
      HomePopupSide.beside => null,
      HomePopupSide.above => box.height - HomePopupMetrics.arrowOverlap,
      HomePopupSide.below =>
        HomePopupMetrics.arrowOverlap - HomePopupMetrics.arrowHeight,
    };
    final pivot = Alignment(
      (place.arrowX / box.width * 2 - 1).clamp(-1.0, 1.0),
      switch (place.side) {
        HomePopupSide.above => 1,
        HomePopupSide.below => -1,
        HomePopupSide.beside => pivotY ?? 0,
      },
    );
    return Stack(
      children: [
        Positioned.fromRect(
          rect: box,
          child: FadeTransition(
            opacity: motion.opacity,
            child: ScaleTransition(
              scale: motion.scale,
              alignment: pivot,
              child: RepaintBoundary(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (arrow != null)
                      Positioned(
                        left: place.arrowX - HomePopupMetrics.arrowWidth / 2,
                        top: arrow,
                        child: CustomPaint(
                          size: const Size(
                            HomePopupMetrics.arrowWidth,
                            HomePopupMetrics.arrowHeight,
                          ),
                          painter: _ArrowPainter(
                            up: place.side == HomePopupSide.below,
                            color: LauncherTones.of(context).popupArrow,
                          ),
                        ),
                      ),
                    child,
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// RoundedArrowDrawable: a triangle with a 2 dp round tip.
class _ArrowPainter extends CustomPainter {
  const _ArrowPainter({required this.up, required this.color});

  final bool up;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = 2 * HomePopupMetrics.dp;
    final half = size.width / 2;
    final side = math.sqrt(half * half + size.height * size.height);
    // The round touches each side this far from the sharp tip.
    final reach = radius * size.height / half;
    final dx = half / side * reach;
    final dy = size.height / side * reach;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(half - dx, size.height - dy)
      ..arcToPoint(
        Offset(half + dx, size.height - dy),
        radius: const Radius.circular(radius),
        clockwise: false,
      )
      ..lineTo(size.width, 0)
      ..close();
    if (up) {
      canvas
        ..translate(0, size.height)
        ..scale(1, -1);
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) =>
      oldDelegate.up != up || oldDelegate.color != color;
}

class _Card extends StatelessWidget {
  const _Card({required this.corners, required this.child});

  final BorderRadius corners;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: LauncherTones.of(context).popup,
    borderRadius: corners,
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.entries});

  final List<HomePopupEntry> entries;

  @override
  Widget build(BuildContext context) => _Card(
    corners: const BorderRadius.all(HomePopupMetrics.outer),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [for (final entry in entries) _Row(entry: entry)],
    ),
  );
}

/// A row: a system icon of 20 dp 16 dp in, or a shortcut's of 35 dp 10 dp
/// in; the text, 14 sp, from 54 dp.
class _Row extends StatelessWidget {
  const _Row({required this.entry});

  final HomePopupEntry entry;

  static const double _textStart = 54 * HomePopupMetrics.dp;
  static const double _imageSize = 35 * HomePopupMetrics.dp;

  String _label(BuildContext context, TextStyle style, double width) {
    if (entry.longLabel.isEmpty) return entry.label;
    final painter = TextPainter(
      text: TextSpan(
        text: entry.longLabel,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final fits = painter.width <= width;
    painter.dispose();
    return fits ? entry.longLabel : entry.label;
  }

  @override
  Widget build(BuildContext context) {
    final color = LauncherTones.of(context).popupForeground;
    final image = entry.image;
    final style = TextStyle(color: color, fontSize: 20.5);
    return InkWell(
      onTap: entry.onSelected,
      child: SizedBox(
        height: HomePopupMetrics.rowHeight,
        child: Row(
          children: [
            SizedBox(
              width: _textStart,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: (image == null ? 16 : 10) * HomePopupMetrics.dp,
                  ),
                  child: image == null
                      ? Icon(entry.icon, size: 29, color: color)
                      : Image(
                          image: image,
                          width: _imageSize,
                          height: _imageSize,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, _, _) =>
                              const SizedBox.square(dimension: _imageSize),
                        ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 14 * HomePopupMetrics.dp),
                child: LayoutBuilder(
                  builder: (context, constraints) => Text(
                    _label(context, style, constraints.maxWidth),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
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

/// The system options as icons alone (system_shortcut_icons_container):
/// 48 dp targets at the end of a 52 dp row.
class _IconRow extends StatelessWidget {
  const _IconRow({required this.entries});

  final List<HomePopupEntry> entries;

  @override
  Widget build(BuildContext context) {
    final color = LauncherTones.of(context).popupForeground;
    return _Card(
      corners: const BorderRadius.all(HomePopupMetrics.outer),
      child: SizedBox(
        height: HomePopupMetrics.rowHeight,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (final entry in entries)
              Semantics(
                button: true,
                label: entry.label,
                child: InkResponse(
                  onTap: entry.onSelected,
                  child: SizedBox.square(
                    dimension: 48 * HomePopupMetrics.dp,
                    child: Icon(entry.icon, size: 29, color: color),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
