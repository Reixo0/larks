import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';

import '../phone/theme/phone_scheme.dart';
import 'desktop_month.dart';

/// Where on the bar the calendar was asked for; it opens centred over that.
final desktopCalendarAnchorProvider =
    NotifierProvider<DesktopPanelAnchor, Rect>(DesktopPanelAnchor.new);

/// The same for Quick Settings; zero where no bar shows its status area.
final desktopDashboardAnchorProvider =
    NotifierProvider<DesktopPanelAnchor, Rect>(DesktopPanelAnchor.new);

class DesktopPanelAnchor extends Notifier<Rect> {
  @override
  Rect build() => Rect.zero;

  void set(Rect value) => state = value;
}

/// A month at a glance, over the bar's clock.
class DesktopCalendar extends ConsumerStatefulWidget {
  const DesktopCalendar({
    super.key,
    required this.visible,
    required this.onDismiss,
  });

  static const double width = 360;
  static const double height = 438;

  final bool visible;
  final VoidCallback onDismiss;

  @override
  ConsumerState<DesktopCalendar> createState() => _DesktopCalendarState();
}

class _DesktopCalendarState extends ConsumerState<DesktopCalendar> {
  final FocusNode _focus = FocusNode(debugLabel: 'Desktop calendar');
  DateTime _today = DateTime.now();
  late DateTime _month = DateTime(_today.year, _today.month);

  /// The year's months instead of the month's days.
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _focus.requestFocus();
  }

  @override
  void didUpdateWidget(DesktopCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible || oldWidget.visible) return;
    // Every opening starts on today.
    _today = DateTime.now();
    _month = DateTime(_today.year, _today.month);
    _picking = false;
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _step(int by) => setState(
    () => _month = _picking
        ? DateTime(_month.year + by, _month.month)
        : DateTime(_month.year, _month.month + by),
  );

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape:
        if (event is KeyDownEvent) widget.onDismiss();
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.pageUp:
        _step(-1);
      case LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.pageDown:
        _step(1);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final scheme = phoneSchemeOf(context);
    final locale = Localizations.localeOf(context).toString();
    final app = ref.watch(
      homeGridControllerProvider.select(
        (grid) => (grid.value?.known ?? const <HomeGridItem>[])
            .map((item) => item.app)
            .whereType<DesktopApp>()
            .where((app) => app.id.toLowerCase().contains('calendar'))
            .firstOrNull,
      ),
    );
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.panelColor(context.shellColors.surfaceContainer),
          borderRadius: BorderRadius.circular(theme.panelRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    _Tap(
                      label: _picking
                          ? '${_month.year}'
                          : DateFormat.yMMMM(locale).format(_month),
                      onTap: () => setState(() => _picking = !_picking),
                      radius: 12,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Text(
                              _picking
                                  ? DateFormat.y(locale).format(_month)
                                  : DateFormat.yMMMM(locale).format(_month),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              _picking
                                  ? Icons.arrow_drop_up_rounded
                                  : Icons.arrow_drop_down_rounded,
                              size: 24,
                              color: scheme.onSurface,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    for (final (icon, by) in const [
                      (Icons.chevron_left_rounded, -1),
                      (Icons.chevron_right_rounded, 1),
                    ])
                      SizedBox.square(
                        dimension: 48,
                        child: Center(
                          child: _Tap(
                            label: by < 0
                                ? context.l10n.desktopCalendarPrevious
                                : context.l10n.desktopCalendarNext,
                            onTap: () => _step(by),
                            radius: 20,
                            child: SizedBox.square(
                              dimension: 40,
                              child: Icon(
                                icon,
                                size: 24,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_picking) _months(locale) else _days(locale),
              const Spacer(),
              if (app != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _Tap(
                    label: context.l10n.desktopCalendarOpen,
                    onTap: () {
                      widget.onDismiss();
                      ref.read(appLauncherProvider).launch(app);
                    },
                    radius: 20,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Text(
                        context.l10n.desktopCalendarOpen,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _days(String locale) {
    final scheme = phoneSchemeOf(context);
    final symbols = DateFormat.yMMMM(locale).dateSymbols;
    // intl counts the first day from Monday, its names from Sunday.
    final first = (symbols.FIRSTDAYOFWEEK + 1) % 7;
    final style = TextStyle(fontSize: 14, color: scheme.onSurface);
    final cells = monthCells(_month, firstWeekday: first);
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                      symbols.STANDALONENARROWWEEKDAYS[(first + i) % 7],
                      style: style,
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (var week = 0; week < 6; week++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: switch (cells[week * 7 + i]) {
                      final day? => Center(
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _isToday(day) ? scheme.primary : null,
                          ),
                          child: Text(
                            '$day',
                            style: _isToday(day)
                                ? style.copyWith(color: scheme.onPrimary)
                                : style,
                          ),
                        ),
                      ),
                      null => null,
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }

  bool _isToday(int day) =>
      day == _today.day &&
      _month.month == _today.month &&
      _month.year == _today.year;

  Widget _months(String locale) {
    final scheme = phoneSchemeOf(context);
    return Column(
      children: [
        for (var row = 0; row < 4; row++)
          Row(
            children: [
              for (var column = 0; column < 3; column++)
                Expanded(
                  child: _monthCell(row * 3 + column + 1, locale, scheme),
                ),
            ],
          ),
      ],
    );
  }

  Widget _monthCell(int month, String locale, ColorScheme scheme) {
    final current = month == _today.month && _month.year == _today.year;
    final name = DateFormat.MMM(locale).format(DateTime(_month.year, month));
    return SizedBox(
      height: 72,
      child: Center(
        child: _Tap(
          label: name,
          onTap: () => setState(() {
            _month = DateTime(_month.year, month);
            _picking = false;
          }),
          radius: 20,
          child: Container(
            width: 88,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: current ? scheme.primary : null,
            ),
            child: Text(
              name,
              style: TextStyle(
                fontSize: 14,
                color: current ? scheme.onPrimary : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tap extends StatefulWidget {
  const _Tap({
    required this.label,
    required this.onTap,
    required this.radius,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final double radius;
  final Widget child;

  @override
  State<_Tap> createState() => _TapState();
}

class _TapState extends State<_Tap> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    excludeSemantics: true,
    onTap: widget.onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            color: phoneSchemeOf(context).onSurface
                .withValues(alpha: _hovered ? 0.08 : 0),
          ),
          child: widget.child,
        ),
      ),
    ),
  );
}
