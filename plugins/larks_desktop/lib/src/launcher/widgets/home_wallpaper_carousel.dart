import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/wallpaper.dart';

import '../../core/motion/android_motion.dart';
import '../launcher_tones.dart';

/// How many wallpapers the carousel shows (WallpaperDao.getTopWallpapers).
const int homeCarouselWallpaperCount = 4;

/// The wallpaper in use, then the newest others.
List<WallpaperCandidate> homeCarouselOrder(
  WallpaperResource current,
  Iterable<({WallpaperCandidate wallpaper, DateTime added})> all,
) {
  final others = [
    for (final entry in all)
      if (entry.wallpaper.resource != current) entry,
  ]..sort((a, b) => b.added.compareTo(a.added));
  return [
    for (final entry in all)
      if (entry.wallpaper.resource == current) entry.wallpaper,
    for (final entry in others) entry.wallpaper,
  ].take(homeCarouselWallpaperCount).toList(growable: false);
}

/// The wallpapers above the home options. Home reads them again as a press
/// on its background begins, so they are there when the options open.
final homeCarouselWallpapersProvider = FutureProvider<List<WallpaperCandidate>>(
  (ref) async {
    final page = await ref
        .watch(localWallpaperSourceProvider)
        .search(
          const WallpaperQuery(
            text: '',
            page: 1,
            limit: 500,
            targetPixelSize: Size.zero,
          ),
        );
    final all = <({WallpaperCandidate wallpaper, DateTime added})>[];
    for (final wallpaper in page.items) {
      final resource = wallpaper.resource;
      if (resource == null) continue;
      var added = DateTime.fromMillisecondsSinceEpoch(0);
      if (resource.kind == WallpaperResourceKind.file) {
        final stat = await FileStat.stat(resource.path);
        if (stat.type == FileSystemEntityType.notFound) continue;
        added = stat.modified;
      }
      all.add((wallpaper: wallpaper, added: added));
    }
    return homeCarouselOrder(
      ref.read(wallpaperControllerProvider).assignment.all,
      all,
    );
  },
);

/// Lawnchair's WallpaperCarouselView: the picked wallpaper takes two fifths
/// of the width and a tick; a tap picks another, a tap on the picked one
/// sets it.
class HomeWallpaperCarousel extends ConsumerStatefulWidget {
  const HomeWallpaperCarousel({super.key});

  @override
  ConsumerState<HomeWallpaperCarousel> createState() =>
      _HomeWallpaperCarouselState();
}

class _HomeWallpaperCarouselState extends ConsumerState<HomeWallpaperCarousel> {
  int _picked = 0;

  void _tap(int index, WallpaperCandidate wallpaper) {
    if (index != _picked) {
      setState(() => _picked = index);
      return;
    }
    final resource = wallpaper.resource;
    if (resource == null) return;
    ref
        .read(wallpaperControllerProvider.notifier)
        .commitCandidate(
          wallpaper,
          resource,
          revealOriginFraction: const Offset(0.5, 0.5),
          target: const WallpaperTarget.all(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final wallpapers =
        ref.watch(homeCarouselWallpapersProvider).value ??
        const <WallpaperCandidate>[];
    if (wallpapers.isEmpty) return const SizedBox.shrink();
    final tones = LauncherTones.of(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final gap = width * 0.03;
        final count = wallpapers.length;
        final picked = count == 1 ? width : width * 0.4;
        final other = count == 1
            ? 0.0
            : (width - picked - gap * (count - 1)) / (count - 1);
        // Each picture is laid out at the picked size and cropped, so it is
        // decoded once whatever its width.
        final pixels = Size(picked, height) * ratio;
        return Row(
          children: [
            for (var index = 0; index < count; index++) ...[
              if (index > 0) SizedBox(width: gap),
              GestureDetector(
                onTap: () => _tap(index, wallpapers[index]),
                child: AnimatedContainer(
                  duration: androidDuration(300),
                  curve: AndroidInterpolators.accelerateDecelerate,
                  width: index == _picked ? picked : other,
                  height: height,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: tones.searchPill,
                    borderRadius: BorderRadius.circular(15.35),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image(
                        image: wallpaperImageProvider(
                          wallpapers[index].resource!,
                          targetPixelSize: pixels,
                        ),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                      if (index == _picked)
                        Center(
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: tones.accent,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check_rounded,
                              size: 26,
                              color: tones.popup,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
