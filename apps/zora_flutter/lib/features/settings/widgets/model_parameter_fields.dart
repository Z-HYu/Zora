import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../model_parameters.dart';
import 'settings_surfaces.dart';

class ModelParameterFields extends StatelessWidget {
  const ModelParameterFields({
    super.key,
    required this.parameters,
    required this.onChanged,
    this.notice,
  });

  final ModelParameters parameters;
  final void Function(String name, Object value) onChanged;
  final String? notice;

  static const _labels = {
    'auto': '自动',
    'on': '开启',
    'off': '关闭',
    'low': '低',
    'medium': '中',
    'high': '高',
    'max': '最高',
  };

  @override
  Widget build(BuildContext context) {
    final palette = SettingsSurfacePalette.of(context);
    if (parameters.fields.isEmpty && notice == null) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.outline.withValues(alpha: .6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 16, color: palette.primary),
              const SizedBox(width: 6),
              Text(
                '模型参数',
                style: TextStyle(
                  color: palette.foreground,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                notice!,
                style: TextStyle(fontSize: 12, color: palette.mutedForeground),
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 500 ? 2 : 1;
              return Wrap(
                spacing: 12,
                children: [
                  for (final name in parameters.fields.keys)
                    SizedBox(
                      width: (constraints.maxWidth - (cols - 1) * 12) / cols,
                      child: _control(name, palette),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _control(String name, SettingsSurfacePalette palette) {
    final field = parameters.fields[name]!;
    final value = parameters.values[name];
    final title = field['title']?.toString() ?? name;
    final resolutions = field['resolutions'];
    final disabled =
        name == 'reasoningEffort' && parameters.values['thinking'] == 'off';
    final choices = field['enum'];
    final min = field['minimum'];
    final max = field['maximum'];
    final options = choices is List
        ? choices.cast<Object>()
        : min is int && max is int && max >= min && max - min <= 20
        ? List<Object>.generate(max - min + 1, (index) => index + min)
        : null;
    String label(Object option) {
      final resolution = resolutions is Map ? resolutions[option] : null;
      if (resolution != null) {
        return '$option  ·  ${resolution.toString().replaceAll("x", "×")}';
      }
      return _labels[option] ?? option.toString();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: palette.foreground,
            ),
          ),
          const SizedBox(height: 6),
          if (options != null)
            ZoraSelect<Object>(
              inputKey: ValueKey('model-param-$name'),
              value: value,
              options: options,
              label: label,
              error: parameters.errorFor(name),
              onChanged: disabled
                  ? null
                  : (choice) {
                      if (choice != null) onChanged(name, choice);
                    },
            )
          else
            ZoraField(
              key: ValueKey('model-param-$name'),
              initialValue: value?.toString() ?? '',
              error: parameters.errorFor(name),
              onChanged: (text) => onChanged(
                name,
                field['type'] == 'integer' ? int.tryParse(text) ?? text : text,
              ),
            ),
          if (field['description'] != null && parameters.errorFor(name) == null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                field['description'].toString(),
                style: TextStyle(
                  fontSize: 11.5,
                  color: palette.mutedForeground,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
