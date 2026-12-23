import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/platform.dart';
import 'package:larks_flutter_sdk/tokens.dart';

import 'package:larks_desktop/src/core/motion/android_motion.dart';
import 'package:larks_desktop/src/core/state/reference_shell_metrics.dart';
import 'package:larks_desktop/src/phone/shade/quick_settings_panel.dart'
    show PixelShadeViewport;
import 'package:larks_desktop/src/phone/theme/phone_scheme.dart';

import 'keyboard_languages.dart';

part 'shell_osk_tools.dart';

enum ShellOskKeyAction { text, key, space, backspace, enter, replace }

class ShellOskKeyIntent {
  const ShellOskKeyIntent._({
    required this.action,
    this.text,
    this.key,
    this.ctrl = false,
    this.alt = false,
    this.shift = false,
    this.replaced,
    this.after,
  });

  const ShellOskKeyIntent.text(String value)
    : this._(action: ShellOskKeyAction.text, text: value);

  const ShellOskKeyIntent.key(
    String value, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
  }) : this._(
         action: ShellOskKeyAction.key,
         key: value,
         ctrl: ctrl,
         alt: alt,
         shift: shift,
       );

  const ShellOskKeyIntent.space({bool ctrl = false})
    : this._(
        action: ShellOskKeyAction.space,
        text: ' ',
        key: 'space',
        ctrl: ctrl,
      );

  const ShellOskKeyIntent.backspace({bool ctrl = false})
    : this._(action: ShellOskKeyAction.backspace, key: 'BackSpace', ctrl: ctrl);

  const ShellOskKeyIntent.enter({bool ctrl = false})
    : this._(action: ShellOskKeyAction.enter, key: 'Return', ctrl: ctrl);

  /// Replaces [replaced], the text just before the cursor, and [after], the
  /// text just after it, with [text].
  const ShellOskKeyIntent.replace(String replaced, String text, {String? after})
    : this._(
        action: ShellOskKeyAction.replace,
        text: text,
        replaced: replaced,
        after: after,
      );

  final ShellOskKeyAction action;
  final String? text;
  final String? key;
  final bool ctrl;
  final bool alt;
  final bool shift;
  final String? replaced;
  final String? after;
}

/// The word being typed, for suggestions.
class ShellOskWordRequest {
  const ShellOskWordRequest({
    required this.serial,
    required this.word,
    required this.touchX,
    required this.touchY,
    required this.manualCapital,
    this.previous = '',
  });

  final int serial;

  /// Empty asks for the next word.
  final String word;

  /// The words before [word], oldest first and space separated; "." marks a
  /// sentence start. Empty when the keyboard does not know them.
  final String previous;

  /// Where each letter's key was touched, in key pitches from its center;
  /// NaN when unknown. One per character, or both empty.
  final List<double> touchX;
  final List<double> touchY;

  /// The user capitalized the first letter, not automatic capitals.
  final bool manualCapital;
}

/// The software keyboard's keys.
///
/// One recognizer takes every touch on the panel and maps it to the key
/// whose square band contains it, gaps and margins included. A key types
/// when its finger lifts, or when the next finger lands first. Shift and
/// Backspace act as soon as they are touched.
///
/// With [predictions] the panel shows suggestions for the word being typed
/// above the keys, corrects a mistyped word when a space or punctuation
/// follows it, and undoes that correction on the next Backspace.
class ShellOskPanel extends StatefulWidget {
  const ShellOskPanel({
    super.key,
    this.onKey,
    this.onKeyDown,
    this.textInputStates,
    this.predictions,
    this.onPredict,
    this.layout = 'en',
    this.languages = const [],
    this.onLanguageChanged,
    this.pcKeys = false,
    this.onPcKeysChanged,
    this.autocorrect = true,
    this.terminal = false,
    this.clipboardEntries = const [],
    this.onPasteClipboardText,
    this.onPasteClipboardImage,
    this.onLoadClipboardImage,
    this.onPinClipboardEntry,
    this.onEditClipboardEntry,
    this.onDeleteClipboardEntry,
    this.onDismiss,
    this.toolbarTools = const ['clipboard', 'emoji', 'textEditing'],
    this.menuTools = const ['pcKeys', 'oneHanded'],
    this.onToolsChanged,
  });

  final ValueChanged<ShellOskKeyIntent>? onKey;

  /// The tools on the toolbar, between the menu button and the hide arrow,
  /// and the rest in menu order, by id (see [ShellOskSettings.tools]).
  final List<String> toolbarTools;
  final List<String> menuTools;

  /// The user rearranged the tools.
  final void Function(List<String> toolbar, List<String> menu)? onToolsChanged;

  /// The language typed: its letters and long-press accents. 'en' (US
  /// QWERTY), 'es' (QWERTY with Ñ and Spanish accents) or an installed
  /// language pack's id (see [KeyboardLanguage]).
  final String layout;

  /// The languages on, in the user's order; with more than one a language
  /// key sits beside the space bar and steps through them in that order.
  final List<String> languages;

  /// The language key picked the next language.
  final ValueChanged<String>? onLanguageChanged;

  /// Whether the row of PC keys shows above the keys.
  final bool pcKeys;

  /// The PC keys toggle was tapped.
  final ValueChanged<bool>? onPcKeysChanged;

  /// Whether a misspelt word is replaced as a space or a mark follows it.
  final bool autocorrect;

  /// The focused app is a terminal: copy and paste take Shift too, and it
  /// has no Select all or Cut.
  final bool terminal;

  /// Recent clipboard entries shown in the inline Gboard clipboard drawer.
  final List<ClipboardHistoryEntry> clipboardEntries;

  /// Inserts a chosen clipboard text entry into the focused editor.
  final ValueChanged<String>? onPasteClipboardText;

  /// Activates and pastes a chosen clipboard image entry into the focused app.
  final Future<void> Function(ClipboardHistoryEntry entry)?
  onPasteClipboardImage;

  /// Loads image bytes for a clipboard history image entry thumbnail.
  final Future<Uint8List?> Function(ClipboardHistoryEntry entry)?
  onLoadClipboardImage;

  /// Toggles pinned state on a clipboard entry.
  final ValueChanged<ClipboardHistoryEntry>? onPinClipboardEntry;

  /// Opens the clipboard editor for an entry.
  final ValueChanged<ClipboardHistoryEntry>? onEditClipboardEntry;

  /// Deletes a clipboard entry.
  final ValueChanged<ClipboardHistoryEntry>? onDeleteClipboardEntry;

  /// Collapses the software keyboard when the toolbar hide button is tapped.
  final VoidCallback? onDismiss;

  /// A finger landed on a key.
  final VoidCallback? onKeyDown;

  /// The focused editor's state; its content type drives automatic
  /// capitals and the first layer.
  final Stream<LarksTextInputState>? textInputStates;

  /// Answers to [onPredict]. Without them the panel has no strip.
  final Stream<LarksTextPrediction>? predictions;
  final ValueChanged<ShellOskWordRequest>? onPredict;

  @override
  State<ShellOskPanel> createState() => _ShellOskPanelState();
}

enum _Shift { off, once, locked }

enum _AutoCapitals { none, sentences, words }

enum _OskDrawer { none, tools, clipboard, emoji, textEditing }

enum _OskTool { clipboard, emoji, textEditing, pcKeys, oneHanded }

/// At most this many tools sit between the menu button and the hide arrow.
const _maxToolbarTools = 5;

List<_OskTool> _toolsFrom(List<String> ids) => [
  for (final id in ids)
    for (final tool in _OskTool.values)
      if (tool.name == id) tool,
];

enum _OneHandedSide { none, right, left }

enum _PopupAction { emoji, oneHanded, settings }

/// zwp_text_input_v3 content hints and purposes the panel acts on.
abstract final class _ContentType {
  static const hintCompletion = 0x1;
  static const hintSpellcheck = 0x2;
  static const hintAutoCapitalization = 0x4;
  static const hintLowercase = 0x8;
  static const hintUppercase = 0x10;
  static const hintTitlecase = 0x20;
  static const hintHidden = 0x40;
  static const hintSensitive = 0x80;

  static const purposeNormal = 0;
  static const purposeAlpha = 1;
  static const purposeName = 7;
  static const purposePin = 9;
  static const numericPurposes = {2, 3, 4, 9};
}

class _Touch {
  _Touch(this.key, this.position) : origin = position;

  _PlacedKey key;
  Offset position;
  final Offset origin;
  final Stopwatch held = Stopwatch()..start();

  /// The key already acted; lifting the finger only releases it.
  bool done = false;

  /// Horizontal swipe gesture active (spacebar cursor move or backspace word delete).
  bool swiping = false;
  double swipeCarry = 0;

  Timer? longPress;

  /// Accented letters a long press opened, and the one under the finger.
  List<String>? accents;
  int accent = 0;

  /// Action icons a long press on Enter or comma opened.
  List<_PopupAction>? popupActions;

  /// Long-press alternate PC key (e.g. Home/End/PgUp/PgDn) shown in popup.
  String? pcLongPressKey;
}

/// A correction the next Backspace takes back.
/// The suggestion strip, left to right.
class _Strip {
  const _Strip(this.left, this.center, this.right, {this.committing = false});

  static const none = _Strip(null, null, null);

  final String? left;
  final String? center;
  final String? right;

  /// Space commits the middle word instead of the typed one.
  final bool committing;

  bool get shown => left != null || center != null || right != null;
}

class _Autocorrection {
  const _Autocorrection(this.typed, this.correction, this.separator);

  final String typed;
  final String correction;
  final String separator;
}

/// Accented letters a long press offers, per language.
const _accents = <String, Map<String, List<String>>>{
  'it': {
    'a': ['à'],
    'e': ['è', 'é'],
    'i': ['ì'],
    'o': ['ò'],
    'u': ['ù'],
  },
};

/// Every row but the bottom one is this much taller than it.
const _tallRow = 1.0;

const _separators = ' \n.,!?;:';

class _ShellOskPanelState extends State<ShellOskPanel> {
  static const _shiftDoubleTap = Duration(milliseconds: 350);
  static const _longPress = Duration(milliseconds: 450);
  static const _repeatDelay = Duration(milliseconds: 400);
  static const _repeatInterval = Duration(milliseconds: 55);

  late final _OskTouchRecognizer _recognizer = _OskTouchRecognizer(this);
  final _pressed = _PressedKeys();
  final _popup = ValueNotifier<_Bubble?>(null);
  final _touches = <int, _Touch>{};
  _OskGeometry? _geometry;
  bool _visible = true;

  _OskLayer _layer = _OskLayer.letters;
  _OskDrawer _drawer = _OskDrawer.none;
  int _emojiCategory = 0;
  _OneHandedSide _oneHanded = _OneHandedSide.none;
  late List<_OskTool> _toolbar = _toolsFrom(widget.toolbarTools);
  late List<_OskTool> _menu = _toolsFrom(widget.menuTools);

  /// The menu shows its customize page.

  /// Text editing's Select: arrows extend the selection.
  bool _selecting = false;
  _Shift _shift = _Shift.off;

  /// Shift was set by automatic capitals, which may also clear it.
  bool _shiftAutomatic = false;
  bool _ctrlArmed = false;
  bool _altArmed = false;
  late bool _pcKeys = widget.pcKeys;
  Duration? _lastShiftDown;
  Timer? _repeat;

  StreamSubscription<LarksTextInputState>? _inputSubscription;
  LarksTextInputState? _input;

  /// The end of what was typed into the focused editor, as far as the panel
  /// knows, and whether it reaches back to the editor's activation.
  String _typed = '';
  bool _typedFromStart = false;

  /// The rest of the word after the cursor, when the cursor is inside one.
  String _after = '';

  /// Time since the panel last changed the text: the editor's reports of
  /// its text may lag behind that long.
  final _sinceEdit = Stopwatch();
  Timer? _resync;

  StreamSubscription<LarksTextPrediction>? _predictionSubscription;
  final _strip = ValueNotifier<_Strip>(_Strip.none);
  int _predictionSerial = 0;

  /// The word last asked about, the words before it, and the answer once
  /// it came.
  String? _requestedWord;
  String? _requestedPrevious;
  LarksTextPrediction? _prediction;

  /// Where each letter of the current word was touched; see
  /// [ShellOskWordRequest.touchX].
  final _wordTouches = <Offset>[];
  bool _wordManualCapital = false;
  Set<String> _languages = const {};
  _Autocorrection? _undo;

  /// The language typed, and its letter rows.
  KeyboardLanguage _language = KeyboardLanguage.english;
  List<_OskRowData> _letterRows = _letterRowsFor(
    KeyboardLanguage.english,
    languageKey: false,
  );

  @override
  void initState() {
    super.initState();
    _inputSubscription = widget.textInputStates?.listen(_handleInput);
    _listenPredictions();
    _loadLanguage();
  }

  /// Takes [ShellOskPanel.layout]'s letters: a built-in language at once,
  /// a pack once its header is read (English letters meanwhile).
  void _loadLanguage() {
    final id = widget.layout;
    final languageKey = widget.languages.length > 1;
    final builtIn = KeyboardLanguage.builtIn(id);
    void take(KeyboardLanguage language) {
      _language = language;
      _letterRows = _letterRowsFor(language, languageKey: languageKey);
    }

    take(builtIn ?? KeyboardLanguage.english);
    if (builtIn != null) return;
    unawaited(
      KeyboardLanguage.load(id).then((language) {
        if (!mounted || widget.layout != id || language == null) return;
        setState(() => take(language));
      }),
    );
  }

  @override
  void didUpdateWidget(ShellOskPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.textInputStates != widget.textInputStates) {
      unawaited(_inputSubscription?.cancel());
      _inputSubscription = widget.textInputStates?.listen(_handleInput);
    }
    if (!_sameIds(oldWidget.toolbarTools, widget.toolbarTools) ||
        !_sameIds(oldWidget.menuTools, widget.menuTools)) {
      _toolbar = _toolsFrom(widget.toolbarTools);
      _menu = _toolsFrom(widget.menuTools);
    }
    if (oldWidget.predictions != widget.predictions) {
      unawaited(_predictionSubscription?.cancel());
      _listenPredictions();
    } else if (oldWidget.layout != widget.layout ||
        !_sameIds(oldWidget.languages, widget.languages)) {
      // larksd loads the languages on the first question naming them.
      _askNextWords();
    }
    if (oldWidget.layout != widget.layout ||
        (oldWidget.languages.length > 1) != (widget.languages.length > 1)) {
      _loadLanguage();
    }
  }

  static bool _sameIds(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _listenPredictions() {
    _predictionSubscription = widget.predictions?.listen(_handlePrediction);
    _askNextWords();
  }

  void _askNextWords() {
    // An empty word tells which languages are on.
    widget.onPredict?.call(
      ShellOskWordRequest(
        serial: ++_predictionSerial,
        word: '',
        touchX: const [],
        touchY: const [],
        manualCapital: false,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    // The mobile sheet is retained while hidden: each showing starts fresh.
    _releaseAll();
    if (_drawer != _OskDrawer.none) _drawer = _OskDrawer.none;
    _selecting = false;
    _beginEditor();
  }

  @override
  void dispose() {
    _resync?.cancel();
    unawaited(_inputSubscription?.cancel());
    unawaited(_predictionSubscription?.cancel());
    _releaseAll();
    _recognizer.dispose();
    _pressed.dispose();
    _popup.dispose();
    _strip.dispose();
    super.dispose();
  }

  void _handleInput(LarksTextInputState input) {
    final previous = _input;
    _input = input;
    final begins =
        input.active &&
        (previous == null ||
            !previous.active ||
            previous.activationSerial != input.activationSerial ||
            previous.contentPurpose != input.contentPurpose ||
            previous.contentHint != input.contentHint);
    if (begins) {
      setState(_beginEditor);
    } else if (input.active && input.textBefore != null) {
      _followCursor();
    }
  }

  /// Reports of the editor's text lag the panel's own edits by this much.
  static const _echoDelay = Duration(milliseconds: 350);

  static final _wordAhead = RegExp(r"^[\p{L}\p{M}'’]+", unicode: true);

  /// The editor reported its text: when the cursor is not where the
  /// panel's own typing left it, the user moved it, and the word there is
  /// the one to suggest for, as on Gboard.
  void _followCursor() {
    final input = _input;
    final before = input?.textBefore;
    if (input == null || before == null) return;
    if (input.selection) {
      if (_typed.isNotEmpty || _after.isNotEmpty || _strip.value.shown) {
        _update(() {
          _forgetTyped();
          _typedFromStart = false;
        });
      }
      return;
    }
    final ahead = _wordAheadOf(before, input.textAfter);
    final matches = _typedFromStart
        ? input.textStart && before == _typed
        : _typed.isNotEmpty && before.endsWith(_typed);
    if (matches && ahead == _after) return;
    if (_sinceEdit.isRunning && _sinceEdit.elapsed < _echoDelay) {
      // Maybe an echo of text the panel already sent: look again once the
      // editor has caught up.
      _resync?.cancel();
      _resync = Timer(_echoDelay - _sinceEdit.elapsed, _followCursor);
      return;
    }
    _update(() {
      _typed = before.length > 64
          ? before.substring(before.length - 64)
          : before;
      _typedFromStart = input.textStart && before.length <= 64;
      _after = ahead;
      _undo = null;
      _wordTouches.clear();
      _wordManualCapital = false;
      _requestedWord = null;
    });
    _sinceEdit.stop();
  }

  void _beginEditor() {
    final input = _input;
    final active = input != null && input.active;
    final before = active ? input.textBefore : null;
    _typed = before == null
        ? ''
        : before.length > 64
        ? before.substring(before.length - 64)
        : before;
    _typedFromStart =
        before == null || (input!.textStart && before.length <= 64);
    _after = before == null ? '' : _wordAheadOf(before, input!.textAfter);
    _ctrlArmed = false;
    _undo = null;
    _wordTouches.clear();
    _wordManualCapital = false;
    _requestedWord = null;
    _requestedPrevious = null;
    _prediction = null;
    _strip.value = _Strip.none;
    _layer = active && input.contentPurpose == _ContentType.purposePin
        ? _OskLayer.pin
        : active && _ContentType.numericPurposes.contains(input.contentPurpose)
        ? _OskLayer.numpad
        : _OskLayer.letters;
    _shiftAutomatic = false;
    _shift = active && input.contentHint & _ContentType.hintUppercase != 0
        ? _Shift.locked
        : _Shift.off;
    _updateAutoShift();
    // A tap into text starts a new editor session: suggest for the word
    // the cursor landed in, as on Gboard.
    if (before != null) {
      scheduleMicrotask(() {
        if (mounted) _wordChanged();
      });
    }
  }

  /// The rest of the word after the cursor, when the cursor is inside one.
  static String _wordAheadOf(String before, String? after) {
    final inWord =
        before.isNotEmpty && _isWordCharacter(before[before.length - 1]);
    if (!inWord) return '';
    return _wordAhead.firstMatch(after ?? '')?.group(0) ?? '';
  }

  _AutoCapitals get _autoCapitals {
    final input = _input;
    if (input == null || !input.active) return _AutoCapitals.none;
    final hint = input.contentHint;
    const refused =
        _ContentType.hintLowercase |
        _ContentType.hintHidden |
        _ContentType.hintSensitive;
    if (hint & refused != 0) return _AutoCapitals.none;
    if (hint & _ContentType.hintTitlecase != 0 ||
        input.contentPurpose == _ContentType.purposeName) {
      return _AutoCapitals.words;
    }
    if (hint & _ContentType.hintAutoCapitalization != 0) {
      return _AutoCapitals.sentences;
    }
    // An editor that states hints without capitals does not want them.
    if (hint != 0 || input.legacy) return _AutoCapitals.none;
    return input.contentPurpose == _ContentType.purposeNormal ||
            input.contentPurpose == _ContentType.purposeAlpha
        ? _AutoCapitals.sentences
        : _AutoCapitals.none;
  }

  bool get _wantsCapital {
    final mode = _autoCapitals;
    if (mode == _AutoCapitals.none || _layer != _OskLayer.letters) {
      return false;
    }
    if (_typed.isEmpty) return _typedFromStart;
    final last = _typed[_typed.length - 1];
    if (last == '\n') return true;
    if (last != ' ') return false;
    if (mode == _AutoCapitals.words) return true;
    final sentence = _typed.trimRight();
    if (sentence.isEmpty) return _typedFromStart;
    return '.!?'.contains(sentence[sentence.length - 1]);
  }

  /// Turns automatic Shift on where a capital is due and off where it is
  /// no longer, leaving a Shift the user chose alone.
  void _updateAutoShift() {
    if (_shift == _Shift.locked) return;
    final wanted = _wantsCapital;
    if (wanted && _shift == _Shift.off) {
      _shift = _Shift.once;
      _shiftAutomatic = true;
    } else if (!wanted && _shift == _Shift.once && _shiftAutomatic) {
      _shift = _Shift.off;
      _shiftAutomatic = false;
    }
  }

  void _remember(String text) {
    _typed += text;
    if (_typed.length > 64) {
      _typed = _typed.substring(_typed.length - 32);
      _typedFromStart = false;
    }
  }

  /// The cursor moved or text changed in a way the panel cannot follow.
  void _forgetTyped() {
    _typed = '';
    _typedFromStart = false;
    _after = '';
  }

  void _replaceTyped(String replaced, String text) {
    if (_typed.endsWith(replaced)) {
      _typed = _typed.substring(0, _typed.length - replaced.length) + text;
    } else {
      _forgetTyped();
    }
  }

  // Words.

  static bool _isWordCharacter(String character) =>
      character == "'" || character.toLowerCase() != character.toUpperCase();

  /// The word just before the cursor.
  String get _word {
    var start = _typed.length;
    while (start > 0 && _isWordCharacter(_typed[start - 1])) {
      start--;
    }
    while (start < _typed.length && _typed[start] == "'") {
      start++;
    }
    return _typed.substring(start);
  }

  /// Suggestions suit the editor.
  bool get _predicts {
    final input = _input;
    if (widget.onPredict == null || input == null || !input.active) {
      return false;
    }
    if (input.legacy ||
        input.contentHint &
                (_ContentType.hintHidden | _ContentType.hintSensitive) !=
            0) {
      return false;
    }
    return input.contentPurpose == _ContentType.purposeNormal ||
        input.contentPurpose == _ContentType.purposeAlpha ||
        input.contentPurpose == _ContentType.purposeName;
  }

  /// Corrections suit the editor: not names, and not an editor that
  /// states hints without asking for spellchecking or completion.
  bool get _autocorrects {
    final input = _input;
    if (!widget.autocorrect ||
        !_predicts ||
        input!.contentPurpose == _ContentType.purposeName) {
      return false;
    }
    final hint = input.contentHint;
    return hint == 0 ||
        hint & (_ContentType.hintSpellcheck | _ContentType.hintCompletion) != 0;
  }

  static const _unknownTouch = Offset(double.nan, double.nan);

  /// Keeps the word's touches in step with [_typed] and asks about a
  /// changed word.
  void _wordChanged() {
    final before = _word;
    final word = before + _after;
    final length = before.runes.length;
    if (_wordTouches.length > length) {
      _wordTouches.removeRange(length, _wordTouches.length);
    }
    while (_wordTouches.length < length) {
      // A word Backspace returned to: where it was touched is gone.
      _wordTouches.insert(0, _unknownTouch);
    }
    if (length == 0) _wordManualCapital = false;
    final previous = _previousWords(before);
    if (word == _requestedWord && previous == _requestedPrevious) return;
    _requestedWord = word;
    _requestedPrevious = previous;
    _prediction = null;
    // Next words only after a space or a new line, as on Gboard; an empty
    // editor shows the toolbar.
    final next =
        word.isEmpty &&
        _typed.isNotEmpty &&
        (_typed.endsWith(' ') || _typed.endsWith('\n'));
    if (!_predicts || (word.isEmpty && !next)) {
      _strip.value = _Strip.none;
      return;
    }
    widget.onPredict?.call(
      ShellOskWordRequest(
        serial: ++_predictionSerial,
        word: word,
        touchX: [
          for (final touch in _wordTouches) touch.dx,
          for (final _ in _after.runes) double.nan,
        ],
        touchY: [
          for (final touch in _wordTouches) touch.dy,
          for (final _ in _after.runes) double.nan,
        ],
        manualCapital: _wordManualCapital,
        previous: previous,
      ),
    );
  }

  /// Up to three words before the current one, "." where a sentence ended;
  /// empty when nothing before it is known.
  String _previousWords(String word) {
    final before = _typed.substring(0, _typed.length - word.length);
    final tokens = <String>[];
    final pattern = RegExp(r"[\p{L}\p{M}'’-]+|[.!?\n]", unicode: true);
    for (final match in pattern.allMatches(before)) {
      final token = match.group(0)!;
      final end = '.!?\n'.contains(token);
      if (end) {
        if (tokens.isNotEmpty && tokens.last != '.') tokens.add('.');
      } else {
        tokens.add(token.replaceAll('’', "'"));
      }
    }
    // The editor's start is a sentence start.
    if (_typedFromStart && (tokens.isEmpty || tokens.first != '.')) {
      tokens.insert(0, '.');
    }
    final last = tokens.length > 3 ? tokens.sublist(tokens.length - 3) : tokens;
    return last.join(' ');
  }

  void _handlePrediction(LarksTextPrediction prediction) {
    _languages = prediction.languages.toSet();
    final word = prediction.word;
    if (prediction.serial != _predictionSerial || word != _requestedWord) {
      return;
    }
    final others = prediction.suggestions;
    String? at(List<String> words, int index) =>
        index < words.length ? words[index] : null;
    if (word.isEmpty) {
      // Next words: the likeliest in the middle, as on Gboard.
      _strip.value = others.isEmpty
          ? _Strip.none
          : _Strip(at(others, 1), others[0], at(others, 2));
      return;
    }
    _prediction = prediction;
    final correction = prediction.correction;
    final committed = _autocorrects && _after.isEmpty ? correction : null;
    // Gboard: the word as typed on the left, then the best other word (what
    // Space commits, when it corrects) and the next one.
    final rest = <String>[];
    for (final candidate in [?(committed ?? correction), ...others]) {
      if (candidate != word && !rest.contains(candidate)) rest.add(candidate);
    }
    _strip.value = _Strip(
      word,
      at(rest, 0),
      at(rest, 1),
      committing: committed != null,
    );
  }

  /// A space or punctuation mark that replaces a mistyped word with its
  /// correction, the mark included: one replacement, never a replacement
  /// and a key, which an editor may apply in either order. Enter types
  /// as it is; it may submit.
  _Autocorrection? _correctWord(String separator) {
    final word = _word;
    final correction = _prediction?.correction;
    // Inside a word a space splits it; only a tapped suggestion replaces it.
    if (_after.isNotEmpty ||
        !_autocorrects ||
        separator == '\n' ||
        correction == null ||
        word.isEmpty ||
        word != _requestedWord) {
      return null;
    }
    widget.onKey?.call(ShellOskKeyIntent.replace(word, correction + separator));
    _replaceTyped(word, correction + separator);
    return _Autocorrection(word, correction, separator);
  }

  void _pickSuggestion(String choice) {
    final word = _word;
    widget.onKeyDown?.call();
    if (_after.isNotEmpty) {
      // The whole word around the cursor goes, as on Gboard.
      final after = _after;
      _update(() {
        widget.onKey?.call(
          ShellOskKeyIntent.replace(word, choice, after: after),
        );
        _after = '';
        if (word.isEmpty) {
          _remember(choice);
        } else {
          _replaceTyped(word, choice);
        }
      });
      return;
    }
    final nextAfter = _input?.textAfter ?? '';
    final spaceAfter =
        nextAfter.isNotEmpty && nextAfter.startsWith(RegExp(r'\s'));
    final trailing = spaceAfter ? '' : ' ';
    if (word.isEmpty) {
      // A next word, and the space after it (unless whitespace already follows).
      _update(() {
        widget.onKey?.call(ShellOskKeyIntent.text('$choice$trailing'));
        _remember('$choice$trailing');
      });
      return;
    }
    _update(() {
      if (choice == word) {
        if (!spaceAfter) {
          widget.onKey?.call(const ShellOskKeyIntent.space());
        }
      } else {
        widget.onKey?.call(ShellOskKeyIntent.replace(word, '$choice$trailing'));
      }
      _replaceTyped(word, '$choice$trailing');
    });
  }

  static const _periodLongPress = ['?', '!', ',', '-', ':', ';', '@', '/'];

  List<String> _accentsFor(_OskKeySpec spec) {
    if (spec.control != null || _layer == _OskLayer.pin) return const [];
    final hint = spec.hint;
    if (spec.value == '.') return _periodLongPress;
    if (_layer == _OskLayer.numpad) {
      return switch (spec.value) {
        '+' => const ['('],
        '-' => const [')'],
        '*' => const ['/'],
        _ => const [],
      };
    }
    final layout = _language.accents[spec.value];
    if (!spec.isLetter) {
      return [?hint, ...?layout];
    }
    return {
      ?hint,
      ...?layout,
      for (final language in _languages) ...?_accents[language]?[spec.value],
    }.toList(growable: false);
  }

  String get _spaceLabel {
    final primary = widget.layout.toUpperCase();
    if (_languages.length > 1) {
      final other = _languages
          .map((l) => l.toUpperCase())
          .firstWhere((l) => l != primary, orElse: () => '');
      if (other.isNotEmpty) return '$primary · $other';
    }
    return primary;
  }

  Offset _touchOffset(_Touch touch) {
    final geometry = _geometry;
    if (geometry == null) return _unknownTouch;
    final center = touch.key.rect.center;
    return Offset(
      (touch.position.dx - center.dx) / geometry.pitch,
      (touch.position.dy - center.dy) / geometry.rowPitch,
    );
  }

  // Touches, called by the recognizer.

  bool _touchDown(int pointer, Offset position, Duration time) {
    final key = _geometry?.keyAt(position);
    if (!_visible || key == null) return false;
    // A finger that lands commits the keys still held: fast typists touch
    // the next key before lifting the last.
    for (final MapEntry(key: other, value: touch)
        in _touches.entries.toList()) {
      if (!touch.done && touch.key.spec.rollsOver) {
        _recognizer.claim(other);
        touch.done = true;
        touch.longPress?.cancel();
        _commit(touch.key.spec, touch: touch);
      }
    }
    final touch = _Touch(key, position);
    _touches[pointer] = touch;
    widget.onKeyDown?.call();
    _pressed.press(key.spec);
    _popup.value = key.spec.showsPopup ? _Bubble(key) : null;
    if (key.spec.control == _OskControl.enter) {
      touch.longPress = Timer(_longPress, () => _openEnterPopup(touch));
    } else if (key.spec.control == null && key.spec.value == ',') {
      touch.longPress = Timer(_longPress, () => _openCommaPopup(touch));
    } else if (key.spec.control == _OskControl.pcKey &&
        key.spec.longPressKeyName != null) {
      touch.longPress = Timer(_longPress, () => _openPcLongPressPopup(touch));
    } else if (_accentsFor(key.spec).isNotEmpty) {
      touch.longPress = Timer(_longPress, () => _openAccents(touch));
    }
    switch (key.spec.control) {
      case _OskControl.shift:
        touch.done = true;
        _tapShift(time);
      case _OskControl.backspace:
        touch.done = true;
        final repeat = !_ctrlArmed;
        _backspace();
        if (repeat) {
          _repeat?.cancel();
          _repeat = Timer(_repeatDelay, () {
            _repeat = Timer.periodic(_repeatInterval, (_) => _backspace());
          });
        }
      default:
        break;
    }
    return true;
  }

  void _touchMove(int pointer, Offset position) {
    final touch = _touches[pointer];
    final geometry = _geometry;
    if (touch == null || geometry == null) return;
    // Spacebar horizontal cursor swipe (Gboard-style).
    if (touch.key.spec.control == _OskControl.space) {
      final dx = position.dx - touch.position.dx;
      touch.position = position;
      if (!touch.swiping) {
        if ((position.dx - touch.origin.dx).abs() >= 16.0) {
          touch.swiping = true;
          touch.done = true;
          touch.longPress?.cancel();
          _recognizer.claim(pointer);
          touch.swipeCarry = position.dx - touch.origin.dx;
        } else {
          return;
        }
      } else {
        touch.swipeCarry += dx;
      }
      const step = 14.0;
      while (touch.swipeCarry.abs() >= step) {
        final right = touch.swipeCarry > 0;
        touch.swipeCarry -= right ? step : -step;
        widget.onKeyDown?.call();
        _sendCursorKey(ShellOskKeyIntent.key(right ? 'Right' : 'Left'));
      }
      return;
    }
    // Backspace leftward swipe deletes by word.
    if (touch.key.spec.control == _OskControl.backspace) {
      final dx = position.dx - touch.position.dx;
      touch.position = position;
      if (!touch.swiping) {
        if (touch.origin.dx - position.dx >= 28.0) {
          touch.swiping = true;
          _repeat?.cancel();
          _repeat = null;
          _recognizer.claim(pointer);
          touch.swipeCarry = touch.origin.dx - position.dx;
        } else {
          return;
        }
      } else {
        touch.swipeCarry -= dx;
      }
      const wordStep = 28.0;
      while (touch.swipeCarry >= wordStep) {
        touch.swipeCarry -= wordStep;
        widget.onKeyDown?.call();
        _sendCursorKey(const ShellOskKeyIntent.backspace(ctrl: true));
      }
      return;
    }
    if (touch.done) return;
    final popupActions = touch.popupActions;
    if (popupActions != null) {
      final bubble = _Bubble.actions(touch.key, popupActions, touch.accent);
      final cell = bubble.cellWidth;
      final left = bubble.left(geometry.size.width);
      final raw = ((position.dx - left) / cell - 0.5).clamp(
        0.0,
        (popupActions.length - 1).toDouble(),
      );
      final index = raw.round().clamp(0, popupActions.length - 1);
      touch.accent = index;
      _popup.value = _Bubble.actionsTracked(
        touch.key,
        popupActions,
        index,
        fingerSlot: raw,
      );
      return;
    }
    if (touch.pcLongPressKey != null) return;
    final accents = touch.accents;
    if (accents != null) {
      final bubble = _Bubble(touch.key, accents, 0);
      final cell = bubble.cellWidth;
      final left = bubble.left(geometry.size.width);
      final raw = ((position.dx - left) / cell - 0.5).clamp(
        0.0,
        (accents.length - 1).toDouble(),
      );
      final index = raw.round().clamp(0, accents.length - 1);
      touch.accent = index;
      _popup.value = _Bubble.tracked(
        touch.key,
        accents,
        index,
        fingerSlot: raw,
      );
      return;
    }
    touch.position = position;
    if (touch.key.hit.inflate(geometry.slideMargin).contains(position)) return;
    final next = geometry.keyAt(position);
    if (next == null || next.spec == touch.key.spec) return;
    // The finger slid to another key: it types that one instead.
    touch.longPress?.cancel();
    touch.longPress = null;
    _pressed.lift(touch.key.spec, heldFor: _PressedKeys.minimum);
    touch.key = next;
    _pressed.press(next.spec);
    _popup.value = next.spec.showsPopup ? _Bubble(next) : null;
    if (_accentsFor(next.spec).isNotEmpty) {
      touch.longPress = Timer(_longPress, () => _openAccents(touch));
    }
  }

  void _openAccents(_Touch touch) {
    touch.longPress = null;
    final accents = _accentsFor(touch.key.spec);
    if (touch.done || accents.isEmpty) return;
    touch.accents = accents;
    touch.accent = 0;
    widget.onKeyDown?.call();
    _popup.value = _Bubble(touch.key, accents, 0);
  }

  void _openEnterPopup(_Touch touch) {
    touch.longPress = null;
    if (touch.done) return;
    const actions = [_PopupAction.oneHanded, _PopupAction.emoji];
    touch.popupActions = actions;
    touch.accent = 1; // Emoji directly above Enter by default
    widget.onKeyDown?.call();
    _popup.value = _Bubble.actionsTracked(
      touch.key,
      actions,
      1,
      fingerSlot: 1.0,
    );
  }

  void _openCommaPopup(_Touch touch) {
    touch.longPress = null;
    if (touch.done) return;
    const actions = [
      _PopupAction.emoji,
      _PopupAction.oneHanded,
      _PopupAction.settings,
    ];
    touch.popupActions = actions;
    touch.accent = 0; // Emoji directly above comma by default
    widget.onKeyDown?.call();
    _popup.value = _Bubble.actionsTracked(
      touch.key,
      actions,
      0,
      fingerSlot: 0.0,
    );
  }

  void _openPcLongPressPopup(_Touch touch) {
    touch.longPress = null;
    final altKey = touch.key.spec.longPressKeyName;
    if (touch.done || altKey == null) return;
    touch.pcLongPressKey = altKey;
    final label = switch (altKey) {
      'Prior' => 'PgUp',
      'Next' => 'PgDn',
      _ => altKey,
    };
    widget.onKeyDown?.call();
    _popup.value = _Bubble.tracked(touch.key, [label], 0, fingerSlot: 0.0);
  }

  void _toggleOneHanded() {
    widget.onKeyDown?.call();
    setState(() {
      _oneHanded = _oneHanded == _OneHandedSide.none
          ? _OneHandedSide.right
          : _OneHandedSide.none;
    });
  }

  void _arrangeTools(List<_OskTool> toolbar, List<_OskTool> menu) {
    setState(() {
      _toolbar = toolbar;
      _menu = menu;
    });
    widget.onToolsChanged?.call(
      [for (final tool in toolbar) tool.name],
      [for (final tool in menu) tool.name],
    );
  }

  void _activateTool(_OskTool tool) {
    switch (tool) {
      case _OskTool.clipboard:
        _toggleDrawer(_OskDrawer.clipboard);
      case _OskTool.emoji:
        _toggleDrawer(_OskDrawer.emoji);
      case _OskTool.pcKeys:
        _togglePcKeys();
      case _OskTool.textEditing:
        _toggleDrawer(_OskDrawer.textEditing);
      case _OskTool.oneHanded:
        setState(() => _drawer = _OskDrawer.none);
        _toggleOneHanded();
    }
  }

  void _touchUp(int pointer) {
    final touch = _touches.remove(pointer);
    if (touch == null) return;
    if (!touch.done) _commit(touch.key.spec, touch: touch);
    _release(touch);
  }

  void _touchCancel(int pointer) {
    final touch = _touches.remove(pointer);
    if (touch != null) _release(touch);
  }

  void _release(_Touch touch) {
    touch.longPress?.cancel();
    if (touch.key.spec.control == _OskControl.backspace) {
      _repeat?.cancel();
      _repeat = null;
    }
    _pressed.lift(touch.key.spec, heldFor: touch.held.elapsed);
    if (_popup.value?.placed.spec == touch.key.spec) _popup.value = null;
  }

  void _releaseAll() {
    for (final touch in _touches.values) {
      touch.longPress?.cancel();
    }
    _touches.clear();
    _repeat?.cancel();
    _repeat = null;
    _pressed.clear();
    _popup.value = null;
  }

  // Key actions.

  /// Applies [change], then automatic capitals, and rebuilds only when
  /// the keys look different.
  /// A correction survives only until the next action.
  void _update(VoidCallback change) {
    final before = (_layer, _shift, _ctrlArmed, _altArmed);
    final undo = _undo;
    change();
    _sinceEdit
      ..reset()
      ..start();
    if (identical(_undo, undo)) _undo = null;
    _updateAutoShift();
    _wordChanged();
    if ((_layer, _shift, _ctrlArmed, _altArmed) != before) setState(() {});
  }

  void _commit(_OskKeySpec spec, {_Touch? touch}) {
    final popupActions = touch?.popupActions;
    if (popupActions != null) {
      final chosen = popupActions[touch!.accent];
      switch (chosen) {
        case _PopupAction.oneHanded:
          _toggleOneHanded();
        case _PopupAction.emoji:
          setState(() => _drawer = _OskDrawer.emoji);
        case _PopupAction.settings:
          setState(() => _drawer = _OskDrawer.tools);
      }
      return;
    }
    final pcAlt = touch?.pcLongPressKey;
    if (pcAlt != null) {
      _sendPcKey(pcAlt);
      return;
    }
    final control = spec.control;
    if (control == _OskControl.pcKey) {
      _sendPcKey(spec.keyName!);
      return;
    }
    if (control != null) {
      _handleControl(control);
      return;
    }
    final capital = _shift != _Shift.off;
    final named = _ctrlArmed || _altArmed
        ? spec.namedKey(capital: capital)
        : null;
    if (named != null) {
      widget.onKey?.call(
        ShellOskKeyIntent.key(named, ctrl: _ctrlArmed, alt: _altArmed),
      );
      _update(() {
        _ctrlArmed = false;
        _altArmed = false;
        _forgetTyped();
      });
      return;
    }
    final accents = touch?.accents;
    final plain = accents?[touch!.accent] ?? spec.value ?? '';
    final text = capital && spec.isLetter ? plain.toUpperCase() : plain;
    if (text.isNotEmpty && _separators.contains(text)) {
      _sendSeparator(ShellOskKeyIntent.text(text), text);
      return;
    }
    widget.onKey?.call(ShellOskKeyIntent.text(text));
    _update(() {
      if (_isWordCharacter(text)) {
        if (_word.isEmpty) {
          _wordManualCapital = capital && !_shiftAutomatic;
        }
        _wordTouches.add(
          touch == null || !spec.isLetter ? _unknownTouch : _touchOffset(touch),
        );
      }
      _remember(text);
      if (_shift == _Shift.once && spec.isLetter) {
        _shift = _Shift.off;
        _shiftAutomatic = false;
      }
    });
  }

  /// A space, newline or punctuation mark, after correcting the word
  /// before it.
  void _sendSeparator(ShellOskKeyIntent intent, String text) {
    _update(() {
      final correction = _correctWord(text);
      if (correction == null) {
        widget.onKey?.call(intent);
        _remember(text);
      } else {
        _undo = correction;
      }
    });
  }

  void _handleControl(_OskControl control) {
    switch (control) {
      case _OskControl.shift:
        _tapShift(null);
      case _OskControl.symbols:
        _setLayer(_OskLayer.numbers);
      case _OskControl.extraSymbols:
        _setLayer(_OskLayer.symbols);
      case _OskControl.numpad:
        _setLayer(_OskLayer.numpad);
      case _OskControl.letters:
        _setLayer(_OskLayer.letters);
      case _OskControl.language:
        final on = widget.languages;
        if (on.length > 1) {
          final next = on[(on.indexOf(widget.layout) + 1) % on.length];
          _forgetTyped();
          widget.onLanguageChanged?.call(next);
        }
      case _OskControl.space:
        _sendTyped(const ShellOskKeyIntent.space(), ' ');
      case _OskControl.backspace:
        _backspace();
      case _OskControl.enter:
        _sendTyped(const ShellOskKeyIntent.enter(), '\n');
      case _OskControl.arrowUp:
        _sendCursorKey(ShellOskKeyIntent.key('Up', ctrl: _ctrlArmed));
      case _OskControl.arrowDown:
        _sendCursorKey(ShellOskKeyIntent.key('Down', ctrl: _ctrlArmed));
      case _OskControl.pcKeys:
        setState(() => _pcKeys = !_pcKeys);
        widget.onPcKeysChanged?.call(_pcKeys);
      case _OskControl.ctrl:
        setState(() => _ctrlArmed = !_ctrlArmed);
      case _OskControl.alt:
        setState(() => _altArmed = !_altArmed);
      case _OskControl.pcKey:
        break;
    }
  }

  /// A key from the PC row, with the armed Ctrl and Alt and the Shift key.
  void _sendPcKey(String name) {
    _sendCursorKey(
      ShellOskKeyIntent.key(
        name,
        ctrl: _ctrlArmed,
        alt: _altArmed,
        shift: _shift != _Shift.off,
      ),
    );
    if (_shift == _Shift.once) {
      setState(() {
        _shift = _Shift.off;
        _shiftAutomatic = false;
      });
    }
  }

  /// The app's own shortcut for [edit]: Ctrl with its letter, and Shift as
  /// well in a terminal, where Ctrl+C stops a program.
  void _sendEdit(_OskEdit edit) {
    widget.onKeyDown?.call();
    _sendCursorKey(
      ShellOskKeyIntent.key(edit.letter, ctrl: true, shift: widget.terminal),
    );
  }

  void _tapShift(Duration? time) {
    final last = _lastShiftDown;
    final quick = time != null && last != null && time - last < _shiftDoubleTap;
    _lastShiftDown = time;
    setState(() {
      _shiftAutomatic = false;
      _shift = switch (_shift) {
        _Shift.off => quick ? _Shift.locked : _Shift.once,
        _Shift.once => quick ? _Shift.locked : _Shift.off,
        _Shift.locked => _Shift.off,
      };
    });
  }

  void _backspace() {
    if (_ctrlArmed) {
      _sendCursorKey(const ShellOskKeyIntent.backspace(ctrl: true));
      return;
    }
    final undo = _undo;
    if (undo != null) {
      final corrected = undo.correction + undo.separator;
      final typed = undo.typed + undo.separator;
      widget.onKey?.call(ShellOskKeyIntent.replace(corrected, typed));
      _update(() => _replaceTyped(corrected, typed));
      return;
    }
    widget.onKey?.call(const ShellOskKeyIntent.backspace());
    _update(() {
      if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
    });
  }

  void _setLayer(_OskLayer layer) {
    _update(() {
      _layer = layer;
      _shift = _Shift.off;
      _shiftAutomatic = false;
      _ctrlArmed = false;
      _altArmed = false;
    });
  }

  /// Space or Enter: typed text, or a Ctrl shortcut while Ctrl is armed.
  void _sendTyped(ShellOskKeyIntent intent, String text) {
    if (_ctrlArmed) {
      _sendCursorKey(
        intent.action == ShellOskKeyAction.space
            ? const ShellOskKeyIntent.space(ctrl: true)
            : const ShellOskKeyIntent.enter(ctrl: true),
      );
      return;
    }
    _sendSeparator(intent, text);
  }

  /// A key after which the panel no longer knows what precedes the cursor.
  void _sendCursorKey(ShellOskKeyIntent intent) {
    widget.onKey?.call(intent);
    _update(() {
      _ctrlArmed = false;
      _altArmed = false;
      _forgetTyped();
    });
  }

  // Layout.

  List<_OskRowData> get _rows {
    final rows = switch (_layer) {
      _OskLayer.letters => _letterRows,
      _OskLayer.numbers => _numberRows,
      _OskLayer.symbols => _extraSymbolRows,
      _OskLayer.numpad => _numpadRows,
      _OskLayer.pin => _pinRows,
    };
    return _pcKeys && _layer != _OskLayer.pin ? [_pcKeyRow, ...rows] : rows;
  }

  void _toggleDrawer(_OskDrawer target) {
    widget.onKeyDown?.call();
    setState(() {
      _drawer = _drawer == target ? _OskDrawer.none : target;
      _selecting = false;
    });
  }

  /// A Text editing key: an arrow, Home or End, with Shift while Select is
  /// on.
  void _sendEditingKey(String name) {
    widget.onKeyDown?.call();
    _sendCursorKey(ShellOskKeyIntent.key(name, shift: _selecting));
  }

  void _sendEditingEdit(_OskEdit edit) {
    _sendEdit(edit);
    if (edit != _OskEdit.selectAll && _selecting) {
      setState(() => _selecting = false);
    }
  }

  void _togglePcKeys() {
    widget.onKeyDown?.call();
    setState(() {
      _pcKeys = !_pcKeys;
      if (_drawer == _OskDrawer.clipboard || _drawer == _OskDrawer.emoji) {
        _drawer = _OskDrawer.none;
      }
    });
    widget.onPcKeysChanged?.call(_pcKeys);
  }

  void _insertEmoji(String emoji) {
    widget.onKeyDown?.call();
    widget.onKey?.call(ShellOskKeyIntent.text(emoji));
    _update(() {
      _forgetTyped();
    });
  }

  void _insertClipboardText(String text) {
    widget.onKeyDown?.call();
    widget.onPasteClipboardText?.call(text);
    setState(() => _drawer = _OskDrawer.none);
    _update(_forgetTyped);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final screenSize = MediaQuery.sizeOf(context);
    final dp = PixelShadeViewport.scaleFor(screenSize);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final suggestions = widget.predictions == null ? null : _strip;

    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape = constraints.maxWidth > constraints.maxHeight * 1.6;
        final oneHanded = !landscape && _oneHanded != _OneHandedSide.none;
        final panelWidth = oneHanded
            ? constraints.maxWidth * 0.82
            : constraints.maxWidth;
        final gutterWidth = constraints.maxWidth - panelWidth;
        final stripHeight = ReferenceShellMetrics.oskSuggestionStripHeight;
        // The PIN pad's three columns stand in the middle, as on Gboard.
        final horizontalPadding = _layer == _OskLayer.pin
            ? panelWidth * 0.135
            : 4.8 * dp;
        // Portrait: Gboard's key block (ReferenceShellMetrics.osk*).
        final padding = EdgeInsets.fromLTRB(
          horizontalPadding,
          (landscape ? 2.0 : ReferenceShellMetrics.oskKeysTopDp) * dp,
          horizontalPadding,
          math.max(
            safeBottom + 6.0 * dp,
            (landscape ? 10.0 : ReferenceShellMetrics.oskKeysBottomDp) * dp,
          ),
        );
        final keyGap = (oneHanded ? 4.0 : 5.5) * dp;
        final rowGap =
            (landscape
                ? 5.5
                : rows.length <= 4
                ? ReferenceShellMetrics.oskRowGapDp
                : 7.5) *
            dp;
        final size = Size(
          panelWidth,
          math.max(0, constraints.maxHeight - stripHeight),
        );
        final maxRowHeight =
            (rows.length <= 4 ? ReferenceShellMetrics.oskKeyHeightDp : 38.0) *
            dp;
        // Rows always fit the panel, however short a landscape view makes it.
        final rowHeight =
            ((size.height - padding.vertical - rowGap * (rows.length - 1)) /
                    (rows.length + (rows.length - 1) * (_tallRow - 1)))
                .clamp(0.0, maxRowHeight)
                .toDouble();
        final geometry = _geometry = _OskGeometry.layout(
          rows,
          size: size,
          padding: padding,
          keyGap: keyGap,
          rowGap: rowGap,
          rowHeight: rowHeight,
        );

        final Widget body;
        if (_drawer == _OskDrawer.clipboard) {
          body = SizedBox.fromSize(
            size: size,
            child: _ClipboardDrawer(
              dp: dp,
              entries: widget.clipboardEntries,
              bottomPadding: padding.bottom,
              onSelect: (entry) {
                if (entry.isImage) {
                  widget.onKeyDown?.call();
                  setState(() => _drawer = _OskDrawer.none);
                  final pasteImage = widget.onPasteClipboardImage;
                  if (pasteImage != null) {
                    unawaited(
                      pasteImage(entry).then((_) {
                        if (mounted) _sendEdit(_OskEdit.paste);
                      }),
                    );
                  } else {
                    _sendEdit(_OskEdit.paste);
                  }
                } else {
                  _insertClipboardText(entry.preview);
                }
              },
              onLoadImage: widget.onLoadClipboardImage,
              onPin: (entry) {
                widget.onKeyDown?.call();
                widget.onPinClipboardEntry?.call(entry);
              },
              onEdit: (entry) {
                widget.onKeyDown?.call();
                // The letters come back to type in the editor.
                setState(() => _drawer = _OskDrawer.none);
                widget.onEditClipboardEntry?.call(entry);
              },
              onDelete: (entry) {
                widget.onKeyDown?.call();
                widget.onDeleteClipboardEntry?.call(entry);
              },
              onPasteFallback: () {
                _sendEdit(_OskEdit.paste);
                setState(() => _drawer = _OskDrawer.none);
              },
            ),
          );
        } else if (_drawer == _OskDrawer.emoji) {
          body = SizedBox.fromSize(
            size: size,
            child: _EmojiDrawer(
              dp: dp,
              categoryIndex: _emojiCategory,
              bottomPadding: padding.bottom,
              onCategoryChanged: (index) {
                widget.onKeyDown?.call();
                setState(() => _emojiCategory = index);
              },
              onSelect: _insertEmoji,
              onBackspace: () {
                widget.onKeyDown?.call();
                _backspace();
              },
              onClose: () => _toggleDrawer(_OskDrawer.none),
            ),
          );
        } else if (_drawer == _OskDrawer.textEditing) {
          body = SizedBox.fromSize(
            size: size,
            child: _TextEditingDrawer(
              dp: dp,
              terminal: widget.terminal,
              selecting: _selecting,
              bottomPadding: padding.bottom,
              onKey: _sendEditingKey,
              onEdit: _sendEditingEdit,
              onBackspace: () {
                widget.onKeyDown?.call();
                _backspace();
              },
              onToggleSelect: () {
                widget.onKeyDown?.call();
                setState(() => _selecting = !_selecting);
              },
            ),
          );
        } else {
          final spaceLabel = _spaceLabel;
          body = Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _recognizer.addPointer,
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: ListenableBuilder(
                        listenable: _pressed,
                        builder: (context, _) => Stack(
                          children: [
                            for (final key in geometry.keys)
                              Positioned.fromRect(
                                rect: key.rect,
                                child: _OskKeyCap(
                                  dp: dp,
                                  spec: key.spec,
                                  shift: _shift,
                                  ctrlArmed: _ctrlArmed,
                                  altArmed: _altArmed,
                                  pcKeys: _pcKeys,
                                  spaceLabel: spaceLabel,
                                  pressed: _pressed.contains(key.spec),
                                  onActivate: () => _commit(key.spec),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder<_Bubble?>(
                    valueListenable: _popup,
                    builder: (context, bubble, _) => bubble == null
                        ? const Positioned(left: 0, top: 0, child: SizedBox())
                        : _KeyPopup(
                            dp: dp,
                            bubble: bubble,
                            capital: _shift != _Shift.off,
                            width: size.width,
                          ),
                  ),
                ],
              ),
            ),
          );
        }

        Widget toolbar({required bool menuOpen}) => _GboardToolbar(
          key: const ValueKey('gboard-toolbar'),
          dp: dp,
          pcKeys: _pcKeys,
          oneHanded: _oneHanded != _OneHandedSide.none,
          tools: _toolbar,
          menuOpen: menuOpen,
          onTools: () => _toggleDrawer(_OskDrawer.tools),
          onActivateTool: _activateTool,
          onDismiss: widget.onDismiss,
        );

        Widget buildToolbar(_Strip strip) {
          if (_drawer == _OskDrawer.tools) return toolbar(menuOpen: true);
          if (_drawer != _OskDrawer.none) {
            final title = switch (_drawer) {
              _OskDrawer.clipboard => 'Clipboard',
              _OskDrawer.emoji => 'Emoji',
              _OskDrawer.textEditing => 'Text editing',
              _OskDrawer.tools || _OskDrawer.none => '',
            };
            return _DrawerHeaderStrip(
              key: ValueKey(('drawer', _drawer)),
              dp: dp,
              title: title,
              onBack: () => _toggleDrawer(_OskDrawer.none),
              onDismiss: widget.onDismiss,
            );
          }
          if (strip.shown) {
            return _SuggestionStrip(
              key: const ValueKey('words'),
              dp: dp,
              strip: strip,
              onSelected: _pickSuggestion,
              onTools: () => _toggleDrawer(_OskDrawer.tools),
              onDismiss: widget.onDismiss,
            );
          }
          return toolbar(menuOpen: false);
        }

        // Gboard's menu takes the toolbar too: its tools are dragged in
        // place, between the back arrow and the hide arrow.
        final mainPanel = _drawer == _OskDrawer.tools
            ? SizedBox(
                width: panelWidth,
                height: stripHeight + size.height,
                child: _ToolsMenu(
                  dp: dp,
                  stripHeight: stripHeight,
                  toolbar: _toolbar,
                  menu: _menu,
                  pcKeys: _pcKeys,
                  oneHanded: _oneHanded != _OneHandedSide.none,
                  bottomPadding: padding.bottom,
                  onActivateTool: _activateTool,
                  onPickUp: () => widget.onKeyDown?.call(),
                  onChanged: _arrangeTools,
                  onClose: () => _toggleDrawer(_OskDrawer.none),
                  onDismiss: widget.onDismiss,
                ),
              )
            : SizedBox(
                width: panelWidth,
                child: Column(
                  children: [
                    SizedBox(
                      height: stripHeight,
                      child: suggestions == null
                          ? buildToolbar(_Strip.none)
                          : ValueListenableBuilder<_Strip>(
                              valueListenable: suggestions,
                              builder: (context, words, _) => AnimatedSwitcher(
                                duration: androidDuration(140),
                                switchInCurve:
                                    AndroidInterpolators.standardDecelerate,
                                switchOutCurve:
                                    AndroidInterpolators.standardAccelerate,
                                child: buildToolbar(words),
                              ),
                            ),
                    ),
                    body,
                  ],
                ),
              );

        if (!oneHanded) return mainPanel;

        final gutter = _OneHandedGutter(
          dp: dp,
          width: gutterWidth,
          onRight: _oneHanded == _OneHandedSide.right,
          onExpand: () {
            widget.onKeyDown?.call();
            setState(() => _oneHanded = _OneHandedSide.none);
          },
          onFlipSide: () {
            widget.onKeyDown?.call();
            setState(() {
              _oneHanded = _oneHanded == _OneHandedSide.right
                  ? _OneHandedSide.left
                  : _OneHandedSide.right;
            });
          },
        );

        return Row(
          children: _oneHanded == _OneHandedSide.right
              ? [gutter, mainPanel]
              : [mainPanel, gutter],
        );
      },
    );
  }
}

/// Takes the panel's touches in the gesture arena. A key types only once
/// this recognizer owns its touch, so a sheet drag that wins first cancels
/// the key instead of typing it.
class _OskTouchRecognizer extends OneSequenceGestureRecognizer {
  _OskTouchRecognizer(this._panel) : super(debugOwner: _panel);

  final _ShellOskPanelState _panel;

  void claim(int pointer) =>
      resolvePointer(pointer, GestureDisposition.accepted);

  @override
  void handleEvent(PointerEvent event) {
    switch (event) {
      case PointerDownEvent():
        if (!_panel._touchDown(
          event.pointer,
          event.localPosition,
          event.timeStamp,
        )) {
          resolvePointer(event.pointer, GestureDisposition.rejected);
        }
      case PointerMoveEvent():
        _panel._touchMove(event.pointer, event.localPosition);
      case PointerUpEvent():
        claim(event.pointer);
        _panel._touchUp(event.pointer);
      case PointerCancelEvent():
        resolvePointer(event.pointer, GestureDisposition.rejected);
        _panel._touchCancel(event.pointer);
      default:
        break;
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  @override
  void rejectGesture(int pointer) {
    _panel._touchCancel(pointer);
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'keyboard keys';
}

/// Keys under a finger, and keys just released that stay lit a moment so
/// a quick tap still shows.
class _PressedKeys extends ChangeNotifier {
  static const minimum = Duration(milliseconds: 90);

  final _held = <_OskKeySpec, int>{};
  final _lingering = <_OskKeySpec, Timer>{};

  bool contains(_OskKeySpec spec) =>
      _held.containsKey(spec) || _lingering.containsKey(spec);

  void press(_OskKeySpec spec) {
    _lingering.remove(spec)?.cancel();
    _held.update(spec, (count) => count + 1, ifAbsent: () => 1);
    notifyListeners();
  }

  void lift(_OskKeySpec spec, {required Duration heldFor}) {
    final count = _held[spec];
    if (count == null) return;
    if (count > 1) {
      _held[spec] = count - 1;
      return;
    }
    _held.remove(spec);
    final remaining = minimum - heldFor;
    if (remaining > Duration.zero) {
      _lingering[spec] = Timer(remaining, () {
        _lingering.remove(spec);
        notifyListeners();
      });
    } else {
      notifyListeners();
    }
  }

  void clear() {
    for (final timer in _lingering.values) {
      timer.cancel();
    }
    _lingering.clear();
    _held.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final timer in _lingering.values) {
      timer.cancel();
    }
    super.dispose();
  }
}

class _PlacedKey {
  const _PlacedKey(this.spec, this.rect, this.hit);

  final _OskKeySpec spec;

  /// Where the key is drawn.
  final Rect rect;

  /// Where a touch reaches it: the key with half of each gap around it,
  /// out to the panel's edges for the outer keys.
  final Rect hit;
}

class _OskGeometry {
  const _OskGeometry._(
    this.rows,
    this.slideMargin,
    this.size,
    this.pitch,
    this.rowPitch,
  );

  factory _OskGeometry.layout(
    List<_OskRowData> data, {
    required Size size,
    required EdgeInsets padding,
    required double keyGap,
    required double rowGap,
    required double rowHeight,
  }) {
    final count = data.length;
    double heightOf(int index) =>
        index == count - 1 ? rowHeight : rowHeight * _tallRow;
    var y =
        size.height -
        padding.bottom -
        rowGap * (count - 1) -
        List.generate(count, heightOf).fold(0.0, (sum, h) => sum + h);
    final inner = size.width - padding.horizontal;
    final rows = <List<_PlacedKey>>[];
    for (var index = 0; index < count; index++) {
      final row = data[index];
      final height = heightOf(index);
      final hitTop = index == 0 ? 0.0 : y - rowGap / 2;
      final hitBottom = index == count - 1
          ? size.height
          : y + height + rowGap / 2;
      final inset = math.min(row.sideInset, inner * 0.08);
      final flex = row.keys.fold<int>(0, (sum, key) => sum + key.flex);
      final unit = (inner - 2 * inset - keyGap * (row.keys.length - 1)) / flex;
      var x = padding.left + inset;
      final placed = <_PlacedKey>[];
      for (var column = 0; column < row.keys.length; column++) {
        final spec = row.keys[column];
        final width = unit * spec.flex;
        placed.add(
          _PlacedKey(
            spec,
            Rect.fromLTWH(x, y, width, height),
            Rect.fromLTRB(
              column == 0 ? 0.0 : x - keyGap / 2,
              hitTop,
              column == row.keys.length - 1
                  ? size.width
                  : x + width + keyGap / 2,
              hitBottom,
            ),
          ),
        );
        x += width + keyGap;
      }
      rows.add(placed);
      y += height + rowGap;
    }
    // A finger must leave its key by a quarter key before it slides on.
    final slideMargin = rows.isEmpty || rows.first.isEmpty
        ? 0.0
        : rows.first.first.rect.width * 0.25;
    final first = rows.isEmpty ? const <_PlacedKey>[] : rows.first;
    final pitch = first.length < 2
        ? 1.0
        : first[1].rect.left - first[0].rect.left;
    final rowPitch = rows.length < 2 || rows[1].isEmpty || rows[0].isEmpty
        ? rowHeight + rowGap
        : rows[1].first.rect.top - rows[0].first.rect.top;
    return _OskGeometry._(rows, slideMargin, size, pitch, rowPitch);
  }

  final List<List<_PlacedKey>> rows;
  final double slideMargin;
  final Size size;

  /// From one letter's center to the next, and from row to row.
  final double pitch;
  final double rowPitch;

  Iterable<_PlacedKey> get keys => rows.expand((row) => row);

  _PlacedKey? keyAt(Offset position) {
    for (final row in rows) {
      if (row.isEmpty) continue;
      final band = row.first.hit;
      if (position.dy < band.top || position.dy >= band.bottom) continue;
      for (final key in row) {
        if (position.dx >= key.hit.left && position.dx < key.hit.right) {
          return key;
        }
      }
    }
    return null;
  }
}

class _OskKeyCap extends StatelessWidget {
  const _OskKeyCap({
    required this.dp,
    required this.spec,
    required this.shift,
    required this.ctrlArmed,
    this.altArmed = false,
    this.pcKeys = false,
    this.spaceLabel = 'EN',
    required this.pressed,
    required this.onActivate,
  });

  final double dp;
  final _OskKeySpec spec;
  final _Shift shift;
  final bool ctrlArmed;
  final bool altArmed;
  final bool pcKeys;
  final String spaceLabel;
  final bool pressed;

  /// Types the key for assistive technology, which has no touch.
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final control = spec.control;
    final scheme = phoneSchemeOf(context);
    final isDark = scheme.brightness == Brightness.dark;
    final selected = spec.isSelected(
      shift: shift,
      ctrlArmed: ctrlArmed,
      altArmed: altArmed,
      pcKeys: pcKeys,
    );
    final capital = shift != _Shift.off;
    final isPill = spec.pill;
    final isEnter = control == _OskControl.enter;
    final isSpace = control == _OskControl.space;
    final isShift = control == _OskControl.shift;
    final isNumpadSpace = isSpace && spec.icon != null;
    final isPcKey =
        control == _OskControl.pcKey ||
        control == _OskControl.ctrl ||
        control == _OskControl.alt;
    final isCommaOrPeriod =
        control == null &&
        (spec.value == ',' ||
            spec.value == '.' ||
            spec.value == '<' ||
            spec.value == '>');
    final isModifier =
        spec.modifierStyle ||
        (control != null && (!isSpace || isNumpadSpace) && !isEnter) ||
        isCommaOrPeriod;

    Color background;
    Color foreground;
    if (isEnter) {
      background = scheme.secondaryContainer;
      foreground = scheme.onSecondaryContainer;
    } else if (selected && !isShift) {
      // Shift keeps its secondaryContainer key cap on Gboard; only the arrow
      // glyph fills inside when Shift/Caps Lock is active.
      background = scheme.primary;
      foreground = scheme.onPrimary;
    } else if (isModifier) {
      background = scheme.secondaryContainer;
      foreground = scheme.onSecondaryContainer;
    } else {
      // Gboard dark letter keys (~#262d33 on EvolutionX, lighter than
      // surfaceContainerHigh #1b2025).
      background = isDark
          ? Color.lerp(scheme.surfaceContainerHigh, scheme.onSurface, 0.06)!
          : scheme.surfaceContainerLowest;
      foreground = isSpace ? scheme.onSurfaceVariant : scheme.onSurface;
    }

    if (pressed) {
      background = Color.lerp(
        background,
        isEnter || (selected && !isShift) ? foreground : scheme.primary,
        isEnter || (selected && !isShift) ? 0.16 : 0.28,
      )!;
    }

    final radius = isPill
        ? BorderRadius.circular(999)
        : BorderRadius.circular(
            (control == _OskControl.extraSymbols ||
                    control == _OskControl.symbols)
                ? 8.5 * dp
                : 6.5 * dp,
          );
    final icon = spec.icon;
    final hint = spec.hint;

    Widget content;
    if (isSpace && !isNumpadSpace) {
      content = Center(
        child: Text(
          spaceLabel,
          softWrap: false,
          style: ShellText.cardTitle.copyWith(
            color: foreground,
            fontSize: 14.0 * dp,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4,
            height: 1,
          ),
        ),
      );
    } else if (isShift) {
      content = Center(
        child: _GboardShiftIcon(
          shift: shift,
          color: foreground,
          size: 25.0 * dp,
        ),
      );
    } else if (control == _OskControl.numpad) {
      content = Center(
        child: Text(
          '12\n34',
          textAlign: TextAlign.center,
          style: ShellText.cardTitle.copyWith(
            color: foreground,
            fontSize: 12.5 * dp,
            fontWeight: FontWeight.w500,
            height: 1.05,
            letterSpacing: 0.6,
          ),
        ),
      );
    } else if (icon != null) {
      content = Center(
        child: Icon(
          icon,
          color: foreground,
          size: (isEnter ? 25.0 : 23.5) * dp,
        ),
      );
    } else {
      content = Center(
        child: _OskKeyLabel(
          dp: dp,
          label: spec.labelText(
            capital: capital,
            ctrlArmed: ctrlArmed,
            l10n: context.l10n,
          ),
          color: foreground,
          isPill:
              (isPill && control != null) ||
              control == _OskControl.extraSymbols ||
              control == _OskControl.symbols,
          isPc: isPcKey,
        ),
      );
    }

    if (hint != null) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          content,
          Positioned(
            top: 2.5 * dp,
            right: 4.0 * dp,
            child: Text(
              hint,
              softWrap: false,
              style: ShellText.cardTitle.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                fontSize: 11.0 * dp,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
            ),
          ),
        ],
      );
    } else if (control == null && spec.value == ',') {
      // Subtle Gboard smiley hint above comma for long-press emoji.
      content = Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 5.5 * dp,
            left: 0,
            right: 0,
            child: Icon(
              Icons.sentiment_satisfied_alt_rounded,
              size: 11.5 * dp,
              color: foreground.withValues(alpha: 0.72),
            ),
          ),
          Align(
            alignment: const Alignment(0, 0.35),
            child: _OskKeyLabel(
              dp: dp,
              label: ',',
              color: foreground,
              isPill: false,
              isPc: false,
            ),
          ),
        ],
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: spec.semanticLabel(shift: shift, l10n: context.l10n),
      onTap: onActivate,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          boxShadow: isDark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x1A000000),
                    blurRadius: 0.5,
                    offset: Offset(0, 1),
                  ),
                ],
        ),
        child: content,
      ),
    );
  }
}

/// Authentic Gboard Shift (Mayús) glyph: chunky hollow arrow when off,
/// filled arrow when once, filled arrow with underline bar when Caps Lock.
class _GboardShiftIcon extends StatelessWidget {
  const _GboardShiftIcon({
    required this.shift,
    required this.color,
    required this.size,
  });

  final _Shift shift;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GboardShiftPainter(shift: shift, color: color),
    );
  }
}

class _GboardShiftPainter extends CustomPainter {
  const _GboardShiftPainter({required this.shift, required this.color});

  final _Shift shift;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final filled = shift != _Shift.off;
    final locked = shift == _Shift.locked;

    // Gboard's arrow (owner's phone): 23 x 22 dp over its stroke at a
    // 25 dp size, stem 22-78% of the width, wings at 54% of the height,
    // a 2 dp stroke. Caps lock lifts it over the bar.
    final bottomY = locked ? h * 0.72 : h * 0.902;
    final shoulderY = locked ? h * 0.40 : h * 0.494;
    final tipY = locked ? h * 0.04 : h * 0.098;

    final path = Path()
      ..moveTo(w * 0.50, tipY)
      ..lineTo(w * 0.924, shoulderY)
      ..lineTo(w * 0.72, shoulderY)
      ..lineTo(w * 0.72, bottomY)
      ..lineTo(w * 0.28, bottomY)
      ..lineTo(w * 0.28, shoulderY)
      ..lineTo(w * 0.076, shoulderY)
      ..close();

    final paint = Paint()
      ..color = color
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = w * 0.08
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawPath(path, paint);

    if (locked) {
      final bar = Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(w * 0.26, h * 0.82, w * 0.74, h * 0.91),
          Radius.circular(h * 0.045),
        ),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_GboardShiftPainter old) =>
      old.shift != shift || old.color != color;
}

class _OskKeyLabel extends StatelessWidget {
  const _OskKeyLabel({
    required this.dp,
    required this.label,
    required this.color,
    this.isPill = false,
    this.isPc = false,
  });

  final double dp;
  final String label;
  final Color color;
  final bool isPill;
  final bool isPc;

  @override
  Widget build(BuildContext context) {
    final fontSize = isPc
        ? 14.5 * dp
        : isPill
        ? 18.0 * dp
        : 28.0 * dp;
    final style = ShellText.cardTitle.copyWith(
      color: color,
      fontSize: fontSize,
      fontWeight: (isPill || isPc) ? FontWeight.w500 : FontWeight.w400,
      height: 1,
    );

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 3 * dp),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, softWrap: false, style: style),
      ),
    );
  }
}

/// What shows above a held key: its character, accented/digit choices, or
/// long-press action icons (emoji / one-handed / settings).
class _Bubble {
  const _Bubble(this.placed, [this.choices, this.selected = 0])
    : actions = null,
      fingerSlot = null;

  const _Bubble.tracked(
    this.placed,
    this.choices,
    this.selected, {
    required this.fingerSlot,
  }) : actions = null;

  const _Bubble.actions(this.placed, this.actions, [this.selected = 0])
    : choices = null,
      fingerSlot = null;

  const _Bubble.actionsTracked(
    this.placed,
    this.actions,
    this.selected, {
    required this.fingerSlot,
  }) : choices = null;

  final _PlacedKey placed;
  final List<String>? choices;
  final List<_PopupAction>? actions;
  final int selected;

  /// Continuous finger position in slot units (0 .. count - 1) so the circular
  /// selection highlight glides smoothly and follows the finger.
  final double? fingerSlot;

  int get _count => actions?.length ?? choices?.length ?? 1;

  bool get isMulti => actions != null || choices != null;

  /// A key's width and a bit, never wider than a letter key's popup (about
  /// 46 dp): a wide key such as Enter must not stretch its options.
  double get cellWidth => (placed.rect.width + 14).clamp(58.0, 68.0);

  double get width => cellWidth * _count;

  double left(double panelWidth) => (placed.rect.center.dx - cellWidth / 2)
      .clamp(0.0, math.max(0.0, panelWidth - width))
      .toDouble();
}

class _KeyPopup extends StatelessWidget {
  const _KeyPopup({
    required this.dp,
    required this.bubble,
    required this.capital,
    required this.width,
  });

  final double dp;
  final _Bubble bubble;
  final bool capital;
  final double width;

  @override
  Widget build(BuildContext context) {
    final rect = bubble.placed.rect;
    final cell = bubble.cellWidth;
    final popupHeight = math.max(rect.height * 1.12, cell);
    final choices = bubble.choices;
    final actions = bubble.actions;
    final scheme = phoneSchemeOf(context);
    final style = ShellText.cardTitle.copyWith(
      color: scheme.onSecondaryContainer,
      fontSize: 28.0 * dp,
      fontWeight: FontWeight.w400,
      height: 1,
    );

    final count = bubble._count;
    final hasSelection = bubble.isMulti;
    final circleSize = math.min(cell, popupHeight) - 8 * dp;
    // Blend 65% snapped slot + 35% live finger position so the circle follows
    // the finger smoothly while settling cleanly onto each option.
    final slotPos = bubble.fingerSlot != null
        ? bubble.selected * 0.65 + bubble.fingerSlot! * 0.35
        : bubble.selected.toDouble();
    final indicatorLeft = slotPos * cell + (cell - circleSize) / 2;
    final indicatorTop = (popupHeight - circleSize) / 2;

    final List<Widget> cells;
    if (actions != null) {
      cells = [
        for (var index = 0; index < actions.length; index++)
          Expanded(
            child: Center(
              child: Icon(
                switch (actions[index]) {
                  _PopupAction.oneHanded => Icons.smartphone_rounded,
                  _PopupAction.emoji => Icons.emoji_emotions_outlined,
                  _PopupAction.settings => Icons.settings_outlined,
                },
                size: 24 * dp,
                color: index == bubble.selected
                    ? scheme.onPrimary
                    : scheme.onSecondaryContainer,
              ),
            ),
          ),
      ];
    } else {
      String shown(String text) => capital ? text.toUpperCase() : text;
      final labels = choices == null
          ? [bubble.placed.spec.outputText(capital: capital)]
          : [for (final choice in choices) shown(choice)];
      cells = [
        for (var index = 0; index < labels.length; index++)
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4 * dp),
                  child: Text(
                    labels[index],
                    softWrap: false,
                    // Words (Home, PgUp) take a smaller size than letters.
                    style:
                        (labels[index].characters.length > 1
                                ? style.copyWith(fontSize: 17.0 * dp)
                                : style)
                            .copyWith(
                              color: hasSelection && index == bubble.selected
                                  ? scheme.onPrimary
                                  : null,
                            ),
                  ),
                ),
              ),
            ),
          ),
      ];
    }

    // A one-word popup (Home, PgUp) grows into a pill around its text.
    final wordLabel =
        actions == null &&
            count == 1 &&
            (choices?.first ?? '').characters.length > 1
        ? choices!.first
        : null;
    final wordWidth = wordLabel == null
        ? 0.0
        : (TextPainter(
            text: TextSpan(
              text: wordLabel,
              style: style.copyWith(fontSize: 17.0 * dp),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout()).width;
    final totalWidth = count == 1
        ? math.max(popupHeight, wordWidth + 32 * dp)
        : bubble.width;
    final left = count == 1
        ? (rect.center.dx - totalWidth / 2)
              .clamp(0.0, math.max(0.0, width - totalWidth))
              .toDouble()
        : bubble.left(width);

    return Positioned(
      left: left,
      top: rect.top - popupHeight - 8 * dp,
      width: totalWidth,
      height: popupHeight,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            children: [
              if (hasSelection)
                AnimatedPositioned(
                  duration: androidDuration(85),
                  curve: AndroidInterpolators.standardDecelerate,
                  left: count == 1 ? indicatorTop : indicatorLeft,
                  top: indicatorTop,
                  width: count == 1
                      ? totalWidth - 2 * indicatorTop
                      : circleSize,
                  height: circleSize,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              Positioned.fill(child: Row(children: cells)),
            ],
          ),
        ),
      ),
    );
  }
}

enum _OskEdit {
  selectAll('a', Icons.select_all_rounded),
  cut('x', Icons.content_cut_rounded),
  copy('c', Icons.content_copy_rounded),
  paste('v', Icons.content_paste_rounded);

  const _OskEdit(this.letter, this.icon);

  /// The letter Ctrl takes for it.
  final String letter;
  final IconData icon;

  String get label => switch (this) {
    selectAll => 'Select all',
    cut => 'Cut',
    copy => 'Copy',
    paste => 'Paste',
  };
}

class _DrawerHeaderStrip extends StatelessWidget {
  const _DrawerHeaderStrip({
    super.key,
    required this.dp,
    required this.title,
    required this.onBack,
    this.onDismiss,
  });

  final double dp;
  final String title;
  final VoidCallback onBack;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Row(
      children: [
        _ToolbarIconButton(
          dp: dp,
          icon: Icons.arrow_back_rounded,
          semanticLabel: 'Back',
          color: scheme.onSurfaceVariant,
          onTap: onBack,
        ),
        SizedBox(width: 4 * dp),
        Expanded(
          child: Text(
            title,
            style: ShellText.cardTitle.copyWith(
              color: scheme.onSurface,
              fontSize: 16.5 * dp,
              fontWeight: FontWeight.w500,
              height: 1,
            ),
          ),
        ),
        if (onDismiss != null)
          _ToolbarIconButton(
            dp: dp,
            icon: Icons.keyboard_arrow_down_rounded,
            semanticLabel: 'Hide keyboard',
            color: scheme.onSurfaceVariant,
            onTap: onDismiss!,
          ),
      ],
    );
  }
}

class _ToolbarIconButton extends StatelessWidget {
  const _ToolbarIconButton({
    required this.dp,
    required this.icon,
    required this.semanticLabel,
    required this.color,
    this.fill,
    required this.onTap,
  });

  final double dp;
  final IconData icon;
  final String semanticLabel;
  final Color color;
  final Color? fill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 48 * dp,
          height: 44 * dp,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(18 * dp),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 10 * dp,
                  vertical: 5 * dp,
                ),
                child: Icon(icon, size: 22.5 * dp, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Inline Gboard-style clipboard history panel with 2-column dynamic-height
/// cards and long-press action menu (Paste / Pin / Edit / Delete).
class _ClipboardDrawer extends StatefulWidget {
  const _ClipboardDrawer({
    required this.dp,
    required this.entries,
    required this.bottomPadding,
    required this.onSelect,
    required this.onLoadImage,
    required this.onPin,
    required this.onEdit,
    required this.onDelete,
    required this.onPasteFallback,
  });

  final double dp;
  final List<ClipboardHistoryEntry> entries;
  final double bottomPadding;
  final ValueChanged<ClipboardHistoryEntry> onSelect;
  final Future<Uint8List?> Function(ClipboardHistoryEntry entry)? onLoadImage;
  final ValueChanged<ClipboardHistoryEntry> onPin;
  final ValueChanged<ClipboardHistoryEntry> onEdit;
  final ValueChanged<ClipboardHistoryEntry> onDelete;
  final VoidCallback onPasteFallback;

  @override
  State<_ClipboardDrawer> createState() => _ClipboardDrawerState();
}

class _ClipboardDrawerState extends State<_ClipboardDrawer> {
  int? _selectedId;
  final Map<int, Future<Uint8List?>> _imageFutures = {};

  Future<Uint8List?> _imageFor(ClipboardHistoryEntry entry) {
    return _imageFutures.putIfAbsent(
      entry.id,
      () => widget.onLoadImage?.call(entry) ?? Future<Uint8List?>.value(null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dp = widget.dp;
    final scheme = phoneSchemeOf(context);
    final isDark = scheme.brightness == Brightness.dark;
    final visibleEntries = widget.entries
        .where((e) => e.isImage || e.preview.trim().isNotEmpty)
        .take(24)
        .toList(growable: false);
    if (visibleEntries.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.bottomPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.assignment_outlined,
                size: 32 * dp,
                color: scheme.onSurfaceVariant,
              ),
              SizedBox(height: 8 * dp),
              Text(
                'Nothing copied yet',
                style: ShellText.cardTitle.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: 15 * dp,
                  fontWeight: FontWeight.w400,
                ),
              ),
              SizedBox(height: 12 * dp),
              GestureDetector(
                onTap: widget.onPasteFallback,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 18 * dp,
                      vertical: 9 * dp,
                    ),
                    child: Text(
                      'Paste',
                      style: ShellText.cardTitle.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontSize: 14.5 * dp,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final selectedEntry = _selectedId == null
        ? null
        : visibleEntries.cast<ClipboardHistoryEntry?>().firstWhere(
            (e) => e?.id == _selectedId,
            orElse: () => null,
          );

    // Pinned entries first, then recent; balanced into 2 masonry columns.
    final ordered = [
      ...visibleEntries.where((e) => e.pinned),
      ...visibleEntries.where((e) => !e.pinned),
    ];
    final left = <ClipboardHistoryEntry>[];
    final right = <ClipboardHistoryEntry>[];
    var leftWeight = 0;
    var rightWeight = 0;
    for (final entry in ordered) {
      final weight = entry.isImage
          ? 6
          : (entry.preview.length ~/ 22).clamp(1, 6) + 2;
      if (leftWeight <= rightWeight) {
        left.add(entry);
        leftWeight += weight;
      } else {
        right.add(entry);
        rightWeight += weight;
      }
    }

    Widget buildCard(ClipboardHistoryEntry entry) {
      final selected = selectedEntry?.id == entry.id;
      return Padding(
        padding: EdgeInsets.only(bottom: 8 * dp),
        child: GestureDetector(
          onTap: () {
            if (_selectedId != null) {
              setState(() => _selectedId = null);
            } else {
              widget.onSelect(entry);
            }
          },
          onLongPress: () => setState(() => _selectedId = entry.id),
          child: AnimatedScale(
            scale: selected ? 1.04 : 1.0,
            duration: androidDuration(150),
            curve: AndroidInterpolators.emphasizedDecelerate,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: isDark
                    ? scheme.surfaceContainerHigh
                    : scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12 * dp),
                border: selected
                    ? Border.all(color: scheme.primary, width: 2 * dp)
                    : null,
                boxShadow: selected
                    ? const [
                        BoxShadow(
                          color: Color(0x44000000),
                          blurRadius: 14,
                          offset: Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: entry.isImage
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12 * dp),
                      child: SizedBox(
                        height: 112 * dp,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            FutureBuilder<Uint8List?>(
                              future: _imageFor(entry),
                              builder: (context, snapshot) {
                                final bytes = snapshot.data;
                                if (bytes != null && bytes.isNotEmpty) {
                                  return Image.memory(
                                    bytes,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, _, _) => Center(
                                      child: Icon(
                                        Icons.image_outlined,
                                        size: 28 * dp,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  );
                                }
                                return Center(
                                  child: Icon(
                                    Icons.image_outlined,
                                    size: 28 * dp,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                );
                              },
                            ),
                            if (entry.pinned)
                              Positioned(
                                right: 6 * dp,
                                bottom: 6 * dp,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: scheme.surface.withValues(
                                      alpha: 0.78,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.all(4 * dp),
                                    child: Icon(
                                      Icons.push_pin_rounded,
                                      size: 13 * dp,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  : Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12 * dp,
                        vertical: 10 * dp,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.preview,
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                            style: ShellText.cardTitle.copyWith(
                              color: scheme.onSurface,
                              fontSize: 14.5 * dp,
                              fontWeight: FontWeight.w400,
                              height: 1.3,
                            ),
                          ),
                          if (entry.pinned) ...[
                            SizedBox(height: 4 * dp),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Icon(
                                Icons.push_pin_rounded,
                                size: 13 * dp,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _selectedId != null
              ? () => setState(() => _selectedId = null)
              : null,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              8 * dp,
              4 * dp,
              8 * dp,
              widget.bottomPadding + (selectedEntry != null ? 56 * dp : 0),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [for (final entry in left) buildCard(entry)],
                  ),
                ),
                SizedBox(width: 8 * dp),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [for (final entry in right) buildCard(entry)],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (selectedEntry != null)
          Positioned(
            left: 10 * dp,
            right: 10 * dp,
            bottom: widget.bottomPadding + 4 * dp,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x48000000),
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 8 * dp,
                  vertical: 4 * dp,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _ClipboardActionPill(
                      dp: dp,
                      icon: Icons.content_paste_rounded,
                      label: 'Paste',
                      color: scheme.onSecondaryContainer,
                      onTap: () {
                        setState(() => _selectedId = null);
                        widget.onSelect(selectedEntry);
                      },
                    ),
                    _ClipboardActionPill(
                      dp: dp,
                      icon: selectedEntry.pinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      label: selectedEntry.pinned ? 'Unpin' : 'Pin',
                      color: scheme.onSecondaryContainer,
                      onTap: () {
                        setState(() => _selectedId = null);
                        widget.onPin(selectedEntry);
                      },
                    ),
                    if (!selectedEntry.isImage)
                      _ClipboardActionPill(
                        dp: dp,
                        icon: Icons.edit_outlined,
                        label: 'Edit',
                        color: scheme.onSecondaryContainer,
                        onTap: () {
                          setState(() => _selectedId = null);
                          widget.onEdit(selectedEntry);
                        },
                      ),
                    _ClipboardActionPill(
                      dp: dp,
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      color: scheme.error,
                      onTap: () {
                        setState(() => _selectedId = null);
                        widget.onDelete(selectedEntry);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ClipboardActionPill extends StatelessWidget {
  const _ClipboardActionPill({
    required this.dp,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final double dp;
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 10 * dp, vertical: 8 * dp),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18 * dp, color: color),
            SizedBox(width: 5 * dp),
            Text(
              label,
              style: ShellText.cardTitle.copyWith(
                color: color,
                fontSize: 13.5 * dp,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OneHandedGutter extends StatelessWidget {
  const _OneHandedGutter({
    required this.dp,
    required this.width,
    required this.onRight,
    required this.onExpand,
    required this.onFlipSide,
  });

  final double dp;
  final double width;
  final bool onRight;
  final VoidCallback onExpand;
  final VoidCallback onFlipSide;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return SizedBox(
      width: width,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _ToolbarIconButton(
            dp: dp,
            icon: Icons.open_in_full_rounded,
            semanticLabel: 'Full width keyboard',
            color: scheme.onSurfaceVariant,
            onTap: onExpand,
          ),
          SizedBox(height: 16 * dp),
          _ToolbarIconButton(
            dp: dp,
            icon: onRight
                ? Icons.chevron_left_rounded
                : Icons.chevron_right_rounded,
            semanticLabel: 'Switch one-handed side',
            color: scheme.onSurfaceVariant,
            onTap: onFlipSide,
          ),
        ],
      ),
    );
  }
}

class _EmojiCategory {
  const _EmojiCategory(this.icon, this.label, this.emojis);

  final IconData icon;
  final String label;
  final List<String> emojis;
}

const _emojiCategories = <_EmojiCategory>[
  _EmojiCategory(Icons.sentiment_satisfied_alt_rounded, 'Smileys', [
    '😀',
    '😃',
    '😄',
    '😁',
    '😆',
    '😅',
    '🤣',
    '😂',
    '🙂',
    '😉',
    '😊',
    '😇',
    '🥰',
    '😍',
    '🤩',
    '😘',
    '😋',
    '😛',
    '😜',
    '🤪',
    '😝',
    '🤑',
    '🤗',
    '🤭',
    '🤫',
    '🤔',
    '🤐',
    '🤨',
    '😐',
    '😑',
    '😶',
    '😏',
    '😒',
    '🙄',
    '😬',
    '😮‍💨',
    '😌',
    '😔',
    '😪',
    '😴',
    '😷',
    '🤒',
    '🤕',
    '🤢',
    '🤮',
    '🤧',
    '🥵',
    '🥶',
    '🤯',
    '🤠',
    '🥳',
    '😎',
    '🤓',
    '🧐',
    '😕',
    '😟',
    '🙁',
    '😮',
    '😯',
    '😲',
    '😳',
    '🥺',
    '😦',
    '😨',
    '😰',
    '😥',
    '😢',
    '😭',
    '😱',
    '😖',
    '😣',
    '😞',
    '😤',
    '😡',
    '😠',
    '🤬',
    '💀',
    '☠️',
    '💩',
    '🤡',
  ]),
  _EmojiCategory(Icons.thumb_up_alt_outlined, 'Gestures', [
    '👋',
    '🤚',
    '✋',
    '🖖',
    '👌',
    '🤌',
    '🤏',
    '✌️',
    '🤞',
    '🤟',
    '🤘',
    '🤙',
    '👈',
    '👉',
    '👆',
    '👇',
    '☝️',
    '👍',
    '👎',
    '✊',
    '👊',
    '🤛',
    '🤜',
    '👏',
    '🙌',
    '👐',
    '🤲',
    '🤝',
    '🙏',
    '💪',
    '🫶',
    '🫡',
    '🤦',
    '🤷',
    '🙋',
    '🙆',
    '🙅',
    '💃',
    '🕺',
    '👀',
  ]),
  _EmojiCategory(Icons.favorite_border_rounded, 'Hearts & Symbols', [
    '❤️',
    '🧡',
    '💛',
    '💚',
    '💙',
    '💜',
    '🖤',
    '🤍',
    '🤎',
    '💔',
    '❤️‍🔥',
    '💕',
    '💞',
    '💓',
    '💗',
    '💖',
    '💘',
    '💝',
    '✨',
    '⭐',
    '🌟',
    '💫',
    '🔥',
    '💥',
    '💯',
    '💢',
    '💬',
    '💭',
    '💤',
    '🎉',
    '🎊',
    '🎈',
    '✅',
    '❌',
    '❓',
    '❗',
    '⚠️',
    '🔔',
    '🎵',
    '🎶',
  ]),
  _EmojiCategory(Icons.pets_rounded, 'Nature & Food', [
    '🐶',
    '🐱',
    '🐭',
    '🐹',
    '🐰',
    '🦊',
    '🐻',
    '🐼',
    '🐨',
    '🐯',
    '🦁',
    '🐮',
    '🐷',
    '🐸',
    '🐵',
    '🐔',
    '🐧',
    '🐦',
    '🦆',
    '🦉',
    '🦄',
    '🐝',
    '🦋',
    '🐢',
    '☀️',
    '🌙',
    '⭐',
    '☁️',
    '🌧️',
    '⛈️',
    '🌈',
    '❄️',
    '🍎',
    '🍕',
    '🍔',
    '🍟',
    '🌮',
    '🍣',
    '🍜',
    '🍩',
    '🍪',
    '🎂',
    '🍰',
    '☕',
    '🍵',
    '🍺',
    '🍷',
    '🥂',
  ]),
  _EmojiCategory(Icons.sports_esports_outlined, 'Objects & Fun', [
    '🎮',
    '🕹️',
    '🎲',
    '🎯',
    '🏆',
    '🥇',
    '⚽',
    '🏀',
    '🏈',
    '⚾',
    '🎾',
    '🏐',
    '🎳',
    '🎸',
    '🎧',
    '🎤',
    '📱',
    '💻',
    '⌨️',
    '🖥️',
    '📷',
    '🎥',
    '💡',
    '🔋',
    '🔑',
    '🔒',
    '📦',
    '📝',
    '📅',
    '📌',
    '📎',
    '✂️',
    '🚗',
    '✈️',
    '🚀',
    '🛸',
    '🏠',
    '🌍',
    '⏰',
    '🎁',
  ]),
];

/// Inline Gboard-style emoji picker with category tabs and ABC / Backspace bar.
class _EmojiDrawer extends StatelessWidget {
  const _EmojiDrawer({
    required this.dp,
    required this.categoryIndex,
    required this.bottomPadding,
    required this.onCategoryChanged,
    required this.onSelect,
    required this.onBackspace,
    required this.onClose,
  });

  final double dp;
  final int categoryIndex;
  final double bottomPadding;
  final ValueChanged<int> onCategoryChanged;
  final ValueChanged<String> onSelect;
  final VoidCallback onBackspace;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final category =
        _emojiCategories[categoryIndex.clamp(0, _emojiCategories.length - 1)];
    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            padding: EdgeInsets.symmetric(horizontal: 8 * dp, vertical: 4 * dp),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4 * dp,
              crossAxisSpacing: 4 * dp,
            ),
            itemCount: category.emojis.length,
            itemBuilder: (context, index) {
              final emoji = category.emojis[index];
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(emoji),
                child: Center(
                  child: Text(emoji, style: TextStyle(fontSize: 27 * dp)),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(8 * dp, 4 * dp, 8 * dp, bottomPadding),
          child: SizedBox(
            height: 44 * dp,
            child: Row(
              children: [
                GestureDetector(
                  onTap: onClose,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 15 * dp,
                        vertical: 10 * dp,
                      ),
                      child: Text(
                        'ABC',
                        style: ShellText.cardTitle.copyWith(
                          color: scheme.onSecondaryContainer,
                          fontSize: 15 * dp,
                          fontWeight: FontWeight.w500,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 4 * dp),
                for (var i = 0; i < _emojiCategories.length; i++)
                  Expanded(
                    child: _ToolbarIconButton(
                      dp: dp,
                      icon: _emojiCategories[i].icon,
                      semanticLabel: _emojiCategories[i].label,
                      color: i == categoryIndex
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                      fill: i == categoryIndex ? scheme.primaryContainer : null,
                      onTap: () => onCategoryChanged(i),
                    ),
                  ),
                SizedBox(width: 4 * dp),
                _ToolbarIconButton(
                  dp: dp,
                  icon: Icons.backspace_outlined,
                  semanticLabel: 'Backspace',
                  color: scheme.onSurfaceVariant,
                  onTap: onBackspace,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum _OskLayer { letters, numbers, symbols, numpad, pin }

enum _OskControl {
  shift,
  symbols,
  extraSymbols,
  numpad,
  letters,
  space,
  backspace,
  enter,
  arrowUp,
  arrowDown,

  /// Shows or hides the PC keys row.
  pcKeys,

  /// Sticky Ctrl and Alt for the next key.
  ctrl,
  alt,

  /// A named key from the PC row.
  pcKey,

  /// Steps to the next keyboard language.
  language,
}

class _OskRowData {
  const _OskRowData(this.keys, {this.sideInset = 0});

  final List<_OskKeySpec> keys;
  final double sideInset;
}

class _OskKeySpec {
  const _OskKeySpec.text(
    this.value, {
    this.flex = 10,
    this.hint,
    this.modifierStyle = false,
    this.pill = false,
  }) : control = null,
       icon = null,
       keyName = null,
       longPressKeyName = null;

  const _OskKeySpec.control(
    this.control, {
    this.icon,
    this.flex = 14,
    this.pill = false,
  }) : value = null,
       keyName = null,
       longPressKeyName = null,
       hint = null,
       modifierStyle = false;

  /// A PC row key: [value] is its label, [keyName] the key it sends.
  const _OskKeySpec.pc(
    this.keyName, {
    this.value,
    this.icon,
    this.hint,
    this.longPressKeyName,
  }) : control = _OskControl.pcKey,
       flex = 10,
       pill = false,
       modifierStyle = false;

  const _OskKeySpec.modifier(this.control, this.value)
    : icon = null,
      keyName = null,
      longPressKeyName = null,
      flex = 10,
      hint = null,
      pill = false,
      modifierStyle = false;

  final String? value;
  final String? keyName;
  final String? longPressKeyName;
  final String? hint;
  final _OskControl? control;
  final IconData? icon;
  final int flex;
  final bool pill;
  final bool modifierStyle;

  bool get isLetter {
    final text = value;
    if (control != null || text == null || text.length != 1) {
      return false;
    }
    return text.toLowerCase() == text && text.toUpperCase() != text;
  }

  bool get showsPopup => control == null;

  /// Types when the next finger lands, without waiting for its own lift.
  bool get rollsOver => control == null || control == _OskControl.space;

  String outputText({required bool capital}) {
    final text = value ?? '';
    return capital && isLetter ? text.toUpperCase() : text;
  }

  String labelText({
    required bool capital,
    required bool ctrlArmed,
    required AppLocalizations l10n,
  }) {
    if (control == _OskControl.symbols) {
      return l10n.oskNumbersAndSymbolsKey;
    }
    if (control == _OskControl.extraSymbols) {
      return l10n.oskMoreSymbolsKey;
    }
    if (control == _OskControl.letters) {
      return l10n.oskLettersKey;
    }
    if (control == _OskControl.pcKey ||
        control == _OskControl.ctrl ||
        control == _OskControl.alt) {
      return value ?? '';
    }
    return outputText(capital: capital);
  }

  String semanticLabel({
    required _Shift shift,
    required AppLocalizations l10n,
  }) {
    return switch (control) {
      _OskControl.shift =>
        shift == _Shift.locked ? l10n.oskCapsLock : l10n.oskShift,
      _OskControl.symbols => l10n.oskNumbersAndSymbols,
      _OskControl.extraSymbols => l10n.oskMoreSymbols,
      _OskControl.numpad => 'Number pad',
      _OskControl.letters => l10n.oskLetters,
      _OskControl.space => l10n.oskSpace,
      _OskControl.backspace => l10n.oskBackspace,
      _OskControl.enter => l10n.oskEnter,
      _OskControl.arrowUp => l10n.oskArrowUp,
      _OskControl.arrowDown => l10n.oskArrowDown,
      _OskControl.pcKeys => 'PC keys',
      _OskControl.language => 'Next language',
      _OskControl.ctrl || _OskControl.alt || _OskControl.pcKey => value ?? '',
      null => labelText(
        capital: shift != _Shift.off,
        ctrlArmed: false,
        l10n: l10n,
      ),
    };
  }

  String? namedKey({required bool capital}) {
    final control = this.control;
    if (control != null) {
      return switch (control) {
        _OskControl.space => 'space',
        _OskControl.backspace => 'BackSpace',
        _OskControl.enter => 'Return',
        _OskControl.arrowUp => 'Up',
        _OskControl.arrowDown => 'Down',
        _ => null,
      };
    }

    final text = value;
    if (text == null || text.isEmpty) {
      return null;
    }
    if (isLetter) {
      return text.toLowerCase();
    }
    return switch (text) {
      ',' => 'comma',
      '.' => 'period',
      '/' => 'slash',
      r'\' => 'backslash',
      '-' => 'minus',
      '=' => 'equal',
      "'" => 'apostrophe',
      ';' => 'semicolon',
      ':' => 'colon',
      '[' => 'bracketleft',
      ']' => 'bracketright',
      _ => capital ? outputText(capital: true) : text,
    };
  }

  bool isSelected({
    required _Shift shift,
    required bool ctrlArmed,
    bool altArmed = false,
    bool pcKeys = false,
  }) {
    return (control == _OskControl.shift && shift != _Shift.off) ||
        (control == _OskControl.ctrl && ctrlArmed) ||
        (control == _OskControl.alt && altArmed) ||
        (control == _OskControl.pcKeys && pcKeys);
  }
}

/// The letters layer of [language]: its three rows, digits hinted on the
/// top one, a row shorter than the top one inset from both sides, the
/// bottom one between Shift and Backspace, then the space row.
List<_OskRowData> _letterRowsFor(
  KeyboardLanguage language, {
  required bool languageKey,
}) {
  final rows = language.keys;
  const digits = '1234567890';
  final top = rows[0].length;
  return [
    _OskRowData([
      for (final (index, key) in rows[0].indexed)
        _OskKeySpec.text(
          key,
          hint: index < digits.length ? digits[index] : null,
        ),
    ]),
    _OskRowData([
      for (final key in rows[1]) _OskKeySpec.text(key),
    ], sideInset: rows[1].length < top ? 28.0 * (top - rows[1].length) : 0),
    _OskRowData([
      const _OskKeySpec.control(
        _OskControl.shift,
        icon: Icons.arrow_upward_rounded,
        flex: 16,
      ),
      for (final key in rows[2]) _OskKeySpec.text(key),
      const _OskKeySpec.control(
        _OskControl.backspace,
        icon: Icons.backspace_outlined,
        flex: 16,
      ),
    ]),
    languageKey ? _letterSpaceRowWithLanguage : _letterSpaceRow,
  ];
}

const _letterSpaceRow = _OskRowData([
  _OskKeySpec.control(_OskControl.symbols, flex: 150, pill: true),
  _OskKeySpec.text(',', flex: 95),
  _OskKeySpec.control(_OskControl.space, flex: 515),
  _OskKeySpec.text('.', flex: 95),
  _OskKeySpec.control(
    _OskControl.enter,
    icon: Icons.keyboard_return_rounded,
    flex: 150,
    pill: true,
  ),
]);

/// With more than one language on, the language key takes a key's width
/// from the space bar, between the comma and it, as on Gboard.
const _letterSpaceRowWithLanguage = _OskRowData([
  _OskKeySpec.control(_OskControl.symbols, flex: 150, pill: true),
  _OskKeySpec.text(',', flex: 95),
  _OskKeySpec.control(_OskControl.language, icon: Icons.language, flex: 95),
  _OskKeySpec.control(_OskControl.space, flex: 420),
  _OskKeySpec.text('.', flex: 95),
  _OskKeySpec.control(
    _OskControl.enter,
    icon: Icons.keyboard_return_rounded,
    flex: 150,
    pill: true,
  ),
]);

/// Compact 8-key PC row for terminals and editors: full-size arrows with
/// subtle corner hints and long-press popups for Home / PgDn / PgUp / End.
const _pcKeyRow = _OskRowData([
  _OskKeySpec.pc('Escape', value: 'Esc'),
  _OskKeySpec.pc('Tab', icon: Icons.keyboard_tab_rounded),
  _OskKeySpec.modifier(_OskControl.ctrl, 'Ctrl'),
  _OskKeySpec.modifier(_OskControl.alt, 'Alt'),
  _OskKeySpec.pc(
    'Left',
    icon: Icons.keyboard_arrow_left_rounded,
    hint: 'Home',
    longPressKeyName: 'Home',
  ),
  _OskKeySpec.pc(
    'Down',
    icon: Icons.keyboard_arrow_down_rounded,
    hint: 'PgDn',
    longPressKeyName: 'Next',
  ),
  _OskKeySpec.pc(
    'Up',
    icon: Icons.keyboard_arrow_up_rounded,
    hint: 'PgUp',
    longPressKeyName: 'Prior',
  ),
  _OskKeySpec.pc(
    'Right',
    icon: Icons.keyboard_arrow_right_rounded,
    hint: 'End',
    longPressKeyName: 'End',
  ),
]);

/// Gboard ?123 layout (matched to emulator capture).
const _numberRows = [
  _OskRowData([
    _OskKeySpec.text('1'),
    _OskKeySpec.text('2'),
    _OskKeySpec.text('3'),
    _OskKeySpec.text('4'),
    _OskKeySpec.text('5'),
    _OskKeySpec.text('6'),
    _OskKeySpec.text('7'),
    _OskKeySpec.text('8'),
    _OskKeySpec.text('9'),
    _OskKeySpec.text('0'),
  ]),
  _OskRowData([
    _OskKeySpec.text('@'),
    _OskKeySpec.text('#'),
    _OskKeySpec.text(r'$'),
    _OskKeySpec.text('_'),
    _OskKeySpec.text('&'),
    _OskKeySpec.text('-'),
    _OskKeySpec.text('+'),
    _OskKeySpec.text('('),
    _OskKeySpec.text(')'),
    _OskKeySpec.text('/'),
  ]),
  _OskRowData([
    _OskKeySpec.control(_OskControl.extraSymbols, flex: 15),
    _OskKeySpec.text('*'),
    _OskKeySpec.text('"'),
    _OskKeySpec.text("'"),
    _OskKeySpec.text(':'),
    _OskKeySpec.text(';'),
    _OskKeySpec.text('!'),
    _OskKeySpec.text('?'),
    _OskKeySpec.control(
      _OskControl.backspace,
      icon: Icons.backspace_outlined,
      flex: 15,
    ),
  ]),
  _symbolSpaceRow,
];

/// Gboard =\< secondary symbols layout (matched to emulator capture).
const _extraSymbolRows = [
  _OskRowData([
    _OskKeySpec.text('~'),
    _OskKeySpec.text('`'),
    _OskKeySpec.text('|'),
    _OskKeySpec.text('•'),
    _OskKeySpec.text('√'),
    _OskKeySpec.text('π'),
    _OskKeySpec.text('÷'),
    _OskKeySpec.text('×'),
    _OskKeySpec.text('§'),
    _OskKeySpec.text('Δ'),
  ]),
  _OskRowData([
    _OskKeySpec.text('£'),
    _OskKeySpec.text('¢'),
    _OskKeySpec.text('€'),
    _OskKeySpec.text('¥'),
    _OskKeySpec.text('^'),
    _OskKeySpec.text('°'),
    _OskKeySpec.text('='),
    _OskKeySpec.text('{'),
    _OskKeySpec.text('}'),
    _OskKeySpec.text(r'\'),
  ]),
  _OskRowData([
    _OskKeySpec.control(_OskControl.symbols, flex: 15),
    _OskKeySpec.text('%'),
    _OskKeySpec.text('©'),
    _OskKeySpec.text('®'),
    _OskKeySpec.text('™'),
    _OskKeySpec.text('✓'),
    _OskKeySpec.text('['),
    _OskKeySpec.text(']'),
    _OskKeySpec.control(
      _OskControl.backspace,
      icon: Icons.backspace_outlined,
      flex: 15,
    ),
  ]),
  _extraSymbolSpaceRow,
];

/// Bottom row for ?123 symbols (includes 12/34 numpad key as on Gboard).
const _symbolSpaceRow = _OskRowData([
  _OskKeySpec.control(_OskControl.letters, flex: 15, pill: true),
  _OskKeySpec.text(',', flex: 10),
  _OskKeySpec.control(_OskControl.numpad, flex: 10),
  _OskKeySpec.control(_OskControl.space, flex: 38),
  _OskKeySpec.text('.', flex: 10),
  _OskKeySpec.control(
    _OskControl.enter,
    icon: Icons.keyboard_return_rounded,
    flex: 17,
    pill: true,
  ),
]);

/// Bottom row for =\< symbols (< and > replace , and ., with 12/34 numpad key).
const _extraSymbolSpaceRow = _OskRowData([
  _OskKeySpec.control(_OskControl.letters, flex: 15, pill: true),
  _OskKeySpec.text('<', flex: 10),
  _OskKeySpec.control(_OskControl.numpad, flex: 10),
  _OskKeySpec.control(_OskControl.space, flex: 38),
  _OskKeySpec.text('>', flex: 10),
  _OskKeySpec.control(
    _OskControl.enter,
    icon: Icons.keyboard_return_rounded,
    flex: 17,
    pill: true,
  ),
]);

/// Gboard's pad for a PIN: the digits, delete and enter.
const _pinRows = [
  _OskRowData([
    _OskKeySpec.text('1', pill: true),
    _OskKeySpec.text('2', pill: true),
    _OskKeySpec.text('3', pill: true),
  ]),
  _OskRowData([
    _OskKeySpec.text('4', pill: true),
    _OskKeySpec.text('5', pill: true),
    _OskKeySpec.text('6', pill: true),
  ]),
  _OskRowData([
    _OskKeySpec.text('7', pill: true),
    _OskKeySpec.text('8', pill: true),
    _OskKeySpec.text('9', pill: true),
  ]),
  _OskRowData([
    _OskKeySpec.control(
      _OskControl.backspace,
      icon: Icons.backspace_outlined,
      flex: 10,
      pill: true,
    ),
    _OskKeySpec.text('0', pill: true),
    _OskKeySpec.control(
      _OskControl.enter,
      icon: Icons.keyboard_tab_rounded,
      flex: 10,
      pill: true,
    ),
  ]),
];

/// Gboard 12/34 numerical keypad (matched to emulator capture).
const _numpadRows = [
  _OskRowData([
    _OskKeySpec.text('+', flex: 14, hint: '(', modifierStyle: true),
    _OskKeySpec.text('1', flex: 24),
    _OskKeySpec.text('2', flex: 24),
    _OskKeySpec.text('3', flex: 24),
    _OskKeySpec.text('%', flex: 14, modifierStyle: true),
  ]),
  _OskRowData([
    _OskKeySpec.text('-', flex: 14, hint: ')', modifierStyle: true),
    _OskKeySpec.text('4', flex: 24),
    _OskKeySpec.text('5', flex: 24),
    _OskKeySpec.text('6', flex: 24),
    _OskKeySpec.control(
      _OskControl.space,
      icon: Icons.space_bar_rounded,
      flex: 14,
    ),
  ]),
  _OskRowData([
    _OskKeySpec.text('*', flex: 14, hint: '/', modifierStyle: true),
    _OskKeySpec.text('7', flex: 24),
    _OskKeySpec.text('8', flex: 24),
    _OskKeySpec.text('9', flex: 24),
    _OskKeySpec.control(
      _OskControl.backspace,
      icon: Icons.backspace_outlined,
      flex: 14,
    ),
  ]),
  _OskRowData([
    _OskKeySpec.control(_OskControl.letters, flex: 14, pill: true),
    _OskKeySpec.text(',', flex: 10),
    _OskKeySpec.control(_OskControl.symbols, flex: 14),
    _OskKeySpec.text('0', flex: 24),
    _OskKeySpec.text('=', flex: 14, modifierStyle: true),
    _OskKeySpec.text('.', flex: 10),
    _OskKeySpec.control(
      _OskControl.enter,
      icon: Icons.keyboard_return_rounded,
      flex: 14,
      pill: true,
    ),
  ]),
];
