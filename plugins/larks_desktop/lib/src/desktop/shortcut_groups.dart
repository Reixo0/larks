/// Sorting shortcuts for the list of them; free of Flutter.
enum ShortcutGroup { system, windows, desks, input, apps }

/// The group of one of larksd's actions, by its [name].
ShortcutGroup shortcutGroupOf(String name) {
  final lower = name.toLowerCase();
  bool has(List<String> parts) => parts.any(lower.contains);
  if (lower.contains('workspace')) return ShortcutGroup.desks;
  if (has(const [
    'window',
    'maximize',
    'fullscreen',
    'resize',
    'focus',
    'swap',
    'overview',
  ])) {
    return ShortcutGroup.windows;
  }
  if (has(const ['volume', 'brightness', 'keyboard', 'pointer'])) {
    return ShortcutGroup.input;
  }
  return ShortcutGroup.system;
}

/// The keys of [shortcut] as they are written on a keyboard.
List<String> shortcutKeys(String shortcut) => [
  for (final key in shortcut.split('+'))
    switch (key) {
      'Super' => '⊞',
      'Slash' => '/',
      'Minus' => '-',
      'Equal' => '=',
      'Comma' => ',',
      'Period' => '.',
      'Left' => '←',
      'Right' => '→',
      'Up' => '↑',
      'Down' => '↓',
      'Escape' => 'Esc',
      _ => key.replaceAllMapped(RegExp('(?<=[a-z])(?=[A-Z])'), (_) => ' '),
    },
];
