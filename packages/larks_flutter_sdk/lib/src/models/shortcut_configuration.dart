enum LarksShortcutAction {
  shutdown,
  openApplications,
  openDashboard,
  openOverview,
  toggleVerticalMaximize,
  resizeGrowWidth,
  resizeShrinkWidth,
  resizeGrowHeight,
  resizeShrinkHeight,
  resetWindowHeight,
  resetWindowWidth,

  windowSwitcher,
  openClipboard,
  captureRegion,
  closeWindow,
  minimizeWindow,
  minimizeAllWindows,
  toggleMaximize,
  toggleFullscreen,
  toggleWindowAlwaysOnTop,
  releasePointer,
  lockScreen,
  volumeUp,
  volumeDown,
  volumeMute,
  brightnessUp,
  brightnessDown,
  nextKeyboardLayout,
  previousKeyboardLayout,
  openSettings,
  focusLeft,
  focusRight,
  focusUp,
  focusDown,
  previousWorkspace,
  nextWorkspace,
  moveToPreviousWorkspace,
  moveToNextWorkspace,
  switchWorkspace1,
  switchWorkspace2,
  switchWorkspace3,
  switchWorkspace4,
  switchWorkspace5,
  switchWorkspace6,
  switchWorkspace7,
  switchWorkspace8,
  switchWorkspace9,
  moveToWorkspace1,
  moveToWorkspace2,
  moveToWorkspace3,
  moveToWorkspace4,
  moveToWorkspace5,
  moveToWorkspace6,
  moveToWorkspace7,
  moveToWorkspace8,
  moveToWorkspace9;

  int? get workspaceNumber => switch (this) {
    switchWorkspace1 || moveToWorkspace1 => 1,
    switchWorkspace2 || moveToWorkspace2 => 2,
    switchWorkspace3 || moveToWorkspace3 => 3,
    switchWorkspace4 || moveToWorkspace4 => 4,
    switchWorkspace5 || moveToWorkspace5 => 5,
    switchWorkspace6 || moveToWorkspace6 => 6,
    switchWorkspace7 || moveToWorkspace7 => 7,
    switchWorkspace8 || moveToWorkspace8 => 8,
    switchWorkspace9 || moveToWorkspace9 => 9,
    _ => null,
  };

  bool get movesWindowToWorkspace => switch (this) {
    moveToWorkspace1 ||
    moveToWorkspace2 ||
    moveToWorkspace3 ||
    moveToWorkspace4 ||
    moveToWorkspace5 ||
    moveToWorkspace6 ||
    moveToWorkspace7 ||
    moveToWorkspace8 ||
    moveToWorkspace9 => true,
    _ => false,
  };
}

enum LarksShortcutInputKind { key, gesture }

enum LarksShortcutInputCategory {
  modifier,
  navigation,
  editing,
  punctuation,
  function,
  media,
  hardware,
  special,
  gesture,
}

enum LarksShortcutValidationKind { valid, conflict, invalid }

sealed class LarksShortcutTarget {
  const LarksShortcutTarget();

  factory LarksShortcutTarget.fromJson(Map<String, Object?> json) {
    return switch (json['type']) {
      'pluginAction' => LarksShortcutPluginActionTarget(json['id'] as String),
      'larksAction' => LarksShortcutActionTarget(
        LarksShortcutAction.values.byName(json['action'] as String),
      ),
      'spawn' => LarksShortcutSpawnTarget(
        (json['command'] as List<Object?>).whereType<String>().toList(),
        desktopFileId: json['desktopFileId'] as String?,
      ),
      'spawnSh' => LarksShortcutSpawnShTarget(json['command'] as String),
      _ => throw const FormatException('invalid shortcut target'),
    };
  }

  Map<String, Object> toJson();
}

class LarksShortcutActionTarget extends LarksShortcutTarget {
  const LarksShortcutActionTarget(this.action);

  final LarksShortcutAction action;

  @override
  Map<String, Object> toJson() => <String, Object>{
    'type': 'larksAction',
    'action': action.name,
  };
}

class PluginActionDescriptor {
  const PluginActionDescriptor({
    required this.id,
    required this.label,
    required this.description,
    required this.provider,
  });
  factory PluginActionDescriptor.fromJson(Map<String, Object?> json) =>
      PluginActionDescriptor(
        id: json['id'] as String,
        label: json['label'] as String,
        description: json['description'] as String,
        provider: json['provider'] as String,
      );
  final String id;
  final String label;
  final String description;
  final String provider;
  @override
  bool operator ==(Object other) =>
      other is PluginActionDescriptor && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class LarksShortcutPluginActionTarget extends LarksShortcutTarget {
  const LarksShortcutPluginActionTarget(this.id, {this.descriptor});
  final String id;
  final PluginActionDescriptor? descriptor;
  @override
  Map<String, Object> toJson() => {'type': 'pluginAction', 'id': id};
}

class LarksShortcutSpawnTarget extends LarksShortcutTarget {
  LarksShortcutSpawnTarget(List<String> command, {this.desktopFileId})
    : command = List<String>.unmodifiable(command);

  final List<String> command;
  final String? desktopFileId;

  @override
  Map<String, Object> toJson() => <String, Object>{
    'type': 'spawn',
    'command': command,
    'desktopFileId': ?desktopFileId,
  };
}

class LarksShortcutSpawnShTarget extends LarksShortcutTarget {
  const LarksShortcutSpawnShTarget(this.command);

  final String command;

  @override
  Map<String, Object> toJson() => <String, Object>{
    'type': 'spawnSh',
    'command': command,
  };
}

class LarksShortcutBinding {
  const LarksShortcutBinding({required this.shortcut, required this.target});

  /// Canonical shortcut text is the binding's unique identity.
  final String shortcut;
  final LarksShortcutTarget target;

  factory LarksShortcutBinding.fromJson(Map<String, Object?> json) {
    return LarksShortcutBinding(
      shortcut: json['shortcut'] as String,
      target: LarksShortcutTarget.fromJson(
        (json['target'] as Map<Object?, Object?>).cast<String, Object?>(),
      ),
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'shortcut': shortcut,
    'target': target.toJson(),
  };
}

class LarksShortcutInput {
  LarksShortcutInput({
    required this.canonical,
    required this.kind,
    required this.category,
    required List<String> aliases,
  }) : aliases = List<String>.unmodifiable(aliases);

  final String canonical;
  final LarksShortcutInputKind kind;
  final LarksShortcutInputCategory category;
  final List<String> aliases;

  factory LarksShortcutInput.fromJson(Map<String, Object?> json) {
    return LarksShortcutInput(
      canonical: json['canonical'] as String,
      kind: LarksShortcutInputKind.values.byName(json['kind'] as String),
      category: LarksShortcutInputCategory.values.byName(
        json['category'] as String,
      ),
      aliases: (json['aliases'] as List<Object?>).whereType<String>().toList(),
    );
  }
}

class LarksShortcutConfiguration {
  LarksShortcutConfiguration({
    required this.revision,
    required List<LarksShortcutBinding> shortcuts,
    required List<LarksShortcutAction> supportedActions,
    required List<LarksShortcutInput> supportedInputs,
    List<PluginActionDescriptor> pluginActions = const [],
    this.actionGeneration = 0,
  }) : shortcuts = List<LarksShortcutBinding>.unmodifiable(
         shortcuts.map((binding) {
           final target = binding.target;
           if (target is! LarksShortcutPluginActionTarget) return binding;
           final matches = pluginActions.where(
             (action) => action.id == target.id,
           );
           return LarksShortcutBinding(
             shortcut: binding.shortcut,
             target: LarksShortcutPluginActionTarget(
               target.id,
               descriptor: matches.firstOrNull,
             ),
           );
         }),
       ),
       pluginActions = List.unmodifiable(pluginActions),
       supportedActions = List<LarksShortcutAction>.unmodifiable(
         supportedActions,
       ),
       supportedInputs = List<LarksShortcutInput>.unmodifiable(supportedInputs);

  final int revision;
  final List<LarksShortcutBinding> shortcuts;
  final List<LarksShortcutAction> supportedActions;
  final List<PluginActionDescriptor> pluginActions;
  final int actionGeneration;
  List<Object> get actionChoices => [...supportedActions, ...pluginActions];
  final List<LarksShortcutInput> supportedInputs;

  factory LarksShortcutConfiguration.fromJson(Map<String, Object?> json) {
    return LarksShortcutConfiguration(
      revision: json['revision'] as int? ?? 0,
      actionGeneration: json['action_generation'] as int? ?? 0,
      pluginActions: (json['plugin_actions'] as List? ?? [])
          .map(
            (a) => PluginActionDescriptor.fromJson(
              (a as Map).cast<String, Object?>(),
            ),
          )
          .toList(),
      shortcuts: (json['shortcuts'] as List<Object?>? ?? const <Object?>[])
          .whereType<Map<String, Object?>>()
          .map(LarksShortcutBinding.fromJson)
          .toList(growable: false),
      supportedActions:
          (json['supported_actions'] as List<Object?>? ?? const <Object?>[])
              .whereType<String>()
              .map(LarksShortcutAction.values.byName)
              .toList(growable: false),
      supportedInputs:
          (json['supported_inputs'] as List<Object?>? ?? const <Object?>[])
              .whereType<Map<String, Object?>>()
              .map(LarksShortcutInput.fromJson)
              .toList(growable: false),
    );
  }
}

class LarksShortcutValidation {
  const LarksShortcutValidation({
    required this.revision,
    required this.kind,
    this.canonical,
    this.conflict,
    this.error,
  });

  final int revision;
  final LarksShortcutValidationKind kind;
  final String? canonical;
  final LarksShortcutBinding? conflict;
  final String? error;

  bool get isValid => kind == LarksShortcutValidationKind.valid;

  factory LarksShortcutValidation.fromJson(Map<String, Object?> json) {
    final conflict = json['conflict'];
    return LarksShortcutValidation(
      revision: json['revision'] as int? ?? 0,
      kind: LarksShortcutValidationKind.values.byName(json['kind'] as String),
      canonical: json['canonical'] as String?,
      conflict: conflict is Map<String, Object?>
          ? LarksShortcutBinding.fromJson(conflict)
          : null,
      error: json['error'] as String?,
    );
  }
}
