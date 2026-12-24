import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/rendering.dart' show WindowSurfaceTree;

/// Where [window]'s frame lies in the mobile scene: the app in front fills
/// the area below [topInset], a dialog sits centred over it at its own size,
/// shrunk only to fit ([mobileWindowFrameRect]).
Rect? mobileWindowSceneFrame({
  required LarksWindow window,
  required Size viewSize,
  required double topInset,
}) {
  final frame = window.presentationCoordinateRect;
  if (frame.isEmpty || viewSize.isEmpty) return null;
  final placed = mobileWindowFrameRect(
    frame.size,
    Size(
      viewSize.width,
      (viewSize.height - topInset).clamp(0.0, viewSize.height),
    ),
  );
  return placed.shift(Offset(0.0, topInset));
}

/// Where a dialog's content (its client area, without a title bar) lies in
/// the mobile scene, over its app.
Rect? mobileDialogRect({
  required LarksWindow dialog,
  required Size viewSize,
  required double topInset,
}) {
  final placed = mobileWindowSceneFrame(
    window: dialog,
    viewSize: viewSize,
    topInset: topInset,
  );
  final frame = dialog.presentationCoordinateRect;
  final content = dialog.contentCoordinateRect;
  if (placed == null || content.isEmpty) return null;
  final scale = placed.width / frame.width;
  return Rect.fromLTWH(
    placed.left + (content.left - frame.left) * scale,
    placed.top + (content.top - frame.top) * scale,
    content.width * scale,
    content.height * scale,
  );
}

/// A dialog's content drawn at [content] in the scene. Its surfaces map
/// onto its whole frame ([frame], title bar included), so the frame is laid
/// out around the content and clipped to it: drawing the frame into the
/// content rect would squeeze the dialog against its touches.
class MobileDialogSurface extends StatelessWidget {
  const MobileDialogSurface({
    super.key,
    required this.dialog,
    required this.frame,
    required this.content,
  });

  final LarksWindow dialog;
  final Rect frame;
  final Rect content;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: frame.shift(-content.topLeft),
          child: WindowSurfaceTree(window: dialog, includePopups: true),
        ),
      ],
    ),
  );
}

/// The dialog drawn over its app at its place in a scene of [viewSize].
Widget? mobilePositionedDialog({
  required LarksWindow dialog,
  required Size viewSize,
  required double topInset,
}) {
  final frame = mobileWindowSceneFrame(
    window: dialog,
    viewSize: viewSize,
    topInset: topInset,
  );
  final content = mobileDialogRect(
    dialog: dialog,
    viewSize: viewSize,
    topInset: topInset,
  );
  if (frame == null || content == null) return null;
  // One made for the phone fills it as an app does, with the strips behind
  // the system's bars, which are in its frame.
  final area = dialog.keyboardInset ? frame : content;
  return Positioned.fromRect(
    key: ValueKey<int>(dialog.objectId),
    rect: area,
    child: IgnorePointer(
      child: MobileDialogSurface(
        dialog: dialog,
        frame: frame,
        content: area,
      ),
    ),
  );
}

/// Where a positioned popup window (an X11 override-redirect menu, tooltip or
/// drop-down) lies over the app in front, in the mobile scene's coordinates.
///
/// X11 clients place these themselves in screen coordinates, beside their
/// toplevel rather than inside it, so the mobile stage, which draws only the
/// app's own surface tree, never shows them. They follow the frame of the
/// window they open from, the app or one of its [dialogs], the way the stage
/// maps it.
Rect? mobilePopupSurfaceRect({
  required LarksWindow app,
  required LarksWindow popup,
  required Size viewSize,
  required double topInset,
  List<LarksWindow> dialogs = const <LarksWindow>[],
}) {
  final geometry = popup.geometry;
  if (geometry == null) return null;
  // Another app's menus stay with that app (X11 sets WM_CLASS on them too).
  if (popup.appId.isNotEmpty && popup.appId != app.appId) return null;
  // A dialog's drop-down opens over the dialog.
  var anchor = app;
  for (final dialog in dialogs.reversed) {
    final bounds = dialog.geometry;
    if (bounds != null && bounds.inflate(4.0).contains(geometry.topLeft)) {
      anchor = dialog;
      break;
    }
  }
  final anchorGeometry = anchor.geometry;
  final frame = anchor.presentationCoordinateRect;
  final placed = mobileWindowSceneFrame(
    window: anchor,
    viewSize: viewSize,
    topInset: topInset,
  );
  if (anchorGeometry == null || placed == null) return null;
  final scale = placed.width / frame.width;
  // The popup lies in screen coordinates, the frame in the window's own: its
  // content starts at the content rect's origin, on screen at the window's
  // geometry.
  final content = anchor.contentCoordinateRect;
  final x = geometry.left - anchorGeometry.left + content.left - frame.left;
  final y = geometry.top - anchorGeometry.top + content.top - frame.top;
  return Rect.fromLTWH(
    placed.left + x * scale,
    placed.top + y * scale,
    geometry.width * scale,
    geometry.height * scale,
  );
}
