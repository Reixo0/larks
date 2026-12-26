import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/models.dart' show LarksWindow;

import '../../core/state/game_session.dart';
import '../shade/quick_settings_panel.dart' show PixelShadeViewport;
import 'game_pad_face.dart';
import 'game_pad_link.dart';

/// The on-screen controller as part of its game's picture: on the card in
/// recents, and on the way there and home.
class GamePadPicture extends ConsumerWidget {
  const GamePadPicture({super.key, required this.window});

  final LarksWindow window;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.watch(
      gameOfWindowProvider((window.objectId, window.appId)),
    );
    if (game == null || game.kind == GameKind.android) {
      return const SizedBox.shrink();
    }
    final pad = ref.watch(gameLibraryProvider.select((l) => l.pad(game.id)));
    if (!pad.on) return const SizedBox.shrink();
    final link = ref.watch(gamePadLinkProvider);
    final switched = link?.window == window.objectId ? link!.areas : null;
    return IgnorePointer(
      child: RepaintBoundary(
        child: PixelShadeViewport(
          child: ListenableBuilder(
            listenable: switched ?? kAlwaysCompleteAnimation,
            builder: (context, _) => _all(pad, switched?.value ?? true),
          ),
        ),
      ),
    );
  }

  Widget _all(GamePad pad, bool areas) => LayoutBuilder(
    builder: (context, box) => Stack(
      children: [
        for (final control in pad.controls(wide: box.maxWidth > box.maxHeight))
          // Those that start anywhere show under a finger only.
          if (!control.floating || !areas)
            _placed(control, pad, box.biggest, areas),
      ],
    ),
  );

  Widget _placed(PadControl control, GamePad pad, Size size, bool areas) {
    final middle = padMiddle(control, size.width, size.height);
    final (:w, :h) = control.extent;
    return Positioned(
      left: middle.x - w / 2,
      top: middle.y - h / 2,
      child: PadFace(
        control: control,
        labels: pad.labels,
        opacity: pad.opacity,
        look: areas && control.kind == PadKind.areas
            ? padSwitchedOn
            : padAtRest,
      ),
    );
  }
}
