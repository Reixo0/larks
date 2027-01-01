import 'dart:io';

import 'package:flutter/material.dart';

import '../../phone/theme/phone_scheme.dart';

/// A file on the desktop: a picture shows itself, anything else its kind.
class DeskFileIcon extends StatefulWidget {
  const DeskFileIcon({super.key, required this.path});

  final String path;

  @override
  State<DeskFileIcon> createState() => _DeskFileIconState();
}

class _DeskFileIconState extends State<DeskFileIcon> {
  late FileSystemEntityType _type;

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(DeskFileIcon old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _look();
  }

  void _look() => _type = FileSystemEntity.typeSync(widget.path);

  IconData get _glyph {
    if (_type == FileSystemEntityType.directory) return Icons.folder_rounded;
    return switch (widget.path.split('/').last.toLowerCase().split('.').last) {
      'png' || 'jpg' || 'jpeg' || 'webp' || 'gif' => Icons.image_rounded,
      'mp4' || 'mkv' || 'webm' || 'mov' || 'avi' => Icons.movie_rounded,
      'mp3' ||
      'ogg' ||
      'opus' ||
      'flac' ||
      'wav' ||
      'm4a' => Icons.music_note_rounded,
      'pdf' => Icons.picture_as_pdf_rounded,
      'zip' || '7z' || 'tar' || 'gz' || 'xz' => Icons.folder_zip_rounded,
      'apk' => Icons.android_rounded,
      'txt' || 'md' || 'odt' || 'docx' => Icons.description_rounded,
      _ => Icons.insert_drive_file_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final gone = _type == FileSystemEntityType.notFound;
    final glyph = Icon(_glyph, size: 30, color: scheme.onPrimaryContainer);
    return Opacity(
      opacity: gone ? 0.5 : 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ColoredBox(
          color: scheme.primaryContainer,
          child: _glyph == Icons.image_rounded && !gone
              ? Image.file(
                  File(widget.path),
                  fit: BoxFit.cover,
                  cacheWidth: 160,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => glyph,
                )
              : glyph,
        ),
      ),
    );
  }
}
