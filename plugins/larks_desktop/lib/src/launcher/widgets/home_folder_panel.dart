import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/motion.dart';
import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/tokens.dart';

import '../../core/motion/android_motion.dart';
import '../home_grid_geometry.dart';
import '../home_interactions.dart';
import '../launcher_layout_rules.dart';
import '../icon_look.dart';
import '../launcher_profile.dart';
import '../launcher_tones.dart';
import 'home_app_tile.dart';
import 'home_grid_page.dart';
import 'home_item_icon.dart';

/// The open folder: a paged card that springs out of the folder's icon over
/// Lawnchair 16's dimmed home, with page dots and an editable name below.
///
/// Its apps launch and lift like home's. An app dragged off the panel
/// closes it and continues onto the grid.
class HomeFolderPanel extends ConsumerStatefulWidget {
  const HomeFolderPanel({super.key});

  @override
  ConsumerState<HomeFolderPanel> createState() => _HomeFolderPanelState();
}

class _HomeFolderPanelState extends ConsumerState<HomeFolderPanel>
    with SingleTickerProviderStateMixin
    implements HomeFolderLayout {
  /// Lawnchair 16's open folder (FolderPagedView + FolderSpringAnimatorSet):
  /// pages of [folderGrid] with dots under them when there are several;
  /// 28 dp (41 px) corners; name centred in an 82 px footer under them; scrim
  /// black @ 0.32 dark / 0.20 light; spring 380 / 0.98.
  static const double _margin = 16;
  static const double _padX = 11.5;
  static const double _padTop = 35;
  static const double _maxTileWidth = 121;
  static const double _tileHeight = 138.5;
  static const double _dotsHeight = 22;
  static const double _footer = 82;
  static const double _radius = 41;

  /// Lawnchair 16 `FolderSpringAnimatorSet`: stiffness 380, damping 0.98.
  static SpringDescription _springDescription() {
    final s = androidAnimatorScale;
    final stiffness = s > 0 ? 380.0 / (s * s) : 38000.0;
    return SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: stiffness,
      ratio: 0.98,
    );
  }

  /// Unbounded controller so the spring simulation never clips velocity.
  late final _open =
      AnimationController.unbounded(
          vsync: this,
          animationBehavior: AnimationBehavior.normal,
          value: 0,
        )
        ..addListener(_openTick)
        ..addStatusListener(_openStatusChanged);

  /// The folder name fades in after 32 ms (~0.16 of the open progress).
  static const double _nameDelay = 32 / 200;

  late HomeFolderController _folders;
  bool _attached = false;
  HomeOpenFolder? _shown;

  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _folderPages = PageController(keepPage: false);
  bool _editing = false;
  int _currentPage = 0;

  // The current layout, in this panel's coordinates.
  Rect _card = Rect.zero;
  int _columns = 3;
  int _rows = 1;
  int _pageCount = 1;
  Size _tile = const Size(_maxTileWidth, _tileHeight);

  int get _perPage => _columns * _rows;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus) _commitName();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final folders = HomeInteractionScope.of(context).folders;
    if (_attached && identical(folders, _folders)) return;
    if (_attached) {
      _folders.open.removeListener(_openChanged);
      _folders.snapCloseToken.removeListener(_snapClosed);
    }
    _folders = folders;
    _attached = true;
    _folders.open.addListener(_openChanged);
    _folders.snapCloseToken.addListener(_snapClosed);
    _openChanged();
  }

  @override
  void dispose() {
    _folders.open.removeListener(_openChanged);
    _folders.snapCloseToken.removeListener(_snapClosed);
    if (identical(_folders.layout, this)) _folders.layout = null;
    _folders.progress.value = 0;
    _open.dispose();
    _folderPages.dispose();
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _snapClosed() {
    _commitName();
    if (identical(_folders.layout, this)) _folders.layout = null;
    _open.stop();
    _open.value = 0;
    _folders.progress.value = 0;
    if (mounted) {
      setState(() {
        _editing = false;
        _shown = null;
        _currentPage = 0;
      });
    }
  }

  void _openTick() {
    if (_attached) {
      _folders.progress.value = _open.value.clamp(0.0, 1.0);
    }
  }

  void _openStatusChanged(AnimationStatus status) {
    if ((status == AnimationStatus.completed ||
            status == AnimationStatus.dismissed) &&
        _folders.open.value == null &&
        _open.value <= 0.01) {
      _open.value = 0;
      _folders.progress.value = 0;
      if (_shown != null && mounted) {
        setState(() {
          _shown = null;
          _currentPage = 0;
        });
      }
    }
  }

  void _animateTo(double target) {
    if (androidAnimatorScale == 0) {
      _open.value = target;
      _folders.progress.value = target;
      if (target == 0 && _shown != null && mounted) {
        setState(() {
          _shown = null;
          _currentPage = 0;
        });
      }
      return;
    }
    final simulation = SpringSimulation(
      _springDescription(),
      _open.value,
      target,
      _open.velocity,
      tolerance: const Tolerance(distance: 0.004, velocity: 0.01),
    );
    _open.play(simulation);
  }

  void _openChanged() {
    final open = _folders.open.value;
    if (open != null) {
      final changedFolder = _shown?.id != open.id;
      _folders.layout = this;
      _editing = false;
      if (changedFolder) {
        _currentPage = 0;
        if (_folderPages.hasClients) _folderPages.jumpToPage(0);
      }
      setState(() => _shown = open);
      _animateTo(1);
    } else if (_shown != null) {
      _commitName();
      if (identical(_folders.layout, this)) _folders.layout = null;
      setState(() => _editing = false);
      _animateTo(0);
    }
  }

  ({int index, HomeGridItem folder})? _folderIn(List<HomeGridItem?>? slots) {
    final id = _shown?.id;
    if (id == null || slots == null) return null;
    final index = slots.indexWhere((item) => item?.id == id);
    return index < 0 ? null : (index: index, folder: slots[index]!);
  }

  void _commitName() {
    if (!_editing) return;
    _editing = false;
    final slots = ref.read(homeGridControllerProvider).asData?.value.slots;
    final found = _folderIn(slots);
    final name = _name.text.trim();
    if (found != null && name.isNotEmpty) {
      ref
          .read(homeGridControllerProvider.notifier)
          .renameFolder(found.index, name);
    }
    if (mounted) setState(() {});
  }

  void _startEditing(String name) {
    _name
      ..text = name
      ..selection = TextSelection(baseOffset: 0, extentOffset: name.length);
    setState(() => _editing = true);
    _nameFocus.requestFocus();
  }

  // HomeFolderLayout --------------------------------------------------------

  RenderBox? get _box {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  Rect _toGlobal(Rect rect) {
    final box = _box;
    return box == null ? rect : rect.shift(box.localToGlobal(Offset.zero));
  }

  /// Position of [localIndex] (0.._perPage - 1) inside a folder page's grid.
  Rect _pageTile(int localIndex) => Rect.fromLTWH(
    (localIndex % _columns) * _tile.width,
    (localIndex ~/ _columns) * _tile.height,
    _tile.width,
    _tile.height,
  );

  @override
  Rect get bounds => _toGlobal(_card);

  @override
  int positionAt(Offset global) {
    final box = _box;
    final count =
        _folderIn(ref.read(homeGridControllerProvider).asData?.value.slots)
            ?.folder
            .folderApps
            .length ??
        1;
    final local =
        (box?.globalToLocal(global) ?? global) -
        _card.topLeft -
        const Offset(_padX, _padTop);
    final column = (local.dx / _tile.width).floor().clamp(0, _columns - 1);
    final row = (local.dy / _tile.height).floor().clamp(0, _rows - 1);
    final page = _currentPage.clamp(0, math.max(0, _pageCount - 1));
    return (page * _perPage + row * _columns + column)
        .clamp(0, math.max(0, count - 1))
        .toInt();
  }

  @override
  Rect tileRect(int position) {
    final page = position ~/ _perPage;
    final localIndex = position % _perPage;
    final pageWidth = _columns * _tile.width;
    return _toGlobal(
      _pageTile(localIndex).shift(
        _card.topLeft +
            Offset(_padX + (page - _currentPage) * pageWidth, _padTop),
      ),
    );
  }

  // Building -----------------------------------------------------------------

  void _layOut(Size size, int count, Rect origin) {
    // Launcher3's FolderGridOrganizer.
    final grid = folderGrid(
      count,
      maxColumns: LauncherProfile.current.folder.columns,
      maxRows: LauncherProfile.current.folder.rows,
    );
    _columns = grid.columns;
    _rows = grid.rows;
    _pageCount = grid.pages;
    if (_currentPage >= _pageCount) {
      _currentPage = math.max(0, _pageCount - 1);
    }
    final maxCardWidth = math.max(1.0, size.width - _margin * 2);
    final tileWidth = math.min(
      _maxTileWidth,
      (maxCardWidth - _padX * 2) / _columns,
    );
    _tile = Size(tileWidth, _tileHeight);
    final width = _padX * 2 + _columns * _tile.width;
    final dots = _pageCount > 1 ? _dotsHeight : 0.0;
    final height = _padTop + _rows * _tile.height + dots + _footer;
    final metrics = PhoneHomeMetrics(size, profile: LauncherProfile.current);
    final bounds = Rect.fromLTRB(
      _margin,
      metrics.workspaceTop,
      size.width - _margin,
      metrics.workspaceBottom - 48.5,
    );
    double fit(double start, double min, double max) =>
        max < min ? (min + max) / 2 : start.clamp(min, max);
    _card = Rect.fromLTWH(
      fit(origin.center.dx - width / 2, bounds.left, bounds.right - width),
      fit(origin.center.dy - height / 2, bounds.top, bounds.bottom - height),
      width,
      height,
    );
  }

  /// Builds the folder's inner page view once per data/layout change so the
  /// open/close spring never rebuilds the `PageView` or its icon tiles.
  Widget _buildCardContents(
    HomeOpenFolder shown,
    ({int index, HomeGridItem folder}) found,
    String name,
    LauncherTones tones,
    Rect circle,
    double startScale,
  ) {
    final apps = found.folder.folderApps;
    final gridWidth = _columns * _tile.width;
    final gridHeight = _rows * _tile.height;

    Offset previewShift(int localIndex, double t, double scale) {
      if (localIndex >= 4 || t >= 1 || scale <= 0) return Offset.zero;
      final mini = circle.width * HomeFolderIcon.miniOffset;
      final spot =
          circle.center +
          Offset(
            localIndex.isEven ? -mini : mini,
            localIndex < 2 ? -mini : mini,
          );
      final icon = HomeTileMetrics.iconRectIn(_pageTile(localIndex)).center;
      final start = circle.topLeft + icon * startScale;
      return (spot - start) * (1 - t) / scale;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          key: const ValueKey('folder_grid'),
          left: _padX,
          top: _padTop,
          width: gridWidth,
          height: gridHeight,
          child: HomeLabelFade(
            opacity: _folders.progress,
            child: PageView.builder(
              key: ValueKey('folder_paged_view:${shown.id}'),
              controller: _folderPages,
              physics: _pageCount > 1
                  ? const PageScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              itemCount: _pageCount,
              onPageChanged: (page) {
                if (page != _currentPage) {
                  setState(() => _currentPage = page);
                }
              },
              itemBuilder: (context, pageIndex) {
                final start = pageIndex * _perPage;
                final end = math.min(apps.length, start + _perPage);
                return Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    for (var i = start; i < end; i++)
                      if (pageIndex == 0)
                        Positioned.fill(
                          key: ValueKey(apps[i].id),
                          child: AnimatedBuilder(
                            animation: _open,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                HomeSlidingTile(
                                  key: ValueKey(apps[i].id),
                                  rect: _pageTile(i - start),
                                  item: apps[i],
                                  index: found.index,
                                  inFolder: true,
                                ),
                              ],
                            ),
                            builder: (context, child) {
                              final t = _open.value.clamp(0.0, 1.0);
                              final scale = lerpDouble(startScale, 1, t)!;
                              return Transform.translate(
                                offset: i - start < 4
                                    ? previewShift(i - start, t, scale)
                                    : Offset.zero,
                                child: child,
                              );
                            },
                          ),
                        )
                      else
                        HomeSlidingTile(
                          key: ValueKey(apps[i].id),
                          rect: _pageTile(i - start),
                          item: apps[i],
                          index: found.index,
                          inFolder: true,
                        ),
                  ],
                );
              },
            ),
          ),
        ),
        if (_pageCount > 1)
          Positioned(
            key: const ValueKey('folder_dots'),
            left: _padX,
            width: gridWidth,
            top: _padTop + gridHeight,
            height: _dotsHeight,
            child: ValueListenableBuilder<double>(
              valueListenable: _folders.progress,
              builder: (context, t, _) {
                final nameFade = ((t - _nameDelay) / (1 - _nameDelay)).clamp(
                  0.0,
                  1.0,
                );
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var p = 0; p < _pageCount; p++)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tones.folderTitle.withValues(
                            alpha: (p == _currentPage ? 1.0 : 0.35) * nameFade,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        Positioned(
          key: const ValueKey('folder_footer'),
          left: _padX,
          width: _card.width - _padX * 2,
          top: _card.height - _footer,
          height: _footer,
          child: Center(
            child: _editing
                ? _NameField(controller: _name, focusNode: _nameFocus)
                : ValueListenableBuilder<double>(
                    valueListenable: _folders.progress,
                    builder: (context, t, _) {
                      final nameFade = ((t - _nameDelay) / (1 - _nameDelay))
                          .clamp(0.0, 1.0);
                      return GestureDetector(
                        onTap: () => _startEditing(name),
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _NameField.style.copyWith(
                            color: tones.folderTitle.withValues(
                              alpha: tones.folderTitle.a * nameFade,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  /// The panel [_open] of the way out of the folder's icon: only the outer
  /// clip, background colour, and card transform tick per frame; [cardContents]
  /// is passed as `AnimatedBuilder.child` so `PageView` and icon tiles never
  /// rebuild during the spring.
  Widget _openingFrame(
    LauncherTones tones,
    Rect circle,
    double startScale,
    Widget cardContents,
  ) {
    final t = _open.value.clamp(0.0, 1.0);
    const pad = Offset(_padX, _padTop);
    final scale = lerpDouble(startScale, 1, t)!;
    final origin = Offset.lerp(
      circle.topLeft - pad * startScale,
      _card.topLeft,
      t,
    )!;
    final reveal = RRect.fromRectAndRadius(
      Rect.lerp(circle, _card, t)!,
      Radius.circular(
        lerpDouble(
          circle.shortestSide / 2 * ref.read(iconLookProvider).folder.roundness,
          _radius,
          t,
        )!,
      ),
    );
    final cardTransform = Matrix4.identity()
      ..translateByDouble(origin.dx, origin.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);

    return Positioned.fill(
      child: ClipRRect(
        clipper: _RevealClipper(reveal),
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: reveal.outerRect,
              child: ColoredBox(
                color: Color.lerp(
                  folderPreviewColor(tones),
                  tones.folderBackground.withValues(
                    alpha: LauncherProfile.current.folder.opacity,
                  ),
                  t,
                )!,
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: _card.width,
              height: _card.height,
              child: Transform(transform: cardTransform, child: cardContents),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final slots = ref.watch(
      homeGridControllerProvider.select((value) => value.asData?.value.slots),
    );
    final found = _folderIn(slots);
    if (shown == null || found == null) {
      if (shown != null && _folders.open.value?.id == shown.id) {
        // The folder dissolved under the panel.
        WidgetsBinding.instance.addPostFrameCallback((_) => _folders.close());
      }
      return const SizedBox.shrink();
    }
    final folder = found.folder;
    final apps = folder.folderApps;
    final tones = LauncherTones.of(context);
    // Closing, the panel lets home take touches at once.
    return IgnorePointer(
      ignoring: _folders.open.value == null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _layOut(constraints.biggest, apps.length, shown.origin);
          final name = folder.folderName ?? '';
          final box = _box;
          final circle = box == null
              ? shown.origin
              : shown.origin.shift(-box.localToGlobal(Offset.zero));
          final startScale =
              circle.width * HomeFolderIcon.miniFraction / HomeTileMetrics.icon;
          final cardContents = _buildCardContents(
            shown,
            found,
            name,
            tones,
            circle,
            startScale,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _folders.close,
                child: ValueListenableBuilder<double>(
                  valueListenable: _folders.progress,
                  builder: (context, progress, _) => ColoredBox(
                    color: tones.folderScrim.withValues(
                      alpha: tones.folderScrim.a * progress,
                    ),
                  ),
                ),
              ),
              // A tap between the apps stays on the panel, not the scrim.
              Positioned.fromRect(
                key: const ValueKey('folder_card_shield'),
                rect: _card,
                child: AbsorbPointer(absorbing: _folders.open.value != null),
              ),
              AnimatedBuilder(
                key: const ValueKey('folder_content'),
                animation: _open,
                child: cardContents,
                builder: (context, child) =>
                    _openingFrame(tones, circle, startScale, child!),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RevealClipper extends CustomClipper<RRect> {
  const _RevealClipper(this.reveal);

  final RRect reveal;

  @override
  RRect getClip(Size size) => reveal;

  @override
  bool shouldReclip(_RevealClipper oldClipper) => oldClipper.reveal != reveal;
}

class _NameField extends StatelessWidget {
  const _NameField({required this.controller, required this.focusNode});

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Lawnchair's folder name: 16 sp, regular, in [LauncherTones.folderTitle].
  static const TextStyle style = TextStyle(
    fontSize: 23.4,
    height: 1.15,
    letterSpacing: 0,
  );

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        hint: context.l10n.homeFolderRename,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          textAlign: TextAlign.center,
          maxLength: 40,
          maxLines: 1,
          style: style.copyWith(color: LauncherTones.of(context).folderTitle),
          cursorColor: ShellMediaColors.lightForeground,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration.collapsed(hintText: null)
              .copyWith(counterText: ''),
          onSubmitted: (_) => focusNode.unfocus(),
        ),
      ),
    );
  }
}
