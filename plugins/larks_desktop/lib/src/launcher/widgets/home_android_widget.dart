import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart';

import '../android_widgets.dart';
import '../home_interactions.dart';
import '../launcher_profile.dart';

/// An Android app's widget in its cells: the picture LarksDroid draws of it.
class HomeAndroidWidget extends ConsumerStatefulWidget {
  const HomeAndroidWidget({
    super.key,
    required this.widget,
    this.onDesk = false,
  });

  final HomeWidget widget;

  /// On a monitor's desktop, without home's gestures around it.
  final bool onDesk;

  /// Launcher3 DeviceProfile.MIN_WIDGET_PADDING_DP, less the cells' own
  /// spacing, which an upright phone has none of.
  static const double paddingDp = 6;

  static double paddingFor(Size screen) => PhoneHomeMetrics.applies(screen)
      ? paddingDp *
            PhoneHomeMetrics(screen).dp *
            LauncherProfile.current.layout.widgetPaddingFactor
      : 0;

  @override
  ConsumerState<HomeAndroidWidget> createState() => _HomeAndroidWidgetState();
}

class _HomeAndroidWidgetState extends ConsumerState<HomeAndroidWidget> {
  late final AndroidWidgets _widgets = ref.read(androidWidgetsProvider);
  late int _id = _idOf(widget.widget);

  /// A widget Android has yet to make shows its preview.
  bool get _pending => widget.widget.id < 0;

  int _idOf(HomeWidget widget) =>
      widget.id < 0 ? _widgets.previewOf(widget.provider) : widget.id;

  @override
  void initState() {
    super.initState();
    _widgets.hold(_id);
  }

  @override
  void didUpdateWidget(covariant HomeAndroidWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final id = _idOf(widget.widget);
    if (id == _id) return;
    _widgets
      ..hold(id)
      ..release(_id);
    _id = id;
  }

  @override
  void dispose() {
    _widgets.release(_id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final padding = HomeAndroidWidget.paddingFor(MediaQuery.sizeOf(context));
    // The drag layer draws the widget outside home's scope, without touch.
    final interactions = context
        .getInheritedWidgetOfExactType<HomeInteractionScope>()
        ?.interactions;
    return Semantics(
      label: widget.widget.label,
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            if (size.isFinite && !size.isEmpty) {
              _widgets.resize(
                _id,
                (size.width * ratio).round(),
                (size.height * ratio).round(),
                dpi: widget.onDesk ? AndroidWidgets.desktopDpi(ratio) : 0,
              );
            }
            return RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: {
                _WidgetTouch:
                    GestureRecognizerFactoryWithHandlers<_WidgetTouch>(
                      _WidgetTouch.new,
                      (touch) => touch
                        ..scrolls = (() => _widgets.scrolls(_id))
                        ..blocked = (() =>
                            _pending ||
                            (interactions == null
                                ? !widget.onDesk
                                : interactions.resize.active ||
                                      interactions.drag.active))
                        ..onTouch = (action, at) => _widgets.touch(
                          _id,
                          action,
                          at.dx * ratio,
                          at.dy * ratio,
                        ),
                    ),
              },
              // A list scrolling in it draws none of the page again.
              child: RepaintBoundary(
                child: ValueListenableBuilder<ui.Image?>(
                  valueListenable: _widgets.picture(_id),
                  builder: (context, picture, _) => picture == null
                      ? const _Waiting()
                      : RawImage(
                          image: picture,
                          // Fills the new cells until the picture for them.
                          fit: BoxFit.fill,
                          width: double.infinity,
                          height: double.infinity,
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Android has not drawn the widget yet: its place, as Launcher3's
/// PendingAppWidgetHostView keeps it.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: Color(0x1fffffff),
      borderRadius: BorderRadius.all(Radius.circular(24)),
    ),
    child: SizedBox.expand(),
  );
}

/// Hands a finger to the widget as Android's host view does: at once, taken
/// back when home turns out to want it (a page swipe, the drawer, a hold).
/// A list in the widget keeps a finger that moves up or down.
class _WidgetTouch extends OneSequenceGestureRecognizer {
  static const _down = 0;
  static const _up = 1;
  static const _move = 2;
  static const _cancel = 3;

  bool Function() scrolls = () => false;
  bool Function() blocked = () => false;
  void Function(int action, Offset at) onTouch = (_, _) {};

  int? _pointer;
  Offset _start = Offset.zero;
  Offset _last = Offset.zero;
  bool _won = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _pointer == null &&
      event.buttons == kPrimaryButton &&
      !blocked() &&
      super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _pointer = event.pointer;
    _won = false;
    _start = _last = event.localPosition;
    onTouch(_down, _start);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      _last = event.localPosition;
      final moved = _last - _start;
      // Half home's own slop: a list decides before the drawer does.
      if (!_won && moved.distance > kTouchSlop / 2) {
        if (!scrolls() || moved.dx.abs() > moved.dy.abs()) {
          resolve(GestureDisposition.rejected);
          return;
        }
        resolve(GestureDisposition.accepted);
      }
      onTouch(_move, _last);
    } else if (event is PointerUpEvent) {
      // Lifted far from where it went down, with no move told of: no tap.
      if (!_won && (event.localPosition - _start).distance > kTouchSlop) {
        resolve(GestureDisposition.rejected);
        return;
      }
      _pointer = null;
      onTouch(_up, event.localPosition);
      if (!_won) resolve(GestureDisposition.accepted);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerCancelEvent) {
      _giveBack();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) => _won = true;

  @override
  void rejectGesture(int pointer) {
    if (pointer != _pointer) return;
    _giveBack();
    stopTrackingPointer(pointer);
  }

  void _giveBack() {
    if (_pointer == null) return;
    _pointer = null;
    onTouch(_cancel, _last);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  void dispose() {
    _giveBack();
    super.dispose();
  }

  @override
  String get debugDescription => 'android widget';
}
