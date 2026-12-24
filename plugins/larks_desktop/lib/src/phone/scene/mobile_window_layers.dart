import 'package:larks_desktop/src/core/state/reference_shell_controller.dart';
import 'package:larks_desktop/src/core/state/reference_shell_presentation.dart';

import 'package:larks_flutter_sdk/rendering.dart' show FrostedBackdrop;

import '../recents/app_deck_layer.dart';
import '../shade/shade_progress.dart';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../../core/state/quick_settings.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/rendering.dart' show WindowSurfaceTree;

import 'mobile_popup_surfaces.dart';
import 'mobile_primary_window_stage.dart';
import '../../core/output/phone_desk.dart';

/// Sheets that dim the app under them by themselves: Android's share sheet
/// (LarksDroid's window for IntentResolver) and Files' window for choosing.
const _ownDim = {'com.android.intentresolver', 'org.larks.FilePicker'};

/// The app in front at rest. While the deck presents, it draws the apps.
class MobilePrimaryWindowLayer extends ConsumerWidget {
  const MobilePrimaryWindowLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = ref.watch(
      referenceShellProvider.select(
        (state) => (
          window: state.primaryWindow,
          homeActive: state.homeTransitionActive,
          popups: state.positionedPopupSurfaces,
          dialogs: state.primaryDialogs,
        ),
      ),
    );
    final window = visual.window;
    if (window == null) return const SizedBox.shrink();
    final deck = ref.read(referenceShellProvider.notifier).deck;
    final topInset = ref.watch(mobilePresentationTopInsetProvider);
    // The shade's frosted glass hides the app completely once established.
    // Leaving the app in the scene would composite it, and everything above
    // it, for every frame the shade moves or the app draws behind it.
    final shadeOccludes = shadeFrostOccludes(context);
    return ValueListenableBuilder<bool>(
      valueListenable: deck.presenting,
      builder: (context, presenting, _) {
        final hidden = presenting || visual.homeActive;
        // An in-bundle app's widget tree can live in one place at a time.
        if (window.isLocalFlutter && hidden) {
          return const SizedBox.shrink();
        }
        return ValueListenableBuilder<bool>(
          valueListenable: ref.watch(shadeCoversProvider),
          builder: (context, shadeCovers, stage) => Positioned.fill(
            child: Offstage(
              offstage: shadeOccludes && shadeCovers,
              child: stage,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final view = constraints.biggest;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: topInset),
                    child: MobilePrimaryWindowStage(
                      currentWindow: window,
                      opacity: hidden ? 0.0 : 1.0,
                    ),
                  ),
                  // The app's dialogs sit centred over it, which Android's
                  // dim (Material's 32 %) sets apart; the input layout gives
                  // them the touches. Android's share sheet and the file window
                  // bring their own dim, which fades with their slide.
                  if (!hidden && visual.dialogs.isNotEmpty) ...[
                    if (visual.dialogs.any(
                      (dialog) => !_ownDim.contains(dialog.appId),
                    ))
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: ColoredBox(color: Color(0x52000000)),
                        ),
                      ),
                    for (final dialog in visual.dialogs)
                      ?mobilePositionedDialog(
                        dialog: dialog,
                        viewSize: view,
                        topInset: topInset,
                      ),
                  ],
                  // The app's X11 menus and tooltips, which it places beside
                  // its window; the input layout routes their touches.
                  if (!hidden)
                    for (final popup in visual.popups)
                      if (mobilePopupSurfaceRect(
                            app: window,
                            popup: popup,
                            viewSize: view,
                            topInset: topInset,
                            dialogs: visual.dialogs,
                          )
                          case final rect?)
                        Positioned.fromRect(
                          key: ValueKey<int>(popup.objectId),
                          rect: rect,
                          child: IgnorePointer(
                            child: WindowSurfaceTree(
                              window: popup,
                              includePopups: true,
                            ),
                          ),
                        ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class MobileAppDeckLayer extends ConsumerWidget {
  const MobileAppDeckLayer({
    super.key,
    this.backdrop,
    required this.onPresentationChanged,
    this.onProgressChanged,
  });

  /// The scene behind recents, frosted once for its translucent cards.
  final ValueListenable<FrostedBackdrop?>? backdrop;
  final ValueChanged<bool> onPresentationChanged;
  final ValueChanged<double>? onProgressChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recents = ref.watch(
      referenceShellProvider.select((state) => state.overviewVisible),
    );
    final controller = ref.read(referenceShellProvider.notifier);
    final deskBeside = ref.watch(phoneDeskProvider) != null;
    // A new window snapshot brings the apps' dialogs to their cards.
    final platform = ref.watch(
      referenceShellProvider.select((state) => state.platform),
    );
    return AppDeckLayer(
      deck: controller.deck,
      // The phone's apps; beside a desk the desk's stay off the deck.
      windows: ref.watch(
        referenceShellProvider.select((state) => state.openAppWindows),
      ),
      dialogsOf: (window) => platform.dialogsOf(window.objectId),
      recents: recents,
      backdrop: backdrop,
      onPresentationChanged: onPresentationChanged,
      onProgressChanged: onProgressChanged,
      onCloseRecents: controller.closeOverview,
      onDismissWindow: controller.dismissFromRecents,
      onOpenWindow: controller.openFromRecents,
      onMoveWindowToDesk: deskBeside ? controller.moveToDesk : null,
      // Android screenshots the task; here the app comes back to the
      // screen first and is captured once it fills it.
      onScreenshot: (window) {
        controller.openFromRecents(window);
        final settings = ref.read(quickSettingsProvider.notifier);
        Future<void>.delayed(
          const Duration(milliseconds: 450),
          settings.takeScreenshot,
        );
      },
    );
  }
}
