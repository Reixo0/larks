/// The microphones PipeWire has, read with its own tools. Without Flutter,
/// so `dart test` can run it.
library;

import 'dart:convert';

typedef Microphone = ({int id, String name, String label, bool active});

/// What `pw-dump` says about them.
List<Microphone> microphonesOf(String dump) {
  final Object? objects;
  try {
    objects = jsonDecode(dump);
  } on FormatException {
    return const [];
  }
  if (objects is! List) return const [];
  String? current;
  final found = <({int id, String name, String label})>[];
  for (final object in objects.whereType<Map<String, Object?>>()) {
    if (object case {
      'props': {'metadata.name': 'default'},
      'metadata': final List<Object?> entries,
    }) {
      for (final entry in entries) {
        if (entry case {
          'key': 'default.audio.source',
          'value': {'name': final String name},
        }) {
          current = name;
        }
      }
    }
    if (object case {
      'id': final int id,
      'info': {
        'props':
            {'media.class': 'Audio/Source', 'node.name': final String name} &&
            final Map<String, Object?> props,
      },
    }) {
      found.add((
        id: id,
        name: name,
        label: soundDeviceLabel(props['node.description'] as String? ?? name),
      ));
    }
  }
  return [
    for (final mic in found)
      (
        id: mic.id,
        name: mic.name,
        label: mic.label,
        active: mic.name == current,
      ),
  ]..sort((a, b) => a.label.compareTo(b.label));
}

/// ALSA puts the card's name before every one of its devices.
String soundDeviceLabel(String description) {
  const card = 'Built-in Audio ';
  return description.startsWith(card) && description.length > card.length
      ? description.substring(card.length)
      : description;
}
