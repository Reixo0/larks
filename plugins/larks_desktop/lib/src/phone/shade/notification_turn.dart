import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../notifications/notification_pull_expand.dart'
    show playNotificationSpring;
import 'notification_shade_list.dart';

/// A row that takes over another's place: a group's last notification as a
/// card of its own, or a card that became a group. It starts as high as the
/// row it replaces ([from]) and grows or shrinks to its own height, as
/// Android's stack animates a row's height. Without [from] it is only [child].
class NotificationTurn extends StatefulWidget {
  const NotificationTurn({required this.child, this.from, super.key});

  /// Read once, when the row comes.
  final double? from;
  final Widget child;

  @override
  State<NotificationTurn> createState() => _NotificationTurnState();
}

class _NotificationTurnState extends State<NotificationTurn>
    with SingleTickerProviderStateMixin {
  late final double? _from = widget.from;
  late final AnimationController _place = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
    value: _from == null ? 1 : 0,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || _from == null) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _place.value = 1;
    } else {
      _place.addListener(_moved);
      playNotificationSpring(_place, 1);
    }
  }

  void _moved() {
    if (mounted) NotificationShadeList.invalidateOcclusion(context);
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _TurnHeight(from: _from, place: _place, child: widget.child);
}

class _TurnHeight extends SingleChildRenderObjectWidget {
  const _TurnHeight({required this.from, required this.place, super.child});

  final double? from;
  final Animation<double> place;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTurnHeight(from, place);
}

class _RenderTurnHeight extends RenderProxyBox {
  _RenderTurnHeight(this._from, this._place);

  final double? _from;
  final Animation<double> _place;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    if (_from != null) _place.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    if (_from != null) _place.removeListener(markNeedsLayout);
    super.detach();
  }

  bool _clips = false;

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    final from = _from;
    final own = child.size.height;
    final place = _place.value;
    final height = from == null || place == 1
        ? own
        : lerpDouble(from, own, place)!.clamp(0.0, double.infinity);
    size = constraints.constrain(Size(child.size.width, height));
    _clips = size.height < own;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_clips) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    // Sideways a swiped card may leave its row.
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTRB(-size.width, 0, size.width * 2, size.height),
      super.paint,
      oldLayer: layer as ClipRectLayer?,
    );
  }
}
