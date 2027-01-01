import 'package:flutter/material.dart';
import 'package:larks_flutter_sdk/localization.dart';

import '../theme/phone_scheme.dart';

/// What a click or a drag takes.
enum ScreenshotMode { window, area, screen }

/// CapivaOS's bar over the frozen picture.
class ScreenshotToolbar extends StatelessWidget {
  const ScreenshotToolbar({
    super.key,
    required this.mode,
    required this.onMode,
    required this.onClose,
  });

  final ScreenshotMode mode;
  final ValueChanged<ScreenshotMode> onMode;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = phoneSchemeOf(context);
    final modes = [
      (
        ScreenshotMode.window,
        Icons.web_asset_rounded,
        l10n.screenshotModeWindow,
      ),
      (ScreenshotMode.area, Icons.crop_free_rounded, l10n.screenshotModeArea),
      (
        ScreenshotMode.screen,
        Icons.fullscreen_rounded,
        l10n.screenshotModeScreen,
      ),
    ];
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(32),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 12, 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: onClose,
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                icon: Icon(Icons.close_rounded, color: scheme.onSurface),
              ),
              const SizedBox(width: 8),
              for (final (index, (value, icon, label)) in modes.indexed) ...[
                if (index > 0) const SizedBox(width: 2),
                _ModeButton(
                  icon: icon,
                  label: label,
                  selected: value == mode,
                  first: index == 0,
                  last: index == modes.length - 1,
                  onTap: () => onMode(value),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.first,
    required this.last,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    const round = Radius.circular(20), square = Radius.circular(4);
    final ink = selected ? scheme.onPrimary : scheme.onSecondaryContainer;
    return Material(
      color: selected ? scheme.primary : scheme.secondaryContainer,
      borderRadius: BorderRadius.horizontal(
        left: selected || first ? round : square,
        right: selected || last ? round : square,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(icon, size: 20, color: ink),
                const SizedBox(width: 8),
                Text(label, style: TextStyle(fontSize: 14, color: ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
