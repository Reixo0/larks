import 'package:larks_desktop/src/phone/scene/panel_turn.dart';
import 'package:test/test.dart';

void main() {
  test('a spot of the panel follows the turned screen', () {
    expect(turnedPanelSpot(0.5, 0.75, 0), (0.5, 0.75));
    // The fingerprint sensor, low on the upright panel: right, then left.
    expect(turnedPanelSpot(0.5, 0.75, 1), (0.75, 0.5));
    expect(turnedPanelSpot(0.5, 0.75, 3), (0.25, 0.5));
    expect(turnedPanelSpot(0.5, 0.75, 2), (0.5, 0.25));
    // The panel's top left corner goes down the left side, then up right.
    expect(turnedPanelSpot(0, 0, 1), (0, 1));
    expect(turnedPanelSpot(0, 0, 3), (1, 0));
  });
}
