part of 'lock_screen_layer.dart';

/// Draws the lock screen's face for Phone Settings' Wallpaper and style, out
/// of sight beside the phone's scene, while Settings asks for it. A request is
/// `lock-request` in the folder home's picture uses, a JSON object; the answer
/// is `lock-<ask>.png`. It never holds notifications or what is playing.
///
/// `ask`: a number, new for each request. `clockScale`, `left`, `right`: a
/// clock size and shortcuts tried out, else the settings'. `wall`: false
/// leaves the wallpaper to Settings.
class LockPictureStage extends ConsumerStatefulWidget {
  const LockPictureStage({super.key});

  @override
  ConsumerState<LockPictureStage> createState() => _LockPictureStageState();
}

class _LockPictureStageState extends ConsumerState<LockPictureStage> {
  static const double _scale = 0.6;

  /// The first picture waits for the wallpaper, its subject and the
  /// fingerprint mark; later ones find them there.
  static const Duration _settle = Duration(milliseconds: 450);
  static const Duration _idle = Duration(seconds: 12);

  final _boundary = GlobalKey(debugLabel: 'Lock picture');
  final _face = ValueNotifier<Offset>(Offset.zero);
  final _hint = ValueNotifier<bool>(false);
  StreamSubscription<FileSystemEvent>? _requests;
  Timer? _away;
  String _latest = '';
  Map<String, Object?>? _asked;
  bool _settled = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final runtime = Platform.environment['XDG_RUNTIME_DIR'];
    if (runtime == null || runtime.isEmpty) return;
    final folder = Directory('$runtime/larks/home-picture');
    try {
      await folder.create(recursive: true);
      if (!mounted) return;
      _requests = folder
          .watch(events: FileSystemEvent.create | FileSystemEvent.modify)
          .where((event) => event.path.endsWith('/lock-request'))
          .listen((_) => unawaited(_answer(folder)), onError: (Object _) {});
    } on FileSystemException {
      // Settings then shows the wallpaper alone.
    }
  }

  Future<void> _answer(Directory folder) async {
    try {
      final text = await File('${folder.path}/lock-request').readAsString();
      // Creating and filling the file say so twice.
      if (!mounted || text.isEmpty || text == _latest) return;
      final asked = jsonDecode(text);
      if (asked is! Map<String, Object?> || asked['ask'] is! int) return;
      _latest = text;
      if (_asked == null) _settled = false;
      setState(() => _asked = asked);
      _away?.cancel();
      _away = Timer(_idle, () {
        if (mounted) setState(() => _asked = null);
      });
      await SchedulerBinding.instance.endOfFrame;
      if (!_settled) {
        await Future<void>.delayed(_settle);
        if (!mounted) return;
        await SchedulerBinding.instance.endOfFrame;
        _settled = true;
      }
      if (!mounted || _latest != text) return;
      final context = _boundary.currentContext;
      final face = context?.findRenderObject();
      if (context == null || !context.mounted) return;
      if (face is! RenderRepaintBoundary) return;
      await writePicture(
        face,
        View.of(context).devicePixelRatio * _scale,
        folder,
        'lock-${asked['ask']}.png',
      );
    } on Object {
      // Settings asks again, or shows the wallpaper alone.
    }
  }

  @override
  void dispose() {
    _away?.cancel();
    unawaited(_requests?.cancel());
    _face.dispose();
    _hint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asked = _asked;
    if (asked == null) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final settings = ref.watch(
      shellSettingsProvider.select((value) => value.lockScreen),
    );
    final authentication = ref.watch(authenticationProvider);
    final wall = asked['wall'] != false;
    final scale = switch (asked['clockScale']) {
      final num scale => scale.toDouble().clamp(0.5, 1.6),
      _ => settings.clockScale,
    };
    String? word(String key) => switch (asked[key]) {
      final String word => word,
      _ => null,
    };
    Widget clock(_KeyguardClockLayer layer) => _KeyguardClock(
      layer: layer,
      small: settings.dynamicClock
          ? kAlwaysDismissedAnimation
          : kAlwaysCompleteAnimation,
      doze: kAlwaysDismissedAnimation,
      clockScale: scale,
    );
    return Transform.translate(
      // Painted, so it can be taken, but past the screen's edge.
      offset: Offset(size.width * 2, 0),
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            key: _boundary,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (wall) const _LockBackdrop(),
                if (wall) CustomPaint(painter: _KeyguardScrimPainter()),
                clock(_KeyguardClockLayer.largeTime),
                if (wall) const _LockDepthForeground(),
                clock(_KeyguardClockLayer.overlay),
                _KeyguardBottomArea(
                  face: _face,
                  fadeDistance: size.height,
                  hint: _hint,
                ),
                _KeyguardBottomShortcuts(
                  dp: _KeyguardGeometry(size).dp,
                  expanded: false,
                  hint: _hint,
                  shownLeft: word('left'),
                  shownRight: word('right'),
                ),
                _LockFingerprintRing(
                  present: authentication.fingerprintReader,
                  ready: true,
                  scanning: false,
                  rejectCount: 0,
                  sensor: authentication.fingerprintSensor,
                  face: _face,
                  fadeDistance: size.height,
                  ambient: kAlwaysDismissedAnimation,
                  iconStyle: settings.udfpsIcon,
                  animStyle: settings.udfpsAnimation,
                  scheme: phoneSchemeOf(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
