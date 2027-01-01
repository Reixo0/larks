import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/actions.dart';
import 'package:larks_flutter_sdk/input.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/state.dart';

import 'shortcut_names.dart';
import '../phone/theme/phone_scheme.dart';
import 'shortcut_groups.dart';

final desktopShortcutListProvider = NotifierProvider<DesktopShortcutList, bool>(
  DesktopShortcutList.new,
);

class DesktopShortcutList extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
  void close() => state = false;
}

/// Shows the list; larksd binds it to Super+/ as Android does.
final class ShortcutListAction implements ShellAction {
  const ShortcutListAction(this._toggle);

  final VoidCallback _toggle;

  /// larksd's name for it, `SHORTCUT_LIST_ACTION`.
  @override
  String get id => 'larks_desktop.shortcutList';
  @override
  String get provider => 'Desktop';
  @override
  String label(BuildContext context) =>
      context.l10n.settingsPermissionsKeyboardShortcutsTitle;
  @override
  String description(BuildContext context) => '';
  @override
  void invoke(ShellActionContext context) => _toggle();
}

/// Every keyboard shortcut, sorted and searchable, over a dimmed desktop.
class DesktopShortcutListLayer extends ConsumerStatefulWidget {
  const DesktopShortcutListLayer({
    super.key,
    required this.displayRect,
    required this.onCustomize,
  });

  final Rect displayRect;
  final VoidCallback onCustomize;

  @override
  ConsumerState<DesktopShortcutListLayer> createState() =>
      _DesktopShortcutListLayerState();
}

typedef _Entry = ({String label, List<String> shortcuts, ShortcutGroup group});

class _DesktopShortcutListLayerState
    extends ConsumerState<DesktopShortcutListLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 250),
        reverseDuration: const Duration(milliseconds: 150),
      )..addStatusListener((status) {
        if (status.isDismissed && mounted) setState(() {});
      });
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'Shortcut search');
  ShortcutGroup _group = ShortcutGroup.system;

  @override
  void dispose() {
    _motion.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _close() => ref.read(desktopShortcutListProvider.notifier).close();

  void _shown(bool open) {
    if (open) {
      _search.clear();
      _group = ShortcutGroup.system;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    } else {
      _focus.unfocus();
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = open ? 1 : 0;
    } else if (open) {
      _motion.forward();
    } else {
      _motion.reverse();
    }
    setState(() {});
  }

  List<_Entry> _entries(BuildContext context) {
    final bindings =
        ref.watch(shortcutConfigurationProvider).configuration?.shortcuts ??
        const <LarksShortcutBinding>[];
    final byLabel = <String, _Entry>{};
    for (final binding in bindings) {
      // Touch gestures are no keys.
      if (binding.shortcut.contains('Swipe')) continue;
      final (label, group) = switch (binding.target) {
        LarksShortcutActionTarget(:final action) => (
          settingsShortcutTargetLabel(context, binding),
          shortcutGroupOf(action.name),
        ),
        LarksShortcutPluginActionTarget(:final id, :final descriptor) => (
          descriptor?.label ?? id,
          ShortcutGroup.system,
        ),
        _ => (
          settingsShortcutTargetLabel(context, binding),
          ShortcutGroup.apps,
        ),
      };
      final known = byLabel[label];
      byLabel[label] = (
        label: label,
        shortcuts: [...?known?.shortcuts, binding.shortcut],
        group: known?.group ?? group,
      );
    }
    return byLabel.values.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(desktopShortcutListProvider, (_, open) => _shown(open));
    final open = ref.watch(desktopShortcutListProvider);
    if (!open && _motion.isDismissed) return const SizedBox.shrink();
    final display = widget.displayRect;
    final card = Rect.fromCenter(
      center: display.center,
      width: (display.width - 48).clamp(0.0, 960.0),
      height: (display.height - 160).clamp(0.0, 768.0),
    );
    return ShellInputRegion(
      debugLabel: 'Keyboard shortcut list',
      active: open,
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: open
          ? ShellKeyboardPolicy.capture
          : ShellKeyboardPolicy.none,
      child: IgnorePointer(
        ignoring: !open,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
          child: FadeTransition(
            opacity: _motion,
            child: Stack(
              children: [
                Positioned.fromRect(
                  rect: display,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                    child: const ColoredBox(color: Color(0x99000000)),
                  ),
                ),
                Positioned.fromRect(rect: card, child: _card(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final query = _search.text.trim().toLowerCase();
    final entries = [
      for (final entry in _entries(context))
        if (query.isEmpty
            ? entry.group == _group
            : entry.label.toLowerCase().contains(query))
          entry,
    ];
    final (names, icons) = (
      {
        ShortcutGroup.system: l10n.shortcutListSystem,
        ShortcutGroup.windows: l10n.shortcutListWindows,
        ShortcutGroup.desks: l10n.shortcutListDesks,
        ShortcutGroup.input: l10n.shortcutListInput,
        ShortcutGroup.apps: l10n.shortcutListApps,
      },
      const {
        ShortcutGroup.system: Icons.desktop_windows_outlined,
        ShortcutGroup.windows: Icons.vertical_split_outlined,
        ShortcutGroup.desks: Icons.view_carousel_outlined,
        ShortcutGroup.input: Icons.keyboard_outlined,
        ShortcutGroup.apps: Icons.apps_rounded,
      },
    );
    return Theme(
      data: ThemeData(colorScheme: scheme, useMaterial3: true),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    const SizedBox(width: 180),
                    Expanded(
                      child: Text(
                        l10n.settingsPermissionsKeyboardShortcutsTitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 24, color: scheme.onSurface),
                      ),
                    ),
                    SizedBox(
                      width: 180,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () {
                              _close();
                              widget.onCustomize();
                            },
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: Text(l10n.shortcutListCustomize),
                          ),
                          IconButton(
                            onPressed: _close,
                            tooltip: MaterialLocalizations.of(context)
                                .closeButtonTooltip,
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 240,
                      child: Column(
                        children: [
                          TextField(
                            controller: _search,
                            focusNode: _focus,
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(
                              fontSize: 16,
                              color: scheme.onSurface,
                            ),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search_rounded),
                              hintText: l10n.shortcutListSearch,
                              border: InputBorder.none,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final group in ShortcutGroup.values)
                            _GroupRow(
                              icon: icons[group]!,
                              label: names[group]!,
                              selected: query.isEmpty && group == _group,
                              onTap: () => setState(() {
                                _search.clear();
                                _group = group;
                              }),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 48),
                    Expanded(
                      child: entries.isEmpty
                          ? Center(
                              child: Text(
                                l10n.shortcutListEmpty,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: entries.length,
                              separatorBuilder: (_, _) => Divider(
                                height: 1,
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                              itemBuilder: (_, index) => _entry(entries[index]),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entry(_Entry entry) {
    final scheme = phoneSchemeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              entry.label,
              style: TextStyle(fontSize: 14, color: scheme.onSurface),
            ),
          ),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                for (final shortcut in entry.shortcuts)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final key in shortcutKeys(shortcut))
                        Container(
                          height: 32,
                          constraints: const BoxConstraints(minWidth: 32),
                          margin: const EdgeInsets.only(left: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            key,
                            style: TextStyle(
                              fontSize: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final ink = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              const SizedBox(width: 24),
              Icon(icon, size: 22, color: ink),
              const SizedBox(width: 14),
              Expanded(
                child: Text(label, style: TextStyle(fontSize: 16, color: ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
