import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/popups.dart';
import 'package:larks_flutter_sdk/rendering.dart' show ShellMouseCursors;
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_clock_ui/clock_face.dart';

import '../../core/output/phone_desk.dart';
import '../../core/shell_plugin_services.dart' show ShellApplicationIcon;
import '../../launcher/android_widgets.dart';
import '../../launcher/widget_picker_model.dart';
import 'desk_items.dart';
import 'desk_items_controller.dart';

/// Opens every widget there is: Larks' own, then those of Android's apps.
void showDeskWidgetPicker(WidgetRef ref) {
  final bounds = ref.read(deskDisplayLayoutProvider)?.mainOutput?.logicalRect;
  ref
      .read(shellPopupControllerProvider.notifier)
      .show(
        keyName: 'desk-widgets',
        debugLabel: 'Desktop widgets',
        barrierColor: Colors.black26,
        builder: (context, handle) =>
            _Picker(bounds: bounds, onClose: handle.close),
      );
}

class _Picker extends ConsumerStatefulWidget {
  const _Picker({required this.bounds, required this.onClose});
  final Rect? bounds;
  final VoidCallback onClose;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  final _search = TextEditingController();
  List<PickerApp>? _apps;

  /// The package shown; null for Larks' own.
  String? _package;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final grid = ref.read(deskItemsProvider.notifier).grid;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final widgets = ref.read(androidWidgetsProvider);
    unawaited(
      widgets.providers().then((offered) {
        if (!mounted) return;
        final displayDpi = widgets.displayDpi > 0 ? widgets.displayDpi : 460;
        final deskDpi = AndroidWidgets.desktopDpi(ratio);
        // AndroidWidgetInfo sizes are in Android's default display pixels;
        // scale monitor cells into the same pixel space so spans match dp.
        final scale = displayDpi / deskDpi;
        final cells = (
          width: grid.cell.width * ratio * scale,
          height: grid.cell.height * ratio * scale,
          gap: 0.0,
          padding: 0.0,
          columns: grid.cells.columns,
          rows: grid.cells.rows,
        );
        setState(() => _apps = pickerApps(offered, cells));
      }),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _add(void Function(DeskItems desk) by) {
    final desk = ref.read(deskItemsProvider.notifier);
    widget.onClose();
    by(desk);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.shellColors;
    final text = context.shellTheme.text.base.copyWith(
      color: colors.textPrimary,
    );
    final l10n = context.l10n;
    final bounds = widget.bounds ?? Offset.zero & MediaQuery.sizeOf(context);
    final size = Size(
      math.min(1040, bounds.width - 32),
      math.min(744, bounds.height - 120),
    );
    final query = _search.text;
    final apps = searchPicker(_apps ?? const [], query);
    final own = foldForSearch(query.trim()).isEmpty;
    final chosen =
        apps.where((app) => app.package == _package).firstOrNull ??
        (own ? null : apps.firstOrNull);
    return Stack(
      children: [
        Positioned.fromRect(
          rect: Rect.fromCenter(
            center: bounds.center.translate(0, -20),
            width: size.width,
            height: size.height,
          ),
          child: Material(
            color: colors.surfaceContainerHigh.withValues(alpha: 1),
            elevation: 6,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SizedBox(
                  height: 76,
                  width: double.infinity,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        l10n.deskMenuWidgets,
                        style: text.copyWith(fontSize: 24),
                      ),
                      Positioned(
                        right: 18,
                        child: IconButton(
                          icon: const Icon(Icons.close_rounded, size: 24),
                          color: colors.textPrimary,
                          mouseCursor: ShellMouseCursors.link,
                          onPressed: widget.onClose,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: math.min(352, size.width * 0.36),
                          child: Column(
                            children: [
                              _searchField(text, l10n.homeWidgetsSearch),
                              const SizedBox(height: 16),
                              Expanded(child: _list(apps, chosen, own)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.textPrimary.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: SingleChildScrollView(
                              key: ValueKey(chosen?.package),
                              padding: const EdgeInsets.all(24),
                              child: Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 24,
                                runSpacing: 24,
                                children: chosen == null
                                    ? (own ? _ownWidgets() : const [])
                                    : [
                                        for (final widget in chosen.widgets)
                                          _AndroidPreview(
                                            key: ValueKey(widget.info.provider),
                                            picked: widget,
                                            onAdd: () => _add(
                                              (desk) => unawaited(
                                                desk.addWidget(
                                                  widget.info,
                                                  widget.spans,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _searchField(TextStyle text, String hint) => Container(
    height: 52,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: context.shellColors.textPrimary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(26),
    ),
    child: Row(
      children: [
        Icon(Icons.search_rounded, size: 22, color: text.color),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _search,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            style: text.copyWith(fontSize: 16),
            cursorColor: context.shellTheme.accent,
            decoration: InputDecoration.collapsed(
              hintText: hint,
              hintStyle: text.copyWith(
                fontSize: 16,
                color: context.shellColors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _list(List<PickerApp> apps, PickerApp? chosen, bool own) {
    final l10n = context.l10n;
    final loaded = _apps;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (own)
          _Entry(
            icon: const Icon(Icons.star_rounded, size: 28),
            name: 'Larks',
            detail: l10n.homeWidgetsCount(2),
            chosen: chosen == null,
            onTap: () => setState(() => _package = null),
          ),
        for (final app in apps)
          _Entry(
            icon: _PackageIcon(package: app.package),
            name: app.name,
            detail: l10n.homeWidgetsCount(app.widgets.length),
            chosen: chosen?.package == app.package,
            onTap: () => setState(() => _package = app.package),
          ),
        if (loaded == null || loaded.isEmpty || (apps.isEmpty && !own))
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              loaded == null
                  ? l10n.deskWidgetsWaiting
                  : loaded.isEmpty
                  ? l10n.homeWidgetsNone
                  : l10n.homeWidgetsNoMatch,
              style: context.shellTheme.text.base.copyWith(
                fontSize: 14,
                color: context.shellColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _ownWidgets() => [
    _Preview(
      label: context.l10n.deskClock,
      size: const Size(280, 170),
      onAdd: () => _add((desk) => desk.add(DeskItem.clock)),
      child: IgnorePointer(
        child: Consumer(
          builder: (context, ref, _) =>
              HomeClockWidget(clock: ref.watch(homeClockProvider)),
        ),
      ),
    ),
    _Preview(
      label: context.l10n.deskTrash,
      size: const Size(120, 170),
      onAdd: () => _add((desk) => desk.add(DeskItem.trash)),
      child: Icon(
        Icons.delete_rounded,
        size: 64,
        color: context.shellColors.textPrimary,
      ),
    ),
  ];
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.name,
    required this.detail,
    required this.chosen,
    required this.onTap,
  });
  final Widget icon;
  final String name;
  final String detail;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Material(
      color: chosen ? theme.accent.withValues(alpha: 0.24) : Colors.transparent,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: ShellMouseCursors.link,
        onTap: onTap,
        child: SizedBox(
          height: 80,
          child: Row(
            children: [
              const SizedBox(width: 16),
              IconTheme(
                data: IconThemeData(color: context.shellColors.textPrimary),
                child: SizedBox.square(dimension: 44, child: icon),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.text.base.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: context.shellColors.textPrimary,
                      ),
                    ),
                    Text(
                      detail,
                      maxLines: 1,
                      style: theme.text.base.copyWith(
                        fontSize: 13,
                        color: context.shellColors.textSecondary,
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
}

class _PackageIcon extends ConsumerWidget {
  const _PackageIcon({required this.package});
  final String package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(
      homeGridControllerProvider.select(
        (value) => value.value?.known
            .where((item) => item.app?.androidPackage == package)
            .firstOrNull
            ?.app
            ?.id,
      ),
    );
    return id == null
        ? const Icon(Icons.widgets_outlined, size: 28)
        : ShellApplicationIcon(appId: id);
  }
}

class _Preview extends StatefulWidget {
  const _Preview({
    required this.label,
    required this.size,
    required this.onAdd,
    required this.child,
  });
  final String label;
  final Size size;
  final VoidCallback onAdd;
  final Widget child;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: MouseRegion(
      cursor: ShellMouseCursors.link,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onAdd,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.shellColors.textPrimary.withValues(
              alpha: _hovered ? 0.08 : 0,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.fromSize(size: widget.size, child: widget.child),
              const SizedBox(height: 10),
              SizedBox(
                width: math.max(120, widget.size.width),
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.shellTheme.text.base.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: context.shellColors.textPrimary,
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

class _AndroidPreview extends ConsumerStatefulWidget {
  const _AndroidPreview({super.key, required this.picked, required this.onAdd});
  final PickerWidget picked;
  final VoidCallback onAdd;

  @override
  ConsumerState<_AndroidPreview> createState() => _AndroidPreviewState();
}

class _AndroidPreviewState extends ConsumerState<_AndroidPreview> {
  late final AndroidWidgets _widgets = ref.read(androidWidgetsProvider);
  late final int _id = _widgets.previewOf(widget.picked.info.provider);

  @override
  void initState() {
    super.initState();
    _widgets.hold(_id);
  }

  @override
  void dispose() {
    _widgets.release(_id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cell = ref.read(deskItemsProvider.notifier).grid.cell;
    final spans = widget.picked.spans;
    final full = Size(cell.width * spans.columns, cell.height * spans.rows);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    _widgets.resize(
      _id,
      (full.width * ratio).round(),
      (full.height * ratio).round(),
      dpi: AndroidWidgets.desktopDpi(ratio),
    );
    final scale = math.min(1.0, math.min(240 / full.width, 220 / full.height));
    return _Preview(
      label: '${widget.picked.info.label}  ${spans.columns} × ${spans.rows}',
      size: full * scale,
      onAdd: widget.onAdd,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          _widgets.picture(_id),
          _widgets.plain(_id),
        ]),
        builder: (context, _) {
          final picture = _widgets.picture(_id).value;
          if (picture != null) {
            return RawImage(
              image: picture,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            );
          }
          return _widgets.plain(_id).value
              ? Center(
                  child: SizedBox.square(
                    dimension: 48,
                    child: _PackageIcon(package: widget.picked.info.package),
                  ),
                )
              : const SizedBox.expand();
        },
      ),
    );
  }
}
