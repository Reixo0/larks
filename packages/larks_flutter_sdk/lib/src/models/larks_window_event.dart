import 'package:flutter/widgets.dart';
import 'package:larks_sdk/windows.dart';

export 'package:larks_sdk/windows.dart' show LarksWindowAction;

sealed class LarksWindowEvent {
  const LarksWindowEvent({required this.windowId});

  final int windowId;
}

enum LarksWindowPlacementPhase { begin, update, end }

enum LarksWindowPlacementChange { move, resize }

@immutable
class LarksWindowPlacementEvent extends LarksWindowEvent {
  const LarksWindowPlacementEvent({
    required this.sequence,
    required super.windowId,
    required this.contentRect,
    required this.monitorId,
    required this.workspaceId,
    required this.phase,
    required this.change,
  });

  final int sequence;
  final Rect contentRect;
  final int monitorId;
  final int workspaceId;
  final LarksWindowPlacementPhase phase;
  final LarksWindowPlacementChange change;
}

@immutable
class LarksWindowActionEvent extends LarksWindowEvent {
  const LarksWindowActionEvent({required super.windowId, required this.action});

  final LarksWindowAction action;
}
