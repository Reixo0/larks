import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:larks_flutter_sdk/system_services.dart'
    show MprisPlaybackStatus, mediaPlaybackProvider, weatherProvider;
import 'package:larks_flutter_sdk/tokens.dart';

import '../../core/motion/android_motion.dart';
import '../../core/state/flashlight.dart';
import '../../core/weather_look.dart';
import '../../phone/shade/dynamic_bar_keyguard.dart'
    show keyguardBatteryReadingsProvider, shortChargeDuration;
import '../glance_cards.dart';
import '../home_interactions.dart';
import '../launcher_profile.dart';

/// Lawnchair's At a Glance on home's first row (BcSmartspaceView,
/// smartspace_enhanced.xml): cards of a title and a subtitle, paged, with
/// Lawnchair's dot indicator under them when there is more than one.
///
/// Cards, as Lawnchair's own providers make them (glance_cards.dart): the
/// flashlight, the battery while it charges or runs low, what plays, then
/// the date. The date shows the time too, as the owner had it
/// (smartspace_show_time; ICU skeleton "HH:mm dd MMMM", which English
/// writes "21 November at 00:18").
///
/// Measured in Lawnchair 16 on the emulator, relative to the view, which is
/// centred in its cell: title 18 sp Google Sans at 20.5 dp, subtitle 14 sp
/// at 48.2 dp, dots in a 25.6 dp box at 82.7 dp; the view 108.4 dp tall;
/// text 16 dp in from the cell.
class HomeAtAGlance extends ConsumerWidget {
  const HomeAtAGlance({super.key, required this.clock, required this.dp});

  final HomeClockInfo clock;

  /// Logical pixels per Android dp.
  final double dp;

  _Card _card(
    BuildContext context,
    WidgetRef ref,
    GlanceCardKind kind,
    LauncherProfile profile,
  ) {
    final l10n = context.l10n;
    final level = clock.power.capacity ?? 0;
    switch (kind) {
      case GlanceCardKind.torch:
        return _Card(
          kind: kind,
          title: l10n.glanceTorchOn,
          subtitle: l10n.glanceTorchOff,
          icon: Icons.flashlight_off_rounded,
        );
      case GlanceCardKind.batteryLow:
        return _Card(
          kind: kind,
          title: l10n.glanceBatteryLow,
          subtitle: '$level%',
          icon: Icons.battery_alert,
        );
      case GlanceCardKind.charging:
        // To the minute: the battery's other readings change every 2 s.
        final minutes = ref.watch(
          keyguardBatteryReadingsProvider.select(
            (value) => ((value.value?.timeToFullSeconds ?? 0) / 60).ceil(),
          ),
        );
        return _Card(
          kind: kind,
          title: l10n.batteryCharging,
          subtitle: minutes > 0
              ? l10n.glanceChargingTime(
                  level,
                  shortChargeDuration(l10n, minutes * 60),
                )
              : '$level%',
          icon: Icons.bolt,
        );
      case GlanceCardKind.media:
        final media = ref.watch(
          mediaPlaybackProvider.select(
            (value) => (
              title: value.value?.title ?? '',
              artist: value.value?.artists.join(', ') ?? '',
              app: value.value?.identity ?? '',
            ),
          ),
        );
        return _Card(
          kind: kind,
          title: media.title,
          subtitle: media.artist.isEmpty ? media.app : media.artist,
          icon: Icons.music_note_rounded,
        );
      case GlanceCardKind.date:
        final now = clock.now;
        final weather = profile.glanceWeather
            ? ref.watch(weatherProvider)
            : null;
        return _Card(
          kind: kind,
          title: profile.glanceShowsTime
              ? l10n.glanceDateTime(
                  now.day,
                  localizedMonth(l10n, now.month),
                  localizedTime(context, now),
                )
              : localizedShortDate(context, now),
          subtitle: weather?.line(condition: weatherWords(l10n, weather.sky)),
          icon: weather == null ? null : weatherIcon(weather).$1,
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched here: home keeps its tiles when only these settings change.
    final profile = LauncherProfile.of(
      ref.watch(shellSettingsProvider.select((settings) => settings.home)),
    );
    final power = clock.power;
    final kinds = glanceCards(
      batteryLevel: power.capacity,
      charging: power.state == 'charging',
      full: power.state == 'full',
      torchOn:
          profile.glanceTorch &&
          ref.watch(flashlightProvider.select((torch) => torch.on)),
      mediaPlaying:
          profile.glanceNowPlaying &&
          ref.watch(
            mediaPlaybackProvider.select(
              (value) =>
                  value.value?.status == MprisPlaybackStatus.playing &&
                  (value.value?.title.isNotEmpty ?? false),
            ),
          ),
      showBattery: profile.glanceBattery,
    );
    final cards = [
      for (final kind in kinds) _card(context, ref, kind, profile),
    ];
    final interactions = HomeInteractionScope.of(context);
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final top = ((constraints.maxHeight - 108.4 * dp) / 2).clamp(
            0.0,
            double.infinity,
          );
          final shift = (108.4 + 16) * dp;
          final shown = ValueKey(kinds.map((kind) => kind.name).join(' '));
          // BcSmartspaceView.animateSmartspaceUpdate: the old cards leave
          // upwards, fading, as the new ones come from below.
          return AnimatedSwitcher(
            duration: androidDuration(300),
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [
                for (final old in previous) IgnorePointer(child: old),
                ?current,
              ],
            ),
            transitionBuilder: (child, animation) => AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, child) {
                final entering = child!.key == shown;
                final t = AndroidInterpolators.accelerateDecelerate.transform(
                  animation.value,
                );
                return Opacity(
                  opacity: entering ? 1 : t,
                  child: Transform.translate(
                    offset: Offset(0, (entering ? 1 : -1) * (1 - t) * shift),
                    child: child,
                  ),
                );
              },
            ),
            child: _GlancePager(
              key: shown,
              cards: cards,
              top: top,
              dp: dp,
              onTap: interactions.tapGlance,
            ),
          );
        },
      ),
    );
  }
}

/// One set of cards, paged from the first.
class _GlancePager extends StatefulWidget {
  const _GlancePager({
    super.key,
    required this.cards,
    required this.top,
    required this.dp,
    required this.onTap,
  });

  final List<_Card> cards;
  final double top;
  final double dp;
  final void Function(GlanceCardKind card, Rect rect) onTap;

  @override
  State<_GlancePager> createState() => _GlancePagerState();
}

class _GlancePagerState extends State<_GlancePager> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _tap(BuildContext card, GlanceCardKind kind) {
    final box = card.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    widget.onTap(kind, box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final dp = widget.dp;
    final top = widget.top;
    final cards = widget.cards;
    final profile = LauncherProfile.current;
    final title = TextStyle(
      fontFamily: ShellText.clockFontFamily,
      fontSize: 18 * dp,
      height: 1.25,
      color: profile.textColor,
      shadows: profile.shadows(_shadows),
    );
    final subtitle = title.copyWith(
      fontSize: 14 * dp,
      height: 20 / 14,
      color: profile.textColor.withValues(alpha: 0.9),
    );
    // Larger text than this would leave the card's place on home.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Stack(
        children: [
          Positioned(
            left: 16 * dp,
            right: 0,
            top: top,
            height: 82.7 * dp,
            child: PageView.builder(
              controller: _pages,
              itemCount: cards.length,
              onPageChanged: (index) => setState(() => _page = index),
              itemBuilder: (context, index) => Builder(
                builder: (context) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _tap(context, cards[index].kind),
                  child: _CardView(
                    card: cards[index],
                    title: title,
                    subtitle: subtitle,
                    dp: dp,
                  ),
                ),
              ),
            ),
          ),
          if (cards.length > 1)
            Positioned(
              left: 16 * dp + 2 * dp,
              top: top + 82.7 * dp,
              height: 25.6 * dp,
              child: Center(
                child: _Dots(count: cards.length, active: _page, dp: dp),
              ),
            ),
        ],
      ),
    );
  }

  /// Launcher3's double text shadow, as DoubleShadowTextView draws it.
  static const List<Shadow> _shadows = [
    Shadow(color: Color(0x40000000), blurRadius: 4),
    Shadow(color: Color(0x89000000), blurRadius: 1.5, offset: Offset(0, 0.7)),
  ];
}

class _Card {
  const _Card({
    required this.kind,
    required this.title,
    this.subtitle,
    this.icon,
  });

  final GlanceCardKind kind;
  final String title;
  final String? subtitle;
  final IconData? icon;
}

class _CardView extends StatelessWidget {
  const _CardView({
    required this.card,
    required this.title,
    required this.subtitle,
    required this.dp,
  });

  final _Card card;
  final TextStyle title;
  final TextStyle subtitle;
  final double dp;

  @override
  Widget build(BuildContext context) {
    final text = card.subtitle;
    return Padding(
      padding: EdgeInsets.only(top: 20.5 * dp, right: 16 * dp),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: math.max(
              22.6 * dp,
              MediaQuery.textScalerOf(context).scale(title.fontSize!) *
                  title.height!,
            ),
            child: Text(
              card.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: title,
            ),
          ),
          if (text != null) ...[
            SizedBox(height: 5 * dp),
            Row(
              children: [
                if (card.icon case final icon?) ...[
                  Icon(
                    icon,
                    size: 20 * dp,
                    color: subtitle.color,
                    shadows: subtitle.shadows,
                  ),
                  SizedBox(width: 6 * dp),
                ],
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: subtitle,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Lawnchair's smartspace PageIndicator: 6 dp dots 4 dp apart, the current
/// one twice as wide; the others at half opacity.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.active, required this.dp});

  final int count;
  final int active;
  final double dp;

  @override
  Widget build(BuildContext context) {
    final diameter = 6 * dp;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < count; index++) ...[
          if (index > 0) SizedBox(width: 4 * dp),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: index == active ? diameter * 2 : diameter,
            height: diameter,
            decoration: BoxDecoration(
              color: LauncherProfile.current.textColor.withValues(
                alpha: index == active ? 1 : 0.5,
              ),
              borderRadius: BorderRadius.circular(diameter / 2),
            ),
          ),
        ],
      ],
    );
  }
}
