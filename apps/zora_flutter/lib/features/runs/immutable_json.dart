import 'dart:collection';

/// Detaches a JSON object from the producer before publishing it to readers.
///
/// The wire and local presentation models both use string keys. Scalars can be
/// shared, but nested lists and maps must never expose a writable reference.
Map<String, dynamic> freezeRow(Map row) =>
    UnmodifiableMapView<String, dynamic>({
      for (final entry in row.entries)
        entry.key as String: freezeJson(entry.value),
    });

/// Makes a JSON value safe to retain in a public snapshot.
Object? freezeJson(Object? value) => switch (value) {
  Map row => freezeRow(row),
  List items => List<dynamic>.unmodifiable(items.map(freezeJson)),
  _ => value,
};
