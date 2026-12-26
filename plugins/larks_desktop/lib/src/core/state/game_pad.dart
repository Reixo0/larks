import 'dart:convert';
import 'dart:math' as math;

/// The buttons of the on-screen controller, in the order `nx809j-gamepad`
/// numbers them; named after where an Xbox controller has them.
enum PadButton {
  a,
  b,
  x,
  y,
  l1,
  r1,
  l2,
  r2,
  l3,
  r3,
  share,
  options,
  home,
  touchpad,
  up,
  down,
  left,
  right;

  int get mask => 1 << index;

  bool get isFace => index <= y.index;
  bool get isShoulder => index >= l1.index && index <= r2.index;

  static PadButton? named(Object? name) {
    for (final button in values) {
      if (button.name == name) return button;
    }
    return null;
  }
}

/// Whose names the buttons wear.
enum PadLabels { xbox, playstation, nintendo }

/// What [button] is called on such a controller.
String padButtonName(PadButton button, PadLabels labels) {
  final at = labels.index;
  return switch (button) {
    PadButton.a => const ['A', '✕', 'B'][at],
    PadButton.b => const ['B', '○', 'A'][at],
    PadButton.x => const ['X', '□', 'Y'][at],
    PadButton.y => const ['Y', '△', 'X'][at],
    PadButton.l1 => const ['LB', 'L1', 'L'][at],
    PadButton.r1 => const ['RB', 'R1', 'R'][at],
    PadButton.l2 => const ['LT', 'L2', 'ZL'][at],
    PadButton.r2 => const ['RT', 'R2', 'ZR'][at],
    PadButton.l3 => const ['LS', 'L3', 'LS'][at],
    PadButton.r3 => const ['RS', 'R3', 'RS'][at],
    PadButton.share => const ['View', 'Create', '−'][at],
    PadButton.options => const ['Menu', 'Options', '+'][at],
    PadButton.home => const ['Guide', 'PS', 'Home'][at],
    PadButton.touchpad => 'Touchpad',
    PadButton.up => '↑',
    PadButton.down => '↓',
    PadButton.left => '←',
    PadButton.right => '→',
  };
}

enum PadKind {
  button,
  dpad,
  stick,
  touchpad,

  /// Switches the sticks' areas off and on, so that the game can be touched
  /// where they are.
  areas,

  /// Where one of the phone's shoulder triggers touches the game. It takes no
  /// finger, and does not show while the game is played.
  touch,
}

/// One thing to touch on the on-screen controller.
class PadControl {
  const PadControl.button(
    this.buttons, {
    required this.x,
    required this.y,
    this.size = 1,
    this.latch = false,
  }) : kind = PadKind.button,
       right = false,
       floating = false,
       follows = false,
       areaW = 0,
       areaH = 0,
       click = false;

  const PadControl.dpad({required this.x, required this.y, this.size = 1})
    : kind = PadKind.dpad,
      buttons = const {},
      latch = false,
      right = false,
      floating = false,
      follows = false,
      areaW = 0,
      areaH = 0,
      click = false;

  const PadControl.touchpad({
    required this.x,
    required this.y,
    this.size = 1,
    this.click = true,
  }) : kind = PadKind.touchpad,
       buttons = const {},
       latch = false,
       right = false,
       floating = false,
       follows = false,
       areaW = 0,
       areaH = 0;

  const PadControl.areas({required this.x, required this.y, this.size = 1})
    : kind = PadKind.areas,
      buttons = const {},
      latch = false,
      right = false,
      floating = false,
      follows = false,
      areaW = 0,
      areaH = 0,
      click = false;

  const PadControl.touch({required this.x, required this.y, this.right = false})
    : kind = PadKind.touch,
      buttons = const {},
      size = 1,
      latch = false,
      floating = false,
      follows = false,
      areaW = 0,
      areaH = 0,
      click = false;

  const PadControl.stick({
    required this.x,
    required this.y,
    this.right = false,
    this.size = 1,
    this.floating = false,
    this.follows = false,
    this.areaW = 0,
    this.areaH = 0,
    this.click = true,
  }) : kind = PadKind.stick,
       buttons = const {},
       latch = false;

  const PadControl._(
    this.kind, {
    required this.buttons,
    required this.x,
    required this.y,
    required this.size,
    required this.latch,
    required this.right,
    required this.floating,
    required this.follows,
    required this.areaW,
    required this.areaH,
    required this.click,
  });

  /// Null for what is no control.
  static PadControl? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = PadKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    final (x, y, size) = (json['x'], json['y'], json['size']);
    if (kind == null || x is! num || y is! num) return null;
    if (!x.isFinite || !y.isFinite) return null;
    double side(Object? json) =>
        json is num && json.isFinite ? json.toDouble().clamp(0, maxArea) : 0;
    final buttons = json['buttons'];
    final presses = <PadButton>{
      if (buttons is List)
        for (final name in buttons) ?PadButton.named(name),
    };
    if (kind == PadKind.button && presses.isEmpty) return null;
    return PadControl._(
      kind,
      buttons: presses,
      x: x.toDouble().clamp(0.0, 1.0),
      y: y.toDouble().clamp(0.0, 1.0),
      size: size is num && size.isFinite
          ? size.toDouble().clamp(minSize, maxSize)
          : 1,
      latch: json['latch'] == true,
      right: json['right'] == true,
      floating: kind == PadKind.stick && json['floating'] == true,
      follows: json['follows'] == true,
      areaW: side(json['areaW']),
      areaH: side(json['areaH']),
      click: json['click'] == true,
    );
  }

  static const minSize = 0.5;
  static const maxSize = 2.0;

  /// In dp; more than any phone's screen.
  static const maxArea = 2000.0;

  final PadKind kind;

  /// What a button presses: more than one together is a combination.
  final Set<PadButton> buttons;

  /// Its middle, 0 to 1 across and down the screen.
  final double x;
  final double y;

  /// Of its usual size.
  final double size;

  /// A button that stays down until it is pressed again.
  final bool latch;

  /// The right stick or shoulder trigger, not the left.
  final bool right;

  /// A stick whose middle is wherever the finger lands in its area.
  final bool floating;

  /// A stick that is dragged along by a finger that goes further than it does.
  final bool follows;

  /// How large a floating stick's area is, in dp; 0 for a little more than
  /// the stick.
  final double areaW;
  final double areaH;

  /// A stick that is pressed in (L3, R3), or a touchpad, by a second tap.
  final bool click;

  /// In dp.
  ({double w, double h}) get extent {
    final (w, h) = switch (kind) {
      PadKind.dpad => (124.0, 124.0),
      PadKind.stick => (124.0, 124.0),
      PadKind.touchpad => (192.0, 108.0),
      PadKind.areas => (44.0, 44.0),
      PadKind.touch => (56.0, 56.0),
      PadKind.button when buttons.length > 1 => (64.0, 44.0),
      PadKind.button => switch (buttons.first) {
        PadButton.l1 ||
        PadButton.r1 ||
        PadButton.l2 ||
        PadButton.r2 => (72.0, 42.0),
        PadButton.share ||
        PadButton.options ||
        PadButton.home ||
        PadButton.touchpad => (40.0, 40.0),
        PadButton.l3 || PadButton.r3 => (44.0, 44.0),
        _ => (54.0, 54.0),
      },
    };
    return (w: w * size, h: h * size);
  }

  /// Where it takes a finger: a floating stick's whole area.
  ({double w, double h}) get reach => reachWith(areas: true);

  /// The same, with the sticks' areas switched off or not.
  ({double w, double h}) reachWith({required bool areas}) {
    final (:w, :h) = extent;
    return floating && areas
        ? (
            w: areaW == 0 ? w * 1.6 : math.max(w, areaW),
            h: areaH == 0 ? h * 1.6 : math.max(h, areaH),
          )
        : (w: w + 2 * slack, h: h + 2 * slack);
  }

  /// Around what is seen, for a thumb nobody watches.
  static const slack = 5.0;

  PadControl copyWith({
    Set<PadButton>? buttons,
    double? x,
    double? y,
    double? size,
    bool? latch,
    bool? right,
    bool? floating,
    bool? follows,
    double? areaW,
    double? areaH,
    bool? click,
  }) => PadControl._(
    kind,
    buttons: buttons ?? this.buttons,
    x: (x ?? this.x).clamp(0.0, 1.0),
    y: (y ?? this.y).clamp(0.0, 1.0),
    size: (size ?? this.size).clamp(minSize, maxSize),
    latch: latch ?? this.latch,
    right: right ?? this.right,
    floating: floating ?? this.floating,
    follows: follows ?? this.follows,
    areaW: (areaW ?? this.areaW).clamp(0.0, maxArea),
    areaH: (areaH ?? this.areaH).clamp(0.0, maxArea),
    click: click ?? this.click,
  );

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    if (kind == PadKind.button) ...{
      'buttons': [for (final button in buttons) button.name],
      'latch': latch,
    },
    if (kind == PadKind.stick) ...{
      'right': right,
      'floating': floating,
      'follows': follows,
      'areaW': areaW,
      'areaH': areaH,
    },
    if (kind == PadKind.stick || kind == PadKind.touchpad) 'click': click,
    if (kind == PadKind.touch) 'right': right,
    'x': x,
    'y': y,
    'size': size,
  };
}

/// The on-screen controller of one game: whether it shows, what is on it for
/// either way the phone is held, and how it behaves.
class GamePad {
  const GamePad({
    this.on = false,
    this.landscape = padLandscape,
    this.portrait = padPortrait,
    this.opacity = 0.5,
    this.labels = PadLabels.xbox,
    this.vibrate = true,
    this.gyro = false,
    this.hides = true,
    this.leftTrigger,
    this.rightTrigger,
  });

  factory GamePad.fromJson(Object? json) {
    const defaults = GamePad();
    if (json is! Map) return defaults;
    List<PadControl> controls(Object? list, List<PadControl> otherwise) =>
        list is! List
        ? otherwise
        : [for (final each in list.take(most)) ?PadControl.fromJson(each)];
    final opacity = json['opacity'];
    return GamePad(
      on: json['on'] == true,
      landscape: controls(json['landscape'], defaults.landscape),
      portrait: controls(json['portrait'], defaults.portrait),
      opacity: opacity is num && opacity.isFinite
          ? opacity.toDouble().clamp(leastOpacity, 1.0)
          : defaults.opacity,
      labels:
          PadLabels.values
              .where((each) => each.name == json['labels'])
              .firstOrNull ??
          defaults.labels,
      vibrate: json['vibrate'] != false,
      gyro: json['gyro'] == true,
      hides: json['hides'] != false,
      leftTrigger: PadButton.named(json['leftTrigger']),
      rightTrigger: PadButton.named(json['rightTrigger']),
    );
  }

  /// Controls on one screen.
  static const most = 40;

  /// Any less and it could not be found again.
  static const leastOpacity = 0.1;

  final bool on;
  final List<PadControl> landscape;
  final List<PadControl> portrait;
  final double opacity;
  final PadLabels labels;
  final bool vibrate;

  /// The phone's own motion is the controller's.
  final bool gyro;

  /// Makes way for a controller that is connected.
  final bool hides;

  /// What the phone's shoulder triggers press; null leaves them alone.
  final PadButton? leftTrigger;
  final PadButton? rightTrigger;

  List<PadControl> controls({required bool wide}) =>
      wide ? landscape : portrait;

  GamePad withControls(List<PadControl> controls, {required bool wide}) =>
      wide ? copyWith(landscape: controls) : copyWith(portrait: controls);

  /// Whether that shoulder trigger touches the game somewhere, held one way
  /// at least. It presses no button then.
  bool touches({required bool right}) => [
    ...landscape,
    ...portrait,
  ].any((each) => each.kind == PadKind.touch && each.right == right);

  /// Whether the game needs `nx809j-gamepad` for anything.
  bool get used => on || touches(right: false) || touches(right: true);

  static List<PadControl> _without(List<PadControl> controls, bool right) => [
    for (final each in controls)
      if (each.kind != PadKind.touch || each.right != right) each,
  ];

  /// Without the places the triggers touch: those are one game's alone.
  GamePad get untouched => copyWith(
    landscape: _without(_without(landscape, true), false),
    portrait: _without(_without(portrait, true), false),
  );

  /// The trigger touches the game, first in the middle of its side.
  GamePad withTouch({required bool right}) {
    final spot = PadControl.touch(right: right, x: right ? 0.7 : 0.3, y: 0.5);
    final pad = withTrigger(null, right: right);
    return pad.copyWith(
      landscape: [...pad.landscape, spot],
      portrait: [...pad.portrait, spot],
    );
  }

  /// The trigger presses [button], or nothing, and touches nothing.
  GamePad withTrigger(PadButton? button, {required bool right}) => GamePad(
    on: on,
    landscape: _without(landscape, right),
    portrait: _without(portrait, right),
    opacity: opacity,
    labels: labels,
    vibrate: vibrate,
    gyro: gyro,
    hides: hides,
    leftTrigger: right ? leftTrigger : button,
    rightTrigger: right ? button : rightTrigger,
  );

  GamePad copyWith({
    bool? on,
    List<PadControl>? landscape,
    List<PadControl>? portrait,
    double? opacity,
    PadLabels? labels,
    bool? vibrate,
    bool? gyro,
    bool? hides,
  }) => GamePad(
    on: on ?? this.on,
    landscape: landscape ?? this.landscape,
    portrait: portrait ?? this.portrait,
    opacity: (opacity ?? this.opacity).clamp(leastOpacity, 1.0),
    labels: labels ?? this.labels,
    vibrate: vibrate ?? this.vibrate,
    gyro: gyro ?? this.gyro,
    hides: hides ?? this.hides,
    leftTrigger: leftTrigger,
    rightTrigger: rightTrigger,
  );

  Map<String, Object?> toJson() => {
    'on': on,
    'landscape': [for (final each in landscape) each.toJson()],
    'portrait': [for (final each in portrait) each.toJson()],
    'opacity': opacity,
    'labels': labels.name,
    'vibrate': vibrate,
    'gyro': gyro,
    'hides': hides,
    'leftTrigger': leftTrigger?.name,
    'rightTrigger': rightTrigger?.name,
  };

  /// As it is while a controller is [connected], or none is.
  GamePad beside({required bool connected}) =>
      connected && hides && on ? copyWith(on: false) : this;

  /// What `nx809j-gamepad` is told about how this game wants it. A game that
  /// sees a controller may stop taking touches, so it only sees one that
  /// shows.
  Map<String, Object?> get request {
    int pressed(PadButton? button, {required bool right}) =>
        !on || touches(right: right) ? 0 : button?.mask ?? 0;
    return {
      'pad': on,
      'gyro': on && gyro,
      'triggers': [
        pressed(leftTrigger, right: false),
        pressed(rightTrigger, right: true),
      ],
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GamePad && jsonEncode(other) == jsonEncode(this);

  @override
  int get hashCode => jsonEncode(this).hashCode;
}

const padLandscape = <PadControl>[
  PadControl.stick(x: 0.13, y: 0.65),
  PadControl.dpad(x: 0.29, y: 0.81),
  PadControl.stick(right: true, x: 0.71, y: 0.81),
  PadControl.button({PadButton.a}, x: 0.87, y: 0.71),
  PadControl.button({PadButton.b}, x: 0.925, y: 0.585),
  PadControl.button({PadButton.x}, x: 0.815, y: 0.585),
  PadControl.button({PadButton.y}, x: 0.87, y: 0.46),
  PadControl.button({PadButton.l2}, x: 0.1, y: 0.13),
  PadControl.button({PadButton.l1}, x: 0.1, y: 0.27),
  PadControl.button({PadButton.r2}, x: 0.9, y: 0.13),
  PadControl.button({PadButton.r1}, x: 0.9, y: 0.27),
  PadControl.button({PadButton.l3}, x: 0.225, y: 0.47),
  PadControl.button({PadButton.r3}, x: 0.61, y: 0.65),
  PadControl.button({PadButton.share}, x: 0.43, y: 0.1),
  PadControl.button({PadButton.home}, x: 0.5, y: 0.1),
  PadControl.button({PadButton.options}, x: 0.57, y: 0.1),
];

const padPortrait = <PadControl>[
  PadControl.stick(x: 0.23, y: 0.7),
  PadControl.dpad(x: 0.23, y: 0.86),
  PadControl.stick(right: true, x: 0.77, y: 0.86),
  PadControl.button({PadButton.a}, x: 0.77, y: 0.755),
  PadControl.button({PadButton.b}, x: 0.895, y: 0.7),
  PadControl.button({PadButton.x}, x: 0.645, y: 0.7),
  PadControl.button({PadButton.y}, x: 0.77, y: 0.645),
  PadControl.button({PadButton.l2}, x: 0.13, y: 0.52),
  PadControl.button({PadButton.l1}, x: 0.13, y: 0.58),
  PadControl.button({PadButton.r2}, x: 0.87, y: 0.52),
  PadControl.button({PadButton.r1}, x: 0.87, y: 0.58),
  PadControl.button({PadButton.l3}, x: 0.37, y: 0.62),
  PadControl.button({PadButton.r3}, x: 0.5, y: 0.9),
  PadControl.button({PadButton.share}, x: 0.37, y: 0.55),
  PadControl.button({PadButton.home}, x: 0.5, y: 0.55),
  PadControl.button({PadButton.options}, x: 0.63, y: 0.55),
];

typedef PadPoint = ({double x, double y});

/// Where the middle of [control] is on a screen this large, in dp: never so
/// near an edge that some of it is off the screen, nor a trigger's touch where
/// it would be a swipe for the shade or for home.
PadPoint padMiddle(PadControl control, double width, double height) {
  final (:w, :h) = control.kind == PadKind.touch
      ? (w: control.extent.w, h: 72.0)
      : control.extent;
  double within(double at, double all, double half) =>
      half * 2 >= all ? all / 2 : (at * all).clamp(half, all - half);
  return (
    x: within(control.x, width, w / 2),
    y: within(control.y, height, h / 2),
  );
}

/// Where each trigger, the left one first, touches a screen this large that is
/// turned by [transform] (the index of its `LarksOutputTransform`): across and
/// down the panel as it is built in, 0 to 1.
List<List<List<double>>> triggerTouches(
  List<PadControl> controls,
  double width,
  double height,
  int transform,
) => [
  for (final right in const [false, true])
    [
      for (final each in controls)
        if (each.kind == PadKind.touch && each.right == right)
          _onPanel(padMiddle(each, width, height), width, height, transform),
    ],
];

/// The way back from what the shell makes of a touch on the turned panel.
List<double> _onPanel(PadPoint at, double width, double height, int transform) {
  final (x, y) = (at.x / width, at.y / height);
  return switch (transform) {
    1 => [y, 1 - x],
    2 => [1 - x, 1 - y],
    3 => [1 - y, x],
    4 => [1 - x, y],
    5 => [y, x],
    6 => [x, 1 - y],
    7 => [1 - y, 1 - x],
    _ => [x, y],
  };
}

/// [at] drawn to the line of whichever of [others] is nearest, across and
/// down each for itself.
PadPoint padSnapped(PadPoint at, Iterable<PadPoint> others, {double by = 5}) {
  var (x, y) = (at.x, at.y);
  var (offX, offY) = (by, by);
  for (final other in others) {
    if ((other.x - at.x).abs() < offX) {
      offX = (other.x - at.x).abs();
      x = other.x;
    }
    if ((other.y - at.y).abs() < offY) {
      offY = (other.y - at.y).abs();
      y = other.y;
    }
  }
  return (x: x, y: y);
}
