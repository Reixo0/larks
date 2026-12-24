import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/settings.dart';
import 'package:larks_flutter_sdk/state.dart' show larksBridgeProvider;

import '../shade/pixel_media_card.dart';

/// EvolutionX's music ticker (pulse_on_new_tracks): a new song lights the
/// always-on picture for a moment while the screen is dark.
final musicTickerProvider = NotifierProvider<MusicTicker, void>(
  MusicTicker.new,
);

class MusicTicker extends Notifier<void> {
  @override
  void build() {
    ref.listen(
      mediaCardProvider.select(
        (card) => card != null && card.active ? card.playback.title : '',
      ),
      (_, title) {
        if (title.isEmpty) return;
        if (!ref.read(shellSettingsProvider).lockScreen.musicTicker) return;
        final state = WidgetsBinding.instance.lifecycleState;
        final bridge = ref.read(larksBridgeProvider);
        // Asked for while the screen is on, it would only keep it on.
        if (state == null ||
            state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive ||
            bridge.ambientDisplayActive) {
          return;
        }
        bridge.requestAmbientPulse();
      },
    );
  }
}
