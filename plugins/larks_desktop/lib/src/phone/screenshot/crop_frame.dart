/// The frame that crops a partial screenshot, by the rules of SystemUI's
/// CropView: four edges with a handle each, the corners, and the middle that
/// moves it whole. Its edges are fractions of the picture.
library;

import 'dart:math' as math;

/// What a finger holds of the frame: up to one edge each way, or all of it.
typedef CropGrip = ({bool left, bool top, bool right, bool bottom});

const CropGrip cropMiddle = (left: true, top: true, right: true, bottom: true);

class CropFrame {
  const CropFrame(this.left, this.top, this.right, this.bottom);

  static const full = CropFrame(0, 0, 1, 1);

  /// How near an edge a finger takes it, in dp; and how near each other two
  /// edges may come.
  static const double reach = 24;

  final double left, top, right, bottom;

  /// What a finger at (x, y) takes, in dp from the picture's corner; null
  /// when it takes nothing. [width] and [height] are the picture's, in dp.
  CropGrip? gripAt(double x, double y, double width, double height) {
    bool near(double at, double edge) => (at - edge).abs() < reach;
    final (l, r) = (left * width, right * width);
    final (t, b) = (top * height, bottom * height);
    final nearLeft = near(x, l);
    final nearRight = !nearLeft && near(x, r);
    final nearTop = near(y, t);
    final nearBottom = !nearTop && near(y, b);
    if (nearTop || nearBottom || nearLeft || nearRight) {
      return (left: nearLeft, top: nearTop, right: nearRight, bottom: nearBottom);
    }
    return x > l && x < r && y > t && y < b ? cropMiddle : null;
  }

  /// The frame after a finger that took [grip] of this one moved by (dx, dy)
  /// dp.
  CropFrame moved(
    CropGrip grip,
    double dx,
    double dy,
    double width,
    double height,
  ) {
    if (width <= 0 || height <= 0) return this;
    final (fx, fy) = (dx / width, dy / height);
    if (grip == cropMiddle) {
      final x = fx.clamp(-left, 1 - right);
      final y = fy.clamp(-top, 1 - bottom);
      return CropFrame(left + x, top + y, right + x, bottom + y);
    }
    final (gapX, gapY) = (reach / width, reach / height);
    return CropFrame(
      grip.left ? (left + fx).clamp(0, math.max(0, right - gapX)) : left,
      grip.top ? (top + fy).clamp(0, math.max(0, bottom - gapY)) : top,
      grip.right ? (right + fx).clamp(math.min(1, left + gapX), 1) : right,
      grip.bottom ? (bottom + fy).clamp(math.min(1, top + gapY), 1) : bottom,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CropFrame &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'CropFrame($left, $top, $right, $bottom)';
}

/// What a partial screenshot is taken for: kept, or kept and then opened in
/// Markup or shared.
enum CropPurpose { save, edit, share }

/// The purpose of the picture about to be saved, from the crop page to the
/// screenshot shelf. One that never came is forgotten.
class CropHandover {
  static const _expires = Duration(seconds: 2);

  /// Where on the screen the picture was, as left, top, width and height:
  /// Markup's grows from there.
  (double, double, double, double)? place;
  CropPurpose? _purpose;
  DateTime? _since;

  void leave(
    CropPurpose purpose,
    DateTime now, {
    (double, double, double, double)? place,
  }) {
    this.place = place;
    _purpose = purpose;
    _since = now;
  }

  CropPurpose? take(DateTime now) {
    final (purpose, since) = (_purpose, _since);
    _purpose = _since = null;
    return since != null && now.difference(since) <= _expires ? purpose : null;
  }
}
