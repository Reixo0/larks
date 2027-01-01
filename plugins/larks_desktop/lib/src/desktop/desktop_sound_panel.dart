import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:larks_flutter_sdk/localization.dart';
import 'package:larks_flutter_sdk/state.dart';

import '../phone/shade/quick_settings_dialogs.dart';
import '../phone/shade/quick_settings_panel.dart' show QsVolume;
import '../phone/theme/phone_scheme.dart';
import 'microphones.dart';

/// The microphones as they are now; asked again after a change.
final _microphonesProvider = FutureProvider.autoDispose<List<Microphone>>((
  ref,
) async {
  try {
    final dump = await Process.run(
      'pw-dump',
      const [],
    ).timeout(const Duration(seconds: 3));
    return microphonesOf(dump.stdout as String);
  } on Object {
    return const [];
  }
});

/// Where sound plays, how loud, and what records, inside the desktop's quick
/// settings.
class DesktopSoundPanel extends ConsumerStatefulWidget {
  const DesktopSoundPanel({
    super.key,
    required this.onDone,
    required this.onConnect,
  });

  /// With the panel's own edge.
  static const double height = 360;

  final VoidCallback onDone;
  final VoidCallback onConnect;

  @override
  ConsumerState<DesktopSoundPanel> createState() => _DesktopSoundPanelState();
}

enum _Choice { output, input }

class _DesktopSoundPanelState extends ConsumerState<DesktopSoundPanel> {
  _Choice? _choice;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) ref.read(audioDevicesProvider.notifier).refresh();
    });
  }

  Future<void> _record(Microphone microphone) async {
    try {
      await Process.run('wpctl', ['set-default', '${microphone.id}']);
      // The session manager moves the default a moment later.
      await Future<void>.delayed(const Duration(milliseconds: 150));
    } on Object {
      // The list says which one it still is.
    }
    if (mounted) ref.invalidate(_microphonesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final outputs = ref.watch(audioDevicesProvider);
    final inputs = ref.watch(_microphonesProvider).value ?? const [];
    final output = outputs.activeDevice;
    final input = inputs.where((mic) => mic.active).firstOrNull;
    final outputName = output == null
        ? l10n.desktopNoAudioOutputDevices
        : soundDeviceLabel(output.description);
    final fade = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        QsDialogPage(
          title: l10n.volumeTitle,
          onDone: widget.onDone,
          rows: [
            _Heading(l10n.deskSoundOutput, height: 52),
            _Card(
              caption: l10n.deskSoundPlaysOn,
              name: outputName,
              icon: _outputIcon(output?.description),
              onTap: () => setState(() => _choice = _Choice.output),
            ),
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: QsVolume(alone: true, icon: Icons.music_note_rounded),
            ),
            if (input != null) ...[
              _Heading(l10n.deskSoundInput, height: 60),
              _Card(
                caption: l10n.deskSoundMic,
                name: input.label,
                icon: Icons.mic_none_rounded,
                onTap: () => setState(() => _choice = _Choice.input),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
        Positioned(
          left: -8,
          top: -8,
          right: -8,
          bottom: -8,
          child: IgnorePointer(
            ignoring: _choice == null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _choice = null),
              child: AnimatedContainer(
                duration: fade,
                color: Colors.black.withValues(
                  alpha: _choice == null ? 0 : 0.6,
                ),
              ),
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: fade,
          child: switch (_choice) {
            null => const SizedBox.shrink(),
            _Choice.output => _Chooser(
              key: const ValueKey(_Choice.output),
              onConnect: widget.onConnect,
              onDone: () => setState(() => _choice = null),
              children: [
                if (output != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 26, bottom: 20),
                    child: Text(
                      outputName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: phoneSchemeOf(context).onSurface,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: QsVolume(
                      alone: true,
                      desk: true,
                      icon: _outputIcon(output.description),
                    ),
                  ),
                ],
                for (final device in outputs.devices)
                  if (!device.active)
                    _Choosable(
                      icon: _outputIcon(device.description),
                      name: soundDeviceLabel(device.description),
                      detail: device.available
                          ? null
                          : l10n.desktopAudioOutputDeviceNotConnected,
                      onTap: device.available && !outputs.changing
                          ? () => ref
                                .read(audioDevicesProvider.notifier)
                                .select(device.name)
                          : null,
                    ),
              ],
            ),
            _Choice.input => _Chooser(
              key: const ValueKey(_Choice.input),
              onConnect: widget.onConnect,
              onDone: () => setState(() => _choice = null),
              children: [
                const SizedBox(height: 16),
                for (final microphone in inputs)
                  _Choosable(
                    icon: Icons.mic_none_rounded,
                    name: microphone.label,
                    chosen: microphone.active,
                    onTap: microphone.active
                        ? null
                        : () => unawaited(_record(microphone)),
                  ),
              ],
            ),
          },
        ),
      ],
    );
  }

  static IconData _outputIcon(String? description) {
    final name = description?.toLowerCase() ?? '';
    if (name.contains('head') || name.contains('ear')) {
      return Icons.headphones_rounded;
    }
    if (name.contains('display') || name.contains('hdmi')) {
      return Icons.monitor_rounded;
    }
    return name.contains('speaker')
        ? Icons.smartphone_rounded
        : Icons.speaker_rounded;
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.height});

  final String text;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.only(left: 24),
    alignment: Alignment.centerLeft,
    child: Text(
      text,
      style: TextStyle(fontSize: 16, color: phoneSchemeOf(context).onSurface),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.caption,
    required this.name,
    required this.icon,
    required this.onTap,
  });

  final String caption;
  final String name;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Material(
        color: scheme.surfaceEffect1,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        caption,
                        style: TextStyle(fontSize: 13, color: scheme.onSurface),
                      ),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: scheme.onSurface),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(icon, size: 24, color: scheme.onSurface),
                const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The card over the page that lists what there is.
class _Chooser extends StatelessWidget {
  const _Chooser({
    super.key,
    required this.children,
    required this.onConnect,
    required this.onDone,
  });

  final List<Widget> children;
  final VoidCallback onConnect;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    // Escape puts away the list alone, not the page behind it.
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onDone},
      child: _TakesFocus(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 57, 8, 8),
          child: Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(28),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Material(
                      type: MaterialType.transparency,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: scheme.outlineVariant),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onConnect,
                        child: SizedBox(
                          height: 32,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(width: 8),
                              Icon(
                                Icons.add_rounded,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                context.l10n.deskSoundConnect,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  ...children,
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Material(
                        color: scheme.primary,
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onDone,
                          child: Container(
                            height: 37,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Center(
                              widthFactor: 1,
                              child: Text(
                                context.l10n.quickSettingsDone,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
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
}

class _Choosable extends StatelessWidget {
  const _Choosable({
    required this.icon,
    required this.name,
    required this.onTap,
    this.detail,
    this.chosen = false,
  });

  final IconData icon;
  final String name;
  final String? detail;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final ink = chosen ? scheme.onPrimary : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Opacity(
        opacity: detail == null ? 1 : 0.5,
        child: Material(
          color: chosen ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(icon, size: 24, color: ink),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: ink,
                          ),
                        ),
                        if (detail case final detail?)
                          Text(
                            detail,
                            style: TextStyle(fontSize: 12, color: ink),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Autofocus alone leaves the keyboard with the panel, which has it already;
/// it gets it back when this goes.
class _TakesFocus extends StatefulWidget {
  const _TakesFocus({required this.child});

  final Widget child;

  @override
  State<_TakesFocus> createState() => _TakesFocusState();
}

class _TakesFocusState extends State<_TakesFocus> {
  final _node = FocusNode(debugLabel: 'Desktop sound list');

  @override
  void initState() {
    super.initState();
    _node.requestFocus();
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, child: widget.child);
}
