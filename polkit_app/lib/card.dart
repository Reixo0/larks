import 'dart:math' as math;

import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'glass.dart';
import 'phone.dart';

/// A dialog card, centered in a transparent overlay canvas.
///
/// Layers, from the desktop up: compositor glass under the card, then the
/// card's translucent body and rim, then [child].
class PromptCanvas extends StatefulWidget {
  const PromptCanvas({
    required this.revealed,
    required this.child,
    this.shake,
    super.key,
  });

  /// Hidden, not faded, until the card's final colors are known.
  final bool revealed;

  /// Shakes the card sideways from 0 to 1, on the desktop only.
  final Animation<double>? shake;
  final Widget child;

  @override
  State<PromptCanvas> createState() => _PromptCanvasState();
}

class _PromptCanvasState extends State<PromptCanvas> {
  static const _cardWidth = 520.0;
  static const _canvasMargin = 28.0;

  /// On a phone the card is Android's dialog and all there is of the
  /// overlay, which follows the card's size; the shell dims what is around.
  static const _overlay = MethodChannel('larks/overlay', JSONMethodCodec());
  final _cardKey = GlobalKey();
  Size? _fitted;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final palette = PromptPalette.of(theme);
    final radius = BorderRadius.circular(theme.panelRadius.clamp(8.0, 44.0));
    final fontFamily = theme.fontFamily.isNotEmpty
        ? theme.fontFamily
        : onPhone
        ? 'Google Sans Flex'
        : null;

    final card = onPhone
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: palette.cardTop,
              borderRadius: BorderRadius.circular(dp(dialogCorner)),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(dp(24), dp(18), dp(24), dp(16)),
              child: widget.child,
            ),
          )
        : _glassCard(palette, radius);

    final shown = IgnorePointer(
      ignoring: !widget.revealed,
      child: Opacity(opacity: widget.revealed ? 1 : 0, child: card),
    );

    return DefaultTextStyle(
      style: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: ShellText.fallbackFontFamilies,
        fontSize: onPhone ? dp(14) : 14,
        color: palette.foreground,
        decoration: TextDecoration.none,
      ),
      child: onPhone ? _phoneCanvas(shown) : _desktopCanvas(shown),
    );
  }

  /// The desktop's card, frosted by the compositor.
  Widget _glassCard(PromptPalette palette, BorderRadius radius) {
    return CustomPaint(
      painter: CardShadowPainter(palette: palette, borderRadius: radius),
      child: CustomPaint(
        painter: CardPainter(palette: palette, borderRadius: radius),
        foregroundPainter: RimPainter(
          borderRadius: radius,
          top: palette.rimTop.withValues(alpha: palette.rimTop.a * .5),
          bottom: palette.rimTop.withValues(alpha: palette.rimTop.a * .5),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
            child: widget.child,
          ),
        ),
      ),
    );
  }

  /// The card, centered in the overlay's fixed canvas. An unusually long
  /// message scrolls rather than overflowing it.
  Widget _desktopCanvas(Widget card) {
    final shake = widget.shake;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: _canvasMargin),
              child: SizedBox(
                width: math.max(
                  0,
                  math.min(
                    _cardWidth,
                    constraints.maxWidth - _canvasMargin * 2,
                  ),
                ),
                child: shake == null
                    ? card
                    : AnimatedBuilder(
                        animation: shake,
                        builder: (context, card) {
                          final t = shake.value;
                          return Transform.translate(
                            offset: Offset(
                              10 * math.sin(t * math.pi * 6) * (1 - t),
                              0,
                            ),
                            child: card,
                          );
                        },
                        child: card,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The card as the whole overlay, which takes the card's height once it
  /// is laid out.
  Widget _phoneCanvas(Widget card) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: _cardKey,
            width: dialogWidth(context, constraints.maxWidth),
            child: card,
          ),
        ),
      ),
    );
  }

  void _fit() {
    final size = _cardKey.currentContext?.size;
    if (!mounted || size == null || size.isEmpty || size == _fitted) return;
    _fitted = size;
    _overlay
        .invokeMethod<void>('resize', [size.width, size.height])
        .catchError((Object _) {});
  }
}
