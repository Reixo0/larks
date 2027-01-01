import 'package:larks_desktop/src/desktop/shortcut_groups.dart';
import 'package:test/test.dart';

void main() {
  test('actions land where someone would look for them', () {
    expect(shortcutGroupOf('switchWorkspace3'), ShortcutGroup.desks);
    expect(shortcutGroupOf('moveToNextWorkspace'), ShortcutGroup.desks);
    expect(shortcutGroupOf('closeWindow'), ShortcutGroup.windows);
    expect(shortcutGroupOf('toggleMaximize'), ShortcutGroup.windows);
    expect(shortcutGroupOf('volumeUp'), ShortcutGroup.input);
    expect(shortcutGroupOf('nextKeyboardLayout'), ShortcutGroup.input);
    expect(shortcutGroupOf('lockScreen'), ShortcutGroup.system);
  });

  test('keys read as on a keyboard', () {
    expect(shortcutKeys('Super+Ctrl+Left'), ['⊞', 'Ctrl', '←']);
    expect(shortcutKeys('Super+Slash'), ['⊞', '/']);
    expect(shortcutKeys('PageUp'), ['Page Up']);
  });
}
