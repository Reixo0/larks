import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../../phone/theme/phone_scheme.dart';
import 'desk_file_icon.dart';
import 'desk_folder.dart' show DeskFolderIcon;
import 'desk_items.dart';
import 'desk_items_controller.dart';

/// What is dragged to the desktop from the launcher or a window, and where
/// the pointer has it. It lands only once it is [out] of where it came from.
typedef DeskCarried = ({List<DeskItem> items, Offset at, bool out});

final deskCarriedProvider = NotifierProvider<DeskCarrying, DeskCarried?>(
  DeskCarrying.new,
);

class DeskCarrying extends Notifier<DeskCarried?> {
  static PointerRouter get _routes => GestureBinding.instance.pointerRouter;

  PointerRoute? _route;
  StreamSubscription<Offset>? _pointer;
  Rect _from = Rect.zero;
  VoidCallback? _onOut;

  @override
  DeskCarried? build() {
    final actions = ref.watch(larksBridgeProvider).shellActions.listen(_files);
    ref.onDispose(() {
      unawaited(actions.cancel());
      _stop();
    });
    return null;
  }

  /// Takes an application out of [from]. The pointer is followed from here,
  /// since its tile goes with the launcher when [onOut] closes that.
  void takeApp(
    String appId,
    Offset at, {
    required Rect from,
    required VoidCallback onOut,
  }) {
    if (ref.read(deskItemsProvider).locked) return;
    _stop();
    _from = from;
    _onOut = onOut;
    _routes.addGlobalRoute(_route = _follow);
    state = (items: [DeskItem.app(appId)], at: at, out: false);
  }

  void _follow(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _move(event.position);
    } else if (event is PointerUpEvent) {
      _drop(event.position);
    } else if (event is PointerCancelEvent) {
      _end();
    }
  }

  void _over(PointerEvent event) {
    if (event is PointerHoverEvent || event is PointerMoveEvent) {
      _move(event.position);
    }
  }

  void _files(LarksShellActionEvent event) {
    switch (event.action) {
      case LarksShellAction.filesDragged:
        if (ref.read(deskItemsProvider).locked) return;
        _stop();
        _from = Rect.zero;
        final items = [...event.paths.map(DeskItem.file)];
        if (items.isEmpty) return;
        // Over a window the pointer comes from larksd, elsewhere as events.
        _pointer = ref.read(larksBridgeProvider).cursorPositions.listen(_move);
        _routes.addGlobalRoute(_route = _over);
        state = (items: items, at: event.at, out: true);
      case LarksShellAction.filesDropped:
        _end();
        ref
            .read(deskItemsProvider.notifier)
            .bring(event.paths.map(DeskItem.file), event.at);
      case LarksShellAction.filesDragEnded:
        _end();
      default:
        break;
    }
  }

  void _move(Offset at) {
    final carried = state;
    if (carried == null) return;
    final out = carried.out || !_from.contains(at);
    if (out && !carried.out) _onOut?.call();
    state = (items: carried.items, at: at, out: out);
  }

  void _drop(Offset at) {
    _move(at);
    final carried = state;
    _end();
    if (carried != null && carried.out) {
      ref.read(deskItemsProvider.notifier).bring(carried.items, at);
    }
  }

  void _end() {
    _stop();
    state = null;
  }

  void _stop() {
    if (_route case final route?) _routes.removeGlobalRoute(route);
    _route = null;
    unawaited(_pointer?.cancel());
    _pointer = null;
    _onOut = null;
  }
}

/// Draws it under the pointer, over every window.
class DeskCarriedLayer extends ConsumerWidget {
  const DeskCarriedLayer({super.key, required this.buildIcon});

  final Widget Function(BuildContext context, String appId) buildIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final carried = ref.watch(deskCarriedProvider);
    if (carried == null) return const SizedBox.shrink();
    final first = carried.items.first;
    final count = carried.items.length;
    final scheme = phoneSchemeOf(context);
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: Rect.fromCenter(
              center: carried.at,
              width: DeskFolderIcon.size,
              height: DeskFolderIcon.size,
            ),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (first.kind == DeskItemKind.app)
                  buildIcon(context, first.apps.single)
                else
                  DeskFileIcon(path: first.path),
                if (count > 1)
                  Positioned(
                    top: -8,
                    right: -8,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      height: 22,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
