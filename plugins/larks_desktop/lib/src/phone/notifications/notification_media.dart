import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:larks_flutter_sdk/applications.dart';
import 'package:larks_flutter_sdk/models.dart';
import 'package:larks_flutter_sdk/shell_theme.dart';
import 'package:larks_flutter_sdk/rendering.dart';

@immutable
class NotificationIconRequest {
  const NotificationIconRequest({
    required this.appIcon,
    required this.desktopEntry,
    required this.appName,
  });

  final String appIcon;
  final String desktopEntry;
  final String appName;

  @override
  bool operator ==(Object other) {
    return other is NotificationIconRequest &&
        other.appIcon == appIcon &&
        other.desktopEntry == desktopEntry &&
        other.appName == appName;
  }

  @override
  int get hashCode => Object.hash(appIcon, desktopEntry, appName);
}

final notificationIconPathProvider =
    FutureProvider.family<String?, NotificationIconRequest>((ref, request) {
      final repository = ref.watch(desktopAppsRepositoryProvider);
      return Isolate.run(
        () => repository.resolveNotificationIcon(
          appIcon: request.appIcon,
          desktopEntry: request.desktopEntry,
          appName: request.appName,
        ),
      );
    }, isAutoDispose: true);

const int maxNotificationStaticImageBytes = 4 * 1024 * 1024;

final notificationStaticImageProvider =
    FutureProvider.family<Uint8List?, String>(
      (ref, path) => Isolate.run(() => loadBoundedNotificationImage(path)),
      isAutoDispose: true,
    );

@visibleForTesting
Uint8List? loadBoundedNotificationImage(String path) {
  RandomAccessFile? handle;
  try {
    final file = File(path);
    final stat = file.statSync();
    if (stat.type != FileSystemEntityType.file ||
        stat.size <= 0 ||
        stat.size > maxNotificationStaticImageBytes) {
      return null;
    }
    handle = file.openSync();
    final bytes = handle.readSync(maxNotificationStaticImageBytes + 1);
    return bytes.isEmpty || bytes.length > maxNotificationStaticImageBytes
        ? null
        : bytes;
  } on FileSystemException {
    return null;
  } finally {
    try {
      handle?.closeSync();
    } on FileSystemException {
      // The bounded read has already completed or failed; close errors do not
      // make the notification surface actionable.
    }
  }
}

class NotificationAppIcon extends ConsumerWidget {
  const NotificationAppIcon({required this.notification, super.key});

  final DesktopNotification notification;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (notification.appIcon.isEmpty &&
        notification.desktopEntry.isEmpty &&
        notification.appName.isEmpty) {
      return const AppIconImage(iconPath: null);
    }
    final resolved = ref.watch(
      notificationIconPathProvider(
        NotificationIconRequest(
          appIcon: notification.appIcon,
          desktopEntry: notification.desktopEntry,
          appName: notification.appName,
        ),
      ),
    );
    return AppIconImage(iconPath: resolved.value);
  }
}

/// Renders the freedesktop raw-image tuple or static image path, falling back
/// to the resolved application icon. All decoded textures are capped even
/// though the wire payload is already byte-bounded.
class NotificationArtwork extends ConsumerWidget {
  const NotificationArtwork({
    required this.notification,
    required this.size,
    super.key,
    this.preferContentImage = true,
  });

  final DesktopNotification notification;
  final double size;
  final bool preferContentImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final large = notification.largeIcon;
    final image = notification.imageData;
    final picturePath = _localImagePath(notification.picturePath);
    final imagePath = _localImagePath(notification.imagePath);
    Widget content;
    if (preferContentImage && large != null) {
      content = _RawNotificationImage(
        image: large,
        placeholder: NotificationAppIcon(notification: notification),
      );
    } else if (preferContentImage &&
        picturePath != null &&
        notification.pictureCollapsed) {
      final cacheSize = (size * MediaQuery.devicePixelRatioOf(context))
          .ceil()
          .clamp(32, 512);
      final bytes = ref.watch(notificationStaticImageProvider(picturePath));
      final data = bytes.value;
      content = data == null
          ? NotificationAppIcon(notification: notification)
          : Image.memory(
              data,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              cacheWidth: cacheSize,
              cacheHeight: cacheSize,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  NotificationAppIcon(notification: notification),
            );
    } else if (preferContentImage && image != null) {
      // The app icon only until the picture is decoded: drawn under it, a
      // light icon (Gmail's white circle) showed through the picture's soft
      // round edge as a white ring.
      content = _RawNotificationImage(
        image: image,
        placeholder: NotificationAppIcon(notification: notification),
      );
    } else if (preferContentImage && imagePath != null) {
      final cacheSize = (size * MediaQuery.devicePixelRatioOf(context))
          .ceil()
          .clamp(32, 512);
      final bytes = ref.watch(notificationStaticImageProvider(imagePath));
      final data = bytes.value;
      content = data == null
          ? NotificationAppIcon(notification: notification)
          : Image.memory(
              data,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              cacheWidth: cacheSize,
              cacheHeight: cacheSize,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  NotificationAppIcon(notification: notification),
            );
    } else if (!preferContentImage &&
        notification.desktopEntry.isEmpty &&
        image != null) {
      content = _RawNotificationImage(
        image: image,
        placeholder: NotificationAppIcon(notification: notification),
      );
    } else {
      content = NotificationAppIcon(notification: notification);
    }

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: ClipRRect(
            borderRadius: context.shellTheme.borderRadius(size * 0.24),
            child: content,
          ),
        ),
      ),
    );
  }
}

String? _localImagePath(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri != null && uri.scheme == 'file') {
    try {
      return uri.toFilePath();
    } on UnsupportedError {
      return null;
    }
  }
  if (uri != null && uri.hasScheme) {
    return null;
  }
  return trimmed.startsWith('/') ? trimmed : null;
}

/// A notification's raw RGBA image (e.g. a MessagingStyle sender avatar).
class NotificationRawImage extends StatelessWidget {
  const NotificationRawImage({
    required this.image,
    super.key,
    this.placeholder,
  });

  final DesktopNotificationImageData image;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) =>
      _RawNotificationImage(image: image, placeholder: placeholder);
}

/// A notification's small icon (white on clear), tinted [color] as
/// Android tints its status bar icons.
class NotificationSmallIcon extends StatelessWidget {
  const NotificationSmallIcon({
    required this.image,
    required this.color,
    super.key,
  });

  final DesktopNotificationImageData image;
  final Color color;

  @override
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    child: _RawNotificationImage(image: image),
  );
}

/// Each notification picture decoded once, shared by every widget showing
/// it; freed with the notification's image data.
final Expando<ui.Image> _rawImages = Expando<ui.Image>('rawNotificationImage');
final Expando<Future<ui.Image?>> _rawImageDecodes = Expando<Future<ui.Image?>>(
  'rawNotificationImageDecode',
);

Future<ui.Image?> _decodeRawImage(DesktopNotificationImageData image) async {
  final pixels = _rgbaPixels(image);
  if (pixels == null) return null;

  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? decoded;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: image.width,
      height: image.height,
      rowBytes: image.width * 4,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final longest = image.width > image.height ? image.width : image.height;
    final scale = longest > 512 ? 512 / longest : 1.0;
    codec = await descriptor.instantiateCodec(
      targetWidth: (image.width * scale).round().clamp(1, 512),
      targetHeight: (image.height * scale).round().clamp(1, 512),
    );
    decoded = (await codec.getNextFrame()).image;
  } on Object catch (error) {
    debugPrint(
      'Unable to decode bounded notification image: ${error.runtimeType}',
    );
    decoded?.dispose();
    decoded = null;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
  if (decoded != null) _rawImages[image] = decoded;
  return decoded;
}

class _RawNotificationImage extends StatefulWidget {
  const _RawNotificationImage({required this.image, this.placeholder});

  final DesktopNotificationImageData image;

  /// Shown until the picture is decoded.
  final Widget? placeholder;

  @override
  State<_RawNotificationImage> createState() => _RawNotificationImageState();
}

class _RawNotificationImageState extends State<_RawNotificationImage> {
  ui.Image? _decoded;
  int _decodeGeneration = 0;

  @override
  void initState() {
    super.initState();
    // A card swapping layouts (collapsed to expanded, row to group child)
    // builds a new image widget: reuse the picture already decoded for this
    // notification so the first frame shows it, not the app icon behind it.
    final ready = _rawImages[widget.image];
    if (ready != null) {
      _decoded = ready.clone();
    } else {
      _decode();
    }
  }

  @override
  void didUpdateWidget(covariant _RawNotificationImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.image, widget.image)) {
      _decode();
    }
  }

  Future<void> _decode() async {
    final generation = ++_decodeGeneration;
    final image = widget.image;
    final ready = _rawImages[image];
    if (ready != null) {
      _replaceDecoded(ready.clone(), generation);
      return;
    }
    final decoded = await (_rawImageDecodes[image] ??= _decodeRawImage(image));
    _replaceDecoded(decoded?.clone(), generation);
  }

  void _replaceDecoded(ui.Image? image, int generation) {
    if (!mounted || generation != _decodeGeneration) {
      image?.dispose();
      return;
    }
    final previous = _decoded;
    setState(() => _decoded = image);
    previous?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decoded = _decoded;
    if (decoded == null) {
      return widget.placeholder ?? const SizedBox.expand();
    }
    return RawImage(
      image: decoded,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
  }

  @override
  void dispose() {
    _decodeGeneration += 1;
    _decoded?.dispose();
    super.dispose();
  }
}

Uint8List? _rgbaPixels(DesktopNotificationImageData image) {
  if (image.width <= 0 ||
      image.height <= 0 ||
      image.width > 4096 ||
      image.height > 4096 ||
      image.bitsPerSample != 8 ||
      (image.channels != 3 && image.channels != 4) ||
      image.rowStride < image.width * image.channels) {
    return null;
  }
  final requiredBytes = image.rowStride * image.height;
  if (requiredBytes != image.data.length || requiredBytes > 512 * 1024) {
    return null;
  }

  final output = Uint8List(image.width * image.height * 4);
  for (var y = 0; y < image.height; y += 1) {
    final sourceRow = y * image.rowStride;
    final outputRow = y * image.width * 4;
    for (var x = 0; x < image.width; x += 1) {
      final source = sourceRow + x * image.channels;
      final target = outputRow + x * 4;
      // The spec's image-data is straight alpha; Flutter takes raw pixels
      // premultiplied, so a round picture's soft edge would come out light.
      final alpha = image.channels == 4 ? image.data[source + 3] : 0xff;
      output[target] = (image.data[source] * alpha + 127) ~/ 255;
      output[target + 1] = (image.data[source + 1] * alpha + 127) ~/ 255;
      output[target + 2] = (image.data[source + 2] * alpha + 127) ~/ 255;
      output[target + 3] = alpha;
    }
  }
  return output;
}

/// Renders Android BigPictureStyle artwork (JPEG file at [picturePath]),
/// constrained to Android's `notification_big_picture_max_width/height`
/// (320 × 284 dp) with 12 dp rounded corners.
class NotificationBigPicture extends ConsumerWidget {
  const NotificationBigPicture({required this.picturePath, super.key});

  final String picturePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = _localImagePath(picturePath);
    if (path == null) return const SizedBox.shrink();
    final bytes = ref.watch(notificationStaticImageProvider(path)).value;
    if (bytes == null) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320, maxHeight: 284),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          bytes,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}
