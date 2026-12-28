import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

import 'icon_shape_paths.dart';

/// What icons are cut to: one of [iconShapePaths].
@immutable
class IconShape {
  const IconShape._(this.name);

  /// The system's shape; a circle, as Android's own, for a name not known.
  factory IconShape.system(String name) =>
      iconShapePaths.containsKey(name) ? IconShape._(name) : circle;

  /// Home's or the folders' own shape, or the [system]'s.
  factory IconShape.own(String name, IconShape system) =>
      iconShapePaths.containsKey(name) ? IconShape._(name) : system;

  static const circle = IconShape._('circle');

  final String name;

  bool get isCircle => name == 'circle';

  /// How round its corners are, 1 as a circle: what a window or a folder
  /// opening out of it starts from.
  double get roundness => iconShapeRoundness[name] ?? 1;

  /// Android's config_icon_mask, or null where Android's own circle is it.
  String? get mask => isCircle ? null : iconShapePaths[name];

  /// The outline in a box of [size].
  Path path(Size size) =>
      (_paths[name] ??= _parse(iconShapePaths[name]!)).transform(
        Matrix4.diagonal3Values(size.width / 100, size.height / 100, 1).storage,
      );

  static final _paths = <String, Path>{};

  static Path _parse(String data) {
    final path = Path();
    writeSvgPathDataToPath(data, _PathWriter(path));
    return path;
  }

  @override
  bool operator ==(Object other) => other is IconShape && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

class _PathWriter extends PathProxy {
  _PathWriter(this.path);

  final Path path;

  @override
  void close() => path.close();

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

/// [child] cut to [shape].
class ShapedIcon extends StatelessWidget {
  const ShapedIcon({super.key, required this.shape, required this.child});

  final IconShape shape;
  final Widget child;

  @override
  Widget build(BuildContext context) => shape.isCircle
      ? ClipOval(child: child)
      : ClipPath(clipper: _ShapeClipper(shape), child: child);
}

class _ShapeClipper extends CustomClipper<Path> {
  const _ShapeClipper(this.shape);

  final IconShape shape;

  @override
  Path getClip(Size size) => shape.path(size);

  @override
  bool shouldReclip(_ShapeClipper oldClipper) => oldClipper.shape != shape;
}
