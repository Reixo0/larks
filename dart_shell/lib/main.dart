import 'package:larks_desktop/larks_desktop.dart';
import 'package:larks_flutter_sdk/shell.dart';
import 'package:larks_launcher/larks_launcher.dart';
import 'package:larks_pets/larks_pets.dart';
import 'package:larks_top_bar/larks_top_bar.dart';

Future<void> main() async {
  await runLarksShell(
    shell: const ReferenceDesktop(
      surfaces: [TopBarPlugin(), TopStripPlugin()],
      workArea: TopBarWorkArea(),
      launcher: LauncherPlugin(),
      actions: [OpenApplicationsAction()],
      petHolds: PerchHolds(),
      petShadows: ContactShadows(),
    ).createShell(),
  );
}
