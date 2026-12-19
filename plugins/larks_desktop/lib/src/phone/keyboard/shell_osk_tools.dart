part of 'shell_osk_panel.dart';

// Gboard's toolbar, suggestion strip, tools menu and its customize page,
// and the Text editing panel.

IconData _toolIcon(_OskTool tool) => switch (tool) {
  _OskTool.clipboard => Icons.assignment_outlined,
  _OskTool.emoji => Icons.emoji_emotions_outlined,
  _OskTool.textEditing => Icons.text_fields_rounded,
  _OskTool.pcKeys => Icons.keyboard_outlined,
  _OskTool.oneHanded => Icons.smartphone_rounded,
};

String _toolLabel(_OskTool tool) => switch (tool) {
  _OskTool.clipboard => 'Clipboard',
  _OskTool.emoji => 'Emoji',
  _OskTool.textEditing => 'Text editing',
  _OskTool.pcKeys => 'PC keys',
  _OskTool.oneHanded => 'One-handed',
};

/// The width of the strip's two fixed ends: the menu button on the left,
/// the hide arrow on the right.
const _stripEndDp = 52.0;

/// The menu button, always at the strip's left end.
class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.dp,
    required this.open,
    required this.onTap,
  });

  final double dp;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return SizedBox(
      width: _stripEndDp * dp,
      child: _ToolbarIconButton(
        dp: dp,
        icon: open ? Icons.arrow_back_rounded : Icons.grid_view_rounded,
        semanticLabel: open ? 'Close tools menu' : 'Tools menu',
        color: open ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
        fill: open ? scheme.secondaryContainer : null,
        onTap: onTap,
      ),
    );
  }
}

/// The hide arrow, always at the strip's right end, where Gboard has its
/// microphone.
class _HideButton extends StatelessWidget {
  const _HideButton({required this.dp, required this.onTap});

  final double dp;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return SizedBox(
      width: _stripEndDp * dp,
      child: onTap == null
          ? null
          : _ToolbarIconButton(
              dp: dp,
              icon: Icons.keyboard_arrow_down_rounded,
              semanticLabel: 'Hide keyboard',
              color: scheme.onSurfaceVariant,
              onTap: onTap!,
            ),
    );
  }
}

/// Gboard's toolbar: the menu button, the user's tools spread between, the
/// hide arrow.
class _GboardToolbar extends StatelessWidget {
  const _GboardToolbar({
    super.key,
    required this.dp,
    required this.pcKeys,
    required this.oneHanded,
    required this.tools,
    required this.menuOpen,
    required this.onTools,
    required this.onActivateTool,
    required this.onDismiss,
  });

  final double dp;
  final bool pcKeys;
  final bool oneHanded;
  final List<_OskTool> tools;
  final bool menuOpen;
  final VoidCallback onTools;
  final ValueChanged<_OskTool> onActivateTool;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Row(
      children: [
        _MenuButton(dp: dp, open: menuOpen, onTap: onTools),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final tool in tools)
                _ToolbarIconButton(
                  dp: dp,
                  icon: _toolIcon(tool),
                  semanticLabel: _toolLabel(tool),
                  color: _toolOn(tool, pcKeys: pcKeys, oneHanded: oneHanded)
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  fill: _toolOn(tool, pcKeys: pcKeys, oneHanded: oneHanded)
                      ? scheme.primaryContainer
                      : null,
                  onTap: () => onActivateTool(tool),
                ),
            ],
          ),
        ),
        _HideButton(dp: dp, onTap: onDismiss),
      ],
    );
  }
}

bool _toolOn(_OskTool tool, {required bool pcKeys, required bool oneHanded}) =>
    (tool == _OskTool.pcKeys && pcKeys) ||
    (tool == _OskTool.oneHanded && oneHanded);

/// Three suggestions between the menu button and the hide arrow.
class _SuggestionStrip extends StatelessWidget {
  const _SuggestionStrip({
    super.key,
    required this.dp,
    required this.strip,
    required this.onSelected,
    required this.onTools,
    required this.onDismiss,
  });

  final double dp;
  final _Strip strip;
  final ValueChanged<String>? onSelected;
  final VoidCallback onTools;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final slots = [strip.left, strip.center, strip.right];
    final divider = SizedBox(
      width: 1,
      height: 18 * dp,
      child: ColoredBox(color: scheme.outlineVariant.withValues(alpha: 0.7)),
    );
    return Row(
      children: [
        _MenuButton(dp: dp, open: false, onTap: onTools),
        for (var index = 0; index < slots.length; index++) ...[
          if (index > 0) divider,
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: slots[index] == null || onSelected == null
                  ? null
                  : () => onSelected!(slots[index]!),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6 * dp),
                  child: _SuggestionText(
                    slots[index] ?? '',
                    style: ShellText.cardTitle.copyWith(
                      color: scheme.onSurface,
                      fontSize: 17.0 * dp,
                      fontWeight: index == 1 && strip.committing
                          ? FontWeight.w600
                          : FontWeight.w400,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        _HideButton(dp: dp, onTap: onDismiss),
      ],
    );
  }
}

/// A suggestion as Gboard draws one that is too long for its slot
/// (measured on Android 2026-12-19, evox-capture-20261219 40-43): first
/// squeezed sideways, never smaller, down to [_minSqueeze] of its width;
/// past that, still squeezed that much, it loses letters from the middle
/// ("internaci…lización"), so both ends of the word stay readable.
class _SuggestionText extends StatelessWidget {
  const _SuggestionText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  static const double _minSqueeze = 0.7;

  double _width(String value, TextDirection direction) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: direction,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth;
        var shown = text;
        var width = _width(shown, direction);
        if (room.isFinite && width > room / _minSqueeze) {
          // Keep as many letters as fit at the full squeeze, half from
          // each end (the extra one at the start, as Gboard does).
          final letters = text.characters.toList();
          var keep = letters.length - 1;
          while (keep > 2) {
            final head = (keep + 1) ~/ 2;
            final tail = keep - head;
            shown =
                '${letters.take(head).join()}\u2026'
                '${letters.skip(letters.length - tail).join()}';
            width = _width(shown, direction);
            if (width <= room / _minSqueeze) break;
            keep--;
          }
        }
        final squeeze = !room.isFinite || width <= room
            ? 1.0
            : math.max(_minSqueeze, room / width);
        final line = Text(
          shown,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: style,
        );
        if (squeeze == 1.0) return line;
        return SizedBox(
          width: room,
          child: ClipRect(
            child: OverflowBox(
              maxWidth: double.infinity,
              child: Transform.scale(scaleX: squeeze, scaleY: 1, child: line),
            ),
          ),
        );
      },
    );
  }
}

/// One tool in the menu or on the customize page: a round button with its
/// name under it.
class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.dp,
    required this.tool,
    required this.on,
    this.lifted = false,
  });

  final double dp;
  final _OskTool tool;
  final bool on;
  final bool lifted;

  static const circleDp = 52.0;
  static const tileWidthDp = 74.0;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final circle = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16 * dp),
        color: on
            ? scheme.primaryContainer
            : lifted
            ? scheme.surfaceContainerHighest
            : scheme.surfaceContainerHigh,
        boxShadow: lifted
            ? [
                BoxShadow(
                  color: scheme.shadow.withValues(alpha: 0.3),
                  blurRadius: 10 * dp,
                  offset: Offset(0, 3 * dp),
                ),
              ]
            : null,
      ),
      child: SizedBox(
        width: tileWidthDp * dp,
        height: circleDp * dp,
        child: Icon(
          _toolIcon(tool),
          size: 24 * dp,
          color: on ? scheme.onPrimaryContainer : scheme.onSurface,
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        circle,
        SizedBox(height: 6 * dp),
        Text(
          _toolLabel(tool),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: ShellText.cardTitle.copyWith(
            color: scheme.onSurfaceVariant,
            fontSize: 12.5 * dp,
            fontWeight: FontWeight.w500,
            height: 1,
          ),
        ),
      ],
    );
  }
}

/// Gboard's tools menu, always ready to customize: it covers the toolbar,
/// whose tools sit between the back arrow and the hide arrow, and the menu's
/// tools under "Hold and drag to customize". A tap uses a tool; a held tool
/// follows the finger, the others make room, and it lands where it is let
/// go, on the toolbar or in the menu.
class _ToolsMenu extends StatefulWidget {
  const _ToolsMenu({
    required this.dp,
    required this.stripHeight,
    required this.toolbar,
    required this.menu,
    required this.pcKeys,
    required this.oneHanded,
    required this.bottomPadding,
    required this.onActivateTool,
    required this.onPickUp,
    required this.onChanged,
    required this.onClose,
    required this.onDismiss,
  });

  final double dp;
  final double stripHeight;
  final List<_OskTool> toolbar;
  final List<_OskTool> menu;
  final bool pcKeys;
  final bool oneHanded;
  final double bottomPadding;
  final ValueChanged<_OskTool> onActivateTool;
  final VoidCallback onPickUp;
  final void Function(List<_OskTool> toolbar, List<_OskTool> menu) onChanged;
  final VoidCallback onClose;
  final VoidCallback? onDismiss;

  @override
  State<_ToolsMenu> createState() => _ToolsMenuState();
}

class _ToolsMenuState extends State<_ToolsMenu> {
  _OskTool? _held;
  Offset _finger = Offset.zero;

  /// Where the held tool would land: on the toolbar or in the menu, at
  /// this index.
  bool _toToolbar = false;
  int _index = 0;

  /// The tool just let go, which glides into place.
  _OskTool? _landing;

  double get dp => widget.dp;

  ({
    Rect bar,
    double gridLeft,
    double gridTop,
    double cellWidth,
    double cellHeight,
  })
  _layout(Size size) {
    final end = _stripEndDp * dp;
    final left = 8 * dp;
    return (
      bar: Rect.fromLTWH(end, 0, size.width - 2 * end, widget.stripHeight),
      gridLeft: left,
      gridTop: widget.stripHeight + 40 * dp,
      cellWidth: (size.width - 2 * left) / 4,
      cellHeight: 92 * dp,
    );
  }

  /// The lists as they look with the held tool at its target.
  (List<_OskTool>, List<_OskTool>) _arranged() {
    final held = _held;
    final bar = [...widget.toolbar];
    final menu = [...widget.menu];
    if (held == null) return (bar, menu);
    bar.remove(held);
    menu.remove(held);
    if (_toToolbar) {
      bar.insert(_index.clamp(0, bar.length), held);
      if (bar.length > _maxToolbarTools) menu.insert(0, bar.removeLast());
    } else {
      menu.insert(_index.clamp(0, menu.length), held);
    }
    return (bar, menu);
  }

  /// The toolbar spreads its tools evenly, as the keyboard's toolbar does.
  Rect _barRect(Size size, int index, int count) {
    final l = _layout(size);
    // Row(spaceEvenly) of 48dp buttons, as in _GboardToolbar.
    final button = 48 * dp;
    final gap = (l.bar.width - button * count) / (count + 1);
    final center = Offset(
      l.bar.left + gap * (index + 1) + button * (index + 0.5),
      l.bar.center.dy,
    );
    // The toolbar button's own box: tools stay where they were.
    return Rect.fromCenter(center: center, width: 48 * dp, height: 44 * dp);
  }

  Rect _cellRect(Size size, int index) {
    final l = _layout(size);
    return Rect.fromLTWH(
      l.gridLeft + l.cellWidth * (index % 4),
      l.gridTop + l.cellHeight * (index ~/ 4),
      l.cellWidth,
      l.cellHeight,
    );
  }

  _OskTool? _toolAt(Size size, Offset position) {
    final bar = widget.toolbar;
    for (var i = 0; i < bar.length; i++) {
      if (_barRect(size, i, bar.length).inflate(8 * dp).contains(position)) {
        return bar[i];
      }
    }
    for (var i = 0; i < widget.menu.length; i++) {
      if (_cellRect(size, i).contains(position)) return widget.menu[i];
    }
    return null;
  }

  void _target(Size size, Offset position) {
    final l = _layout(size);
    final held = _held!;
    if (position.dy < l.gridTop - 12 * dp) {
      final others = widget.toolbar.where((tool) => tool != held).length;
      final count = math.min(others + 1, _maxToolbarTools);
      final slot = ((position.dx - l.bar.left) / (l.bar.width / count)).floor();
      _toToolbar = true;
      _index = slot.clamp(0, count - 1);
    } else {
      final others = widget.menu.where((tool) => tool != held).length;
      final column = ((position.dx - l.gridLeft) / l.cellWidth).floor().clamp(
        0,
        3,
      );
      final row = math.max(
        0,
        ((position.dy - l.gridTop) / l.cellHeight).floor(),
      );
      _toToolbar = false;
      _index = (row * 4 + column).clamp(0, others);
    }
  }

  bool _on(_OskTool tool) =>
      _toolOn(tool, pcKeys: widget.pcKeys, oneHanded: widget.oneHanded);

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final l = _layout(size);
        final (bar, menu) = _arranged();

        Widget place(_OskTool tool, bool onBar, int index) {
          final held = tool == _held;
          final Rect rect;
          if (held) {
            final home = onBar
                ? _barRect(size, index, bar.length)
                : _cellRect(size, index);
            rect = Rect.fromCenter(
              center: _finger.translate(0, onBar ? 0 : 20 * dp),
              width: home.width,
              height: home.height,
            );
          } else {
            rect = onBar
                ? _barRect(size, index, bar.length)
                : _cellRect(size, index);
          }
          final on = _on(tool);
          final Widget child;
          if (onBar) {
            // As on the toolbar, with Gboard's tile colour behind each tool.
            final lifted = held || _landing == tool;
            child = Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: on
                      ? scheme.primaryContainer
                      : lifted
                      ? scheme.surfaceContainerHighest
                      : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(10 * dp),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 10 * dp,
                    vertical: 5 * dp,
                  ),
                  child: Icon(
                    _toolIcon(tool),
                    size: 22.5 * dp,
                    color: on
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          } else {
            child = Align(
              alignment: Alignment.topCenter,
              child: _ToolTile(
                dp: dp,
                tool: tool,
                on: on,
                lifted: held || _landing == tool,
              ),
            );
          }
          return AnimatedPositioned.fromRect(
            key: ValueKey(tool),
            rect: rect,
            duration: held ? Duration.zero : androidDuration(180),
            curve: AndroidInterpolators.standardDecelerate,
            onEnd: () {
              if (_landing == tool) setState(() => _landing = null);
            },
            child: AnimatedScale(
              scale: held ? 1.1 : 1.0,
              duration: androidDuration(120),
              child: child,
            ),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final tool = _toolAt(size, details.localPosition);
            if (tool != null) widget.onActivateTool(tool);
          },
          onLongPressStart: (details) {
            final tool = _toolAt(size, details.localPosition);
            if (tool == null) return;
            widget.onPickUp();
            setState(() {
              _held = tool;
              _landing = null;
              _finger = details.localPosition;
              _target(size, details.localPosition);
            });
          },
          onLongPressMoveUpdate: (details) {
            if (_held == null) return;
            setState(() {
              _finger = details.localPosition;
              _target(size, details.localPosition);
            });
          },
          onLongPressEnd: (_) {
            final held = _held;
            if (held == null) return;
            final (bar, menu) = _arranged();
            setState(() {
              _held = null;
              _landing = held;
            });
            widget.onChanged(bar, menu);
          },
          onLongPressCancel: () {
            if (_held != null) setState(() => _held = null);
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                height: widget.stripHeight,
                child: _MenuButton(dp: dp, open: true, onTap: widget.onClose),
              ),
              Positioned(
                right: 0,
                top: 0,
                height: widget.stripHeight,
                child: _HideButton(dp: dp, onTap: widget.onDismiss),
              ),
              Positioned(
                left: l.gridLeft,
                right: l.gridLeft,
                top: widget.stripHeight + 12 * dp,
                child: Text(
                  'Hold and drag to customize',
                  textAlign: TextAlign.center,
                  style: ShellText.cardTitle.copyWith(
                    color: scheme.onSurface,
                    fontSize: 15 * dp,
                    fontWeight: FontWeight.w500,
                    height: 1,
                  ),
                ),
              ),
              for (var i = 0; i < bar.length; i++)
                if (bar[i] != _held) place(bar[i], true, i),
              for (var i = 0; i < menu.length; i++)
                if (menu[i] != _held) place(menu[i], false, i),
              // The held tool, over the others.
              for (var i = 0; i < bar.length; i++)
                if (bar[i] == _held) place(bar[i], true, i),
              for (var i = 0; i < menu.length; i++)
                if (menu[i] == _held) place(menu[i], false, i),
            ],
          ),
        );
      },
    );
  }
}

/// Gboard's Text editing panel: arrows round Select, line start and end,
/// and the edit commands beside them.
class _TextEditingDrawer extends StatelessWidget {
  const _TextEditingDrawer({
    required this.dp,
    required this.terminal,
    required this.selecting,
    required this.bottomPadding,
    required this.onKey,
    required this.onEdit,
    required this.onBackspace,
    required this.onToggleSelect,
  });

  final double dp;
  final bool terminal;
  final bool selecting;
  final double bottomPadding;
  final ValueChanged<String> onKey;
  final ValueChanged<_OskEdit> onEdit;
  final VoidCallback onBackspace;
  final VoidCallback onToggleSelect;

  @override
  Widget build(BuildContext context) {
    final gap = 6 * dp;
    Widget key(
      IconData? icon,
      String? label,
      VoidCallback onTap, {
      bool repeats = false,
      bool on = false,
    }) => Expanded(
      child: _EditingKey(
        dp: dp,
        icon: icon,
        label: label,
        repeats: repeats,
        on: on,
        onTap: onTap,
      ),
    );
    Widget row(List<Widget> keys) => Expanded(
      child: Row(
        children: [
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            keys[i],
          ],
        ],
      ),
    );
    Widget column(List<Widget> rows) => Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          rows[i],
        ],
      ],
    );
    final blank = const Expanded(child: SizedBox());
    final edits = terminal
        ? const [_OskEdit.copy, _OskEdit.paste]
        : const [
            _OskEdit.selectAll,
            _OskEdit.cut,
            _OskEdit.copy,
            _OskEdit.paste,
          ];
    return Padding(
      padding: EdgeInsets.fromLTRB(8 * dp, 6 * dp, 8 * dp, bottomPadding),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: column([
              row([
                blank,
                key(
                  Icons.keyboard_arrow_up_rounded,
                  null,
                  () => onKey('Up'),
                  repeats: true,
                ),
                blank,
              ]),
              row([
                key(
                  Icons.keyboard_arrow_left_rounded,
                  null,
                  () => onKey('Left'),
                  repeats: true,
                ),
                key(null, 'Select', onToggleSelect, on: selecting),
                key(
                  Icons.keyboard_arrow_right_rounded,
                  null,
                  () => onKey('Right'),
                  repeats: true,
                ),
              ]),
              row([
                blank,
                key(
                  Icons.keyboard_arrow_down_rounded,
                  null,
                  () => onKey('Down'),
                  repeats: true,
                ),
                blank,
              ]),
              row([
                key(Icons.first_page_rounded, null, () => onKey('Home')),
                key(Icons.last_page_rounded, null, () => onKey('End')),
              ]),
            ]),
          ),
          SizedBox(width: gap),
          Expanded(
            flex: 2,
            child: column([
              for (final edit in edits)
                row([key(edit.icon, edit.label, () => onEdit(edit))]),
              row([
                key(Icons.backspace_outlined, null, onBackspace, repeats: true),
              ]),
            ]),
          ),
        ],
      ),
    );
  }
}

class _EditingKey extends StatefulWidget {
  const _EditingKey({
    required this.dp,
    required this.icon,
    required this.label,
    required this.repeats,
    required this.on,
    required this.onTap,
  });

  final double dp;
  final IconData? icon;
  final String? label;
  final bool repeats;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_EditingKey> createState() => _EditingKeyState();
}

class _EditingKeyState extends State<_EditingKey> {
  static const _repeatDelay = Duration(milliseconds: 400);
  static const _repeatInterval = Duration(milliseconds: 55);

  bool _pressed = false;
  Timer? _repeat;

  void _down() {
    setState(() => _pressed = true);
    widget.onTap();
    if (!widget.repeats) return;
    _repeat = Timer(_repeatDelay, () {
      _repeat = Timer.periodic(_repeatInterval, (_) => widget.onTap());
    });
  }

  void _up() {
    _repeat?.cancel();
    _repeat = null;
    if (mounted && _pressed) setState(() => _pressed = false);
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final dp = widget.dp;
    final dark = scheme.brightness == Brightness.dark;
    var background = widget.on
        ? scheme.primary
        : dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLowest;
    final foreground = widget.on ? scheme.onPrimary : scheme.onSurface;
    if (_pressed) background = Color.lerp(background, scheme.primary, 0.28)!;
    final icon = widget.icon;
    final label = widget.label;
    return Semantics(
      button: true,
      label: label,
      child: Listener(
        onPointerDown: (_) => _down(),
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8.5 * dp),
          ),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) Icon(icon, size: 22 * dp, color: foreground),
                if (icon != null && label != null) SizedBox(width: 6 * dp),
                if (label != null)
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: ShellText.cardTitle.copyWith(
                        color: foreground,
                        fontSize: 13.5 * dp,
                        fontWeight: FontWeight.w500,
                        height: 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
