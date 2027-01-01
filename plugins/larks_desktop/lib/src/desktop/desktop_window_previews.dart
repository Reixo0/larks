import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/input.dart';

import '../core/output/phone_desk.dart';
import '../core/state/reference_shell_controller.dart';
import 'desktop_menu.dart' show DesktopMenuTail;
import 'desktop_title_bar.dart' show desktopWindowName;

/// The windows of one application, over its button on the bar.
typedef DesktopWindowPreviewsRequest = ({Rect anchor, List<int> windowIds});

final desktopWindowPreviewsProvider =
    NotifierProvider<DesktopWindowPreviews, DesktopWindowPreviewsRequest?>(
      DesktopWindowPreviews.new,
    );

/// Shows the previews once the pointer rests on a button, moves them along
/// from button to button, and takes them away shortly after it leaves both.
class DesktopWindowPreviews extends Notifier<DesktopWindowPreviewsRequest?> {
  Timer? _pending;

  @override
  DesktopWindowPreviewsRequest? build() {
    ref.onDispose(() => _pending?.cancel());
    return null;
  }

  void hover(Rect anchor, List<int> windowIds) {
    _pending?.cancel();
    if (windowIds.isEmpty) return leave();
    final request = (anchor: anchor, windowIds: windowIds);
    if (state != null) {
      state = request;
    } else {
      _pending = Timer(const Duration(milliseconds: 400), () {
        state = request;
      });
    }
  }

  /// The pointer reached the previews.
  void stay() => _pending?.cancel();

  void leave() {
    _pending?.cancel();
    _pending = Timer(const Duration(milliseconds: 200), hide);
  }

  void hide() {
    _pending?.cancel();
    state = null;
  }
}

/// The card with the previews.
class DesktopWindowPreviewsLayer extends ConsumerStatefulWidget {
  const DesktopWindowPreviewsLayer({super.key, required this.buildPreview});

  final Widget Function(BuildContext context, int windowId) buildPreview;

  static const double _width = 236;
  static const double _height = 112;
  static const double _side = 18;
  static const double _header = 52;
  static const double _bottom = 17;
  static const double _tail = 7;

  @override
  ConsumerState<DesktopWindowPreviewsLayer> createState() =>
      _DesktopWindowPreviewsLayerState();
}

class _DesktopWindowPreviewsLayerState
    extends ConsumerState<DesktopWindowPreviewsLayer> {
  DesktopWindowPreviewsRequest? _last;

  @override
  Widget build(BuildContext context) {
    final request = ref.watch(desktopWindowPreviewsProvider);
    final open = request != null;
    final shown = _last = request ?? _last;
    if (shown == null) return const SizedBox.shrink();
    final windowsById = {
      for (final window in ref.watch(
        referenceShellProvider.select((shell) => shell.desk.openAppWindows),
      ))
        window.objectId: window,
    };
    final windows = [for (final id in shown.windowIds) ?windowsById[id]];
    if (windows.isEmpty) return const SizedBox.shrink();
    final within = ref
        .watch(deskDisplayLayoutProvider)
        ?.outputs
        .where((output) => output.logicalRect.contains(shown.anchor.center))
        .firstOrNull
        ?.logicalRect
        .deflate(8);
    if (within == null) return const SizedBox.shrink();
    const layer = DesktopWindowPreviewsLayer._side;
    final natural =
        windows.length * (DesktopWindowPreviewsLayer._width + layer) + layer;
    final width = natural > within.width ? within.width : natural;
    const height =
        DesktopWindowPreviewsLayer._header +
        DesktopWindowPreviewsLayer._height +
        DesktopWindowPreviewsLayer._bottom;
    final left = (shown.anchor.center.dx - width / 2).clamp(
      within.left,
      within.right - width,
    );
    // Clear of the bar, whose buttons are a little smaller than itself.
    final top =
        shown.anchor.top - 5 - DesktopWindowPreviewsLayer._tail - height;
    final color = context.shellColors.surfaceContainerHighest;
    final previews = ref.read(desktopWindowPreviewsProvider.notifier);
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        AnimatedPositioned(
          duration: still || !open
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          left: left,
          top: top,
          width: width,
          height: height + DesktopWindowPreviewsLayer._tail,
          child: ShellInputRegion(
            debugLabel: 'Desktop window previews',
            active: open,
            child: IgnorePointer(
              ignoring: !open,
              child: AnimatedOpacity(
                opacity: open ? 1 : 0,
                duration: still
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                child: MouseRegion(
                  onEnter: (_) => previews.stay(),
                  onExit: (_) => previews.leave(),
                  child: Stack(
                    children: [
                      Positioned(
                        left:
                            shown.anchor.center.dx -
                            left -
                            DesktopWindowPreviewsLayer._tail,
                        bottom: 0,
                        child: CustomPaint(
                          size: const Size(
                            DesktopWindowPreviewsLayer._tail * 2,
                            DesktopWindowPreviewsLayer._tail,
                          ),
                          painter: DesktopMenuTail(color: color, down: true),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: height,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(26),
                            boxShadow: [
                              BoxShadow(
                                color: context.shellColors.shadowSoft,
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.only(left: layer),
                            child: Row(
                              children: [
                                for (final window in windows)
                                  _Preview(
                                    window: window,
                                    child: widget.buildPreview(
                                      context,
                                      window.objectId,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Preview extends ConsumerWidget {
  const _Preview({required this.window, required this.child});

  final LarksWindow window;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.shellColors;
    final previews = ref.read(desktopWindowPreviewsProvider.notifier);
    final shell = ref.read(referenceShellProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(right: DesktopWindowPreviewsLayer._side),
      child: SizedBox(
        width: DesktopWindowPreviewsLayer._width,
        child: Column(
          children: [
            SizedBox(
              height: DesktopWindowPreviewsLayer._header,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      desktopWindowName(context, ref, window),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.textPrimary),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: context.l10n.desktopMenuCloseWindow,
                    child: InkResponse(
                      radius: 18,
                      mouseCursor: ShellMouseCursors.link,
                      onTap: () {
                        previews.hide();
                        shell.closeWindow(window);
                      },
                      child: SizedBox.square(
                        dimension: 32,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            MouseRegion(
              cursor: ShellMouseCursors.link,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  previews.hide();
                  shell.focusWindow(window);
                },
                child: SizedBox(
                  height: DesktopWindowPreviewsLayer._height,
                  width: DesktopWindowPreviewsLayer._width,
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
