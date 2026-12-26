import '../runs/immutable_json.dart';

/// Only the controls supplied by the current endpoint are editable.
class ModelParameters {
  final Map<String, Map<String, dynamic>> fields;
  final Map<String, dynamic> values;

  const ModelParameters.empty() : fields = const {}, values = const {};
  const ModelParameters._(this.fields, this.values);

  factory ModelParameters.fromMetadata(Map metadata, {Map? draft}) {
    final schema = metadata['parameter_schema'];
    final properties = schema is Map ? schema['properties'] : null;
    if (properties is! Map) return const ModelParameters.empty();
    final saved = draft ?? metadata['parameters'];
    final fields = <String, Map<String, dynamic>>{};
    final values = <String, dynamic>{};
    for (final entry in properties.entries) {
      final key = entry.key;
      final field = entry.value;
      if (key is! String || field is! Map) continue;
      final choices = field['enum'];
      final type = field['type'];
      if (type != 'string' && type != 'integer') continue;
      final value =
          (saved is Map ? saved[key] : null) ??
          (key == 'thinking' ? metadata['default_thinking'] : null) ??
          field['default'];
      if (choices is List && choices.isEmpty) continue;
      fields[key] = freezeRow(field);
      values[key] = choices is List && !choices.contains(value)
          ? field['default'] ?? choices.first
          : value;
    }
    return ModelParameters._(
      Map.unmodifiable(fields),
      Map.unmodifiable(values),
    );
  }

  ModelParameters change(String key, Object value) {
    if (!fields.containsKey(key)) return this;
    return ModelParameters._(fields, Map.unmodifiable({...values, key: value}));
  }

  String? errorFor(String key) {
    final field = fields[key]!;
    final value = values[key];
    final choices = field['enum'];
    if (choices is List && !choices.contains(value)) return '请从列表中选择';
    if (field['type'] == 'integer') {
      final min = field['minimum'] as int?;
      final max = field['maximum'] as int?;
      if (value is! int ||
          (min != null && value < min) ||
          (max != null && value > max)) {
        return '请输入范围内的整数';
      }
    }
    final pattern = field['pattern'];
    if (pattern is String && !RegExp(pattern).hasMatch(value.toString())) {
      return field['description']?.toString() ?? '格式不正确';
    }
    return null;
  }

  bool get isValid => fields.keys.every((key) => errorFor(key) == null);
}
