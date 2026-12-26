import 'package:flutter/widgets.dart';
import 'package:larks_flutter_sdk/system_services.dart' show Haptic;

import '../shade/edge_stretch.dart' show RedrawnWhole;
import '../shade/quick_settings_dialogs.dart' show PhoneSwitch, QsDialogPage;
import '../theme/phone_scheme.dart';
import 'glide_box.dart';

typedef GameChoice<T> = ({T value, IconData icon, String title, String about});

const _recolor = Duration(milliseconds: 180);

/// One of several, for a game's panels: rows with what each does or, with
/// the phone on its side, cards beside each other over what the chosen does.
/// The colour glides from the one chosen before to the next.
class GameChoices<T> extends StatefulWidget {
  const GameChoices({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  final List<GameChoice<T>> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  State<GameChoices<T>> createState() => _GameChoicesState<T>();
}

class _GameChoicesState<T> extends State<GameChoices<T>> {
  final _cards = <T, GlobalKey>{};
  final _chosen = GlideControl();

  /// Where the colour is or goes. It stays on the one before until the cards
  /// are laid out anew, or it would be drawn there before it sets out.
  late T _colored = widget.chosen;

  @override
  void didUpdateWidget(GameChoices<T> old) {
    super.didUpdateWidget(old);
    if (old.chosen == widget.chosen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _colored = widget.chosen;
      _chosen.go();
    });
  }

  @override
  void dispose() {
    _chosen.dispose();
    super.dispose();
  }

  RRect? _card(T value, RenderBox within, double radius) {
    final box = _cards[value]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return RRect.fromRectAndRadius(
      MatrixUtils.transformRect(
        box.getTransformTo(within),
        Offset.zero & box.size,
      ),
      Radius.circular(radius),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = QsDialogPage.wideIn(context);
    final scheme = phoneSchemeOf(context);
    Widget choice(GameChoice<T> choice) {
      final on = choice.value == widget.chosen;
      final title = AnimatedDefaultTextStyle(
        duration: _recolor,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DefaultTextStyle.of(context).style.merge(
          TextStyle(
            fontSize: wide ? 13 : 15,
            height: 20 / 15,
            fontWeight: FontWeight.w500,
            color: on ? scheme.onPrimary : scheme.onSurface,
          ),
        ),
        child: Text(choice.title),
      );
      final icon = TweenAnimationBuilder<Color?>(
        duration: _recolor,
        tween: ColorTween(end: on ? scheme.onPrimary : scheme.onSurface),
        builder: (_, color, _) => Icon(choice.icon, size: 22, color: color),
      );
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptic.click.play();
            widget.onChosen(choice.value);
          },
          child: Padding(
            padding: wide
                ? const EdgeInsets.symmetric(horizontal: 3)
                : const EdgeInsets.symmetric(vertical: 2),
            child: PadShape(
              key: _cards.putIfAbsent(choice.value, GlobalKey.new),
              radius: on ? 28 : 16,
              child: Padding(
                padding: wide
                    ? const EdgeInsets.symmetric(horizontal: 6, vertical: 10)
                    : const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: wide
                    ? Column(children: [icon, const SizedBox(height: 4), title])
                    : Row(
                        children: [
                          icon,
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                title,
                                AnimatedDefaultTextStyle(
                                  duration: _recolor,
                                  style: DefaultTextStyle.of(context).style
                                      .merge(
                                        TextStyle(
                                          fontSize: 12,
                                          height: 16 / 12,
                                          color: on
                                              ? scheme.onPrimary
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                  child: Text(choice.about),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      );
    }

    final cards = GlideBox(
      control: _chosen,
      target: (box) => _card(_colored, box, 28),
      color: scheme.primary,
      beds: (box) => [
        for (final each in widget.choices) ?_card(each.value, box, 16),
      ],
      bedColor: scheme.surfaceContainerHighest,
      child: RedrawnWhole(
        child: wide
            ? Row(
                children: [
                  for (final each in widget.choices)
                    Expanded(child: choice(each)),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final each in widget.choices) choice(each)],
              ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: wide
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                cards,
                GameNote(
                  widget.choices
                      .firstWhere((each) => each.value == widget.chosen)
                      .about,
                ),
              ],
            )
          : cards,
    );
  }
}

/// A small line under a panel's choices.
class GameNote extends StatelessWidget {
  const GameNote(this.text, {super.key, this.icon, this.iconColor});

  final String text;

  /// What the text is about, before it.
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
    child: Text.rich(
      TextSpan(
        children: [
          if (icon != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(icon, size: 14, color: iconColor),
              ),
            ),
          TextSpan(text: text),
        ],
      ),
      style: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        color: phoneSchemeOf(context).onSurfaceVariant,
      ),
    ),
  );
}

/// Small buttons under a title, any of which can be on.
class GamePills extends StatelessWidget {
  const GamePills({super.key, required this.title, required this.pills});

  final String title;
  final List<({String label, bool on, VoidCallback onTap})> pills;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty)
            Text(
              title,
              style: TextStyle(fontSize: 14, color: scheme.onSurface),
            ),
          Wrap(
            spacing: 6,
            children: [
              for (final pill in pills)
                Semantics(
                  button: true,
                  selected: pill.on,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Haptic.click.play();
                      pill.onTap();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: AnimatedContainer(
                        duration: _recolor,
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: pill.on
                              ? scheme.primary
                              : scheme.primary.withValues(alpha: 0),
                          border: Border.all(
                            color: pill.on ? scheme.primary : scheme.outline,
                          ),
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedDefaultTextStyle(
                              duration: _recolor,
                              style: DefaultTextStyle.of(context).style.merge(
                                TextStyle(
                                  fontSize: 13,
                                  height: 18 / 13,
                                  fontWeight: FontWeight.w500,
                                  color: pill.on
                                      ? scheme.onPrimary
                                      : scheme.onSurface,
                                ),
                              ),
                              child: Text(pill.label),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Something of a game's to switch on or off.
class GameSwitch extends StatelessWidget {
  const GameSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Haptic.switchToggle.play();
        onChanged();
      },
      child: SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
              PhoneSwitch(value: value),
            ],
          ),
        ),
      ),
    ),
  );
}
